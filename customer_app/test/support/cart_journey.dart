import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/app/navigation/navigation_providers.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/cart/presentation/screens/cart_screen.dart';
import 'package:wearnow_customer/features/cart/presentation/widgets/cart_line_row.dart';
import 'package:wearnow_customer/features/checkout/presentation/screens/checkout_screen.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/products/data/fixtures/catalog_product_details_fixtures.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_selection_controller.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';

/// Normal app journey, with no direct routes, catalog overrides or injected carts.
Future<void> cartJourney(
  WidgetTester t, {
  Future<void> Function(String)? capture,
  bool captureQuantityThree = false,
}) async {
  Future<void> settle() async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 650));
    await t.pump(const Duration(milliseconds: 500));
  }

  Future<void> shot(String name) async {
    expect(t.takeException(), isNull);
    if (capture != null) {
      ScaffoldMessenger.of(t.element(find.byType(Scaffold).last))
          .clearSnackBars();
      await settle();
      await capture(name);
    }
  }

  Finder scroll() => find
      .descendant(
        of: find.byType(CustomScrollView).first,
        matching: find.byType(Scrollable),
      )
      .first;
  Future<void> reveal(Finder target) async {
    await t.scrollUntilVisible(target, 120, scrollable: scroll());
    await settle();
  }

  Future<void> top() async {
    t.state<ScrollableState>(scroll()).position.jumpTo(0);
    await settle();
  }

  Future<void> choose(String key) async {
    final target = find.byKey(ValueKey(key));
    await reveal(target);
    await t.tap(target);
    await settle();
  }

  Future<void> back() async {
    await t.tap(find.byTooltip('Back'));
    await settle();
  }

  entry.main();
  await settle();
  await t.runAsync(() async {
    for (final asset in [
      CatalogProductDetailsFixtures.redPhoto,
      CatalogProductDetailsFixtures.bluePhoto,
    ]) {
      await precacheImage(
        AssetImage(asset),
        t.element(find.byType(Scaffold).first),
      );
    }
  });
  await t.tap(find.byKey(const Key('debug_explore_home_button')));
  await settle();
  final home = find.byType(HomeScreen);
  final homeState = t.state(home);
  final c = ProviderScope.containerOf(t.element(home));
  final header = find.byWidgetPredicate(
    (w) =>
        w is Semantics &&
        (w.properties.label?.startsWith('Shopping Cart,') ?? false),
  );
  await t.tap(header);
  await settle();
  expect(find.byType(CartScreen), findsOneWidget);
  expect(find.text('Your cart is empty'), findsOneWidget);
  await shot('01_empty_cart');
  await back();
  expect(t.state(home), same(homeState));
  Finder homeProduct(String id) => find.byWidgetPredicate(
    (w) => w is ProductCard && w.data.product.id == id,
  );
  await t.ensureVisible(homeProduct('prod-chennai-01'));
  await settle();
  final homeOffset = c.read(homeScrollControllerProvider).offset;
  await t.tap(homeProduct('prod-chennai-01'));
  await settle();
  final productState = t.state(find.byType(ProductDetailsScreen));
  // A valid in-stock pair is preselected (S, then Red); nothing is added
  // until the customer taps Add to Cart.
  final selection = c.read(productSelectionProvider('prod-chennai-01'));
  expect((selection.size, selection.color), ('S', 'Red'));
  expect(c.read(cartTotalQuantityProvider), 0);
  await choose('color-Red');
  await choose('size-M');
  final productPosition = t.state<ScrollableState>(scroll()).position;
  final productOffset = productPosition.pixels;
  await t.tap(find.byKey(const ValueKey('product-add-cart')));
  await settle();
  expect(c.read(cartTotalQuantityProvider), 1);
  expect(find.textContaining('No stock reserved'), findsOneWidget);
  final red = c.read(cartControllerProvider).lines.values.single;
  expect(red.selection.variantId, 'prod-chennai-01-red-m');
  expect(red.variant?.size, 'M');
  expect(red.variant?.colorName, 'Red');
  expect(red.image, CatalogProductDetailsFixtures.redPhoto);
  expect(red.unitPrice.unitMinor, 349900);
  expect(
    find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == 'Shopping cart, 1 item',
    ),
    findsOneWidget,
  );
  await t.tap(find.byTooltip('Shopping cart'));
  await settle();
  await shot('02_one_product_variant');
  final plus = find.byKey(ValueKey(('increase', red.selection)));
  await reveal(plus);
  await t.tap(plus);
  await settle();
  expect(c.read(cartTotalQuantityProvider), 2);
  Finder subtotal(String amount) => find.descendant(
    of: find.byKey(const Key('cart-store-subtotal')),
    matching: find.text(amount),
  );
  await reveal(find.byKey(const Key('cart-store-subtotal')));
  expect(subtotal('₹6,998'), findsOneWidget);
  await shot('03_quantity_and_price_summary');
  if (captureQuantityThree) {
    await reveal(plus);
    await t.tap(plus);
    await settle();
    expect(c.read(cartTotalQuantityProvider), 3);
    expect(
      c.read(cartControllerProvider).activeStore!.summary.subtotal!.unitMinor,
      1049700,
    );
    // No delivery quote exists, so the subtotal is the headline amount.
    await reveal(find.byKey(const Key('cart-store-subtotal')));
    expect(subtotal('₹10,497'), findsOneWidget);
    expect(find.byKey(const Key('cart-order-total')), findsNothing);
    await shot('03b_quantity_three');
    final minus = find.byKey(ValueKey(('decrease', red.selection)));
    await reveal(minus);
    await t.tap(minus);
    await settle();
    expect(c.read(cartTotalQuantityProvider), 2);
  }
  await back();
  expect(t.state(find.byType(ProductDetailsScreen)), same(productState));
  expect(productPosition.pixels, closeTo(productOffset, .1));
  await choose('color-Aqua Blue');
  await choose('size-M');
  await t.tap(find.byKey(const ValueKey('product-add-cart')));
  await settle();
  expect(c.read(cartTotalQuantityProvider), 3);
  expect(c.read(cartControllerProvider).stores.single.lines.length, 2);
  expect(
    c.read(cartControllerProvider).stores.single.summary.subtotal!.unitMinor,
    1059700,
  );
  await t.tap(find.byTooltip('Shopping cart'));
  await settle();
  await shot('04_multiple_variants_same_store');
  await reveal(find.byKey(const Key('cart-store-subtotal')));
  expect(subtotal('₹10,597'), findsOneWidget);
  await t.tap(find.byKey(const Key('cart-checkout')));
  await settle();
  expect(find.byType(CheckoutScreen), findsOneWidget);
  expect(find.text('Moksha Designer Studio'), findsWidgets);
  await shot('05_checkout_preview');
  await t.tap(find.byTooltip('Back to Cart'));
  await settle();
  expect(c.read(cartTotalQuantityProvider), 3);
  await back();
  await back();
  expect(t.state(home), same(homeState));
  expect(c.read(homeScrollControllerProvider).offset, closeTo(homeOffset, .1));
  await t.ensureVisible(homeProduct('prod-chennai-02'));
  await settle();
  await t.tap(homeProduct('prod-chennai-02'));
  await settle();
  await choose('size-M');
  await t.tap(find.byKey(const ValueKey('product-add-cart')));
  await settle();
  expect(c.read(cartTotalQuantityProvider), 4);
  expect(c.read(cartControllerProvider).stores.length, 2);
  await t.tap(find.byTooltip('Shopping cart'));
  await settle();
  expect(
    c.read(cartControllerProvider).activeStore!.storeId,
    'store-alwarpet-03',
  );
  await shot('06_two_saved_store_carts');
  final switchMoksha = find.byKey(const ValueKey('cart-store-store-nungam-02'));
  await t.tap(switchMoksha);
  await settle();
  expect(
    c.read(cartControllerProvider).activeStore!.summary.subtotal!.unitMinor,
    1059700,
  );
  expect(c.read(cartControllerProvider).activeStore!.lines.length, 2);
  await shot('07_switched_store_cart');
  // Pushing an existing Product Details page also preserves this cart's scroll.
  await reveal(find.byKey(const Key('cart-store-subtotal')));
  final cartPosition = t.state<ScrollableState>(scroll()).position;
  final cartOffset = cartPosition.pixels;
  final row = find.byType(CartLineRow).first;
  await t.ensureVisible(row);
  await settle();
  final cartBeforeProduct = t.state<ScrollableState>(scroll()).position.pixels;
  await t.tap(find.descendant(of: row, matching: find.byType(InkWell)).first);
  await settle();
  expect(find.byType(ProductDetailsScreen), findsOneWidget);
  await back();
  expect(cartPosition.pixels, closeTo(cartBeforeProduct, .1));
  expect(cartOffset, greaterThanOrEqualTo(0));
  await top();
  final amethystPill = find.byKey(
    const ValueKey('cart-store-store-alwarpet-03'),
  );
  await reveal(amethystPill);
  await t.tap(amethystPill);
  await settle();
  final jacket = c.read(cartControllerProvider).activeStore!.lines.single;
  final remove = find.byKey(ValueKey(('remove', jacket.selection)));
  await reveal(remove);
  await t.tap(remove);
  await settle();
  expect(c.read(cartControllerProvider).stores.length, 1);
  expect(c.read(cartTotalQuantityProvider), 3);
  await shot('08_other_store_cart_preserved');
  await top();
  await t.tap(find.byTooltip('Store cart options'));
  await settle();
  await t.tap(find.text('Clear store cart'));
  await settle();
  await t.tap(
    find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Clear store cart'),
    ),
  );
  await settle();
  expect(c.read(cartTotalQuantityProvider), 0);
  expect(find.text('Your cart is empty'), findsOneWidget);
  await shot('09_empty_after_removal');
  await back();
  expect(c.read(productSelectionProvider('prod-chennai-02')).size, 'M');
  expect(
    t
        .widget<FilledButton>(find.byKey(const ValueKey('product-buy-now')))
        .onPressed,
    isNull,
  );
  expect(c.read(cartTotalQuantityProvider), 0);
  expect(c.read(authRepositoryProvider).currentUser, isNull);
  expect(t.takeException(), isNull);
}
