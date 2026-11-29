import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/app/navigation/navigation_access.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/widgets/cart_button.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/features/home/data/fixtures/home_preview_fixtures.dart';
import 'package:wearnow_customer/features/home/data/models/home_metadata.dart';
import 'package:wearnow_customer/features/home/data/models/home_data.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/home/data/repositories/home_repository.dart';
import 'package:wearnow_customer/features/location/data/models/location_model.dart';
import 'package:wearnow_customer/features/location/presentation/controllers/location_controller.dart';
import 'package:wearnow_customer/features/nearby_stores/data/preview_nearby_stores_repository.dart';
import 'package:wearnow_customer/features/nearby_stores/domain/nearby_stores_repository.dart';
import 'package:wearnow_customer/features/nearby_stores/domain/store_listing_filters.dart';
import 'package:wearnow_customer/features/nearby_stores/presentation/nearby_stores_controller.dart';
import 'package:wearnow_customer/features/nearby_stores/presentation/nearby_stores_screen.dart';

class StoreTestRepository implements NearbyStoresRepository {
  List<StoreModel> stores = HomePreviewFixtures.stores;
  Completer<List<StoreModel>>? pending;
  bool fail = false;
  double? lat, lng;
  @override
  Future<List<StoreModel>> getNearbyStores({double? lat, double? lng}) async {
    this.lat = lat;
    this.lng = lng;
    if (fail) throw StateError('Test unavailable');
    return pending?.future ?? stores;
  }
}

class SharedStoreCatalog implements HomeRepository {
  List<StoreModel> stores = HomePreviewFixtures.stores;
  double? lat, lng;
  @override
  Future<HomeData> getHomeData({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async {
    this.lat = lat;
    this.lng = lng;
    return HomeData(
      banners: const [],
      categories: const [],
      featuredProducts: const [],
      nearbyStores: stores,
    );
  }
}

void main() {
  final stores = HomePreviewFixtures.stores;
  final missing = StoreModel.fromJson({
    'id': 'missing-fields',
    'name': 'Unspecified boutique',
  });

  test('Home shares exact store objects with nearby repository', () async {
    final home = SharedStoreCatalog();
    final repo = PreviewNearbyStoresRepository(home);
    final result = await repo.getNearbyStores(lat: 13.0418, lng: 80.2341);
    expect(result, same(home.stores));
    expect(home.lat, 13.0418);
    expect(home.lng, 80.2341);
    home.stores = [stores.last];
    expect(await repo.getNearbyStores(), same(home.stores));
  });

  test('name/category search and typed category/rating/status filters share records', () {
    expect(
      const StoreListingFilters().apply(stores, query: '  MOKSHA  ').single,
      same(stores[1]),
    );
    expect(
      const StoreListingFilters().apply(stores, query: 'handloom').single,
      same(stores.first),
    );
    expect(
      StoreListingFilters(category: stores[2].category).apply(stores).single,
      same(stores[2]),
    );
    expect(
      const StoreListingFilters(minRating: 4.8).apply(stores),
      stores.take(2),
    );
    expect(const StoreListingFilters(openOnly: true).apply(stores), stores);
    expect(
      const StoreListingFilters().apply(stores, query: 'nonexistent boutique'),
      isEmpty,
    );
  });

  test('supported sort orders are stable and unknown metadata stays last', () {
    final input = [stores[3], missing, stores[1], stores[2], stores[0]];
    expect(
      const StoreListingFilters(sort: StoreListingSort.distance).apply(input),
      [...stores, missing],
    );
    expect(
      const StoreListingFilters(sort: StoreListingSort.rating).apply(input),
      [...stores, missing],
    );
    expect(
      const StoreListingFilters(sort: StoreListingSort.reviews).apply(input),
      [stores[0], stores[2], stores[1], stores[3], missing],
    );
    expect(const StoreListingFilters().apply(input), input);
    expect(stores[0].id, 'store-tnagar-01');
  });

  test(
    'missing, invalid and untrusted metadata never invents ratings or hours',
    () {
      final untrusted = StoreModel.fromJson({
        'id': 'unknown',
        'name': 'Unknown',
        'isOpen': true,
        'distanceKm': -2,
        'ratingSummary': {
          'averageRating': 5,
          'ratingCount': 100,
          'source': 'UNKNOWN',
        },
        'openStatus': {'status': 'OPEN', 'source': 'UNKNOWN'},
      });
      final invalid = StoreModel.fromJson({
        'id': 'invalid',
        'name': 'Invalid',
        'distanceKm': double.nan,
        'ratingSummary': {
          'averageRating': 6,
          'ratingCount': -1,
          'source': 'DEMO',
        },
      });
      for (final store in [missing, untrusted, invalid]) {
        expect(listingRating(store), isNull);
        expect(listingDistance(store), isNull);
        expect(listingOpenState(store), StoreOpenState.unknown);
        expect(
          const StoreListingFilters(openOnly: true).apply([store]),
          isEmpty,
        );
        expect(const StoreListingFilters(minRating: 4).apply([store]), isEmpty);
      }
      expect(
        const StoreListingFilters().apply([StoreModel.fromJson({})]),
        isEmpty,
      );
    },
  );

  test('nearby-store route cannot bypass release/profile login guard', () {
    for (final path in ['/nearby-stores', '/nearby-stores/store-tnagar-01']) {
      expect(navigationPreviewRedirect(path, isDebugBuild: false), '/login');
      expect(navigationPreviewRedirect(path, isDebugBuild: true), isNull);
    }
  });

  test(
    'stale repository completion cannot replace newer location results',
    () async {
      final repo = StoreTestRepository()
        ..pending = Completer<List<StoreModel>>();
      final first = repo.pending!;
      final container = ProviderContainer(
        overrides: [nearbyStoresRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      container.listen(nearbyStoresControllerProvider, (_, next) {});
      await Future<void>.delayed(Duration.zero);
      final second = Completer<List<StoreModel>>();
      repo.pending = second;
      final load = container
          .read(nearbyStoresControllerProvider.notifier)
          .load();
      second.complete([stores.last]);
      await load;
      first.complete(stores);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(nearbyStoresControllerProvider).stores.single,
        same(stores.last),
      );
      final controller = container.read(
        nearbyStoresControllerProvider.notifier,
      );
      expect(controller.selectStore(''), isFalse);
      expect(controller.selectStore('no-such-store'), isFalse);
      expect(controller.selectStore(stores.last.id), isTrue);
    },
  );

  Future<ProviderContainer> open(
    WidgetTester t,
    StoreTestRepository repo,
  ) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [nearbyStoresRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: AppTheme.development,
          home: const NearbyStoresScreen(),
        ),
      ),
    );
    await t.pump();
    return ProviderScope.containerOf(
      t.element(find.byType(NearbyStoresScreen)),
    );
  }

