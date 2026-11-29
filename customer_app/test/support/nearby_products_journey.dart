import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/app/navigation/navigation_providers.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/nearby_products/presentation/nearby_products_providers.dart';
import 'package:wearnow_customer/features/nearby_products/presentation/nearby_products_screen.dart';
import 'package:wearnow_customer/features/products/data/fixtures/catalog_product_details_fixtures.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_controller.dart';
import 'package:wearnow_customer/features/wishlist/presentation/providers/wishlist_provider.dart';

Future<void> nearbyProductsJourney(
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
  final seeAll = find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == 'See all New Arrivals',
  );
  await t.ensureVisible(seeAll);
  await settle();
  final homeOffset = container.read(homeScrollControllerProvider).offset;
  expect(homeOffset, greaterThan(0));
  await shot('01_home_see_all');
  await t.tap(seeAll);
  await settle();
  final listing = find.byType(NearbyProductsScreen);
  expect(listing, findsOneWidget);
  expect(GoRouterState.of(t.element(listing)).uri.path, '/nearby-products');
  expect(find.text('Nearby Products'), findsOneWidget);
  expect(find.text('6 products'), findsOneWidget);
  final initial = container.read(nearbyProductsControllerProvider);
  expect(initial.products.length, 6);
  expect(initial.hasMore, isFalse);
  expect(container.read(searchControllerProvider).committedSpec, isNull);
  await shot('02_initial_listing');

  await t.tap(find.text('Filters'));
  await settle();
  expect(find.text('Size'), findsNothing);
  expect(find.text('Rating'), findsNothing);
  expect(find.text('In Stock Only'), findsNothing);
  expect(find.text('Open Stores Only'), findsNothing);
  await t.tap(find.text('Sort').first);
  await settle();
  expect(find.text('Newest'), findsNothing);
  expect(find.text('Nearest'), findsNothing);
  await t.tap(find.text('Price: High to Low'));
  await settle();
  await shot('03_filter_sort_selection');
  await t.tap(find.text('Show Results'));
  await settle();
  for (
    var attempt = 0;
    attempt < 10 &&
        container.read(nearbyProductsControllerProvider).isProductsLoading;
    attempt++
  ) {
    await settle();
  }
  expect(
    container.read(nearbyProductsControllerProvider).committedSpec!.sort,
    'price_desc',
  );
  expect(
    container.read(nearbyProductsControllerProvider).products.first.id,
    'prod-chennai-04',
  );

  final listingScroll = t
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position;
  listingScroll.jumpTo(listingScroll.maxScrollExtent);
  await settle();
  final listingOffset = listingScroll.pixels;
  expect(listingOffset, greaterThan(0));
  await shot('04_scrolled_listing');
  final cardFinder = find.byType(ProductCard).last;
  await t.ensureVisible(cardFinder);
  await settle();
  final selected = t.widget<ProductCard>(cardFinder).data;
  final heart = find.descendant(
    of: cardFinder,
    matching: find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == 'Add to wishlist',
    ),
  );
  await t.tap(heart);
  await settle();
  expect(container.read(wishlistProvider), contains(selected.product.id));
  final beforeDetails = listingScroll.pixels;
  await t.tap(cardFinder);
  await settle();
  expect(
    t.widget<ProductDetailsScreen>(find.byType(ProductDetailsScreen)).productId,
    selected.product.id,
  );
  await shot('05_product_details');
  await t.tap(find.byTooltip('Back'));
  await settle();
  expect(listing, findsOneWidget);
  expect(listingScroll.pixels, closeTo(beforeDetails, .1));
  expect(
    container.read(nearbyProductsControllerProvider).committedSpec!.sort,
    'price_desc',
  );
  expect(container.read(wishlistProvider), contains(selected.product.id));
  await shot('06_returned_listing');
  await t.tap(find.byTooltip('Back'));
  await settle();
  expect(t.state(find.byType(HomeScreen)), same(homeState));
  expect(
    container.read(homeScrollControllerProvider).offset,
    closeTo(homeOffset, .1),
  );
  expect(container.read(wishlistProvider), contains(selected.product.id));
  expect(container.read(authRepositoryProvider).currentUser, isNull);
  await shot('07_returned_home');
}
