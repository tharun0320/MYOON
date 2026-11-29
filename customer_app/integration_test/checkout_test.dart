import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/cart/presentation/screens/cart_screen.dart';
import 'package:wearnow_customer/features/checkout/presentation/screens/checkout_screen.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Pixel 8 normal Checkout preview journey', (tester) async {
    var converted = false;
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> shot(String name) async {
      expect(tester.takeException(), isNull);
      if (!converted) {
        await binding.convertFlutterSurfaceToImage();
        converted = true;
        await tester.pump(const Duration(milliseconds: 300));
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

    Future<void> reveal(Finder target) async {
      await tester.scrollUntilVisible(
        target,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await settle();
    }

    Future<void> toTop() async {
      await tester.drag(
        find.byKey(const Key('checkout-scroll')),
        const Offset(0, 3000),
      );
      await settle();
    }

    Future<void> fill(Map<String, String> values) async {
      for (final entry in values.entries) {
        final field = find.byKey(Key('checkout-address-${entry.key}'));
        await reveal(field);
        await tester.enterText(field, entry.value);
        await settle();
      }
      FocusManager.instance.primaryFocus?.unfocus();
      await settle();
    }

    entry.main();
    await settle();
    await tester.tap(find.byKey(const Key('debug_explore_home_button')));
    await settle();
    final product = find.byWidgetPredicate(
      (w) => w is ProductCard && w.data.product.id == 'prod-chennai-01',
    );
    await tester.ensureVisible(product);
    await settle();
    await tester.tap(product);
    await settle();
    expect(find.byType(ProductDetailsScreen), findsOneWidget);
    await reveal(find.byKey(const ValueKey('color-Red')));
    await tester.tap(find.byKey(const ValueKey('color-Red')));
    await settle();
    await reveal(find.byKey(const ValueKey('size-M')));
    await tester.tap(find.byKey(const ValueKey('size-M')));
    await settle();
    await tester.tap(find.byKey(const ValueKey('product-add-cart')));
    await settle();
    await tester.tap(find.byTooltip('Shopping cart'));
    await settle();
    expect(find.byType(CartScreen), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CartScreen)),
    );
    final before = container.read(cartControllerProvider).activeStore!;
    expect(before.storeId, 'store-nungam-02');
    expect(before.lines.single.selection.variantId, 'prod-chennai-01-red-m');
    await tester.tap(find.byKey(const Key('cart-checkout')));
    await settle();
    expect(find.byType(CheckoutScreen), findsOneWidget);
    expect(find.text('Moksha Designer Studio'), findsWidgets);
    await shot('01_checkout_initial');

    // Fixed delivery validates the required address.
    await tester.tap(find.byKey(const Key('checkout-review-action')));
    await settle();
    expect(find.byKey(const Key('checkout-feedback')), findsOneWidget);
    await shot('02_validation_address');

    // Home Delivery with an empty session address book opens the form.
    expect(find.text('Home Delivery'), findsOneWidget);
    await settle();
    expect(find.byKey(const Key('checkout-address-form')), findsOneWidget);
    await shot('03_home_delivery_new_address');
    // Development fixture values only (not a real customer).
    await fill(const {
      'name': 'Preview Customer',
      'phone': '9876543210',
      'line1': '12 Example Street',
      'line2': 'Fixture floor',
      'city': 'Chennai',
      'region': 'Tamil Nadu',
      'postalCode': '600017',
    });
    await reveal(find.byKey(const Key('checkout-address-save')));
    await shot('04_address_form_filled');
    await tester.tap(find.byKey(const Key('checkout-address-save')));
    await settle();
    expect(find.byKey(const Key('checkout-address-form')), findsNothing);
    await toTop();
    await reveal(find.byKey(const Key('checkout-address-add')));
    await shot('05_saved_address_selected');

    // Add New Address: an invalid address is rejected, Cancel restores.
    await tester.tap(find.byKey(const Key('checkout-address-add')));
    await settle();
    await fill(const {'phone': '12345'});
    await reveal(find.byKey(const Key('checkout-address-save')));
    await tester.tap(find.byKey(const Key('checkout-address-save')));
    await settle();
    await reveal(find.byKey(const Key('checkout-address-phone')));
    expect(find.text('Enter a valid 10-digit mobile number'), findsOneWidget);
    await shot('06_new_address_validation');
    await reveal(find.byKey(const Key('checkout-address-cancel')));
    await tester.tap(find.byKey(const Key('checkout-address-cancel')));
    await settle();
    expect(find.byKey(const Key('checkout-address-form')), findsNothing);

    await reveal(find.byKey(const Key('checkout-payment-cashOnDelivery')));
    await tester.tap(find.byKey(const Key('checkout-payment-cashOnDelivery')));
    await settle();
    await shot('07_items_and_payment');
    await reveal(find.byKey(const Key('checkout-total-pending')));
    await shot('08_order_summary');
    await tester.tap(find.byKey(const Key('checkout-review-action')));
    await settle();
    expect(find.textContaining('Checkout preview only'), findsOneWidget);
    await shot('09_preview_feedback');

    await toTop();
    expect(find.text('Home Delivery'), findsOneWidget);
    expect(find.byKey(const Key('checkout-pickup')), findsNothing);
    await shot('10_home_delivery_only');
    await tester.tap(find.byTooltip('Back to Cart'));
    await settle();
    expect(find.byType(CartScreen), findsOneWidget);
    final after = container.read(cartControllerProvider).activeStore!;
    expect(after.storeId, before.storeId);
    expect(
      after.lines.single.selection.variantId,
      before.lines.single.selection.variantId,
    );
    expect(after.lines.single.quantity, before.lines.single.quantity);
    expect(
      after.summary.subtotal!.unitMinor,
      before.summary.subtotal!.unitMinor,
    );
    await tester.tap(find.byKey(const Key('cart-checkout')));
    await settle();
    expect(find.byType(CheckoutScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
