import 'models/auth_user.dart';

sealed class AuthState {
  const AuthState();
}

final class AuthInitial extends AuthState {
  const AuthInitial();
}

final class AuthLoading extends AuthState {
  const AuthLoading();
}

final class AuthUnauthenticated extends AuthState {
  const AuthUnauthenticated();
}

final class AuthAuthenticated extends AuthState {
  final AuthUser user;
  const AuthAuthenticated(this.user);
}

final class AuthError extends AuthState {
  final String message;
  const AuthError(this.message);
}

final class AuthPreviewNotice extends AuthState {
  final String message;
  const AuthPreviewNotice(this.message);
}

/// A local view state, without an SMS challenge or verification identifier.
final class AuthOtpPreview extends AuthState {
  final String phoneNumber;
  const AuthOtpPreview(this.phoneNumber);
}

/// The debug-only simulation accepted a code. This is not a session: it only
/// lets the code step open Home, as the debug Explore link does.
final class AuthOtpSimulationAccepted extends AuthState {
  const AuthOtpSimulationAccepted();
}

/// A signup was accepted by the provider and a code was requested for [email].
/// This is a view state only; no session exists until the code is verified.
final class AuthEmailVerificationRequired extends AuthState {
  final String email;
  const AuthEmailVerificationRequired(this.email);
}

/// Opens the preserved reset-link layout, explicitly labeled as a preview.
final class AuthPasswordResetPreview extends AuthState {
  final String email;
  const AuthPasswordResetPreview(this.email);
}

/// Reserved for a future connected implementation; preview never emits this.
final class AuthPasswordResetCompleted extends AuthState {
  const AuthPasswordResetCompleted();
}
