import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/account/presentation/screens/account_screen.dart';
import 'package:wearnow_customer/features/account/presentation/screens/edit_profile_screen.dart';
import 'package:wearnow_customer/features/settings/settings_screen.dart';

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets(
    'Account entry, legal policies, profile management, deletion info, and Back',
    (tester) async {
      await tester.pumpWidget(const ProviderScope(child: CustomerApp()));
      await settle(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(CustomerApp)),
      );
      final router = container.read(appRouterProvider)..go('/account');
      await settle(tester);
      final account = tester.state(find.byType(AccountScreen));
      await tester.ensureVisible(find.text('Privacy and Account'));
      await settle(tester);
      await tester.tap(find.text('Privacy and Account'));
      await settle(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('Privacy and Account'), findsOneWidget);

      await tester.tap(find.text('Terms of Service'));
      await settle(tester);
      expect(find.text('Terms of Service'), findsWidgets);
      await tester.tap(find.text('Close'));
      await settle(tester);

      await tester.tap(find.text('Privacy Policy'));
      await settle(tester);
      expect(find.text('Privacy Policy'), findsWidgets);
      await tester.tap(find.text('Close'));
      await settle(tester);

      await tester.ensureVisible(find.text('Account Deletion & Data Rights'));
      await tester.tap(find.text('Account Deletion & Data Rights'));
      await settle(tester);
      expect(find.text('Account Deletion & Data Retention'), findsOneWidget);
      expect(
        find.textContaining('statutory compliance (up to 7 years)'),
        findsOneWidget,
      );
      await tester.tap(find.text('Understood'));
      await settle(tester);

      await tester.ensureVisible(find.text('Data Privacy & Protection'));
      await tester.tap(find.text('Data Privacy & Protection'));
      await settle(tester);
      expect(find.text('Data Privacy & Protection'), findsWidgets);
      await tester.tap(find.text('Close'));
      await settle(tester);

      await tester.tap(find.text('Manage Profile'));
      await settle(tester);
      expect(find.byType(EditProfileScreen), findsOneWidget);
      router.pop();
      await settle(tester);

      await tester.tap(find.byTooltip('Back'));
      await settle(tester);
      expect(tester.state(find.byType(AccountScreen)), same(account));
    },
  );

  for (final scale in [1.0, 2.0, 3.0]) {
    testWidgets(
      '320dp settings and dialogs at $scale text without profile data',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 568);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: const SettingsScreen(),
            ),
          ),
        );
        await tester.scrollUntilVisible(find.text('App Information'), 250);
        await tester.ensureVisible(find.text('App Information'));
        await settle(tester);
        await tester.tap(find.text('App Information'));
        await settle(tester);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
