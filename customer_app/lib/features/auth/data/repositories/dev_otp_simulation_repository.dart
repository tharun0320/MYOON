import 'package:flutter/foundation.dart';

import 'preview_auth_repository.dart';

enum DevOtpResult { accepted, invalid, expired }

/// Development-only OTP simulation for walking Mobile Number -> OTP -> Home.
///
/// It sends no SMS, calls no service and creates no session: an accepted code
/// only opens Home the way the debug Explore link does. It exists in debug
/// builds started with `--dart-define=WEARNOW_DEV_OTP_SIMULATION=true`, and
/// is compiled out of profile and release builds.
class DevOtpSimulationRepository extends PreviewAuthRepository {
  DevOtpSimulationRepository({this.delay = const Duration(milliseconds: 700)})
    : assert(kDebugMode, 'The OTP simulation is debug-only');

  /// Constant false outside debug builds, so callers' branches compile away.
  static const available = kDebugMode;
  static const enabled =
      kDebugMode && bool.fromEnvironment('WEARNOW_DEV_OTP_SIMULATION');
  static const acceptedCode = '123456';
  static const expiredCode = '000000';

  /// Stands in for network time so loading states can be seen.
  final Duration delay;

  @override
  Future<void> sendOtp({required String phoneNumber}) async {
    await Future<void>.delayed(delay);
    // The inherited refusal opens the code step without an SMS challenge.
    return super.sendOtp(phoneNumber: phoneNumber);
  }

  Future<DevOtpResult> checkCode(String otp) async {
    if (!kDebugMode) throw UnsupportedError('OTP simulation is debug-only');
    await Future<void>.delayed(delay);
    return switch (otp) {
      acceptedCode => DevOtpResult.accepted,
      expiredCode => DevOtpResult.expired,
      _ => DevOtpResult.invalid,
    };
  }
}
