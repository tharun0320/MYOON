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
    router.push('/developer/delivery-partner-preview');
    await settle();
    await shot('01_available_requests');
    await t.tap(find.text('Accept Partner A'));
    await settle();
    expect(find.text('Delivery already assigned'), findsOneWidget);
    await shot('02_two_partner_assignment');
    router.push('/orders/MY-PREVIEW-002?preview=sample');
    await settle();
    await t.scrollUntilVisible(
      find.text('Help & Support'),
      300,
      maxScrolls: 15,
    );
    await shot('03_customer_assigned');
    expect(find.text('Track Delivery'), findsNothing);
    router.push('/orders/MY-PREVIEW-002/delivery-map?preview=sample');
    await settle();
    expect(find.text('No GPS available'), findsOneWidget);
    expect(find.text('Partner A'), findsOneWidget);
    await shot('04_map_floating_card');
    await t.tap(find.text('Delivery details'));
    await settle();
    await shot('05_no_gps_expanded');
    router.pop();
    await settle();
    router.pop();
    await settle();
    router.pop();
    await settle();
    router.push('/orders/MY-PREVIEW-004/delivery-map?preview=sample');
    await settle();
    expect(find.byKey(const Key('delivery-call')), findsNothing);
    await shot('06_delivered_support');
  });
}
