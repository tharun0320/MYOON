import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/email_login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/reset_password_screen.dart';
import 'package:wearnow_customer/main.dart' as entry;

/// Pixel 8 capture of Email Login, Create Account and Reset Password.
/// Preview only: nothing signs in, registers or sends email.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const prefix = String.fromEnvironment('SHOT_PREFIX', defaultValue: 'after');

  testWidgets('Pixel 8 email login, create account and reset visuals', (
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
      FocusManager.instance.primaryFocus?.unfocus();
      await settle();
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

    Future<void> tapText(String text) async {
      await tester.ensureVisible(find.text(text).last);
      await settle();
      await tester.tap(find.text(text).last);
      await settle();
    }

    entry.main();
    await settle();
    expect(find.byType(LoginScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('login_email_button')));
    await settle();
    expect(find.byType(EmailLoginScreen), findsOneWidget);
    await shot('login');

    await tapText('Create one');
    await shot('create-account');

    await tapText('Log in');
    await tapText('Forgot password?');
    expect(find.byType(ResetPasswordScreen), findsOneWidget);
    await shot('reset');

    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    await settle();
    await shot('reset-text-1_5x');
    await tapText('Back to login');
    await settle();
    await shot('login-text-1_5x');
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await settle();
  });
}
