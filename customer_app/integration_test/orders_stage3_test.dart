import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as app;
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/app/navigation/original_bottom_navigation_bar.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Orders Stage 3 preview journey on Pixel 8', (t) async {
    Future<void> settle() async {
      await t.pump();
      await t.pump(const Duration(milliseconds: 700));
    }

    var converted = false;
    Future<void> shot(String name) async {
      expect(t.takeException(), isNull);
      if (!converted) {
        await binding.convertFlutterSurfaceToImage();
        converted = true;
      }
      await binding.reassembleApplication();
      await t.pump(const Duration(milliseconds: 300));
      final frames = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => binding.scheduleFrame(),
      );
      try {
        await binding.takeScreenshot(name).timeout(const Duration(seconds: 25));
      } finally {
        frames.cancel();
      }
    }

    await app.main();
    await settle();
    await t.tap(find.byKey(const Key('debug_explore_home_button')));
    await settle();
    final ref = ProviderScope.containerOf(
      t.element(find.byType(Scaffold).first),
    );
    final router = ref.read(appRouterProvider);
    router.go('/orders');
    await settle();
    expect(find.text('No orders here yet'), findsOneWidget);
    expect(find.byType(OriginalBottomNavigationBar), findsOneWidget);
    await shot('01_empty');
    router.go('/orders?preview=sample');
    await settle();
    await settle();
    expect(find.text('All (4)'), findsOneWidget);
    await shot('02_orders');
    await t.tap(find.text('Active (3)'));
    await settle();
    await t.tap(find.text('Past (1)'));
    await settle();
    await t.tap(find.text('All (4)'));
    await settle();
    router.push('/orders/MY-PREVIEW-001?preview=sample');
    await settle();
    await shot('03_details');
    await t.scrollUntilVisible(find.text('Cancel Order'), 300);
    await settle();
    await shot('04_timeline');
    await t.tap(find.text('Cancel Order'));
    await settle();
    await shot('05_cancel_reason');
    await t.tap(find.text('Ordered by mistake'));
    await settle();
    await t.tap(find.text('Continue'));
    await settle();
    await shot('06_confirm');
    await t.tap(find.widgetWithText(FilledButton, 'Confirm cancellation'));
    await settle();
    expect(find.text('Order cancelled · preview'), findsOneWidget);
    await shot('07_cancelled');
    await t.tap(find.text('Done'));
    await settle();
    router.pop();
    await settle();
    await t.tap(find.text('Past (2)'));
    await settle();
    await shot('08_past');
    router.push('/orders/MY-PREVIEW-001?preview=sample');
    await settle();
    await t.scrollUntilVisible(find.text('Cancellation reason: Ordered by mistake'), 300);
    await settle();
    await shot('08b_cancelled_timeline');
    router.pop();
    await settle();
    router.push('/order-success/preview');
    await settle();
    await shot('09_success');
    await t.scrollUntilVisible(find.text('Track Order'), 300);
    await settle();
    await t.tap(find.text('Track Order'));
    await settle();
    expect(find.text('Order Details'), findsOneWidget);
    router.pop();
    await settle();
    await t.tap(find.text('Continue Shopping'));
    await settle();
    expect(find.byType(OriginalBottomNavigationBar), findsOneWidget);
  });
}
