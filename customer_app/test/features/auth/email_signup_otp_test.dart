import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:wearnow_customer/features/auth/data/repositories/preview_auth_repository.dart';
import 'package:wearnow_customer/features/auth/data/repositories/supabase_auth_repository.dart';
import 'package:wearnow_customer/features/auth/domain/auth_state.dart';
import 'package:wearnow_customer/features/auth/domain/models/auth_user.dart';
import 'package:wearnow_customer/features/auth/domain/repositories/auth_repository.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/otp_verification_screen.dart';

// Synthetic values only. No network: every call is answered by MockClient.
const _email = 'synthetic@example.test';

class _MemoryPkce extends sb.GotrueAsyncStorage {
  final _values = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => _values[key];
  @override
  Future<void> removeItem({required String key}) async => _values.remove(key);
  @override
  Future<void> setItem({required String key, required String value}) async =>
      _values[key] = value;
}

Map<String, dynamic> _user({List<dynamic>? identities}) => {
  'id': '00000000-0000-0000-0000-000000000001',
  'aud': 'authenticated',
  'created_at': '2026-01-01T00:00:00Z',
  'app_metadata': {},
  'user_metadata': {'display_name': 'Test Customer'},
  'email': _email,
  'identities': ?identities,
};

Map<String, dynamic> _session() {
  String enc(String s) => base64Url.encode(utf8.encode(s)).replaceAll('=', '');
  final payload = enc(
    jsonEncode({
      'sub': _user()['id'],
      'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
    }),
  );
  return {
    'access_token': '${enc('{"alg":"HS256"}')}.$payload.sig',
    'refresh_token': 'test-only-refresh',
    'token_type': 'bearer',
    'expires_in': 3600,
    'user': _user(),
  };
}

