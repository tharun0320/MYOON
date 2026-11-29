import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/app/navigation/navigation_access.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/home/data/fixtures/home_preview_fixtures.dart';
import 'package:wearnow_customer/features/home/data/models/home_data.dart';
import 'package:wearnow_customer/features/home/data/repositories/home_repository.dart';
import 'package:wearnow_customer/features/nearby_products/presentation/nearby_products_providers.dart';
import 'package:wearnow_customer/features/nearby_products/presentation/nearby_products_screen.dart';
import 'package:wearnow_customer/features/products/data/fixtures/catalog_product_details_fixtures.dart';
import 'package:wearnow_customer/features/search/data/repositories/preview_search_repository.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_state.dart';
import 'package:wearnow_customer/features/search/presentation/widgets/search_results_view.dart';

class MutableNearbyCatalog implements HomeRepository {
  HomeData data = HomePreviewFixtures.initialHomeData;
  Completer<HomeData>? pending;
  bool fail = false;

  @override
  Future<HomeData> getHomeData({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async {
    if (fail) throw StateError('Test catalog unavailable');
    return pending?.future ?? data;
  }
}

void main() {
  test(
    'nearby scope keeps exact shared products, IDs, stores, images and Money',
    () async {
      final home = MutableNearbyCatalog();
      final repo = PreviewSearchRepository.nearby(home);
      final page = await repo.searchProducts(includeFacets: true);
      expect(page.products.length, 6);
      expect(page.hasMore, isFalse);
      expect(page.nextCursor, isNull);
      for (var i = 0; i < page.products.length; i++) {
        final p = page.products[i];
        final original = home.data.featuredProducts[i];
        expect(p.product, same(original));
        expect(p.id, original.id);
        expect(p.product.imageUrl, original.imageUrl);
        expect(p.product.store.id, original.store.id);
        final money = ProductCardData.fromCatalog(original).money!;
        expect(p.money!.unitMinor, money.unitMinor);
        expect(p.money!.originalUnitMinor, money.originalUnitMinor);
        expect(p.money!.currency, money.currency);
      }
      final changed = home.data.featuredProducts.first.copyWith(price: 1234.56);
      home.data = HomeData(
        banners: home.data.banners,
        categories: home.data.categories,
        nearbyStores: home.data.nearbyStores,
        featuredProducts: [changed, ...home.data.featuredProducts.skip(1)],
      );
      final updated = await repo.searchProducts();
      expect(updated.products.first.product, same(changed));
      expect(updated.products.first.money!.unitMinor, 123456);
    },
  );

  test(
    'scope comes from repository nearby stores, without a radius or UI IDs',
    () async {
      final home = MutableNearbyCatalog();
      final store = home.data.nearbyStores.first;
      home.data = HomeData(
        banners: home.data.banners,
        categories: home.data.categories,
        nearbyStores: [store],
        featuredProducts: home.data.featuredProducts,
      );
      final scoped = await PreviewSearchRepository.nearby(home)
          .searchProducts();
      expect(
        scoped.products.map((p) => p.id),
        home.data.featuredProducts
            .where((p) => p.store.id == store.id)
            .map((p) => p.id),
      );
      expect(
        (await PreviewSearchRepository(home).searchProducts()).products.length,
        6,
      );
    },
  );

  test(
    'shared filtering, exact price order, facets and real local pagination',
    () async {
      final repo = PreviewSearchRepository.nearby(MutableNearbyCatalog());
      final page = await repo.searchProducts(
        sort: 'price_asc',
        limit: 2,
        includeFacets: true,
      );
      expect(page.products.map((p) => p.money!.unitMinor), [145000, 185000]);
      expect(page.hasMore, isTrue);
      final next = await repo.searchProducts(
        sort: 'price_asc',
        limit: 2,
        cursor: page.nextCursor,
      );
      expect(
        next.products
            .map((p) => p.id)
            .toSet()
            .intersection(page.products.map((p) => p.id).toSet()),
        isEmpty,
      );
      expect(page.facets!.sizes, isEmpty);
      expect(page.facets!.verifiedRatings, isFalse);
      final filtered = await repo.searchProducts(
        fashionGroups: ['womenswear'],
        minPrice: '3000',
        maxPrice: '5000',
        sort: 'price_desc',
      );
      expect(filtered.products.map((p) => p.id), ['prod-chennai-01']);
      final store = HomePreviewFixtures.stores.first;
      final byStore = await repo.searchProducts(storeId: store.id);
      expect(byStore.products, isNotEmpty);
      expect(
        byStore.products.every((p) => p.product.store.id == store.id),
        isTrue,
      );
    },
  );

  test('new shopping route is denied outside debug', () {
    for (final path in ['/nearby-products', '/nearby-products/example']) {
      expect(navigationPreviewRedirect(path, isDebugBuild: false), '/login');
      expect(navigationPreviewRedirect(path, isDebugBuild: true), isNull);
    }
  });

  Future<ProviderContainer> open(
    WidgetTester t,
    MutableNearbyCatalog home,
  ) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [homeRepositoryProvider.overrideWithValue(home)],
        child: MaterialApp(home: NearbyProductsScreen(onOpenProduct: (_) {})),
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
      t.element(find.byType(NearbyProductsScreen)),
    );
  }

  testWidgets(
    'loading, error, retry and empty state reuse Search presentation',
    (t) async {
      final home = MutableNearbyCatalog()..pending = Completer<HomeData>();
      final container = await open(t, home);
      expect(
        container.read(nearbyProductsControllerProvider).isProductsLoading,
        isTrue,
      );
      expect(find.byType(ProductCard), findsNothing);
      expect(find.byType(SearchResultsView), findsOneWidget);
      home.pending!.completeError(StateError('Test failure'));
      await t.pumpAndSettle();
      expect(
        find.text('Unable to load products. Please try again.'),
        findsOneWidget,
      );
      home.pending = null;
      await t.tap(find.text('Try again'));
      await t.pumpAndSettle();
      expect(find.byType(ProductCard), findsWidgets);
      await container
          .read(nearbyProductsControllerProvider.notifier)
          .applyFilters(const SearchSpec(minPrice: '999999'));
      await t.pumpAndSettle();
      expect(find.text('No products match your search'), findsOneWidget);
      await t.tap(find.text('Reset filters'));
      await t.pumpAndSettle();
      expect(
        container.read(nearbyProductsControllerProvider).products.length,
        6,
      );
      expect(t.takeException(), isNull);
    },
  );

  for (final size in [
    const Size(320, 568),
    const Size(412, 915),
    const Size(768, 1024),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('canonical two-column cards at $size, text $scale', (
        t,
      ) async {
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await open(t, MutableNearbyCatalog());
        await t.pumpAndSettle();
        final cards = find.byType(ProductCard);
        expect(cards, findsWidgets);
        final first = t.getRect(cards.at(0));
        final second = t.getRect(cards.at(1));
        expect(first.width, closeTo((size.width - 44) / 2, .1));
        expect(second.top, first.top);
        expect(second.left - first.right, closeTo(12, .1));
        // Parent controls width only; the approved image stays 185 logical px.
        final image = find.descendant(
          of: cards.first,
          matching: find.byWidgetPredicate(
            (w) => w is SizedBox && w.height == 185,
          ),
        );
        expect(image, findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  }
}
