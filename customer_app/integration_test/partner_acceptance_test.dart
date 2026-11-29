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
    router.push('/orders/MY-PREVIEW-002?preview=sample');
    await settle();
    await t.scrollUntilVisible(find.text('Cancel Order'), 300, maxScrolls: 15);
    await settle();
    expect(find.text('Waiting for delivery partner'), findsOneWidget);
    expect(find.byKey(const Key('delivery-call')), findsNothing);
    await shot('01_before_acceptance');
    final assignment = container.read(
      deliveryAssignmentPreviewProvider.notifier,
    );
    assignment.accept('Partner A');
    await settle();
    await t.ensureVisible(find.text('Cancel Order'));
    await settle();
    expect(find.text('Partner A'), findsOneWidget);
    expect(assignment.accept('Partner B'), 'Delivery already assigned');
    expect(find.text('Sample Delivery Timeline'), findsOneWidget);
    await shot('02_after_partner_a_acceptance');
    for (final key in ['delivery-call', 'delivery-message']) {
      await t.ensureVisible(find.byKey(Key(key)));
      await t.tap(find.byKey(Key(key)));
      await settle();
      expect(
        find.text('Preview only — no call or message was opened.'),
        findsOneWidget,
      );
      ScaffoldMessenger.of(t.element(find.byType(Scaffold).last))
          .hideCurrentSnackBar();
      await settle();
    }
    assignment.unassign();
    await settle();
    expect(find.text('Partner A'), findsNothing);
    expect(find.text('Waiting for delivery partner'), findsOneWidget);
    await shot('03_after_unassignment');
    assignment.accept('Partner B');
    await settle();
    await t.ensureVisible(find.text('Cancel Order'));
    await settle();
    expect(find.text('Partner B'), findsOneWidget);
    expect(find.text('Partner A'), findsNothing);
    await shot('04_after_partner_b_reassignment');
  });
}
