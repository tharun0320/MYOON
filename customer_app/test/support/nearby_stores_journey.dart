import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/app/navigation/navigation_providers.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/nearby_stores/domain/store_listing_filters.dart';
import 'package:wearnow_customer/features/nearby_stores/presentation/nearby_stores_controller.dart';
import 'package:wearnow_customer/features/nearby_stores/presentation/nearby_stores_screen.dart';
import 'package:wearnow_customer/features/products/data/fixtures/catalog_product_details_fixtures.dart';
import 'package:wearnow_customer/features/stores/presentation/screens/store_details_screen.dart';

Future<void> nearbyStoresJourney(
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
  final homeScroll = container.read(homeScrollControllerProvider);
  homeScroll.jumpTo(
    420.clamp(0, homeScroll.position.maxScrollExtent).toDouble(),
  );
  await settle();
  final seeAll = find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == 'See all Nearby Stores',
  );
  await t.ensureVisible(seeAll);
  await settle();
  final homeOffset = homeScroll.offset;
  expect(homeOffset, greaterThan(0));
  await shot('01_home_nearby_stores');
  await t.tap(seeAll);
  await settle();
  final listing = find.byType(NearbyStoresScreen);
  expect(listing, findsOneWidget);
  expect(GoRouterState.of(t.element(listing)).uri.path, '/nearby-stores');
  expect(find.text('4 nearby boutiques'), findsOneWidget);
  expect(find.byType(StoreCard), findsWidgets);
  await shot('02_initial_listing');
  final scrollable = find
      .descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(Scrollable),
      )
      .first;
  final position = t.state<ScrollableState>(scrollable).position;
  final amethystCard = find.byKey(
    const ValueKey('nearby-store-store-alwarpet-03'),
  );
  await t.scrollUntilVisible(amethystCard, 240, scrollable: scrollable);
  final amethystName = find.descendant(
    of: amethystCard,
    matching: find.text('Amethyst Design House'),
  );
  await t.ensureVisible(amethystName);
  await settle();
  expect(
    t.renderObject<RenderParagraph>(amethystName).didExceedMaxLines,
    isFalse,
  );
  await shot('07_amethyst_full_name');
  final lastCard = find.byKey(
    const ValueKey('nearby-store-store-annanagar-04'),
  );
  await t.scrollUntilVisible(lastCard, 240, scrollable: scrollable);
  await settle();
  expect(position.pixels, greaterThan(0));
  await shot('03_scrolled_listing');

  position.jumpTo(0);
  await settle();
  await t.tap(find.byTooltip('Store filters'));
  await settle();
  await t.tap(find.text('Most reviewed'));
  await settle();
  await shot('04_filter_sort');
  await t.tap(find.text('Show results'));
  await settle();
  expect(
    container.read(nearbyStoresControllerProvider).filters.sort,
    StoreListingSort.reviews,
  );
  expect(
    container
        .read(nearbyStoresControllerProvider)
        .visibleStores
        .map((s) => s.id),
    [
      'store-tnagar-01',
      'store-alwarpet-03',
      'store-nungam-02',
      'store-annanagar-04',
    ],
  );
  await t.scrollUntilVisible(lastCard, 240, scrollable: scrollable);
  await settle();
  final beforeSelect = position.pixels;
  await t.tap(lastCard);
  await settle();
  expect(
    container.read(nearbyStoresControllerProvider).selectedStoreId,
    'store-annanagar-04',
  );
  expect(find.byType(StoreDetailsScreen), findsOneWidget);
  expect(
    t.widget<StoreDetailsScreen>(find.byType(StoreDetailsScreen)).storeId,
    'store-annanagar-04',
  );
  await shot('05_store_details_selection');
  await t.tap(find.byTooltip('Back'));
  await settle();
  expect(position.pixels, closeTo(beforeSelect, .1));
  expect(
    container.read(nearbyStoresControllerProvider).filters.sort,
    StoreListingSort.reviews,
  );
  expect(GoRouterState.of(t.element(listing)).uri.path, '/nearby-stores');
  await t.tap(find.byTooltip('Back'));
  await settle();
  expect(t.state(find.byType(HomeScreen)), same(homeState));
  expect(homeScroll.offset, closeTo(homeOffset, .1));
  expect(
    find.text('Store Details is not available in this frontend preview.'),
    findsNothing,
  );
  expect(container.read(authRepositoryProvider).currentUser, isNull);
  await shot('06_returned_home');
}
