import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/account/presentation/screens/account_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Help support FAQ, contact unavailable, Orders and Back', (
    tester,
  ) async {
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 500));
    }

    var converted = false;
    Future<void> shot(String name) async {
      expect(tester.takeException(), isNull);
      if (!converted) {
        await binding.convertFlutterSurfaceToImage();
        converted = true;
      }
      await binding.reassembleApplication();
      await tester.pump(const Duration(milliseconds: 350));
      final timer = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => binding.scheduleFrame(),
      );
      try {
        await binding.takeScreenshot(name);
      } finally {
        timer.cancel();
      }
    }

    entry.main();
    await settle();
    await tester.tap(find.byKey(const Key('debug_explore_home_button')));
    await settle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CustomerApp)),
    );
    await tester.tap(find.byKey(const ValueKey('nav-tab-account')));
    await settle();
    final account = tester.state(find.byType(AccountScreen));
    await tester.ensureVisible(find.text('Myoon Support & FAQ'));
    await settle();
    await tester.tap(find.text('Myoon Support & FAQ'));
    await settle();
    await shot('01_help_support');
    await tester.tap(find.text('Can I shop from multiple boutiques?'));
    await settle();
    expect(
      find.textContaining('Items from different boutiques'),
      findsOneWidget,
    );
    await shot('02_faq_expanded');
    await tester.tap(find.text('Can I shop from multiple boutiques?'));
    await settle();
    await tester.scrollUntilVisible(find.text('My Orders'), 200);
    await settle();
    await shot('03_contact_unavailable');
    await tester.tap(find.text('My Orders'));
    await settle();
    expect(find.text('My Orders'), findsOneWidget);
    container.read(appRouterProvider).go('/account');
    await settle();
    container.read(appRouterProvider).push('/account/help');
    await settle();
    await tester.tap(find.byTooltip('Back'));
    await settle();
    expect(tester.state(find.byType(AccountScreen)), same(account));
    expect(container.read(authRepositoryProvider).currentUser, isNull);
  });
}
