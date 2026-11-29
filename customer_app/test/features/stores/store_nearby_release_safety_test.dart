import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wearnow_customer/core/commerce/commerce_models.dart';
import 'package:wearnow_customer/core/errors/app_error.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/widgets/floating_back_button.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/features/home/data/fixtures/home_preview_fixtures.dart';
import 'package:wearnow_customer/features/home/data/models/home_data.dart';
import 'package:wearnow_customer/features/home/data/models/product_model.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/home/data/repositories/home_repository.dart';
import 'package:wearnow_customer/features/nearby_products/presentation/nearby_products_providers.dart';
import 'package:wearnow_customer/features/nearby_products/presentation/nearby_products_screen.dart';
import 'package:wearnow_customer/features/nearby_stores/data/unavailable_nearby_stores_repository.dart';
import 'package:wearnow_customer/features/nearby_stores/presentation/nearby_stores_controller.dart';
import 'package:wearnow_customer/features/nearby_stores/presentation/nearby_stores_screen.dart';
import 'package:wearnow_customer/features/products/data/fixtures/catalog_product_details_fixtures.dart';
import 'package:wearnow_customer/features/search/data/repositories/preview_search_repository.dart';
import 'package:wearnow_customer/features/search/data/repositories/unavailable_search_repository.dart';
import 'package:wearnow_customer/features/search/domain/models/search_cancellation.dart';
import 'package:wearnow_customer/features/search/domain/models/search_page_model.dart';
import 'package:wearnow_customer/features/search/domain/models/search_product_model.dart';
import 'package:wearnow_customer/features/search/domain/models/store_filters.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_providers.dart';
import 'package:wearnow_customer/features/stores/data/repositories/preview_store_repository.dart';
import 'package:wearnow_customer/features/stores/data/repositories/search_store_repository.dart';
import 'package:wearnow_customer/features/stores/data/repositories/unavailable_store_repository.dart';
import 'package:wearnow_customer/features/stores/presentation/providers/store_providers.dart';
import 'package:wearnow_customer/features/stores/presentation/screens/store_details_screen.dart';
import 'package:wearnow_customer/features/stores/presentation/widgets/store_information.dart';

