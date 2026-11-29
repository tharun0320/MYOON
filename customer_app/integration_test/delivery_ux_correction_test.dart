import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as app;
import 'package:wearnow_customer/app/routes.dart';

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
      // Preserve user scroll positions between captures.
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
    expect(find.text('Preview delivery assignment'), findsNothing);
    router.push('/orders/MY-PREVIEW-002?preview=sample');
    await settle();
    await t.scrollUntilVisible(
      find.text('Help & Support'),
      300,
      maxScrolls: 15,
    );
    await settle();
    expect(find.text('Sample Delivery Timeline'), findsOneWidget);
    expect(find.byKey(const Key('delivery-call')), findsNothing);
    await shot('01_customer_timeline_before');
    router.pop();
    await settle();
    router.push('/developer/delivery-partner-preview');
    await settle();
    await t.tap(find.text('Accept Partner A'));
    await settle();
    expect(find.text('Delivery already assigned'), findsOneWidget);
    await shot('02_separate_developer_partner_preview');
    router.pop();
    await settle();
    router.push('/orders/MY-PREVIEW-002?preview=sample');
    await settle();
    await t.scrollUntilVisible(
      find.text('Help & Support'),
      300,
      maxScrolls: 15,
    );
    await settle();
    expect(find.text('Sample Delivery Timeline'), findsOneWidget);
    expect(find.text('Partner A'), findsOneWidget);
    await shot('03_customer_timeline_after_and_contact');
    expect(find.text('Track Delivery'), findsNothing);
    router.push('/orders/MY-PREVIEW-002/delivery-map?preview=sample');
    await settle();
    expect(find.text('Confirmed'), findsOneWidget);
    expect(find.text('Partner A'), findsOneWidget);
    await shot('04_map_current_order_progress');
    await t.tap(find.text('Delivery details'));
    await settle();
    await t.ensureVisible(find.text('Sample Delivery Timeline'));
    await settle();
    await shot('05_map_expanded_timeline');
    router.pop();
    await settle();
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
    await shot('06_delivered_support');
  });
}
