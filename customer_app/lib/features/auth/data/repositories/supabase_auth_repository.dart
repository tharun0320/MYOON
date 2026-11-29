import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../../../core/config/supabase_config.dart';
import '../../domain/models/auth_user.dart';
import '../../domain/google_sign_in_failure.dart';
import '../../domain/repositories/auth_repository.dart';

class SupabaseAuthRepository extends ConnectedAuthRepository
    implements EmailSignupVerifier {
  SupabaseAuthRepository(
    this.client, {
    this.googleEnabled = const bool.fromEnvironment(
      'SUPABASE_GOOGLE_LINKING_REVIEWED',
    ),
    this.googleLauncher,
    this.googleTimeout = const Duration(minutes: 3),
  }) {
    _subscription = client.auth.onAuthStateChange.listen(
      (event) {
        if (event.event == sb.AuthChangeEvent.passwordRecovery) {
          _recovery = true;
        }
        if (event.event == sb.AuthChangeEvent.signedOut) _recovery = false;
        _changes.add(currentUser);
      },
      onError: (Object _, StackTrace _) {
        _changes.addError(StateError('Session refresh failed. Sign in again.'));
      },
    );
  }
  final sb.SupabaseClient client;
  final bool googleEnabled;
  final Future<bool> Function(String, Map<String, String>)? googleLauncher;
  final Duration googleTimeout;
  bool _googleInProgress = false;
  final _changes = StreamController<AuthUser?>.broadcast();
  late final StreamSubscription<sb.AuthState> _subscription;
  bool _recovery = false;
  String? _phone;

  @override
  bool get isRecoverySession => _recovery;
  AuthUser _map(sb.User user) {
    final meta = user.userMetadata;
    final name =
        (meta?['display_name'] as String?) ??
        (meta?['full_name'] as String?) ??
        (meta?['name'] as String?);
    final photo =
        (meta?['avatar_url'] as String?) ?? (meta?['picture'] as String?);
    return AuthUser(
      id: user.id,
      email: user.email,
      phoneNumber: user.phone,
      displayName: name,
      photoUrl: photo,
    );
  }

  @override
  AuthUser? get currentUser =>
      (client.auth.currentSession == null ||
          client.auth.currentSession!.isExpired)
      ? null
      : _map(client.auth.currentSession!.user);
  @override
  Stream<AuthUser?> get authStateChanges => _changes.stream;
  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final response = await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    if (response.session == null || response.user == null) {
      throw StateError('No session returned.');
    }
    return _map(response.user!);
  }

  @override
  Future<AuthUser> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
  }) async {
    final response = await client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'display_name': fullName.trim()},
      emailRedirectTo: SupabaseDevelopmentConfig.callback,
    );
    final user = response.user;
    if (user == null) {
      throw StateError('Registration response unavailable.');
    }
    if (response.session != null) {
      // Hosted email confirmation is off: never accept an unverified email.
      await client.auth.signOut();
      throw StateError('Email verification is not enforced by the provider.');
    }
    if (user.identities != null && user.identities!.isEmpty) {
      // Supabase's obfuscated response for an already-registered email.
      throw const sb.AuthException(
        'User already registered',
        code: 'user_already_exists',
      );
    }
    return _map(user); // No session until the emailed code is verified.
  }

  @override
  Future<AuthUser> verifySignupCode({
    required String email,
    required String code,
  }) async {
    final response = await client.auth.verifyOTP(
      email: email.trim(),
      token: code.trim(),
      type: sb.OtpType.signup,
    );
    if (response.session == null || response.user == null) {
      throw StateError('Verification did not create a session.');
    }
    return _map(response.user!);
  }

  @override
  Future<void> resendSignupCode({required String email}) =>
      client.auth.resend(type: sb.OtpType.signup, email: email.trim());

  @override
  Future<void> sendOtp({required String phoneNumber}) async {
    if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phoneNumber)) {
      throw ArgumentError('Invalid phone number');
    }
    await client.auth.signInWithOtp(phone: phoneNumber);
    _phone = phoneNumber;
  }

  @override
  Future<AuthUser> verifyOtp({
    required String verificationId,
    required String otp,
  }) async {
    if (_phone == null) throw StateError('Request a code first.');
    final response = await client.auth.verifyOTP(
      phone: _phone,
      token: otp,
      type: sb.OtpType.sms,
    );
    if (response.session == null || response.user == null) {
      throw StateError('Verification did not create a session.');
    }
    _phone = null;
    return _map(response.user!);
  }

  @override
  Future<void> sendPasswordResetEmail({required String email}) =>
      client.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: SupabaseDevelopmentConfig.callback,
      );
  @override
  Future<void> resetPassword({
    required String code,
    required String newPassword,
  }) async {
    if (!_recovery ||
        (client.auth.currentSession == null ||
            client.auth.currentSession!.isExpired)) {
      throw StateError('Open a valid recovery link first.');
    }
    await client.auth.updateUser(sb.UserAttributes(password: newPassword));
    await client.auth.signOut();
    _recovery = false;
  }

  @override
  Future<AuthUser> signInWithGoogle() async {
    if (!googleEnabled) {
      throw const GoogleSignInFailure(GoogleSignInFailureReason.configuration);
    }
    if (_googleInProgress) {
      throw const GoogleSignInFailure(GoogleSignInFailureReason.busy);
    }
    if (currentUser != null) {
      throw StateError('Sign out before changing login methods.');
    }
    final result = Completer<sb.Session>();
    _googleInProgress = true;
    final subscription = client.auth.onAuthStateChange.listen(
      (event) {
        if (event.event == sb.AuthChangeEvent.signedIn &&
            event.session != null &&
            event.session!.user.identities?.any(
                  (identity) => identity.provider == 'google',
                ) ==
                true &&
            !result.isCompleted) {
          result.complete(event.session!);
        }
      },
      onError: (Object error, StackTrace _) {
        if (!result.isCompleted) {
          result.completeError(_googleFailure(error));
        }
      },
    );
    final timer = Timer(googleTimeout, () {
      if (!result.isCompleted) {
        result.completeError(
          const GoogleSignInFailure(GoogleSignInFailureReason.incomplete),
        );
      }
    });
    try {
      // Listen to both futures immediately: a callback can arrive before the
      // platform browser-launch future completes, including an error callback.
      final responses = await Future.wait<Object>([
        () async {
          const query = {'prompt': 'select_account'};
          final launched =
              await (googleLauncher?.call(
                    SupabaseDevelopmentConfig.callback,
                    query,
                  ) ??
                  client.auth.signInWithOAuth(
                    sb.OAuthProvider.google,
                    redirectTo: SupabaseDevelopmentConfig.callback,
                    authScreenLaunchMode: sb.LaunchMode.externalApplication,
                    queryParams: query,
                  ));
          if (!launched) {
            throw const GoogleSignInFailure(
              GoogleSignInFailureReason.configuration,
            );
          }
          return launched;
        }(),
        result.future,
      ], eagerError: true);
      return _map((responses[1] as sb.Session).user);
    } catch (error) {
      throw _googleFailure(error);
    } finally {
      timer.cancel();
      await subscription.cancel();
      _googleInProgress = false;
    }
  }

  GoogleSignInFailure _googleFailure(Object error) {
    if (error is GoogleSignInFailure) return error;
    if (error is sb.AuthException) {
      if (error.code == 'access_denied') {
        return const GoogleSignInFailure(GoogleSignInFailureReason.cancelled);
      }
      if (error.code == 'provider_disabled' ||
          error.code == 'validation_failed') {
        return const GoogleSignInFailure(
          GoogleSignInFailureReason.configuration,
        );
      }
    }
    return const GoogleSignInFailure(GoogleSignInFailureReason.network);
  }

  @override
  Future<void> signOut() => client.auth.signOut();
  Future<void> dispose() async {
    await _subscription.cancel();
    await _changes.close();
  }
}