/// Home catalog that records every read. Release-mode tests assert it is never
/// touched: preview adapters must not run when previews are disallowed.
class _RecordingHome implements HomeRepository {
  _RecordingHome({this.stores = const []});
  final List<StoreModel> stores;
  int calls = 0;
  @override
  Future<HomeData> getHomeData({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async {
    calls++;
    return HomeData(
      banners: const [],
      categories: const [],
      featuredProducts: const [],
      nearbyStores: stores,
    );
  }
}

/// Live-catalog stand-in with the deployed `search_stores` paging contract
/// (offset/limit, 50 max) and store-scoped `search_catalog` products.
class _LiveCatalog extends UnavailableSearchRepository {
  _LiveCatalog({required this.stores, this.products = const []});
  List<StoreModel> stores;
  List<ProductCardSource> products;
  Object? failure;
  Completer<void>? gate;
  int storeCalls = 0, productCalls = 0;
  final storeOffsets = <int>[];

  @override
  Future<StoreSearchPage> searchStores({
    String? search,
    double? lat,
    double? lng,
    StoreFilters filters = const StoreFilters(),
    int offset = 0,
    int limit = 20,
    bool includeFacets = false,
    SearchCancellation? cancelToken,
  }) async {
    storeCalls++;
    storeOffsets.add(offset);
    await gate?.future;
    if (failure != null) throw failure!;
    final page = stores.skip(offset).take(limit).toList();
    final more = offset + limit < stores.length;
    return StoreSearchPage(
      stores: page,
      total: stores.length,
      nextOffset: more ? offset + limit : null,
    );
  }

  @override
  Future<SearchPageModel> searchProducts({
    String? search,
    String? cursor,
    int limit = 20,
    String sort = 'recommended',
    double? lat,
    double? lng,
    double? radiusKm,
    String? storeId,
    String? categoryId,
    String? fashionGroup,
    List<String>? categoryIds,
    List<String>? fashionGroups,
    double? minRating,
    bool? openStoresOnly,
    List<String>? brands,
    String? minPrice,
    String? maxPrice,
    List<String>? sizes,
    List<String>? colors,
    bool? inStockOnly,
    bool includeFacets = false,
    SearchCancellation? cancelToken,
  }) async {
    productCalls++;
    if (failure != null) throw failure!;
    return SearchPageModel(
      products: [
        for (final p in products)
          if (storeId == null || p.product.store.id == storeId)
            SearchProductModel(product: p.product, money: p.money),
      ],
      hasMore: false,
    );
  }
}

typedef ProductCardSource = ({ProductModel product, Money? money});

List<ProductCardSource> get _fixtureProducts => [
  for (final p in HomePreviewFixtures.products)
    (product: p, money: ProductCardData.fromCatalog(p).money),
];

/// Stores that come before the target on `search_stores`, so it is found only
/// on a later page and never in a Home carousel.
List<StoreModel> _fillers(int count) => [
  for (var i = 0; i < count; i++)
    StoreModel.fromJson({'id': 'filler-$i', 'name': 'Filler boutique $i'}),
];

final _target = HomePreviewFixtures.stores[1]; // store-nungam-02

void main() {
  Future<void> precache(WidgetTester t) => t.runAsync(() async {
    await precacheImage(
      const AssetImage(CatalogProductDetailsFixtures.redPhoto),
      t.element(find.byType(Scaffold).first),
    );
  });

  List<Override> live(_LiveCatalog catalog, {HomeRepository? home}) => [
    searchUsesLiveBackendProvider.overrideWithValue(true),
    searchRepositoryProvider.overrideWithValue(catalog),
    homeRepositoryProvider.overrideWithValue(home ?? _RecordingHome()),
  ];

  List<Override> release(_RecordingHome home) => [
    searchUsesLiveBackendProvider.overrideWithValue(false),
    catalogPreviewAllowedProvider.overrideWithValue(false),
    homeRepositoryProvider.overrideWithValue(home),
  ];

  group('release without a live catalog: no preview adapters', () {
    test('every catalog provider resolves to an unavailable repository', () {
      final home = _RecordingHome();
      final c = ProviderContainer(overrides: release(home));
      addTearDown(c.dispose);
      expect(
        c.read(storeRepositoryProvider),
        isA<UnavailableStoreRepository>(),
      );
      expect(
        c.read(nearbyStoresRepositoryProvider),
        isA<UnavailableNearbyStoresRepository>(),
      );
      expect(
        c.read(nearbyProductsRepositoryProvider),
        isA<UnavailableSearchRepository>(),
      );
      expect(
        c.read(searchRepositoryProvider),
        isA<UnavailableSearchRepository>(),
      );
      expect(home.calls, 0);
    });

    test(
      'typed failure is an immediate error, not ~40 s of hidden retries',
      () async {
        final repo = _CountingFailingStores();
        final c = ProviderContainer(
          overrides: [storeRepositoryProvider.overrideWithValue(repo)],
        );
        addTearDown(c.dispose);
        final sub = c.listen(storeDetailsProvider('a'), (_, _) {});
        addTearDown(sub.close);
        await expectLater(
          c.read(storeDetailsProvider('a').future),
          throwsA(isA<AppError>()),
        );
        await Future<void>.delayed(const Duration(milliseconds: 700));
        final state = c.read(storeDetailsProvider('a'));
        expect(state.isLoading, isFalse);
        expect(state.hasError, isTrue);
        expect(repo.calls, 1);
      },
    );

    test('debug keeps the preview adapters', () {
      final c = ProviderContainer(
        overrides: [
          searchUsesLiveBackendProvider.overrideWithValue(false),
          catalogPreviewAllowedProvider.overrideWithValue(true),
        ],
      );
      addTearDown(c.dispose);
      expect(c.read(storeRepositoryProvider), isA<PreviewStoreRepository>());
      expect(c.read(searchRepositoryProvider), isA<PreviewSearchRepository>());
    });

    testWidgets('Store Details shows a controlled error, never a crash', (
      t,
    ) async {
      final home = _RecordingHome(stores: HomePreviewFixtures.stores);
      await t.pumpWidget(
        ProviderScope(
          overrides: release(home),
          child: MaterialApp(
            theme: AppTheme.development,
            home: StoreDetailsScreen(storeId: _target.id),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('store-profile-error')), findsOneWidget);
      expect(find.text('Unable to load this store.'), findsOneWidget);
      expect(find.text('Please try again shortly.'), findsOneWidget);
      // Retry stays controlled.
      await t.tap(find.text('Try again'));
      await t.pumpAndSettle();
      expect(find.text('Unable to load this store.'), findsOneWidget);
      expect(find.byType(StoreInformation), findsNothing);
      expect(home.calls, 0);
      expect(t.takeException(), isNull);
    });

    testWidgets('Nearby Stores shows a controlled error with retry', (t) async {
      final home = _RecordingHome(stores: HomePreviewFixtures.stores);
      await t.pumpWidget(
        ProviderScope(
          overrides: release(home),
          child: MaterialApp(
            theme: AppTheme.development,
            home: const NearbyStoresScreen(),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.text('Service temporarily unavailable. Please try again shortly.'),
        findsOneWidget,
      );
      expect(find.byType(StoreCard), findsNothing);
      expect(find.text('Preview catalog'), findsNothing);
      await t.tap(find.text('Try again'));
      await t.pumpAndSettle();
      expect(find.byType(StoreCard), findsNothing);
      expect(home.calls, 0);
      expect(t.takeException(), isNull);
    });

    testWidgets('Nearby Products shows a controlled error, no sample data', (
      t,
    ) async {
      final home = _RecordingHome(stores: HomePreviewFixtures.stores);
      await t.pumpWidget(
        ProviderScope(
          overrides: release(home),
          child: MaterialApp(
            theme: AppTheme.development,
            home: NearbyProductsScreen(onOpenProduct: (_) {}),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.text('Service temporarily unavailable. Please try again shortly.'),
        findsOneWidget,
      );
      expect(find.byType(ProductCard), findsNothing);
      expect(find.textContaining('sample distances'), findsNothing);
      expect(home.calls, 0);
      expect(t.takeException(), isNull);
    });
  });

  group('Store Details by store ID over the live catalog', () {
    testWidgets(
      'opens a store absent from Home, with catalog and product navigation',
      (t) async {
        final catalog = _LiveCatalog(
          stores: [..._fillers(60), _target],
          products: _fixtureProducts,
        );
        final home = _RecordingHome(); // empty carousel
        final opened = <String>[];
        final router = GoRouter(
          initialLocation: '/store/${_target.id}',
          routes: [
            GoRoute(
              path: '/store/:id',
              builder: (_, s) =>
                  StoreDetailsScreen(storeId: s.pathParameters['id']!),
            ),
            GoRoute(
              path: '/product/:id',
              builder: (_, s) {
                opened.add(s.pathParameters['id']!);
                return const Scaffold(body: Text('Product page'));
              },
            ),
          ],
        );
        addTearDown(router.dispose);
        await t.pumpWidget(
          ProviderScope(
            overrides: live(catalog, home: home),
            child: MaterialApp.router(
              theme: AppTheme.development,
              routerConfig: router,
            ),
          ),
        );
        await precache(t);
        await t.pumpAndSettle();

        expect(find.byType(StoreInformation), findsOneWidget);
        expect(find.text(_target.name), findsWidgets);
        expect(catalog.storeOffsets, [0, 50]);
        expect(home.calls, 0);
        // Only this store's products (two fixtures belong to it).
        expect(find.byType(ProductCard), findsNWidgets(2));

        await t.ensureVisible(find.byType(ProductCard).first);
        await t.pumpAndSettle();
        await t.tap(find.byType(ProductCard).first);
        await t.pumpAndSettle();
        expect(find.text('Product page'), findsOneWidget);
        expect(opened, hasLength(1));
        expect(
          HomePreviewFixtures.products
              .firstWhere((p) => p.id == opened.single)
              .store
              .id,
          _target.id,
        );
        expect(t.takeException(), isNull);
      },
    );

    testWidgets('invalid, blank or deleted ids show Store not found', (
      t,
    ) async {
      for (final id in ['deleted-store-404', '   ']) {
        final catalog = _LiveCatalog(stores: [..._fillers(3), _target]);
        await t.pumpWidget(
          ProviderScope(
            key: ValueKey(id),
            overrides: live(catalog),
            child: MaterialApp(
              theme: AppTheme.development,
              home: StoreDetailsScreen(storeId: id),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('store-profile-not-found')),
          findsOneWidget,
        );
        expect(
          find.text('This store is unavailable or no longer listed.'),
          findsOneWidget,
        );
        expect(find.textContaining('preview'), findsNothing);
        expect(find.byType(StoreInformation), findsNothing);
      }
      expect(t.takeException(), isNull);
    });

    testWidgets('not-found state keeps a back control to the previous page', (
      t,
    ) async {
      final catalog = _LiveCatalog(stores: [_target]);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (c, s) => const Scaffold(body: Text('Previous page')),
          ),
          GoRoute(
            path: '/store/:id',
            builder: (_, s) =>
                StoreDetailsScreen(storeId: s.pathParameters['id']!),
          ),
        ],
      );
      addTearDown(router.dispose);
      await t.pumpWidget(
        ProviderScope(
          overrides: live(catalog),
          child: MaterialApp.router(
            theme: AppTheme.development,
            routerConfig: router,
          ),
        ),
      );
      unawaited(router.push('/store/deleted-store-404'));
      await t.pumpAndSettle();
      expect(find.text('Store not found'), findsOneWidget);
      await t.tap(find.byType(FloatingBackButton));
      await t.pumpAndSettle();
      expect(find.text('Previous page'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('network failure shows typed error, retry recovers', (t) async {
      final catalog = _LiveCatalog(
        stores: [_target],
        products: _fixtureProducts,
      )..failure = const SocketException('down');
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            ...live(catalog),
            // The real repository maps transport failures to AppError.
            storeRepositoryProvider.overrideWith(
              (ref) => SearchStoreRepository(_TypedErrors(catalog)),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.development,
            home: StoreDetailsScreen(storeId: _target.id),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Unable to load this store.'), findsOneWidget);
      expect(find.text('Check your connection and try again.'), findsOneWidget);

      catalog.failure = null;
      await t.tap(find.text('Try again'));
      await precache(t);
      await t.pumpAndSettle();
      expect(find.byType(StoreInformation), findsOneWidget);
      expect(find.byType(ProductCard), findsNWidgets(2));
      expect(t.takeException(), isNull);
    });

    testWidgets('store with no products shows the empty catalog state', (
      t,
    ) async {
      final catalog = _LiveCatalog(stores: [_target]);
      await t.pumpWidget(
        ProviderScope(
          overrides: live(catalog),
          child: MaterialApp(
            theme: AppTheme.development,
            home: StoreDetailsScreen(storeId: _target.id),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(StoreInformation), findsOneWidget);
      expect(find.text('No matching catalog items'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('Nearby Stores over the live catalog', () {
    Future<void> openNearby(
      WidgetTester t,
      _LiveCatalog catalog, {
      Key? scope,
      ValueChanged<String>? onOpenStore,
    }) async {
      await t.pumpWidget(
        ProviderScope(
          key: scope,
          overrides: live(catalog),
          child: MaterialApp(
            theme: AppTheme.development,
            home: NearbyStoresScreen(onOpenStore: onOpenStore),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    testWidgets('lists live stores without the preview label; opens by id', (
      t,
    ) async {
      final catalog = _LiveCatalog(stores: HomePreviewFixtures.stores);
      final opened = <String>[];
      await openNearby(t, catalog, onOpenStore: opened.add);
      expect(find.byType(StoreCard), findsWidgets);
      expect(
        find.byKey(const ValueKey('nearby-stores-preview-label')),
        findsNothing,
      );
      expect(find.text('Preview catalog'), findsNothing);
      await t.tap(find.byType(StoreCard).first);
      await t.pumpAndSettle();
      expect(opened, [HomePreviewFixtures.stores.first.id]);
      expect(t.takeException(), isNull);
    });

    testWidgets('empty live result shows the empty state', (t) async {
      await openNearby(t, _LiveCatalog(stores: const []));
      expect(find.text('No fashion boutiques found nearby'), findsOneWidget);
      expect(find.byType(StoreCard), findsNothing);
    });

    testWidgets('network failure: typed offline message, retry recovers', (
      t,
    ) async {
      final catalog = _LiveCatalog(stores: HomePreviewFixtures.stores);
      final container = ProviderContainer(
        overrides: [
          ...live(catalog),
          nearbyStoresRepositoryProvider.overrideWith(
            (ref) => _OfflineOnceNearby(catalog),
          ),
        ],
      );
      addTearDown(container.dispose);
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.development,
            home: const NearbyStoresScreen(),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.text('You’re offline. Check your connection and try again.'),
        findsOneWidget,
      );
      await t.tap(find.text('Try again'));
      await t.pumpAndSettle();
      expect(find.byType(StoreCard), findsWidgets);
      expect(t.takeException(), isNull);
    });

    testWidgets('account switch recreates state: fresh load, no reused query', (
      t,
    ) async {
      final catalog = _LiveCatalog(stores: HomePreviewFixtures.stores);
      // The app keys its root ProviderScope by user id (lib/main.dart).
      await openNearby(t, catalog, scope: const ValueKey('customer-a'));
      final first = ProviderScope.containerOf(
        t.element(find.byType(NearbyStoresScreen)),
      );
      first.read(nearbyStoresControllerProvider.notifier).setQuery('moksha');
      await t.pumpAndSettle();
      expect(catalog.storeCalls, 1);

      await openNearby(t, catalog, scope: const ValueKey('customer-b'));
      final second = ProviderScope.containerOf(
        t.element(find.byType(NearbyStoresScreen)),
      );
      expect(identical(first, second), isFalse);
      expect(second.read(nearbyStoresControllerProvider).query, isEmpty);
      expect(catalog.storeCalls, 2);
      expect(t.takeException(), isNull);
    });
  });

  group('Nearby Products over the live catalog', () {
    testWidgets('live products without preview disclaimer; opens product', (
      t,
    ) async {
      final catalog = _LiveCatalog(
        stores: HomePreviewFixtures.stores,
        products: _fixtureProducts,
      );
      final opened = <String>[];
      await t.pumpWidget(
        ProviderScope(
          overrides: live(catalog),
          child: MaterialApp(
            theme: AppTheme.development,
            home: NearbyProductsScreen(onOpenProduct: opened.add),
          ),
        ),
      );
      await precache(t);
      await t.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('nearby-products-preview-label')),
        findsNothing,
      );
      expect(find.textContaining('sample distances'), findsNothing);
      expect(find.byType(ProductCard), findsWidgets);
      await t.tap(find.byType(ProductCard).first);
      await t.pumpAndSettle();
      expect(opened, hasLength(1));
      expect(t.takeException(), isNull);
    });

    testWidgets('empty live result shows the empty state', (t) async {
      final catalog = _LiveCatalog(stores: const []);
      await t.pumpWidget(
        ProviderScope(
          overrides: live(catalog),
          child: MaterialApp(
            theme: AppTheme.development,
            home: NearbyProductsScreen(onOpenProduct: (_) {}),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(ProductCard), findsNothing);
      expect(find.text('No products match your search'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}

/// Maps raw transport failures to the typed error the Supabase adapter emits.
class _TypedErrors extends UnavailableSearchRepository {
  _TypedErrors(this.inner);
  final _LiveCatalog inner;
  @override
  Future<StoreSearchPage> searchStores({
    String? search,
    double? lat,
    double? lng,
    StoreFilters filters = const StoreFilters(),
    int offset = 0,
    int limit = 20,
    bool includeFacets = false,
    SearchCancellation? cancelToken,
  }) async {
    try {
      return await inner.searchStores(offset: offset, limit: limit);
    } catch (e) {
      throw AppError.from(e);
    }
  }
}

class _OfflineOnceNearby extends UnavailableNearbyStoresRepository {
  _OfflineOnceNearby(this.catalog);
  final _LiveCatalog catalog;
  var _failed = false;
  @override
  Future<List<StoreModel>> getNearbyStores({double? lat, double? lng}) async {
    if (!_failed) {
      _failed = true;
      throw AppError.from(const SocketException('down'));
    }
    return catalog.stores;
  }
}

class _CountingFailingStores extends UnavailableStoreRepository {
  int calls = 0;
  @override
  Future<StoreModel?> getById(String storeId) {
    calls++;
    return super.getById(storeId);
  }
}
