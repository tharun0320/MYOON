import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as app;
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/orders/data/delivery_assignment_preview.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('delivery assignment and tracking preview on Pixel 8', (t) async {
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
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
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
    final container = ProviderScope.containerOf(
      t.element(find.byType(Scaffold).first),
    );
    final router = container.read(appRouterProvider);
    router.go('/orders?preview=sample');
    await settle();
    await settle();
    container
        .read(deliveryAssignmentPreviewProvider.notifier)
        .accept('Partner A');
    router.push('/orders/MY-PREVIEW-002?preview=sample');
    await settle();
    await t.scrollUntilVisible(find.text('Cancel Order'), 300, maxScrolls: 15);
    await settle();
    expect(find.text('Sample Delivery Timeline'), findsOneWidget);
    expect(find.text('Partner A'), findsOneWidget);
    expect(find.text('Track Delivery'), findsNothing);
    await shot('01_confirmed_assigned_restored');
    container.read(deliveryAssignmentPreviewProvider.notifier).unassign();
    await settle();
    expect(find.byKey(const Key('delivery-call')), findsNothing);
    await shot('02_confirmed_unassigned');
    router.pop();
    await settle();
    router.push('/orders/MY-PREVIEW-004?preview=sample');
    await settle();
    await t.scrollUntilVisible(
      find.text('Help & Support'),
      300,
      maxScrolls: 15,
    );
    await settle();
    expect(find.byKey(const Key('delivery-call')), findsNothing);
    await shot('03_delivered_support_restored');
    router.pop();
    await settle();
    router.push('/orders/MY-PREVIEW-001?preview=sample');
    await settle();
    await t.scrollUntilVisible(find.text('Cancel Order'), 300, maxScrolls: 15);
    await t.tap(find.text('Cancel Order'));
    await settle();
    await t.tap(find.text('Ordered by mistake'));
    await settle();
    await t.tap(find.text('Continue'));
    await settle();
    await t.tap(find.widgetWithText(FilledButton, 'Confirm cancellation'));
    await settle();
    await t.tap(find.text('Done'));
    await settle();
    await t.scrollUntilVisible(
      find.text('Help & Support'),
      200,
      maxScrolls: 15,
    );
    await settle();
    expect(find.byKey(const Key('delivery-call')), findsNothing);
    await shot('04_cancelled_history_restored');
  });
}
