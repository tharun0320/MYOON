import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as app;
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/core/widgets/cart_button.dart';
import 'package:wearnow_customer/features/cart/presentation/screens/cart_screen.dart';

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
    router.go('/categories');
    await settle();
    await settle();
    expect(find.text('Categories'), findsWidgets);
    await shot('01_categories_header_reference');
    router.go('/orders?preview=sample');
    await settle();
    await settle();
    expect(find.text('My Orders'), findsWidgets);
    expect(find.byType(CartButton), findsOneWidget);

    router.push('/orders/MY-PREVIEW-002?preview=sample');
    await settle();
    expect(find.text('Order Details'), findsOneWidget);
    await shot('03_order_details_header');
    await t.tap(find.byTooltip('Back to Orders'));
    await settle();
    expect(find.text('My Orders'), findsWidgets);
    await settle();
    await settle();
    expect(t.getSize(find.byType(CartButton)), const Size(42, 42));
    await shot('02_my_orders_header');
    await t.tap(find.byType(CartButton));
    await settle();
    expect(find.byType(CartScreen), findsOneWidget);
    router.pop();
    await settle();
    await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
  });
}
