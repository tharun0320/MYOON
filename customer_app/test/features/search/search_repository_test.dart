import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/features/home/data/fixtures/home_preview_fixtures.dart';
import 'package:wearnow_customer/features/home/data/models/home_data.dart';
import 'package:wearnow_customer/features/home/data/repositories/home_repository.dart';
import 'package:wearnow_customer/features/search/data/repositories/memory_recent_searches_repository.dart';
import 'package:wearnow_customer/features/search/data/repositories/preview_search_repository.dart';
import 'package:wearnow_customer/features/search/domain/models/search_cancellation.dart';
import 'package:wearnow_customer/features/search/domain/models/search_suggestion_model.dart';

class CatalogRepository implements HomeRepository {
  HomeData data = HomePreviewFixtures.initialHomeData;
  @override
  Future<HomeData> getHomeData({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async => data;
}

void main() {
  test(
    'Search reuses exact Home products and prices; edits are shared',
    () async {
      final home = CatalogRepository();
      final repository = PreviewSearchRepository(home);
      final page = await repository.searchProducts(search: 'silk');
      expect(page.products, isNotEmpty);
      for (final p in page.products) {
        expect(
          identical(
            p.product,
            home.data.featuredProducts.firstWhere((item) => item.id == p.id),
          ),
          isTrue,
        );
        expect(
          p.money!.unitMinor,
          ProductCardData.fromCatalog(p.product).money!.unitMinor,
        );
      }
      final changed = home.data.featuredProducts.first.copyWith(
        name: 'Edited shared catalog product',
        price: 1234.56,
      );
      home.data = HomeData(
        banners: home.data.banners,
        categories: home.data.categories,
        nearbyStores: home.data.nearbyStores,
        featuredProducts: [changed, ...home.data.featuredProducts.skip(1)],
      );
      final updated = await repository.searchProducts(search: 'Edited shared');
      expect(updated.products.single.product, same(changed));
      expect(updated.products.single.money!.unitMinor, 123456);
    },
  );

  test(
    'original suggestion kinds and store-scoped results use local catalog',
    () async {
      final home = CatalogRepository();
      final repository = PreviewSearchRepository(home);
      for (final kind in SuggestionKind.values) {
        final query = switch (kind) {
          SuggestionKind.phrase => 'silk',
          SuggestionKind.brand => home.data.featuredProducts.first.brand,
          SuggestionKind.category => 'womenswear',
          SuggestionKind.store => 'Moksha',
        };
        expect(
          (await repository.getSuggestions(
            query: query,
            limit: 100,
          )).any((item) => item.kind == kind),
          isTrue,
          reason: '$kind',
        );
      }
      final store = home.data.nearbyStores.first;
      final page = await repository.searchProducts(storeId: store.id);
      expect(page.products, isNotEmpty);
      expect(
        page.products.every((p) => p.product.store.id == store.id),
        isTrue,
      );
      expect(
        (await repository.searchProducts(search: 'no-such-garment-xyz'))
            .products,
        isEmpty,
      );
    },
  );

  test(
    'local filters, exact prices, sorting and cursor pagination work',
    () async {
      final repository = PreviewSearchRepository(CatalogRepository());
      final all = await repository.searchProducts(includeFacets: true);
      final low = await repository.searchProducts(sort: 'price_asc');
      final prices = low.products.map((p) => p.money!.unitMinor).toList();
      expect(prices, [...prices]..sort());
      final high = await repository.searchProducts(sort: 'price_desc');
      expect(
        high.products.map((p) => p.id).toList(),
        low.products.reversed.map((p) => p.id).toList(),
      );
      final first = await repository.searchProducts(limit: 2);
      final next = await repository.searchProducts(
        limit: 2,
        cursor: first.nextCursor,
      );
      expect(first.hasMore, isTrue);
      expect(
        next.products
            .map((p) => p.id)
            .toSet()
            .intersection(first.products.map((p) => p.id).toSet()),
        isEmpty,
      );
      final filtered = await repository.searchProducts(
        fashionGroups: ['womenswear'],
        maxPrice: '3500',
        brands: [all.products.first.brand],
      );
      expect(filtered.products, isNotEmpty);
      expect(
        filtered.products.every(
          (p) =>
              p.product.fashionGroups.contains('womenswear') &&
              p.money!.unitMinor <= 350000,
        ),
        isTrue,
      );
      expect(all.facets!.stores, isNotEmpty);
      expect(all.facets!.brands, isNotEmpty);
    },
  );

  test(
    'unknown stock/sizes and unverified capabilities are not fabricated',
    () async {
      final repository = PreviewSearchRepository(CatalogRepository());
      final page = await repository.searchProducts(
        includeFacets: true,
        sort: 'newest',
      );
      expect(page.facets!.sizes, isEmpty);
      expect(page.facets!.verifiedRatings, isFalse);
      expect(page.facets!.verifiedStoreHours, isFalse);
      expect(page.effectiveSort, 'recommended');
      expect(
        (await repository.searchProducts(inStockOnly: true)).products,
        isEmpty,
      );
      expect((await repository.searchProducts(sizes: ['M'])).products, isEmpty);
      final token = SearchCancellation()..cancel();
      await expectLater(
        repository.searchProducts(cancelToken: token),
        throwsStateError,
      );
    },
  );

  test(
    'recents preserve original max-ten, trim, dedup, remove and clear rules',
    () async {
      final repo = MemoryRecentSearchesRepository();
      for (var i = 0; i < 12; i++) {
        await repo.addSearch('term $i', null);
      }
      expect((await repo.getRecentSearches(null)).length, 10);
      await repo.addSearch(' TERM 11 ', null);
      final recents = await repo.getRecentSearches(null);
      expect(recents.first, 'TERM 11');
      expect(recents.where((s) => s.toLowerCase() == 'term 11').length, 1);
      await repo.removeSearch('term 11', null);
      expect((await repo.getRecentSearches(null)).contains('TERM 11'), isFalse);
      await repo.clearAll(null);
      expect(await repo.getRecentSearches(null), isEmpty);
      expect(
        await MemoryRecentSearchesRepository().getRecentSearches(null),
        isEmpty,
      );
    },
  );
}
