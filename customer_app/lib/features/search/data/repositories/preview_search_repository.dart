import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../../core/models/product_card_data.dart';
import '../../../home/data/models/home_data.dart';
import '../../../home/data/models/product_model.dart';
import '../../../home/data/repositories/home_repository.dart';
import '../../domain/models/search_cancellation.dart';
import '../../domain/models/search_page_model.dart';
import '../../domain/models/search_product_model.dart';
import '../../domain/models/search_suggestion_model.dart';
import '../../domain/models/store_filters.dart';
import '../../domain/repositories/search_repository.dart';
import '../../presentation/providers/search_price.dart';

/// Explicit offline adapter over the same typed catalog used by Home.
/// No HTTP adapter, response fabrication, credentials or inventory quantities.
class PreviewSearchRepository implements SearchRepository {
  const PreviewSearchRepository(this.homeRepository) : nearbyOnly = false;

  /// All catalog products associated with the repository's nearby-preview
  /// stores. This is a sample scope, not a GPS or radius calculation.
  const PreviewSearchRepository.nearby(this.homeRepository) : nearbyOnly = true;
  final HomeRepository homeRepository;
  final bool nearbyOnly;

  Future<HomeData> _catalog(
    SearchCancellation? token, {
    double? lat,
    double? lng,
  }) async {
    if (!kDebugMode) throw UnsupportedError('Local Search is debug-only');
    token?.throwIfCancelled();
    // The customer's location goes through, so any distance comes from the
    // catalog source rather than being inferred here.
    final catalog = await homeRepository.getHomeData(lat: lat, lng: lng);
    token?.throwIfCancelled();
    if (!nearbyOnly) return catalog;
    final storeIds = catalog.nearbyStores.map((s) => s.id).toSet();
    return HomeData(
      banners: catalog.banners,
      categories: catalog.categories,
      nearbyStores: catalog.nearbyStores,
      featuredProducts: catalog.featuredProducts
          .where((p) => storeIds.contains(p.store.id))
          .toList(),
    );
  }

  bool _matches(String text, String query) => query
      .trim()
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .every(text.toLowerCase().contains);
  bool _productMatches(ProductModel p, String query) => _matches(
    [
      p.name,
      p.brand,
      p.category,
      p.subCategory,
      p.store.name,
      ...p.styleTags,
    ].join(' '),
    query,
  );

