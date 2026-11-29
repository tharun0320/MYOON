import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/email_login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/set_new_password_screen.dart';
import 'package:wearnow_customer/main.dart' as entry;

/// Pixel 8 capture of auth field focus states and Create New Password.
/// Runs unconfigured, so the preview repository is used and nothing signs in.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const prefix = String.fromEnvironment('SHOT_PREFIX', defaultValue: 'after');

  testWidgets('Pixel 8 auth focus outlines and Create New Password', (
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

    Future<void> focusField(int index) async {
      await tester.tap(find.byType(TextField).at(index));
      await settle();
    }

    Future<void> clearFocus() async {
      FocusManager.instance.primaryFocus?.unfocus();
      await settle();
    }

    entry.main();
    await settle();
    expect(find.byType(LoginScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('login_email_button')));
    await settle();
    expect(find.byType(EmailLoginScreen), findsOneWidget);

    await shot('login-no-focus');
    await focusField(0);
    await shot('login-email-focused');
    await focusField(1);
    await shot('login-password-focused');
    await clearFocus();

    await tester.tap(find.text('Create one'));
    await settle();
    await focusField(0);
    await shot('register-name-focused');
    await focusField(1);
    await shot('register-email-focused');
    await focusField(2);
    await shot('register-password-focused');
    await clearFocus();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(EmailLoginScreen)),
    );
    container.read(appRouterProvider).push('/set-new-password');
    await settle();
    expect(find.byType(SetNewPasswordScreen), findsOneWidget);

    await shot('new-password-no-focus');
    await focusField(0);
    await shot('new-password-new-focused');
    await focusField(1);
    await shot('new-password-confirm-focused');
    await clearFocus();

    await focusField(0);
    await tester.enterText(find.byType(TextField).at(0), 'first-value');
    await focusField(1);
    await tester.enterText(find.byType(TextField).at(1), 'other-value');
    await clearFocus();
    await shot('new-password-values-kept');

    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    await settle();
    await shot('new-password-text-1_5x');
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await settle();
  });
}