class _Harness {
  _Harness(Future<http.Response> Function(http.Request) handler) {
    repo = SupabaseAuthRepository(
      sb.SupabaseClient(
        'https://new-project.example.test',
        'sb_publishable_test',
        httpClient: MockClient((r) async {
          requests.add(r);
          return handler(r);
        }),
        authOptions: sb.AuthClientOptions(
          autoRefreshToken: false,
          pkceAsyncStorage: _MemoryPkce(),
        ),
      ),
    );
    container = ProviderContainer(
      overrides: [authRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(() async {
      container.dispose();
      await repo.dispose();
      await repo.client.dispose();
    });
  }
  late final SupabaseAuthRepository repo;
  late final ProviderContainer container;
  final requests = <http.Request>[];
  AuthController get controller =>
      container.read(authControllerProvider.notifier);
  AuthState get state => container.read(authControllerProvider);
}

http.Response _err(String code, {int status = 403}) => http.Response(
  '{"error_code":"$code","msg":"server text never shown"}',
  status,
);

void main() {
  test('signup requests a code and creates NO session', () async {
    final h = _Harness(
      (_) async => http.Response(
        jsonEncode(
          _user(
            identities: [
              {
                'id': 'identity-1',
                'user_id': '00000000-0000-0000-0000-000000000001',
                'identity_data': {'email': _email},
                'provider': 'email',
                'created_at': '2026-01-01T00:00:00Z',
                'last_sign_in_at': '2026-01-01T00:00:00Z',
                'updated_at': '2026-01-01T00:00:00Z',
              },
            ],
          ),
        ),
        200,
      ),
    );
    await h.controller.signUpWithEmail(
      _email,
      'Test-only-password!',
      'Test Customer',
    );
    expect(h.state, isA<AuthEmailVerificationRequired>());
    expect((h.state as AuthEmailVerificationRequired).email, _email);
    expect(h.repo.currentUser, isNull);
  });

  test(
    'provider session on signup (confirmation disabled) is refused',
    () async {
      final h = _Harness(
        (r) async => http.Response(
          r.url.path.endsWith('/logout') ? '{}' : jsonEncode(_session()),
          200,
        ),
      );
      await h.controller.signUpWithEmail(
        _email,
        'Test-only-password!',
        'Test Customer',
      );
      expect(h.state, isA<AuthError>());
      expect(h.repo.currentUser, isNull);
    },
  );

  test(
    'already-registered email (empty identities) maps to sign-in message',
    () async {
      final h = _Harness(
        (_) async => http.Response(jsonEncode(_user(identities: [])), 200),
      );
      await h.controller.signUpWithEmail(
        _email,
        'Test-only-password!',
        'Test Customer',
      );
      expect(
        (h.state as AuthError).message,
        'An account already exists for this email. Sign in instead.',
      );
    },
  );

  test('correct code verifies with type=signup and authenticates', () async {
    final h = _Harness((_) async => http.Response(jsonEncode(_session()), 200));
    await h.controller.verifySignupCode(_email, '123456');
    final body = jsonDecode(h.requests.single.body) as Map<String, dynamic>;
    expect(h.requests.single.url.path, '/auth/v1/verify');
    expect(body['type'], 'signup');
    expect(body['email'], _email);
    expect(body['token'], '123456');
    expect(h.state, isA<AuthAuthenticated>());
  });

  test('invalid, expired and already-used codes show the same safe message', () async {
    for (final code in ['otp_expired', 'validation_failed']) {
      final h = _Harness((_) async => _err(code));
      await h.controller.verifySignupCode(_email, '000000');
      expect(
        (h.state as AuthError).message,
        'This code is incorrect, expired or already used. Request a new code.',
      );
      expect(h.repo.currentUser, isNull);
    }
  });

  test(
    'resend calls the resend endpoint with type=signup; rate limit mapped',
    () async {
      final ok = _Harness(
        (_) async => http.Response('{"message_id":"m"}', 200),
      );
      await ok.controller.resendSignupCode(_email);
      expect(ok.requests.single.url.path, '/auth/v1/resend');
      expect((jsonDecode(ok.requests.single.body) as Map)['type'], 'signup');
      expect(ok.state, isA<AuthEmailVerificationRequired>());

      final limited = _Harness(
        (_) async => _err('over_email_send_rate_limit', status: 429),
      );
      await limited.controller.resendSignupCode(_email);
      expect(
        (limited.state as AuthError).message,
        'Too many requests. Please wait and try again.',
      );
    },
  );

  test('preview repository stays isolated: no code step, honest notice', () async {
    final repo = PreviewAuthRepository();
    final c = ProviderContainer(
      overrides: [authRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(() {
      c.dispose();
      repo.dispose();
    });
    await c
        .read(authControllerProvider.notifier)
        .signUpWithEmail(_email, 'x', 'T');
    expect(
      (c.read(authControllerProvider) as AuthPreviewNotice).message,
      'Frontend preview: registration is unavailable. No account was created.',
    );
    await c
        .read(authControllerProvider.notifier)
        .verifySignupCode(_email, '123456');
    expect(c.read(authControllerProvider), isA<AuthPreviewNotice>());
  });

  testWidgets('email code screen: length, cooldown, resend limit, verify', (
    tester,
  ) async {
    final fake = _FakeVerifier();
    final container = ProviderContainer(
      overrides: [authRepositoryProvider.overrideWithValue(fake)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: OtpVerificationScreen(email: _email)),
      ),
    );
    await tester.pump();
    expect(find.text(_email), findsOneWidget);
    expect(find.textContaining('01:00'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('otp_input')), '123456');
    await tester.pump();
    await tester.tap(find.text('Verify & Continue'));
    await tester.pump();
    await tester.pump();
    expect(fake.verified, [_email]);
    expect(
      find.textContaining('incorrect, expired or already used'),
      findsOneWidget,
    );

    // Cooldown elapses; each resend is allowed until the limit of three.
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 61));
      await tester.tap(find.text('Resend code'));
      await tester.pump();
      await tester.pump();
    }
    expect(fake.resent, 3);
    await tester.pump(const Duration(seconds: 61));
    expect(find.textContaining('Resend limit reached'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}

class _FakeVerifier extends ConnectedAuthRepository
    implements EmailSignupVerifier {
  final verified = <String>[];
  var resent = 0;
  @override
  bool get isRecoverySession => false;
  @override
  Future<AuthUser> verifySignupCode({
    required String email,
    required String code,
  }) async {
    verified.add(email);
    throw const sb.AuthException('bad', code: 'otp_expired');
  }

  @override
  Future<void> resendSignupCode({required String email}) async => resent++;
  @override
  Stream<AuthUser?> get authStateChanges => const Stream.empty();
  @override
  AuthUser? get currentUser => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
