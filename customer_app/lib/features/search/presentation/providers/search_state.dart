import 'package:flutter/foundation.dart';

import '../../../home/data/models/store_model.dart';
import '../../domain/models/search_page_model.dart';
import '../../domain/models/search_product_model.dart';
import '../../domain/models/search_suggestion_model.dart';

enum SearchPhase { empty, suggestions, results }

@immutable
class SearchSpec {
  final String? query,
      storeId,
      storeName,
      categoryId,
      categoryName,
      fashionGroup;
  final String sort;
  final List<String> categoryIds, fashionGroups, brands, sizes, colors;
  final String? minPrice, maxPrice;
  final double? minRating, lat, lng, radiusKm;
  final bool inStockOnly, openStoresOnly;

  const SearchSpec({
    this.query,
    this.sort = 'recommended',
    this.storeId,
    this.storeName,
    this.categoryId,
    this.categoryName,
    this.fashionGroup,
    this.categoryIds = const [],
    this.fashionGroups = const [],
    this.brands = const [],
    this.minPrice,
    this.maxPrice,
    this.sizes = const [],
    this.colors = const [],
    this.inStockOnly = false,
    this.openStoresOnly = false,
    this.minRating,
    this.lat,
    this.lng,
    this.radiusKm,
  });

  List<String> get allCategoryIds => {
    ...categoryIds,
    if (categoryId != null && categoryId!.isNotEmpty) categoryId!,
  }.toList();
  List<String> get allFashionGroups => {
    ...fashionGroups,
    if (fashionGroup != null && fashionGroup!.isNotEmpty) fashionGroup!,
  }.toList();
  // Normalize retired customer controls at request/commit boundaries so old
  // selections cannot remain hidden while other applied filters stay intact.
  SearchSpec forCustomerSearch() => colors.isEmpty && sort != 'rating_desc'
      ? this
      : copyWith(
          colors: const [],
          sort: sort == 'rating_desc' ? 'recommended' : sort,
        );

  int get activeFilterCount => [
    allCategoryIds.isNotEmpty || allFashionGroups.isNotEmpty,
    brands.isNotEmpty,
    sizes.isNotEmpty,
    minPrice != null || maxPrice != null,
    minRating != null,
    storeId != null && storeId!.isNotEmpty,
    inStockOnly,
    openStoresOnly,
  ].where((active) => active).length;
  bool get hasAnyFilter => activeFilterCount > 0;

  SearchSpec copyWith({
    String? query,
    bool clearQuery = false,
    String? sort,
    String? storeId,
    String? storeName,
    bool clearStore = false,
    String? categoryId,
    String? categoryName,
    bool clearCategory = false,
    String? fashionGroup,
    bool clearFashionGroup = false,
    List<String>? categoryIds,
    List<String>? fashionGroups,
    List<String>? brands,
    String? minPrice,
    String? maxPrice,
    bool clearPrice = false,
    List<String>? sizes,
    List<String>? colors,
    bool? inStockOnly,
    bool? openStoresOnly,
    double? minRating,
    bool clearRating = false,
    double? lat,
    double? lng,
    double? radiusKm,
    bool clearCoordinates = false,
  }) => SearchSpec(
    query: clearQuery ? null : (query ?? this.query),
    sort: sort ?? this.sort,
    storeId: clearStore ? null : (storeId ?? this.storeId),
    storeName: clearStore ? null : (storeName ?? this.storeName),
    categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
    categoryName: clearCategory ? null : (categoryName ?? this.categoryName),
    fashionGroup: clearFashionGroup
        ? null
        : (fashionGroup ?? this.fashionGroup),
    categoryIds: clearCategory ? const [] : (categoryIds ?? this.categoryIds),
    fashionGroups: clearFashionGroup
        ? const []
        : (fashionGroups ?? this.fashionGroups),
    brands: brands ?? this.brands,
    minPrice: clearPrice ? minPrice : (minPrice ?? this.minPrice),
    maxPrice: clearPrice ? maxPrice : (maxPrice ?? this.maxPrice),
    sizes: sizes ?? this.sizes,
    colors: colors ?? this.colors,
    inStockOnly: inStockOnly ?? this.inStockOnly,
    openStoresOnly: openStoresOnly ?? this.openStoresOnly,
    minRating: clearRating ? null : (minRating ?? this.minRating),
    lat: clearCoordinates ? null : (lat ?? this.lat),
    lng: clearCoordinates ? null : (lng ?? this.lng),
    radiusKm: clearCoordinates ? null : (radiusKm ?? this.radiusKm),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SearchSpec &&
          other.query == query &&
          other.sort == sort &&
          other.storeId == storeId &&
          listEquals(other.allCategoryIds, allCategoryIds) &&
          listEquals(other.allFashionGroups, allFashionGroups) &&
          listEquals(other.brands, brands) &&
          other.minPrice == minPrice &&
          other.maxPrice == maxPrice &&
          listEquals(other.sizes, sizes) &&
          listEquals(other.colors, colors) &&
          other.inStockOnly == inStockOnly &&
          other.openStoresOnly == openStoresOnly &&
          other.minRating == minRating &&
          other.lat == lat &&
          other.lng == lng &&
          other.radiusKm == radiusKm;
  @override
  int get hashCode => Object.hash(
    query,
    sort,
    storeId,
    Object.hashAll(allCategoryIds),
    Object.hashAll(allFashionGroups),
    Object.hashAll(brands),
    minPrice,
    maxPrice,
    Object.hashAll(sizes),
    Object.hashAll(colors),
    inStockOnly,
    openStoresOnly,
    minRating,
    lat,
    lng,
    radiusKm,
  );
}

@immutable
class SearchState {
  final SearchPhase phase;
  final String queryText;
  final SearchSpec? committedSpec;
  final List<String> recentSearches;
  final List<SearchSuggestionItem> suggestions;
  final bool isSuggestionsLoading;
  final String? suggestionsError;
  final List<SearchProductModel> products;

