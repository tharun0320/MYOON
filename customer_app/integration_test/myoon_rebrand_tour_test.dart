import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/main.dart' as entry;

/// Myoon rebrand visual tour of the implemented customer screens. Preview
/// data only: nothing signs in, orders, sends or connects to a service.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Myoon brand tour across implemented screens', (tester) async {
    var converted = false;
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      await Future<void>.delayed(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> shot(String name) async {
      expect(tester.takeException(), isNull, reason: name);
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
        await binding.takeScreenshot(name).timeout(const Duration(seconds: 30));
      } finally {
        frames.cancel();
      }
    }

    entry.main();
    await settle();
    expect(find.text('Myoon.'), findsOneWidget);
    await shot('01_login');

    final container = ProviderScope.containerOf(
      tester.element(find.byType(CustomerApp)),
    );
    final router = container.read(appRouterProvider);
    Future<void> visit(String path, String name, {bool push = false}) async {
      if (push) {
        unawaited(router.push(path));
      } else {
        router.go(path);
      }
      await settle();
      await settle();
      await shot(name);
    }

    await visit('/login/phone', '02_phone_login');
    await visit('/login/email', '03_email_login');
    router.go('/login');
    await settle();
    await tester.tap(find.byKey(const Key('debug_explore_home_button')));
    await settle();
    await settle();
    await shot('04_home');

    await container
        .read(cartControllerProvider.notifier)
        .add('prod-chennai-01', const CartOptions(size: 'M', color: 'Red'));
    await visit('/categories', '05_categories');
    await visit('/stylist', '06_stylist');
    await visit('/orders?preview=sample', '07_orders');
    await visit('/orders/DEV-PICKUP?preview=sample', '08_order_details');
    await visit(
      '/orders/DEV-PICKUP/tracking?preview=sample',
      '09_order_tracking',
    );
    await visit('/account', '10_account');
    await visit('/account/settings', '11_settings');
    await visit('/notifications?preview=sample', '12_notifications');
    await visit('/account/help', '13_help_support');
    await visit('/account/addresses', '14_saved_addresses');
    await visit('/shopping-location', '15_shopping_location');
    await visit('/search?q=saree', '16_search_results');
    await visit('/product/prod-chennai-01', '17_product_details');
    await visit('/store/store-tnagar-01', '18_store_details');
    await visit('/nearby-stores', '19_nearby_stores');
    await visit('/wishlist', '20_wishlist');
    await visit('/cart', '21_cart');
    await tester.tap(find.byKey(const Key('cart-checkout')));
    await settle();
    await settle();
    await shot('22_checkout');
    await visit(
      '/order-confirmation/preview/delivery',
      '23_order_confirmation',
    );
    await visit('/home', '24_home_return');
  });
}
