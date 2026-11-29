import 'dart:async';

import '../../domain/models/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';

/// Frontend-only preview authentication repository.
///
/// In this stage, all live backend integrations (Firebase, SMS, OAuth)
/// are disconnected. Methods honestly indicate unavailability rather than
/// faking production authenticated sessions.
class PreviewAuthRepository implements AuthRepository {
  final _controller = StreamController<AuthUser?>.broadcast();

  @override
  Stream<AuthUser?> get authStateChanges => _controller.stream;

  @override
  AuthUser? get currentUser => null;

  @override
  Future<void> sendOtp({required String phoneNumber}) async {
    throw UnsupportedError(
      'Live SMS OTP service is not connected in frontend preview mode.',
    );
  }

  @override
  Future<AuthUser> verifyOtp({
    required String verificationId,
    required String otp,
  }) async {
    throw UnsupportedError(
      'Live OTP verification is not connected in frontend preview mode.',
    );
  }

  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    throw UnsupportedError(
      'Live email authentication is not connected in frontend preview mode.',
    );
  }

  @override
  Future<AuthUser> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
  }) async {
    throw UnsupportedError(
      'Live account registration is not connected in frontend preview mode.',
    );
  }

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {
    throw UnsupportedError(
      'Live password reset service is not connected in frontend preview mode.',
    );
  }

  @override
  Future<void> resetPassword({
    required String code,
    required String newPassword,
  }) async {
    throw UnsupportedError(
      'Live password reset service is not connected in frontend preview mode.',
    );
  }

  @override
  Future<AuthUser> signInWithGoogle() async {
    throw UnsupportedError(
      'Google Sign-In OAuth is not configured in frontend preview mode.',
    );
  }

  @override
  Future<void> signOut() async {
    _controller.add(null);
  }

  void dispose() {
    _controller.close();
  }
}