  /// Stores matching the submitted text search, shown above products.
  final List<StoreModel> stores;
  final bool isProductsLoading;
  final bool isPaginating;
  final String? nextCursor;
  final bool hasMore;
  final String? productsError;
  final String? paginationError;
  final SearchFacetsModel? facets;
  final bool isFacetsLoading;

  const SearchState({
    this.phase = SearchPhase.empty,
    this.queryText = '',
    this.committedSpec,
    this.recentSearches = const [],
    this.suggestions = const [],
    this.isSuggestionsLoading = false,
    this.suggestionsError,
    this.products = const [],
    this.stores = const [],
    this.isProductsLoading = false,
    this.isPaginating = false,
    this.nextCursor,
    this.hasMore = false,
    this.productsError,
    this.paginationError,
    this.facets,
    this.isFacetsLoading = false,
  });

  SearchState copyWith({
    SearchPhase? phase,
    String? queryText,
    SearchSpec? committedSpec,
    bool clearCommittedSpec = false,
    List<String>? recentSearches,
    List<SearchSuggestionItem>? suggestions,
    bool? isSuggestionsLoading,
    String? suggestionsError,
    bool clearSuggestionsError = false,
    List<SearchProductModel>? products,
    List<StoreModel>? stores,
    bool? isProductsLoading,
    bool? isPaginating,
    String? nextCursor,
    bool clearNextCursor = false,
    bool? hasMore,
    String? productsError,
    bool clearProductsError = false,
    String? paginationError,
    bool clearPaginationError = false,
    SearchFacetsModel? facets,
    bool? isFacetsLoading,
  }) {
    return SearchState(
      phase: phase ?? this.phase,
      queryText: queryText ?? this.queryText,
      committedSpec: clearCommittedSpec
          ? null
          : (committedSpec ?? this.committedSpec),
      recentSearches: recentSearches ?? this.recentSearches,
      suggestions: suggestions ?? this.suggestions,
      isSuggestionsLoading: isSuggestionsLoading ?? this.isSuggestionsLoading,
      suggestionsError: clearSuggestionsError
          ? null
          : (suggestionsError ?? this.suggestionsError),
      products: products ?? this.products,
      stores: stores ?? this.stores,
      isProductsLoading: isProductsLoading ?? this.isProductsLoading,
      isPaginating: isPaginating ?? this.isPaginating,
      nextCursor: clearNextCursor ? null : (nextCursor ?? this.nextCursor),
      hasMore: hasMore ?? this.hasMore,
      productsError: clearProductsError
          ? null
          : (productsError ?? this.productsError),
      paginationError: clearPaginationError
          ? null
          : (paginationError ?? this.paginationError),
      facets: facets ?? this.facets,
      isFacetsLoading: isFacetsLoading ?? this.isFacetsLoading,
    );
  }
}
