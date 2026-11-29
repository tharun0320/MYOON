import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/app/navigation/navigation_providers.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/categories/presentation/screens/categories_screen.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/nearby_stores/presentation/nearby_stores_screen.dart';
import 'package:wearnow_customer/features/products/data/fixtures/catalog_product_details_fixtures.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';
import 'package:wearnow_customer/features/products/presentation/widgets/product_information.dart';
import 'package:wearnow_customer/features/stores/presentation/screens/store_details_screen.dart';
import 'package:wearnow_customer/features/stores/presentation/widgets/store_information.dart';
import 'package:wearnow_customer/features/wishlist/presentation/providers/wishlist_provider.dart';

/// Exercises every real entry point with the normal catalog and debug gate.
Future<void> storeDetailsJourney(
  WidgetTester t, {
  Future<void> Function(String)? capture,
}) async {
  Future<void> settle() async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 650));
    await t.pump(const Duration(milliseconds: 500));
  }

  Future<void> shot(String name) async {
    expect(t.takeException(), isNull);
    if (capture != null) await capture(name);
  }

  Finder scrollable() => find
      .descendant(
        of: find.byType(CustomScrollView).first,
        matching: find.byType(Scrollable),
      )
      .first;
  ScrollPosition position() => t.state<ScrollableState>(scrollable()).position;
  Future<void> reveal(Finder target) async {
    await t.scrollUntilVisible(target, 160, scrollable: scrollable());
    await settle();
  }

  Future<void> back() async {
    await t.tap(find.byTooltip('Back'));
    await settle();
  }

  Future<void> store(String id) async {
    expect(find.byType(StoreDetailsScreen), findsOneWidget);
    expect(
      t.widget<StoreDetailsScreen>(find.byType(StoreDetailsScreen)).storeId,
      id,
    );
    expect(
      GoRouterState.of(t.element(find.byType(StoreDetailsScreen))).uri.path,
      '/store/$id',
    );
    for (
      var attempt = 0;
      attempt < 8 && find.byType(StoreInformation).evaluate().isEmpty;
      attempt++
    ) {
      await settle();
    }
    expect(
      t.widget<StoreInformation>(find.byType(StoreInformation)).store.id,
      id,
    );
  }

  Future<void> query(String text) async {
    final field = find.byType(TextField);
    await reveal(field);
    await t.enterText(field, text);
    await t.testTextInput.receiveAction(TextInputAction.search);
    await settle();
  }

  entry.main();
  await settle();
  await t.runAsync(() async {
    await precacheImage(
      const AssetImage(CatalogProductDetailsFixtures.redPhoto),
      t.element(find.byType(Scaffold).first),
    );
  });
  await t.tap(find.byKey(const Key('debug_explore_home_button')));
  await settle();
  final container = ProviderScope.containerOf(
    t.element(find.byType(HomeScreen)),
  );
  final homeState = t.state(find.byType(HomeScreen));
  final homeCard = find.byType(StoreCard).first;
  await t.ensureVisible(homeCard);
  await settle();
  expect(t.widget<StoreCard>(homeCard).store.id, 'store-tnagar-01');
  final homeOffset = container.read(homeScrollControllerProvider).offset;
  await t.tap(homeCard);
  await settle();
  await store('store-tnagar-01');
  expect(find.text('Store Catalog · 1 product'), findsOneWidget);
  await shot('01_store_profile_top');
  position().jumpTo(100);
  await settle();
  await shot('02_store_information');
  await query('Zari');
  final nalliProduct = find.byKey(
    const ValueKey('store-product-prod-chennai-03'),
  );
  await reveal(nalliProduct);
  expect(
    t.widget<ProductCard>(nalliProduct).data.product.store.id,
    'store-tnagar-01',
  );
  final original = t.widget<ProductCard>(nalliProduct).data.money!.unitMinor;
  expect(original, 185000);
  final nalliPosition = position();
  final nalliOffset = nalliPosition.pixels;
  final wasSaved = container.read(wishlistProvider).contains('prod-chennai-03');
  final heart = find.descendant(
    of: nalliProduct,
    matching: find.byWidgetPredicate(
      (w) =>
          w is Semantics &&
          w.properties.label ==
              (wasSaved ? 'Remove from wishlist' : 'Add to wishlist'),
    ),
  );
  await t.tap(heart);
  await settle();
  expect(
    container.read(wishlistProvider).contains('prod-chennai-03'),
    !wasSaved,
  );
  await shot('03_store_product_catalog');
  await t.tap(nalliProduct);
  await settle();
  expect(
    t.widget<ProductDetailsScreen>(find.byType(ProductDetailsScreen)).productId,
    'prod-chennai-03',
  );
  await shot('04_product_from_store');
  await reveal(find.byType(ProductBoutiqueCard));
  await t.tap(find.byType(ProductBoutiqueCard));
  await settle();
  await store('store-tnagar-01');
  // A second page for the same ID must not clear the first page's query/state.
  await reveal(find.byType(TextField));
  expect(t.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
  await shot('05_product_boutique_entry');
  await back();
  expect(find.byType(ProductDetailsScreen), findsOneWidget);
  await back();
  await store('store-tnagar-01');
  expect(nalliPosition.pixels, closeTo(nalliOffset, .1));
  expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'Zari');
  expect(
    container.read(wishlistProvider).contains('prod-chennai-03'),
    !wasSaved,
  );
  await back();
  expect(t.state(find.byType(HomeScreen)), same(homeState));
  expect(
    container.read(homeScrollControllerProvider).offset,
    closeTo(homeOffset, .1),
  );

  final seeAll = find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == 'See all Nearby Stores',
  );
  await t.ensureVisible(seeAll);
  await settle();
  await t.tap(seeAll);
  await settle();
  final nearby = find.byType(NearbyStoresScreen);
  expect(nearby, findsOneWidget);
  final secondStore = find.byKey(
    const ValueKey('nearby-store-store-nungam-02'),
  );
  await reveal(secondStore);
  final nearbyPosition = position();
  final nearbyOffset = nearbyPosition.pixels;
  await t.tap(secondStore);
  await settle();
  await store('store-nungam-02');
  await shot('06_second_boutique');
  await query('Handloom Linen Nehru Jacket');
  await reveal(find.text('No matching catalog items'));
  expect(find.byType(ProductCard), findsNothing);
  await shot('07_scoped_search_empty');
  await t.tap(find.text('Reset all filters'));
  await settle();
  await reveal(find.byTooltip('Filter catalog'));
  await t.tap(find.byTooltip('Filter catalog'));
  await settle();
  await t.tap(find.text('Sort').first);
  await settle();
  await t.tap(find.text('Price: Low to High'));
  await settle();
  await shot('08_shared_catalog_filters');
  await t.tap(find.text('Show Results'));
  await settle();
  final shacket = find.byKey(const ValueKey('store-product-prod-chennai-06'));
  await reveal(shacket);
  final catalogCards = t
      .widgetList<ProductCard>(find.byType(ProductCard))
      .toList();
  expect(catalogCards.map((p) => p.data.product.id), [
    'prod-chennai-06',
    'prod-chennai-01',
  ]);
  expect(
    catalogCards.every((p) => p.data.product.store.id == 'store-nungam-02'),
    isTrue,
  );
  await shot('09_sorted_store_catalog');
  final catalogPosition = position();
  final catalogOffset = catalogPosition.pixels;
  await t.tap(shacket);
  await settle();
  expect(
    t.widget<ProductDetailsScreen>(find.byType(ProductDetailsScreen)).productId,
    'prod-chennai-06',
  );
  await back();
  expect(catalogPosition.pixels, closeTo(catalogOffset, .1));
  expect(
    t.widget<ProductCard>(find.byType(ProductCard).first).data.product.id,
    'prod-chennai-06',
  );
  await back();
  expect(nearbyPosition.pixels, closeTo(nearbyOffset, .1));
  expect(nearby, findsOneWidget);
  await back();
  await t.tap(find.byKey(const ValueKey('nav-tab-categories')));
  await settle();
  // Categories is a category-only screen; stores open from Home and Search.
  expect(find.byType(CategoriesScreen), findsOneWidget);
  expect(find.text('Nearby Boutiques'), findsNothing);
  expect(container.read(authRepositoryProvider).currentUser, isNull);
  expect(container.read(cartTotalQuantityProvider), 0);
  expect(t.takeException(), isNull);
}
