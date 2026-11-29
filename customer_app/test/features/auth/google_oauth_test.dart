import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:wearnow_customer/core/config/supabase_config.dart';
import 'package:wearnow_customer/features/auth/data/repositories/supabase_auth_repository.dart';
import 'package:wearnow_customer/features/auth/domain/auth_state.dart';
import 'package:wearnow_customer/features/auth/domain/google_sign_in_failure.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';

import 'supabase_auth_test.dart' as fixtures;

void main() {
  late sb.SupabaseClient client;
  setUp(() {
    client = sb.SupabaseClient(
      'https://synthetic.example.test',
      'sb_publishable_test',
      httpClient: MockClient((_) async {
        final data = fixtures.session();
        (data['user'] as Map<String, dynamic>)['identities'] = [
          {
            'id': 'google-test-sub',
            'user_id': fixtures.user()['id'],
            'provider': 'google',
            'identity_data': <String, dynamic>{},
          },
        ];
        return http.Response(jsonEncode(data), 200);
      }),
      authOptions: const sb.AuthClientOptions(autoRefreshToken: false),
    );
  });
  tearDown(() => client.dispose());

  test(
    'browser launch alone never authenticates; timeout releases loading',
    () async {
      final r = SupabaseAuthRepository(
        client,
        googleEnabled: true,
        googleTimeout: const Duration(milliseconds: 10),
        googleLauncher: (redirect, query) async {
          expect(redirect, SupabaseDevelopmentConfig.callback);
          expect(query, {'prompt': 'select_account'});
          return true;
        },
      );
      addTearDown(r.dispose);
      final container = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(r)],
      );
      addTearDown(container.dispose);
      final pending = container
          .read(authControllerProvider.notifier)
          .signInWithGoogle();
      expect(container.read(authControllerProvider), isA<AuthLoading>());
      await pending;
      expect(r.currentUser, isNull);
      expect(container.read(authControllerProvider), isA<AuthError>());
      expect(
        (container.read(authControllerProvider) as AuthError).message,
        contains('did not finish'),
      );
    },
  );

  for (final reason in ['launch', 'denied', 'network']) {
    test('$reason failure has safe feedback and no session', () async {
      final r = SupabaseAuthRepository(
        client,
        googleEnabled: true,
        googleLauncher: (_, _) async {
          if (reason == 'denied') {
            throw const sb.AuthException(
              'sensitive-provider-url',
              code: 'access_denied',
            );
          }
          if (reason == 'network') throw StateError('sensitive-provider-url');
          return false;
        },
      );
      addTearDown(r.dispose);
      final container = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(r)],
      );
      addTearDown(container.dispose);
      await container.read(authControllerProvider.notifier).signInWithGoogle();
      final state = container.read(authControllerProvider) as AuthError;
      expect(state.message, isNot(contains('sensitive-provider-url')));
      expect(
        state.message,
        contains(switch (reason) {
          'denied' => 'cancelled',
          'network' => 'connection',
          _ => 'not configured',
        }),
      );
      expect(r.currentUser, isNull);
    });
  }

  test(
    'Google SDK session completes pending request; duplicate launch rejected',
    () async {
      final launched = Completer<void>();
      final r = SupabaseAuthRepository(
        client,
        googleEnabled: true,
        googleLauncher: (_, _) async {
          launched.complete();
          return true;
        },
      );
      addTearDown(r.dispose);
      final pending = r.signInWithGoogle();
      await launched.future;
      await expectLater(
        r.signInWithGoogle(),
        throwsA(isA<GoogleSignInFailure>()),
      );
      await client.auth.signInWithIdToken(
        provider: sb.OAuthProvider.google,
        idToken: 'synthetic-test-only',
      );
      expect((await pending).id, fixtures.user()['id']);
      expect(r.currentUser?.id, fixtures.user()['id']);
      // Repeated calls cannot attach a new identity to the signed-in customer.
      await expectLater(r.signInWithGoogle(), throwsStateError);
    },
  );
}
