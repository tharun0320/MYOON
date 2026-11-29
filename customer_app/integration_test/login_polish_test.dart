import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/email_login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/phone_login_screen.dart';
import 'package:wearnow_customer/main.dart' as entry;

/// Pixel 8 Login/Welcome visual capture: normal and 1.5x text, plus the
/// existing Phone and Email entry points. Screenshots only; no auth calls.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const prefix = String.fromEnvironment('SHOT_PREFIX', defaultValue: 'after');

  testWidgets('Pixel 8 Login welcome visuals and entry navigation', (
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
    await shot('login');

    await tester.tap(find.text('Continue with Mobile'));
    await settle();
    expect(find.byType(PhoneLoginScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
    await settle();

    await tester.tap(find.byKey(const Key('login_email_button')));
    await settle();
    expect(find.byType(EmailLoginScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
    await settle();
    expect(find.byType(LoginScreen), findsOneWidget);

    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    await settle();
    await shot('login-text-1_5x');
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -600),
    );
    await settle();
    await shot('login-text-1_5x-scrolled');
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await settle();
  });
}
