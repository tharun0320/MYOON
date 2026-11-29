import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/features/auth/data/repositories/dev_otp_simulation_repository.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/otp_verification_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/phone_login_screen.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/main.dart' as entry;

/// Emulator journey for the debug-only OTP simulation. Run with
/// --dart-define=WEARNOW_DEV_OTP_SIMULATION=true: no SMS, no session.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Mobile Number to OTP to Home with failure states', (
    tester,
  ) async {
    var converted = false;
    Future<void> settle([int seconds = 2]) async {
      for (var i = 0; i < seconds * 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    Future<void> shot(String name) async {
      expect(tester.takeException(), isNull);
      if (!converted) {
        await binding.convertFlutterSurfaceToImage();
        converted = true;
      }
      await binding.reassembleApplication();
      await tester.pump(const Duration(milliseconds: 300));
      final frames = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => binding.scheduleFrame(),
      );
      try {
        await binding
            .takeScreenshot('sim-$name')
            .timeout(const Duration(seconds: 30));
      } finally {
        frames.cancel();
      }
    }

    expect(DevOtpSimulationRepository.enabled, isTrue);
    entry.main();
    await settle();
    expect(find.byType(LoginScreen), findsOneWidget);
    await tester.tap(find.text('Continue with Mobile'));
    await settle();
    expect(find.byType(PhoneLoginScreen), findsOneWidget);

    await tester.enterText(find.byType(EditableText).first, '1234567890');
    await settle(1);
    await shot('phone-invalid');

    await tester.enterText(find.byType(EditableText).first, '9876543210');
    await settle(1);
    await shot('phone-valid');
    await tester.tap(find.text('Send OTP'));
    await settle(2);
    expect(find.byType(OtpVerificationScreen), findsOneWidget);
    await shot('otp-countdown');

    final otp = find.byKey(const Key('otp_input'));
    await tester.enterText(otp, '123');
    await settle(1);
    await shot('otp-incomplete');

    await tester.enterText(otp, '654321');
    await settle(1);
    await tester.tap(find.text('Verify & Continue'));
    await settle(2);
    expect(
      find.text('Incorrect code. Check it and try again.'),
      findsOneWidget,
    );
    await shot('otp-invalid');

    await tester.enterText(otp, '000000');
    await settle(1);
    await tester.tap(find.text('Verify & Continue'));
    await settle(2);
    expect(
      find.text('This code has expired. Request another code.'),
      findsOneWidget,
    );
    await shot('otp-expired');

    await settle(31);
    expect(find.text('Resend code'), findsOneWidget);
    await shot('otp-resend-ready');
    await tester.tap(find.text('Resend code'));
    await settle(2);
    expect(find.textContaining('Resend code in '), findsOneWidget);

    await tester.tap(find.byTooltip('Change mobile number'));
    await settle(1);
    expect(find.byType(PhoneLoginScreen), findsOneWidget);
    await tester.tap(find.text('Send OTP'));
    await settle(2);
    expect(find.byType(OtpVerificationScreen), findsOneWidget);

    await tester.enterText(otp, '123456');
    await settle(1);
    await tester.tap(find.text('Verify & Continue'));
    await settle(3);
    expect(find.byType(HomeScreen), findsOneWidget);
    await shot('home');
  });
}
