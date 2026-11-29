import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/dev_otp_simulation_repository.dart';
import '../../data/repositories/preview_auth_repository.dart';
import '../../domain/auth_state.dart';
import '../../domain/google_sign_in_failure.dart';
import '../../domain/repositories/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final repo = DevOtpSimulationRepository.enabled
      ? DevOtpSimulationRepository()
      : PreviewAuthRepository();
  ref.onDispose(repo.dispose);
  return repo;
});

/// Shares the existing auth state across preview and configured SDK repositories.
class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    final repository = ref.watch(authRepositoryProvider);
    final subscription = repository.authStateChanges.listen(
      (user) {
        if (ref.mounted) {
          state = user == null
              ? const AuthUnauthenticated()
              : AuthAuthenticated(user);
        }
      },
      onError: (Object _, StackTrace _) {
        if (ref.mounted) {
          state = const AuthError('Session unavailable. Please sign in again.');
        }
      },
    );
    ref.onDispose(subscription.cancel);
    final user = repository.currentUser;
    return user == null ? const AuthInitial() : AuthAuthenticated(user);
  }

  Future<void> _preview(
    Future<void> Function(AuthRepository repository) action,
    String message, {
    AuthState? localView,
    AuthState? connectedSuccess,
  }) async {
    if (state is AuthLoading) return;
    state = const AuthLoading();
    try {
      await action(ref.read(authRepositoryProvider));
      if (!ref.mounted) return;
      final repository = ref.read(authRepositoryProvider);
      if (repository.isConfigured) {
        final user = repository.currentUser;
        state =
            connectedSuccess ??
            (user == null
                ? (localView ??
                      const AuthPreviewNotice(
                        'Check your email to confirm your account, if registration is eligible.',
                      ))
                : AuthAuthenticated(user));
        return;
      }
      state = const AuthPreviewNotice(
        'Frontend preview: authentication is unavailable. No session was created.',
      );
    } on GoogleSignInFailure catch (error) {
      if (ref.mounted) state = AuthError(error.message);
    } on UnsupportedError {
      if (ref.read(authRepositoryProvider).isConfigured) {
        if (ref.mounted) {
          state = const AuthError('Authentication provider is unavailable.');
        }
        return;
      }
      if (!ref.mounted) return;
      state = localView ?? AuthPreviewNotice(message);
    } on sb.AuthException catch (error) {
      if (!ref.mounted) return;
      final message = switch (error.code) {
        'invalid_credentials' => 'Invalid email or password.',
        'email_not_confirmed' => 'Verify your email before signing in.',
        'user_already_exists' || 'email_exists' =>
          'An account already exists for this email. Sign in instead.',
        'email_address_invalid' => 'Enter a valid email address.',
        'signup_disabled' || 'email_provider_disabled' => 'Email registration is not available yet. Please use another sign-in option.',
        'over_request_rate_limit' ||
        'over_email_send_rate_limit' ||
        'over_sms_send_rate_limit' =>
          'Too many requests. Please wait and try again.',
        'otp_expired' || 'otp_disabled' || 'validation_failed' => 'This code is incorrect, expired or already used. Request a new code.',
        'phone_provider_disabled' => 'Mobile sign-in is not available yet. Please use another sign-in option.',
        'weak_password' =>
          'Password does not meet the required security rules.',
        _ => 'Authentication could not be completed. Check provider configuration or try again.',
      };
      state = AuthError(message);
    } catch (_) {
      if (!ref.mounted) return;
      state = AuthError(
        ref.read(authRepositoryProvider).isConfigured
            ? 'Authentication could not be completed. Please try again.'
            : 'Authentication is unavailable in frontend preview.',
      );
    }
  }

  Future<void> signInWithGoogle() => _preview(
    (repository) async {
      await repository.signInWithGoogle();
    },
    'Google Sign-In is preview-only. Backend authentication is not connected at this stage.',
  );

  Future<void> verifyPhoneNumber(String phoneNumber) => _preview(
    (repository) => repository.sendOtp(phoneNumber: phoneNumber),
    'Frontend preview: no SMS was sent. OTP verification is unavailable.',
    localView: AuthOtpPreview(phoneNumber),
  );

  Future<void> verifyOTP(String otp) {
    final simulation = ref.read(authRepositoryProvider);
    if (DevOtpSimulationRepository.available &&
        simulation is DevOtpSimulationRepository) {
      return _simulateVerify(simulation, otp);
    }
    return _preview(
      // The adapter owns the requested phone challenge; no verification ID is fabricated.
      (repository) async {
        await repository.verifyOtp(verificationId: '', otp: otp);
      },
      'Frontend preview: OTP verification is unavailable. No code was sent and no session was created.',
    );
  }

  Future<void> _simulateVerify(
    DevOtpSimulationRepository simulation,
    String otp,
  ) async {
    if (state is AuthLoading) return;
    state = const AuthLoading();
    final result = await simulation.checkCode(otp);
    if (!ref.mounted) return;
    state = switch (result) {
      DevOtpResult.accepted => const AuthOtpSimulationAccepted(),
      DevOtpResult.expired => const AuthError(
        'This code has expired. Request another code.',
      ),
      DevOtpResult.invalid => const AuthError(
        'Incorrect code. Check it and try again.',
      ),
    };
  }

  Future<void> signInWithEmail(String email, String password) => _preview((
    repository,
  ) async {
    await repository.signInWithEmail(email: email, password: password);
  }, 'Frontend preview: email sign-in is unavailable. No session was created.');

  Future<void> signUpWithEmail(
    String email,
    String password,
    String fullName,
  ) => _preview(
    (repository) async {
      await repository.signUpWithEmail(
        email: email,
        password: password,
        fullName: fullName,
      );
    },
    'Frontend preview: registration is unavailable. No account was created.',
    // Connected only: preview keeps its honest "unavailable" notice.
    connectedSuccess: AuthEmailVerificationRequired(email.trim()),
  );

  EmailSignupVerifier _verifier(AuthRepository repository) =>
      repository is EmailSignupVerifier
      ? repository as EmailSignupVerifier
      : throw UnsupportedError('Email verification is not available.');

  Future<void> verifySignupCode(String email, String code) => _preview(
    (repository) async {
      await _verifier(repository).verifySignupCode(email: email, code: code);
    },
    'Frontend preview: email verification is unavailable. No account was created.',
  );

  Future<void> resendSignupCode(String email) => _preview(
    (repository) => _verifier(repository).resendSignupCode(email: email),
    'Frontend preview: no email was sent.',
    connectedSuccess: AuthEmailVerificationRequired(email.trim()),
  );

  Future<void> requestPasswordReset(String email) => _preview(
    (repository) => repository.sendPasswordResetEmail(email: email),
    'Frontend preview: no password-reset email was sent.',
    localView: AuthPasswordResetPreview(email),
  );

  Future<void> confirmPasswordReset(String code, String newPassword) =>
      _preview(
        (repository) =>
            repository.resetPassword(code: code, newPassword: newPassword),
        'Frontend preview: password updates are unavailable. Your password was not changed.',
        connectedSuccess: const AuthPasswordResetCompleted(),
      );

  void clearNotice() {
    if (state is AuthPreviewNotice ||
        state is AuthError ||
        state is AuthOtpSimulationAccepted) {
      state = const AuthInitial();
    }
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