  testWidgets('loading, error, retry, query empty and reset', (t) async {
    final repo = StoreTestRepository()..pending = Completer<List<StoreModel>>();
    final container = await open(t, repo);
    expect(find.byKey(const ValueKey('store-skeleton-0')), findsOneWidget);
    repo.pending!.completeError(StateError('Test failure'));
    await t.pumpAndSettle();
    expect(
      find.text('Unable to load nearby stores. Please try again.'),
      findsOneWidget,
    );
    repo.pending = null;
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(find.byType(StoreCard), findsWidgets);
    await t.enterText(find.byType(TextField), 'no matching shop');
    await t.pumpAndSettle();
    expect(find.text('No fashion boutiques found nearby'), findsOneWidget);
    await t.tap(find.text('Reset all filters'));
    await t.pumpAndSettle();
    expect(
      container.read(nearbyStoresControllerProvider).visibleStores.length,
      4,
    );
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'missing optional metadata keeps canonical card, unsupported filters hidden',
    (t) async {
      final repo = StoreTestRepository()..stores = [missing];
      await open(t, repo);
      await t.pumpAndSettle();
      expect(find.byType(StoreCard), findsOneWidget);
      expect(find.text('Category unavailable'), findsOneWidget);
      expect(find.text('Photo unavailable'), findsOneWidget);
      expect(find.byType(StoreOpenStatusBadge), findsNothing);
      expect(find.byType(StoreDistanceBadge), findsNothing);
      await t.tap(find.byTooltip('Store filters'));
      await t.pumpAndSettle();
      expect(find.text('Nearest first'), findsNothing);
      expect(find.text('Highest rated'), findsNothing);
      expect(find.text('Open stores only'), findsNothing);
      expect(find.text('Sample rating'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'draft discard, atomic apply, filtering and clear do not leak selections',
    (t) async {
      final container = await open(t, StoreTestRepository());
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Store filters'));
      await t.pumpAndSettle();
      await t.tap(find.text('Most reviewed'));
      await t.tap(find.byTooltip('Dismiss filters'));
      await t.pumpAndSettle();
      expect(
        container.read(nearbyStoresControllerProvider).filters.sort,
        StoreListingSort.recommended,
      );
      await t.tap(find.byTooltip('Store filters'));
      await t.pumpAndSettle();
      await t.tap(find.text('Boutique category'));
      await t.pumpAndSettle();
      final category = find.text(stores.first.category);
      await t.ensureVisible(category);
      await t.tap(category);
      await t.tap(find.text('Show results'));
      await t.pumpAndSettle();
      expect(
        container.read(nearbyStoresControllerProvider).visibleStores.single,
        same(stores.first),
      );
      await t.tap(find.byTooltip('Store filters'));
      await t.pumpAndSettle();
      await t.tap(find.text('Clear all'));
      expect(
        container.read(nearbyStoresControllerProvider).visibleStores.length,
        1,
      );
      await t.tap(find.text('Show results'));
      await t.pumpAndSettle();
      expect(
        container.read(nearbyStoresControllerProvider).visibleStores.length,
        4,
      );
    },
  );

  testWidgets(
    'location changes refresh repository without fabricating GPS coordinates',
    (t) async {
      final repo = StoreTestRepository();
      final container = await open(t, repo);
      await t.pumpAndSettle();
      expect(repo.lat, isNull);
      container
          .read(locationControllerProvider.notifier)
          .selectLocation(
            const LocationModel(
              latitude: 13.085,
              longitude: 80.2101,
              area: 'Anna Nagar',
              city: 'Chennai',
            ),
          );
      await t.pumpAndSettle();
      expect(find.text('Stores near Anna Nagar, Chennai'), findsOneWidget);
      expect(repo.lat, 13.085);
      container.read(locationControllerProvider.notifier).resetLocation();
      await t.pumpAndSettle();
      expect(repo.lat, isNull);
      expect(repo.lng, isNull);
    },
  );

  testWidgets(
    'header includes Back button, center location with turquoise pin, and CartButton',
    (t) async {
      final repo = StoreTestRepository();
      final container = await open(t, repo);
      container
          .read(locationControllerProvider.notifier)
          .selectLocation(LocationController.defaultPreviewLocation);
      await t.pumpAndSettle();

      final backButton = find.byTooltip('Back');
      expect(backButton, findsOneWidget);
      expect(t.getSize(backButton), const Size(44, 44));

      expect(find.text('Nearby Stores'), findsOneWidget);
      expect(find.text('Nearby Stores'), findsOneWidget);

      final locationIcon = t.widget<Icon>(
        find.byIcon(Icons.location_on_outlined),
      );
      expect(locationIcon.color, AppColors.secondary);

      final cartButtonFinder = find.byType(CartButton);
      expect(cartButtonFinder, findsOneWidget);
      expect(t.getSize(cartButtonFinder), const Size(44, 44));

      await t.tap(cartButtonFinder);
      await t.pumpAndSettle();
      expect(
        find.text('Shopping cart: Screen not implemented yet'),
        findsOneWidget,
      );
    },
  );

  testWidgets('header remains responsive with long location names', (t) async {
    final repo = StoreTestRepository();
    final container = await open(t, repo);
    await t.pumpAndSettle();

    container
        .read(locationControllerProvider.notifier)
        .selectLocation(
          const LocationModel(
            latitude: 13.085,
            longitude: 80.2101,
            area: 'Very Long Shopping Neighborhood Name Near Velachery Besant Nagar',
            city: 'Chennai Tamil Nadu',
          ),
        );
    await t.pumpAndSettle();
    expect(
      find.textContaining('Very Long Shopping Neighborhood'),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });

  for (final size in [
    const Size(320, 568),
    const Size(412, 915),
    const Size(768, 1024),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'unchanged single-column StoreCard at $size and text $scale',
        (t) async {
          t.view.physicalSize = size;
          t.view.devicePixelRatio = 1;
          t.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(t.view.resetPhysicalSize);
          addTearDown(t.view.resetDevicePixelRatio);
          addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
          await open(t, StoreTestRepository());
          await t.pumpAndSettle();
          final scrollable = find
              .descendant(
                of: find.byType(CustomScrollView),
                matching: find.byType(Scrollable),
              )
              .first;
          await t.scrollUntilVisible(
            find.byKey(const ValueKey('nearby-store-store-tnagar-01')),
            120,
            scrollable: scrollable,
          );
          await t.pumpAndSettle();
          final first = find.byType(StoreCard).first;
          expect(
            t.getSize(first).width,
            closeTo((size.width - 32).clamp(0, 560), .1),
          );
          final cover = find.descendant(
            of: first,
            matching: find.byType(StoreCardCover),
          );
          expect(t.getSize(cover).height, 140);
          expect(t.takeException(), isNull);
          t.state<ScrollableState>(scrollable).position.jumpTo(0);
          await t.pumpAndSettle();
          await t.scrollUntilVisible(
            find.byTooltip('Store filters'),
            120,
            scrollable: scrollable,
          );
          await t.pumpAndSettle();
          await t.tap(find.byTooltip('Store filters'));
          await t.pumpAndSettle();
          expect(find.text('Show results'), findsOneWidget);
          expect(t.takeException(), isNull);
        },
      );
    }
  }
}
