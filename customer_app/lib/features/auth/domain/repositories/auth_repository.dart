import '../models/auth_user.dart';

abstract class AuthRepository {
  /// Stream of authentication state changes
  Stream<AuthUser?> get authStateChanges;

  /// Get the current user
  AuthUser? get currentUser;

  /// Request OTP for phone number
  Future<void> sendOtp({required String phoneNumber});

  /// Verify OTP
  Future<AuthUser> verifyOtp({
    required String verificationId,
    required String otp,
  });

  /// Sign in with Email and Password
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  });

  /// Register new user with Email and Password
  Future<AuthUser> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
  });

  /// Request password reset email
  Future<void> sendPasswordResetEmail({required String email});

  /// Confirm password reset with new password
  Future<void> resetPassword({
    required String code,
    required String newPassword,
  });

  /// Sign in with Google
  Future<AuthUser> signInWithGoogle();

  /// Sign out
  Future<void> signOut();
}

/// Marker for a real session adapter; legacy test/preview implementations stay valid.
abstract class ConnectedAuthRepository extends AuthRepository {
  bool get isRecoverySession;
}

/// Email ownership verification for NEW password registrations. Separate from
/// [AuthRepository] so preview and test adapters stay valid. No pending state
/// is kept in the repository: the email is always passed explicitly.
abstract interface class EmailSignupVerifier {
  /// Verifies the Supabase-generated signup code; creates the session.
  Future<AuthUser> verifySignupCode({
    required String email,
    required String code,
  });

  /// Asks Supabase to send a fresh signup code.
  Future<void> resendSignupCode({required String email});
}

extension AuthRepositoryMode on AuthRepository {
  bool get isConfigured => this is ConnectedAuthRepository;
  bool get isRecoverySession =>
      this is ConnectedAuthRepository &&
      (this as ConnectedAuthRepository).isRecoverySession;
}
