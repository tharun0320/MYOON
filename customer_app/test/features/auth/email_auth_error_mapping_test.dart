import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:wearnow_customer/features/auth/data/repositories/preview_auth_repository.dart';
import 'package:wearnow_customer/features/auth/data/repositories/supabase_auth_repository.dart';
import 'package:wearnow_customer/features/auth/domain/auth_state.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';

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

/// Mock-HTTP Supabase repository that answers every call with [code].
SupabaseAuthRepository _failing(String code, {int status = 422}) =>
    SupabaseAuthRepository(
      sb.SupabaseClient(
        'https://new-project.example.test',
        'sb_publishable_test',
        httpClient: MockClient(
          (_) async => http.Response(
            '{"error_code":"$code","msg":"server text never shown"}',
            status,
          ),
        ),
        authOptions: sb.AuthClientOptions(
          autoRefreshToken: false,
          pkceAsyncStorage: _MemoryPkce(),
        ),
      ),
    );

Future<AuthState> _signUp(SupabaseAuthRepository r) async {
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
  return c.read(authControllerProvider);
}

void main() {
  const cases = {
    'user_already_exists':
        'An account already exists for this email. Sign in instead.',
    'email_exists':
        'An account already exists for this email. Sign in instead.',
    'email_address_invalid': 'Enter a valid email address.',
    'signup_disabled': 'Email registration is not available yet. Please use another sign-in option.',
    'email_provider_disabled': 'Email registration is not available yet. Please use another sign-in option.',
    'weak_password': 'Password does not meet the required security rules.',
  };
  for (final MapEntry(key: code, value: message) in cases.entries) {
    test('configured sign-up maps $code to a customer message', () async {
      final state = await _signUp(_failing(code));
      expect(state, isA<AuthError>());
      expect((state as AuthError).message, message);
    });
  }

  test('configured email login: unconfirmed account is explained', () async {
    final r = _failing('email_not_confirmed', status: 400);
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
    expect(
      (c.read(authControllerProvider) as AuthError).message,
      'Verify your email before signing in.',
    );
  });

  test('configured repository never yields the preview message', () async {
    final state = await _signUp(_failing('unexpected_failure', status: 500));
    expect(state, isA<AuthError>());
    expect((state as AuthError).message, isNot(contains('Frontend preview')));
  });

  test('only the unconfigured preview repository yields the preview '
      'registration message (the reported phone symptom)', () async {
    final c = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(PreviewAuthRepository()),
      ],
    );
    addTearDown(c.dispose);
    await c
        .read(authControllerProvider.notifier)
        .signUpWithEmail('synthetic@example.test', 'x', 'Test Customer');
    expect(
      (c.read(authControllerProvider) as AuthPreviewNotice).message,
      'Frontend preview: registration is unavailable. No account was created.',
    );
  });
}
