import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/phone_login_screen.dart';
import 'package:wearnow_customer/main.dart' as entry;

/// Pixel 8 capture of Phone Login and OTP verification. Preview only: the
/// disconnected repository sends no SMS and never signs anyone in.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const prefix = String.fromEnvironment('SHOT_PREFIX', defaultValue: 'after');

  testWidgets('Pixel 8 phone login and OTP verification visuals', (
    tester,
  ) async {
    var converted = false;
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      await tester.pump(const Duration(milliseconds: 900));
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
            .takeScreenshot('$prefix-$name')
            .timeout(const Duration(seconds: 30));
      } finally {
        frames.cancel();
      }
    }

    entry.main();
    await settle();
    expect(find.byType(LoginScreen), findsOneWidget);
    await tester.tap(find.text('Continue with Mobile'));
    await settle();
    expect(find.byType(PhoneLoginScreen), findsOneWidget);
    await shot('phone-empty');

    await tester.enterText(find.byType(EditableText).first, '9876543210');
    await settle();
    await shot('phone-filled');

    await tester.tap(find.text('Send OTP'));
    await settle();
    await shot('otp');

    await tester.enterText(find.byType(EditableText).last, '1');
    await settle();
    await shot('otp-first-digit');

    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    await settle();
    await shot('otp-text-1_5x');
    await tester.tap(find.byTooltip('Change mobile number'));
    await settle();
    expect(find.byType(PhoneLoginScreen), findsOneWidget);
    await shot('phone-text-1_5x');
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await settle();
  });
}
