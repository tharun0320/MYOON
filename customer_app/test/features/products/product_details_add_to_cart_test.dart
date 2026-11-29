import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/products/data/fixtures/catalog_product_details_fixtures.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';

/// Product Details Add to Cart with the real session cart: the badge moves
/// once, only after a confirmed add, and "Added!" never shows on failure.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<ProviderContainer> open(WidgetTester t, String id) async {
    t.view.physicalSize = const Size(412, 915);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          productRepositoryProvider.overrideWithValue(
            const PreviewProductRepository(PreviewHomeRepository()),
          ),
        ],
        child: MaterialApp(home: ProductDetailsScreen(productId: id)),
      ),
    );
    await t.runAsync(() async {
      for (final asset in [
        CatalogProductDetailsFixtures.redPhoto,
        CatalogProductDetailsFixtures.bluePhoto,
      ]) {
        await precacheImage(
          AssetImage(asset),
          t.element(find.byType(ProductDetailsScreen)),
        );
      }
    });
    await t.pumpAndSettle();
    return ProviderScope.containerOf(
      t.element(find.byType(ProductDetailsScreen)),
    );
  }

  Finder badge(int count) => find.bySemanticsLabel(
    'Shopping cart, $count ${count == 1 ? 'item' : 'items'}',
  );
  final add = find.byKey(const ValueKey('product-add-cart'));
  final added = find.byKey(const ValueKey('add-to-cart-added'));

  testWidgets('a confirmed add animates and moves the badge exactly once', (
    t,
  ) async {
    final c = await open(t, 'prod-chennai-01');
    expect(c.read(cartTotalQuantityProvider), 0);

    await t.tap(add);
    // Rapid extra taps during the add and the animation are ignored.
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 120));
      await t.tap(add, warnIfMissed: false);
    }
    var sawAdded = false;
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
      sawAdded |= added.evaluate().isNotEmpty;
    }
    await t.pumpAndSettle();
    expect(sawAdded, isTrue);
    expect(c.read(cartTotalQuantityProvider), 1);
    expect(badge(1), findsOneWidget);
    // The session-only scope is still stated; nothing claims Supabase.
    expect(find.textContaining('No stock reserved'), findsOneWidget);
    expect(find.text('Add to Cart'), findsOneWidget);
  });

  testWidgets('a cart rule refusal shows its message and no Added!', (t) async {
    final c = await open(t, 'prod-chennai-01');
    // Add until the demo quantity limit stops the cart growing.
    var previous = -1;
    while (c.read(cartTotalQuantityProvider) != previous) {
      previous = c.read(cartTotalQuantityProvider);
      await t.tap(add);
      await t.pumpAndSettle();
    }
    final atLimit = c.read(cartTotalQuantityProvider);
    expect(atLimit, greaterThan(0));
    // One more: refused by the cart rule, so no celebration and no change.
    await t.tap(add);
    var sawAdded = false;
    for (var i = 0; i < 25; i++) {
      await t.pump(const Duration(milliseconds: 100));
      sawAdded |= added.evaluate().isNotEmpty;
    }
    await t.pumpAndSettle();
    expect(sawAdded, isFalse);
    expect(c.read(cartTotalQuantityProvider), atLimit);
    expect(find.textContaining('No extra item was added'), findsOneWidget);
  });

  testWidgets('stock-unknown product: honest message, no animation, no add', (
    t,
  ) async {
    final c = await open(t, 'prod-chennai-03'); // dupatta, stock unknown
    await t.tap(add);
    var sawAdded = false;
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
      sawAdded |= added.evaluate().isNotEmpty;
    }
    await t.pumpAndSettle();
    expect(sawAdded, isFalse);
    expect(find.textContaining('Stock is unknown'), findsOneWidget);
    expect(c.read(cartTotalQuantityProvider), 0);
  });

  testWidgets('leaving the screen mid-animation is safe', (t) async {
    await open(t, 'prod-chennai-01');
    await t.tap(add);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpWidget(const MaterialApp(home: Text('Elsewhere')));
    await t.pump(const Duration(seconds: 3));
    expect(t.takeException(), isNull);
  });
}