  @override
  Future<List<SearchSuggestionItem>> getSuggestions({
    required String query,
    SearchCancellation? cancelToken,
    double? lat,
    double? lng,
    double? radiusKm,
    String? storeId,
    String? categoryId,
    String? fashionGroup,
    int limit = 8,
  }) async {
    final data = await _catalog(cancelToken, lat: lat, lng: lng);
    final products = data.featuredProducts
        .where((p) => storeId == null || p.store.id == storeId)
        .toList();
    final suggestions = <SearchSuggestionItem>[
      for (final p in products.where((p) => _productMatches(p, query)))
        SearchSuggestionItem(
          kind: SuggestionKind.phrase,
          label: p.name,
          isDemoData: p.isDemoData,
          action: SuggestionAction(
            type: SuggestionActionType.search,
            query: p.name,
          ),
        ),
      for (final brand
          in products
              .map((p) => p.brand)
              .toSet()
              .where((b) => _matches(b, query)))
        SearchSuggestionItem(
          kind: SuggestionKind.brand,
          label: brand,
          isDemoData: true,
          action: SuggestionAction(
            type: SuggestionActionType.brand,
            value: brand,
          ),
        ),
      for (final c in data.categories.where(
        (c) => c.fashionGroup != 'all' && _matches(c.name, query),
      ))
        SearchSuggestionItem(
          kind: SuggestionKind.category,
          label: c.name,
          isDemoData: true,
          action: SuggestionAction(
            type: SuggestionActionType.category,
            categoryId: c.id,
          ),
        ),
      for (final s in data.nearbyStores.where((s) => _matches(s.name, query)))
        SearchSuggestionItem(
          kind: SuggestionKind.store,
          label: s.name,
          isDemoData: s.isDemoData,
          distanceKm: s.distanceKm,
          store: s,
          action: SuggestionAction(
            type: SuggestionActionType.store,
            storeId: s.id,
          ),
        ),
    ];
    return suggestions.take(limit.clamp(0, 100)).toList();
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
    final data = await _catalog(cancelToken, lat: lat, lng: lng);
    final scoped = data.featuredProducts
        .where(
          (p) =>
              (storeId == null || p.store.id == storeId) &&
              _productMatches(p, search ?? ''),
        )
        .toList();
    final selectedCategories = {...?categoryIds, ?categoryId};
    final selectedGroups = {...?fashionGroups, ?fashionGroup};
    final selectedCategoryGroups = data.categories
        .where((c) => selectedCategories.contains(c.id))
        .map((c) => c.fashionGroup)
        .toSet();
    final min = minPrice == null ? null : SearchPrice.parse(minPrice);
    final max = maxPrice == null ? null : SearchPrice.parse(maxPrice);
    final products = scoped.where((p) {
      final money = ProductCardData.fromCatalog(p).money;
      return (selectedCategories.isEmpty ||
              selectedCategories.contains(p.categoryId) ||
              p.fashionGroups.any(selectedCategoryGroups.contains)) &&
          (selectedGroups.isEmpty ||
              p.fashionGroups.any(selectedGroups.contains)) &&
          (brands == null || brands.isEmpty || brands.contains(p.brand)) &&
          (min == null || money != null && money.unitMinor >= min) &&
          (max == null || money != null && money.unitMinor <= max) &&
          (radiusKm == null ||
              p.distanceKm != null && p.distanceKm! <= radiusKm) &&
          // Home fixtures have no verifiable sizes, stock, ratings or live hours.
          (sizes == null || sizes.isEmpty) &&
          inStockOnly != true &&
          openStoresOnly != true &&
          minRating == null;
    }).toList();
    if (sort == 'price_asc' || sort == 'price_desc') {
      products.sort((a, b) {
        final difference =
            (ProductCardData.fromCatalog(a).money?.unitMinor ?? 0).compareTo(
              ProductCardData.fromCatalog(b).money?.unitMinor ?? 0,
            );
        return (sort == 'price_desc' ? -difference : difference);
      });
    } else if (sort == 'nearest') {
      products.sort(
        (a, b) => (a.distanceKm ?? double.infinity).compareTo(
          b.distanceKm ?? double.infinity,
        ),
      );
    }
    // Fixture order is retained for recommended/newest: no invented ranking or dates.
    final start = int.tryParse(cursor ?? '') ?? 0;
    final safeStart = start.clamp(0, products.length);
    final end = math.min(safeStart + limit.clamp(1, 100), products.length);
    final text = (search ?? '').trim();
    return SearchPageModel(
      products: [
        for (final p in products.sublist(safeStart, end))
          SearchProductModel(
            product: p,
            money: ProductCardData.fromCatalog(p).money,
          ),
      ],
      // Matching stores accompany the first page of a text search.
      stores: safeStart == 0 && text.isNotEmpty && storeId == null
          ? data.nearbyStores
                .where(
                  (s) => _matches('${s.name} ${s.category} ${s.address}', text),
                )
                .take(10)
                .toList()
          : const [],
      hasMore: end < products.length,
      nextCursor: end < products.length ? '$end' : null,
      effectiveSort: sort == 'newest' ? 'recommended' : sort,
      facets: includeFacets ? _facets(data, scoped) : null,
    );
  }

  SearchFacetsModel _facets(HomeData data, List<ProductModel> products) {
    final prices =
        products
            .map((p) => ProductCardData.fromCatalog(p).money?.unitMinor)
            .whereType<int>()
            .toList()
          ..sort();
    final storeIds = products.map((p) => p.store.id).toSet();
    final groups = products.expand((p) => p.fashionGroups).toSet();
    return SearchFacetsModel(
      categories: [
        for (final c in data.categories.where(
          (c) => c.fashionGroup != 'all' && groups.contains(c.fashionGroup),
        ))
          SearchFacetCategory(
            id: c.id,
            name: c.name,
            fashionGroup: c.fashionGroup,
          ),
      ],
      fashionGroups: groups.toList(),
      brands: [
        for (final b in products.map((p) => p.brand).toSet())
          SearchFacetOption(value: b, label: b),
      ],
      stores: [
        for (final s in data.nearbyStores.where((s) => storeIds.contains(s.id)))
          SearchFacetOption(value: s.id, label: s.name),
      ],
      priceRange: prices.isEmpty
          ? null
          : SearchFacetPriceRange(
              currency: products.first.currency,
              minUnitMinor: prices.first,
              maxUnitMinor: prices.last,
            ),
    );
  }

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
    final text = (search ?? '').trim();
    if (text.isEmpty) return const StoreSearchPage(stores: [], total: 0);
    final data = await _catalog(cancelToken, lat: lat, lng: lng);
    // Only the preview catalog's stores exist here; filtered on the device.
    final matched = data.nearbyStores
        .where((s) => _matches('${s.name} ${s.category} ${s.address}', text))
        .toList();
    return StoreSearchPage.local(
      matched,
      filters,
      offset: offset,
      limit: limit.clamp(1, 50),
      includeFacets: includeFacets,
    );
  }
}
