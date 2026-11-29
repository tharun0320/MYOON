import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/app/navigation/navigation_access.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/widgets/home_network_media.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/home/data/fixtures/home_preview_fixtures.dart';
import 'package:wearnow_customer/features/home/data/models/home_data.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/home/data/repositories/home_repository.dart';
import 'package:wearnow_customer/features/products/data/fixtures/catalog_product_details_fixtures.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';
import 'package:wearnow_customer/features/search/domain/models/search_page_model.dart';
import 'package:wearnow_customer/features/search/domain/models/search_product_model.dart';
import 'package:wearnow_customer/features/search/domain/repositories/search_repository.dart';
import 'package:wearnow_customer/features/search/data/repositories/preview_search_repository.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_providers.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_state.dart';
import 'package:wearnow_customer/features/stores/data/repositories/preview_store_repository.dart';
import 'package:wearnow_customer/features/stores/domain/repositories/store_repository.dart';
import 'package:wearnow_customer/features/stores/presentation/providers/store_providers.dart';
import 'package:wearnow_customer/features/stores/presentation/screens/store_details_screen.dart';
import 'package:wearnow_customer/features/stores/presentation/widgets/store_information.dart';

class MutableStoreSource implements HomeRepository {
  HomeData data = HomePreviewFixtures.initialHomeData;
  @override
  Future<HomeData> getHomeData({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async => data;
}

class StorePageRepository implements StoreRepository {
  StoreModel? store = HomePreviewFixtures.stores[1];
  Completer<StoreModel?>? pending;
  bool fail = false;
  @override
  Future<StoreModel?> getById(String id) async {
    if (fail) throw StateError('Test load failure');
    return pending?.future ?? store;
  }
}

/// Simulates a faulty future adapter without creating a second business catalog.
class CrossStoreResponse implements SearchRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future.value(
    SearchPageModel(
      products: [
        SearchProductModel(
          product: HomePreviewFixtures.products[2],
          money: ProductCardData.fromCatalog(HomePreviewFixtures.products[2])
              .money,
        ),
      ],
      hasMore: false,
    ),
  );
}

class ControlledSearchResponse implements SearchRepository {
  ControlledSearchResponse()
    : delegate = PreviewSearchRepository(MutableStoreSource());
  final PreviewSearchRepository delegate;
  bool fail = false;
  bool onePerPage = false;
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (fail) {
      return Future<SearchPageModel>.error(StateError('Test catalog failure'));
    }
    final arguments = {...invocation.namedArguments};
    if (onePerPage) arguments[#limit] = 1;
    return Function.apply(
      delegate.searchProducts,
      invocation.positionalArguments,
      arguments,
    );
  }
}

void main() {
  const storeId = 'store-nungam-02';
  StoreCatalogSession session([String id = storeId]) =>
      (storeId: id, page: Object());

  test(
    'store resolver returns exact canonical records and no unknown fallback',
    () async {
      final source = MutableStoreSource();
      final repo = PreviewStoreRepository(source);
      for (final store in source.data.nearbyStores) {
        expect(await repo.getById(store.id), same(store));
      }
      expect(await repo.getById(''), isNull);
      expect(await repo.getById('not-a-real-store'), isNull);
      expect(await repo.getById(source.data.nearbyStores.first.name), isNull);
      source.data = HomeData(
        banners: const [],
        categories: const [],
        nearbyStores: [source.data.nearbyStores.last],
        featuredProducts: source.data.featuredProducts,
      );
      expect(await repo.getById('store-tnagar-01'), isNull);
    },
  );

  test(
    'all six Product Details associations resolve the same canonical store',
    () async {
      final source = MutableStoreSource();
      final stores = PreviewStoreRepository(source);
      final products = PreviewProductRepository(source);
      for (final product in source.data.featuredProducts) {
        final detail = (await products.getById(product.id))!;
        final canonical = await stores.getById(product.store.id);
        expect(detail.store, same(canonical));
        expect(canonical!.name, product.store.name);
        expect(
          detail.listing.money!.unitMinor,
          ProductCardData.fromCatalog(product).money!.unitMinor,
        );
      }
    },
  );

  test(
    'every store query uses only its actual products and exact shared Money',
    () async {
      final container = ProviderContainer(
        overrides: [
          homeRepositoryProvider.overrideWithValue(MutableStoreSource()),
        ],
      );
      addTearDown(container.dispose);
      for (final store in HomePreviewFixtures.stores) {
        final provider = storeCatalogControllerProvider(session(store.id));
        final listener = container.listen(provider, (_, next) {});
        await container
            .read(provider.notifier)
            .applyFilters(const SearchSpec());
        final expected = HomePreviewFixtures.products
            .where((p) => p.store.id == store.id)
            .toList();
        expect(
          container.read(provider).products.map((p) => p.id),
          expected.map((p) => p.id),
        );
        for (var i = 0; i < expected.length; i++) {
          expect(
            container.read(provider).products[i].product,
            same(expected[i]),
          );
          expect(
            container.read(provider).products[i].money!.unitMinor,
            ProductCardData.fromCatalog(expected[i]).money!.unitMinor,
          );
        }
        listener.close();
      }
    },
  );

  test('filter edits, clearing store, query, facets, reset and sorting cannot escape scope', () async {
    final container = ProviderContainer(
      overrides: [
        homeRepositoryProvider.overrideWithValue(MutableStoreSource()),
      ],
    );
    addTearDown(container.dispose);
    final provider = storeCatalogControllerProvider(session());
    container.listen(provider, (_, next) {});
    final controller = container.read(provider.notifier);
    await controller.applyFilters(
      const SearchSpec(storeId: 'store-alwarpet-03', sort: 'price_asc'),
    );
    expect(container.read(provider).committedSpec!.storeId, storeId);
    expect(container.read(provider).products.map((p) => p.money!.unitMinor), [
      219900,
      349900,
    ]);
    await controller.removeFilterTag('store');
    expect(container.read(provider).committedSpec!.storeId, storeId);
    await controller.applyFilters(
      const SearchSpec(query: 'Handloom Linen Nehru Jacket'),
    );
    expect(container.read(provider).products, isEmpty);
    await controller.applyFilters(const SearchSpec(minPrice: '3000'));
    expect(container.read(provider).products.single.id, 'prod-chennai-01');
    await controller.resetFilters();
    expect(container.read(provider).products.length, 2);
    expect(container.read(provider).facets!.stores.map((s) => s.value), [
      storeId,
    ]);
    expect(
      container
          .read(provider)
          .products
          .every((p) => p.product.store.id == storeId),
      isTrue,
    );
  });

  test('same-store nested pages have independent catalog state', () async {
    final container = ProviderContainer(
      overrides: [
        homeRepositoryProvider.overrideWithValue(MutableStoreSource()),
      ],
    );
    addTearDown(container.dispose);
    final first = storeCatalogControllerProvider(session());
    final second = storeCatalogControllerProvider(session());
    container.listen(first, (_, next) {});
    container.listen(second, (_, next) {});
    await container
        .read(first.notifier)
        .applyFilters(const SearchSpec(query: 'Kurta', sort: 'price_desc'));
    await container.read(second.notifier).applyFilters(const SearchSpec());
    expect(container.read(first).products.single.id, 'prod-chennai-01');
    expect(container.read(first).committedSpec!.query, 'Kurta');
    expect(container.read(second).products.length, 2);
  });

  test('cross-store response fails closed instead of rendering another store product', () async {
    final container = ProviderContainer(
      overrides: [
        searchRepositoryProvider.overrideWithValue(CrossStoreResponse()),
      ],
    );
    addTearDown(container.dispose);
    final provider = storeCatalogControllerProvider(session());
    container.listen(provider, (_, next) {});
    await container.read(provider.notifier).applyFilters(const SearchSpec());
    expect(container.read(provider).products, isEmpty);
    expect(container.read(provider).productsError, isNotNull);
  });

  test('store links remain debug-only including missing and unknown IDs', () {
    for (final path in ['/store', '/store/$storeId', '/store/unknown']) {
      expect(navigationPreviewRedirect(path, isDebugBuild: false), '/login');
      expect(navigationPreviewRedirect(path, isDebugBuild: true), isNull);
    }
  });

  test('genuine catalog pages keep the immutable store boundary', () async {
    final repo = ControlledSearchResponse()..onePerPage = true;
    final container = ProviderContainer(
      overrides: [searchRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    final provider = storeCatalogControllerProvider(session());
    container.listen(provider, (_, next) {});
    final controller = container.read(provider.notifier);
    await controller.applyFilters(const SearchSpec());
    expect(container.read(provider).hasMore, isTrue);
    expect(container.read(provider).products.length, 1);
    await controller.loadMore();
    expect(container.read(provider).hasMore, isFalse);
    expect(container.read(provider).products.map((p) => p.id), [
      'prod-chennai-01',
      'prod-chennai-06',
    ]);
  });

  Future<ProviderContainer> open(
    WidgetTester t, {
    StorePageRepository? repo,
    bool reducedMotion = false,
    String id = storeId,
  }) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          if (repo != null) storeRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.development,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: reducedMotion),
            child: child!,
          ),
          home: StoreDetailsScreen(storeId: id),
        ),
      ),
    );
    await t.runAsync(() async {
      await precacheImage(
        const AssetImage(CatalogProductDetailsFixtures.redPhoto),
        t.element(find.byType(Scaffold)),
      );
    });
    await t.pump();
    return ProviderScope.containerOf(
      t.element(find.byType(StoreDetailsScreen)),
    );
  }

  testWidgets(
    'store loading, repository error and retry preserve honest states',
    (t) async {
      final repo = StorePageRepository()..pending = Completer<StoreModel?>();
      await open(t, repo: repo);
      expect(
        find.byKey(const ValueKey('store-profile-loading')),
        findsOneWidget,
      );
      repo.pending!.completeError(StateError('Test load failure'));
      await t.pumpAndSettle();
      expect(find.text('Unable to load this store.'), findsOneWidget);
      repo.pending = null;
      await t.tap(find.text('Try again'));
      await t.pumpAndSettle();
      expect(find.byType(StoreInformation), findsOneWidget);
      final info = t.widget<StoreInformation>(find.byType(StoreInformation));
      expect(info.store, same(HomePreviewFixtures.stores[1]));
      final media = t.widget<HomeNetworkMedia>(
        find.byKey(const ValueKey('store-hero-store-nungam-02')),
      );
      expect(media.url, info.store.imageUrl);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('missing store never substitutes another boutique', (t) async {
    await open(t, repo: StorePageRepository()..store = null);
    await t.pumpAndSettle();
    expect(find.text('Store not found'), findsOneWidget);
    expect(find.byType(StoreInformation), findsNothing);
    expect(find.byType(ProductCard), findsNothing);
  });

  testWidgets('wrong store response cannot replace the requested store', (
    t,
  ) async {
    await open(
      t,
      repo: StorePageRepository()..store = HomePreviewFixtures.stores.first,
    );
    await t.pumpAndSettle();
    expect(find.text('Store not found'), findsOneWidget);
    expect(find.byType(StoreInformation), findsNothing);
    expect(find.text(HomePreviewFixtures.stores.first.name), findsNothing);
  });

  testWidgets('catalog error retries independently of valid store metadata', (
    t,
  ) async {
    final repo = ControlledSearchResponse()..fail = true;
    await t.pumpWidget(
      ProviderScope(
        overrides: [searchRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: AppTheme.development,
          home: const StoreDetailsScreen(storeId: storeId),
        ),
      ),
    );
    await t.runAsync(() async {
      await precacheImage(
        const AssetImage(CatalogProductDetailsFixtures.redPhoto),
        t.element(find.byType(Scaffold)),
      );
    });
    await t.pumpAndSettle();
    expect(find.byType(StoreInformation), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Try again'),
      160,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(
      find.text('Unable to load products. Please try again.'),
      findsOneWidget,
    );
    await t.pumpAndSettle();
    repo.fail = false;
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(find.text('Store Catalog · 2 products'), findsOneWidget);
    expect(find.byType(ProductCard), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'valid store with no products and no metadata uses supported fallbacks',
    (t) async {
      await open(
        t,
        id: 'store-without-products',
        repo: StorePageRepository()
          ..store = const StoreModel(
            id: 'store-without-products',
            name: 'Empty preview fixture',
            imageUrl: '',
            category: '',
            address: '',
          ),
      );
      await t.pumpAndSettle();
      expect(find.text('Store photo unavailable'), findsOneWidget);
      await t.scrollUntilVisible(
        find.text('No matching catalog items'),
        160,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await t.pumpAndSettle();
      expect(find.byType(ProductCard), findsNothing);
      expect(find.text('No matching catalog items'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  for (final size in [
    const Size(320, 568),
    const Size(412, 915),
    const Size(768, 1024),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'store profile and canonical product grid at $size / text $scale',
        (t) async {
          t.view.physicalSize = size;
          t.view.devicePixelRatio = 1;
          t.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(t.view.resetPhysicalSize);
          addTearDown(t.view.resetDevicePixelRatio);
          addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
          await open(t, reducedMotion: true);
          await t.pumpAndSettle();
          final target = find.byKey(
            const ValueKey('store-product-prod-chennai-01'),
          );
          await t.scrollUntilVisible(
            target,
            160,
            scrollable: find
                .descendant(
                  of: find.byType(CustomScrollView),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          await t.pumpAndSettle();
          final card = t.widget<ProductCard>(target);
          expect(card.data.product.store.id, storeId);
          expect(t.getSize(target).width, closeTo((size.width - 46) / 2, .1));
          final image = find.descendant(
            of: target,
            matching: find.byWidgetPredicate(
              (w) => w is SizedBox && w.height == 185,
            ),
          );
          expect(t.getSize(image).height, 185);
          expect(t.takeException(), isNull);
        },
      );
    }
  }
}
