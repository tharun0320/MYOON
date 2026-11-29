import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:wearnow_customer/core/config/supabase_config.dart';
import 'package:wearnow_customer/features/auth/data/repositories/supabase_auth_repository.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/auth/domain/auth_state.dart';
import 'package:wearnow_customer/features/auth/domain/google_sign_in_failure.dart';

import 'package:wearnow_customer/features/auth/domain/auth_redirect.dart';

Map<String, dynamic> user() => {
  'id': '00000000-0000-0000-0000-000000000001',
  'aud': 'authenticated',
  'created_at': '2026-01-01T00:00:00Z',
  'app_metadata': {},
  'user_metadata': {'display_name': 'Test Customer'},
  'email': 'synthetic@example.test',
};
Map<String, dynamic> session() {
  final header = base64Url
      .encode(utf8.encode('{"alg":"HS256"}'))
      .replaceAll('=', '');
  final payload = base64Url
      .encode(
        utf8.encode(
          jsonEncode({
            'sub': user()['id'],
            'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
          }),
        ),
      )
      .replaceAll('=', '');
  return {
    'access_token': '$header.$payload.test-signature',
    'refresh_token': 'test-only-refresh',
    'token_type': 'bearer',
    'expires_in': 3600,
    'user': user(),
  };
}

SupabaseAuthRepository repository(
  Future<http.Response> Function(http.Request) handler,
) => SupabaseAuthRepository(
  sb.SupabaseClient(
    'https://new-project.example.test',
    'sb_publishable_test',
    httpClient: MockClient(handler),
    authOptions: sb.AuthClientOptions(
      autoRefreshToken: false,
      pkceAsyncStorage: _MemoryPkce(),
    ),
  ),
);
void main() {
  test(
    'approved config rejects legacy, secret keys and mismatched origins',
    () {
      expect(
        () => const SupabaseDevelopmentConfig(
          enabled: true,
          projectRef: 'aaaaaaaaaaaaaaaaaaaa',
          url: 'https://aaaaaaaaaaaaaaaaaaaa.supabase.co',
          publishableKey: 'sb_publishable_test',
        ).validate(),
        returnsNormally,
      );
      expect(
        () => const SupabaseDevelopmentConfig(
          enabled: true,
          projectRef: 'aaaaaaaaaaaaaaaaaaaa',
          url: 'https://other.supabase.co',
          publishableKey: 'sb_publishable_test',
        ).validate(),
        throwsStateError,
      );
      expect(
        () => const SupabaseDevelopmentConfig(
          enabled: true,
          projectRef: 'aaaaaaaaaaaaaaaaaaaa',
          url: 'https://aaaaaaaaaaaaaaaaaaaa.supabase.co',
          publishableKey: 'sb_secret_test',
        ).validate(),
        throwsStateError,
      );
      expect(
        () => const SupabaseDevelopmentConfig(
          enabled: true,
          projectRef: 'cwqglcjymkdkpyqyovxp',
          url: 'https://cwqglcjymkdkpyqyovxp.supabase.co',
          publishableKey: 'sb_publishable_test',
        ).validate(),
        throwsStateError,
      );
    },
  );
  test('registration without session requires verification; no authenticated state', () async {
    final r = repository((request) async {
      expect(request.url.path, '/auth/v1/signup');
      return http.Response(jsonEncode(user()), 200);
    });
    addTearDown(() async {
      await r.dispose();
      await r.client.dispose();
    });
    final c = ProviderContainer(
      overrides: [authRepositoryProvider.overrideWithValue(r)],
    );
    addTearDown(c.dispose);
    await c
        .read(authControllerProvider.notifier)
        .signUpWithEmail(
          'synthetic@example.test',
          'Test-only-password!',
          'Test Customer',
        );
    expect(r.currentUser, isNull);
    expect(
      c.read(authControllerProvider),
      isA<AuthEmailVerificationRequired>(),
    );
  });
  test(
    'SDK email login and logout create and clear a session (mock HTTP)',
    () async {
      final r = repository(
        (request) async => http.Response(
          request.url.path.endsWith('/logout') ? '{}' : jsonEncode(session()),
          200,
        ),
      );
      addTearDown(() async {
        await r.dispose();
        await r.client.dispose();
      });
      final result = await r.signInWithEmail(
        email: 'synthetic@example.test',
        password: 'Test-only-password!',
      );
      expect(result.id, user()['id']);
      expect(r.currentUser, isNotNull);
      await r.signOut();
      expect(r.currentUser, isNull);
    },
  );
  test(
    'invalid credentials are sanitized; passwords never become state text',
    () async {
      final r = repository(
        (request) async => http.Response(
          '{"error_code":"invalid_credentials","msg":"Invalid login credentials"}',
          400,
        ),
      );
      addTearDown(() async {
        await r.dispose();
        await r.client.dispose();
      });
      final c = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(r)],
      );
      addTearDown(c.dispose);
      await c
          .read(authControllerProvider.notifier)
          .signInWithEmail('synthetic@example.test', 'do-not-log');
      expect(c.read(authControllerProvider), isA<AuthError>());
      expect(
        (c.read(authControllerProvider) as AuthError).message,
        'Invalid email or password.',
      );
    },
  );
  test('phone verify requires a real requested challenge; reset needs recovery session; Google gated', () async {
    final paths = <String>[];
    final r = repository((request) async {
      paths.add(request.url.path);
      return http.Response(
        request.url.path.endsWith('/verify') ? jsonEncode(session()) : '{}',
        200,
      );
    });
    addTearDown(() async {
      await r.dispose();
      await r.client.dispose();
    });
    await expectLater(
      r.verifyOtp(verificationId: '', otp: '123456'),
      throwsStateError,
    );
    await expectLater(
      r.resetPassword(code: 'invented', newPassword: 'never-used'),
      throwsStateError,
    );
    await expectLater(
      r.signInWithGoogle(),
      throwsA(isA<GoogleSignInFailure>()),
    );
    expect(paths, isEmpty);
    await r.sendOtp(phoneNumber: '+919000000000');
    await r.verifyOtp(verificationId: '', otp: '123456');
    expect(paths, ['/auth/v1/otp', '/auth/v1/verify']);
    expect(r.currentUser, isNotNull);
  });
  test('SDK session serialization and restoration uses the same identity (mock transport)', () async {
    final first = repository(
      (r) async => http.Response(jsonEncode(session()), 200),
    );
    final second = repository(
      (r) async => http.Response(jsonEncode(session()), 200),
    );
    addTearDown(() async {
      await first.dispose();
      await first.client.dispose();
      await second.dispose();
      await second.client.dispose();
    });
    await first.signInWithEmail(
      email: 'synthetic@example.test',
      password: 'test-only',
    );
    await second.client.auth.recoverSession(
      jsonEncode(first.client.auth.currentSession!.toJson()),
    );
    expect(second.currentUser?.id, first.currentUser?.id);
  });
  test('recovery event enables update; update signs out and closes recovery authorization', () async {
    final paths = <String>[];
    final r = repository((request) async {
      paths.add(request.url.path);
      return http.Response(
        jsonEncode(
          request.url.path.endsWith('/user')
              ? user()
              : request.url.path.endsWith('/logout')
              ? {}
              : session(),
        ),
        200,
      );
    });
    addTearDown(() async {
      await r.dispose();
      await r.client.dispose();
    });
    await r.client.auth.verifyOTP(
      tokenHash: 'synthetic-test-only',
      type: sb.OtpType.recovery,
    );
    await Future<void>.delayed(Duration.zero);
    expect(r.isRecoverySession, isTrue);
    await r.resetPassword(code: '', newPassword: 'new-test-password!');
    expect(r.currentUser, isNull);
    expect(r.isRecoverySession, isFalse);
    expect(paths, contains('/auth/v1/user'));
  });
  test(
    'connected guard blocks guests, allows sessions and restricts recovery',
    () {
      expect(
        authenticatedRouteRedirect(
          path: '/home',
          signedIn: false,
          recovery: false,
        ),
        '/login',
      );
      expect(
        authenticatedRouteRedirect(
          path: '/login/email',
          signedIn: false,
          recovery: false,
        ),
        isNull,
      );
      expect(
        authenticatedRouteRedirect(
          path: '/login',
          signedIn: true,
          recovery: false,
        ),
        '/home',
      );
      expect(
        authenticatedRouteRedirect(
          path: '/account',
          signedIn: true,
          recovery: false,
        ),
        isNull,
      );
      expect(
        authenticatedRouteRedirect(
          path: '/home',
          signedIn: true,
          recovery: true,
        ),
        '/set-new-password',
      );
      expect(
        authenticatedRouteRedirect(
          path: '/set-new-password',
          signedIn: true,
          recovery: true,
        ),
        isNull,
      );
      expect(
        authenticatedRouteRedirect(
          path: '/set-new-password',
          signedIn: false,
          recovery: false,
        ),
        '/login',
      );
    },
  );
}

class _MemoryPkce extends sb.GotrueAsyncStorage {
  final values = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => values[key];
  @override
  Future<void> setItem({required String key, required String value}) async {
    values[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    values.remove(key);
  }
}
