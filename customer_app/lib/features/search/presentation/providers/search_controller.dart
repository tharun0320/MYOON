import 'dart:async';

import '../../domain/models/search_cancellation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_error.dart';
import '../../../auth/domain/auth_state.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../location/presentation/controllers/location_controller.dart';
import '../../../location/presentation/controllers/location_state.dart';
import '../../domain/models/search_product_model.dart';
import '../../domain/models/search_page_model.dart';
import '../../domain/models/search_suggestion_model.dart';
import '../../domain/repositories/search_repository.dart';
import 'search_providers.dart';
import 'search_state.dart';

final searchControllerProvider =
    NotifierProvider.autoDispose<SearchController, SearchState>(
      SearchController.new,
    );

class SearchController extends Notifier<SearchState> {
  SearchController({this.repositoryProvider, this.fixedStoreId});

  final Provider<SearchRepository>? repositoryProvider;

  /// Optional immutable catalog boundary. A cleared or edited filter must never
  /// broaden a boutique catalog into the marketplace catalog.
  final String? fixedStoreId;
  static const Duration debounceDuration = Duration(milliseconds: 275);
  static const Duration cacheTtl = Duration(seconds: 30);
  static const int maxCacheEntries = 32;

  Timer? _debounceTimer;
  SearchCancellation? _suggestionsCancelToken;
  SearchCancellation? _productsCancelToken;

  final Map<
    String,
    ({List<SearchSuggestionItem> suggestions, DateTime expiresAt})
  >
  _suggestionsCache = {};

  String? get _userId {
    final auth = ref.read(authControllerProvider);
    return auth is AuthAuthenticated ? auth.user.id : null;
  }

  (double?, double?) get _coordinates {
    final locState = ref.read(locationControllerProvider);
    final location = switch (locState) {
      LocationSelected(:final location) => location,
      LocationResolved(:final location) => location,
      _ => null,
    };
    if (location != null && location.hasCoordinates) {
      return (location.latitude, location.longitude);
    }
    return (null, null);
  }

  SearchSpec _withCurrentCoordinates(SearchSpec spec) {
    final (lat, lng) = _coordinates;
    return spec.copyWith(
      storeId: fixedStoreId,
      lat: lat,
      lng: lng,
      clearCoordinates: lat == null,
      sort: lat == null && spec.sort == 'nearest' ? 'recommended' : spec.sort,
    );
  }

  @override
  SearchState build() {
    ref.onDispose(() {
      _debounceTimer?.cancel();
      _suggestionsCancelToken?.cancel();
      _productsCancelToken?.cancel();
    });

    // Home reads both selected and GPS-resolved locations. Keep committed
    // Search results on that same origin, including asynchronous restoration.
    ref.listen(locationControllerProvider, (_, next) {
      final spec = state.committedSpec;
      if (spec == null || state.phase != SearchPhase.results) return;
      final updated = _withCurrentCoordinates(spec);
      if (updated == spec) return;
      state = state.copyWith(committedSpec: updated);
      unawaited(_executeSearch(updated, reset: true));
    });

    _loadRecentSearches();

    return const SearchState();
  }

  Future<void> _loadRecentSearches() async {
    final repo = ref.read(recentSearchesRepositoryProvider);
    final recents = await repo.getRecentSearches(_userId);
    if (!ref.mounted) return;
    state = state.copyWith(recentSearches: recents);
  }

  bool _hasAtLeastTwoMeaningfulCharacters(String text) {
    final matches = RegExp(r'[\p{L}\p{N}]', unicode: true).allMatches(text);
    return matches.length >= 2;
  }

  String _buildCacheKey(
    String query,
    double? lat,
    double? lng,
    String? storeId,
  ) {
    return '${query.trim().toLowerCase()}|${lat?.toStringAsFixed(4)}|${lng?.toStringAsFixed(4)}|${storeId ?? ''}';
  }

  void onQueryChanged(String text) {
    _debounceTimer?.cancel();
    _suggestionsCancelToken?.cancel();

    final trimmed = text.trim();
    state = state.copyWith(queryText: text);

    if (trimmed.isEmpty) {
      state = state.copyWith(
        phase: SearchPhase.empty,
        suggestions: [],
        isSuggestionsLoading: false,
        clearSuggestionsError: true,
      );
      return;
    }

    if (!_hasAtLeastTwoMeaningfulCharacters(trimmed)) {
      state = state.copyWith(
        phase: SearchPhase.suggestions,
        suggestions: [],
        isSuggestionsLoading: false,
        clearSuggestionsError: true,
      );
      return;
    }

    final (lat, lng) = _coordinates;
    final storeId = state.committedSpec?.storeId;
    final cacheKey = _buildCacheKey(trimmed, lat, lng, storeId);

    final cached = _suggestionsCache[cacheKey];
    if (cached != null && DateTime.now().isBefore(cached.expiresAt)) {
      state = state.copyWith(
        phase: SearchPhase.suggestions,
        suggestions: cached.suggestions,
        isSuggestionsLoading: false,
        clearSuggestionsError: true,
      );
      return;
    }

    state = state.copyWith(
      phase: SearchPhase.suggestions,
      isSuggestionsLoading: true,
      clearSuggestionsError: true,
    );

    _debounceTimer = Timer(debounceDuration, () async {
      final cancelToken = SearchCancellation();
      _suggestionsCancelToken = cancelToken;

      try {
        final repo = ref.read(repositoryProvider ?? searchRepositoryProvider);
        final results = await repo.getSuggestions(
          query: trimmed,
          cancelToken: cancelToken,
          lat: lat,
          lng: lng,
          storeId: storeId,
        );

        if (cancelToken.isCancelled) return;

        // Save to cache (LRU trim)
        if (_suggestionsCache.length >= maxCacheEntries) {
          _suggestionsCache.remove(_suggestionsCache.keys.first);
        }
        _suggestionsCache[cacheKey] = (
          suggestions: results,
          expiresAt: DateTime.now().add(cacheTtl),
        );

        state = state.copyWith(
          suggestions: results,
          isSuggestionsLoading: false,
          clearSuggestionsError: true,
        );
      } catch (e) {
        if (cancelToken.isCancelled) return;
        state = state.copyWith(
          isSuggestionsLoading: false,
          suggestionsError: 'Unable to load suggestions',
        );
      }
    });
  }

  Future<void> submitSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty && !(state.committedSpec?.hasAnyFilter ?? false)) {
      return;
    }

    _debounceTimer?.cancel();
    _suggestionsCancelToken?.cancel();

    if (trimmed.isNotEmpty) {
      final recentRepo = ref.read(recentSearchesRepositoryProvider);
      final updated = await recentRepo.addSearch(trimmed, _userId);
      if (!ref.mounted) return;
      state = state.copyWith(recentSearches: updated);
    }

    final (lat, lng) = _coordinates;
    final baseSpec = state.committedSpec ?? const SearchSpec();
    final newSpec = _withCurrentCoordinates(baseSpec)
        .forCustomerSearch()
        .copyWith(
          query: trimmed.isNotEmpty ? trimmed : null,
          clearQuery: trimmed.isEmpty,
          lat: lat,
          lng: lng,
        );

    state = state.copyWith(queryText: trimmed, committedSpec: newSpec);

    await _executeSearch(newSpec, reset: true);
  }

  Future<void> onSuggestionTapped(SearchSuggestionItem item) async {
    _debounceTimer?.cancel();
    _suggestionsCancelToken?.cancel();

    final (lat, lng) = _coordinates;
    final baseSpec = state.committedSpec ?? const SearchSpec();
    SearchSpec newSpec;

    switch (item.action.type) {
      case SuggestionActionType.search:
        final term = item.action.query ?? item.label;
        final recentRepo = ref.read(recentSearchesRepositoryProvider);
        final updated = await recentRepo.addSearch(term, _userId);
        if (!ref.mounted) return;
        state = state.copyWith(recentSearches: updated, queryText: term);
        newSpec = baseSpec.copyWith(query: term, lat: lat, lng: lng);
        break;

      case SuggestionActionType.brand:
        final brandVal = item.action.value ?? item.label;
        state = state.copyWith(queryText: '');
        newSpec = baseSpec.copyWith(
          clearQuery: true,
          brands: [brandVal],
          lat: lat,
          lng: lng,
        );
        break;

      case SuggestionActionType.category:
        final catId = item.action.categoryId;
        state = state.copyWith(queryText: '');
        newSpec = baseSpec.copyWith(
          clearQuery: true,
          categoryId: catId,
          categoryName: item.label,
          lat: lat,
          lng: lng,
        );
        break;

      case SuggestionActionType.store:
        final stId = item.action.storeId;
        state = state.copyWith(queryText: '');
        newSpec = baseSpec.copyWith(
          clearQuery: true,
          storeId: stId,
          storeName: item.label,
          lat: lat,
          lng: lng,
        );
        break;
    }

    newSpec = _withCurrentCoordinates(newSpec).forCustomerSearch();
    state = state.copyWith(committedSpec: newSpec);
    await _executeSearch(newSpec, reset: true);
  }

  Future<void> onRecentSearchTapped(String term) async {
    state = state.copyWith(queryText: term);
    await submitSearch(term);
  }

  Future<void> removeRecentSearch(String term) async {
    final recentRepo = ref.read(recentSearchesRepositoryProvider);
    final updated = await recentRepo.removeSearch(term, _userId);
    if (!ref.mounted) return;
    state = state.copyWith(recentSearches: updated);
  }

  Future<void> clearAllRecentSearches() async {
    final recentRepo = ref.read(recentSearchesRepositoryProvider);
    await recentRepo.clearAll(_userId);
    if (!ref.mounted) return;
    state = state.copyWith(recentSearches: []);
  }

  Future<SearchPageModel> _requestPage(
    SearchSpec spec, {
    String? cursor,
    bool includeFacets = false,
    int limit = 20,
    SearchCancellation? cancelToken,
  }) async {
    final repo = ref.read(repositoryProvider ?? searchRepositoryProvider);
    final page = await repo.searchProducts(
      search: spec.query,
      cursor: cursor,
      limit: limit,
      sort: spec.sort,
      lat: spec.lat,
      lng: spec.lng,
      radiusKm: spec.radiusKm,
      storeId: fixedStoreId ?? spec.storeId,
      categoryIds: spec.allCategoryIds,
      fashionGroups: spec.allFashionGroups,
      brands: spec.brands.isNotEmpty ? spec.brands : null,
      minPrice: spec.minPrice,
      maxPrice: spec.maxPrice,
      sizes: spec.sizes.isNotEmpty ? spec.sizes : null,
      minRating: spec.minRating,
      openStoresOnly: spec.openStoresOnly,
      inStockOnly: spec.inStockOnly,
      includeFacets: includeFacets,
      cancelToken: cancelToken,
    );
    if (fixedStoreId != null &&
        page.products.any(
          (product) => product.product.store.id != fixedStoreId,
        )) {
      throw StateError('Store catalog response crossed its store boundary');
    }
    return page;
  }

  Future<SearchFacetsModel> fetchFacets(
    SearchSpec draft,
    SearchCancellation token,
  ) async {
    final page = await _requestPage(
      _withCurrentCoordinates(draft)
          .forCustomerSearch()
          .copyWith(sort: 'recommended'),
      includeFacets: true,
      limit: 1,
      cancelToken: token,
    );
    return page.facets ?? const SearchFacetsModel();
  }

  Future<void> _executeSearch(SearchSpec spec, {bool reset = true}) async {
    _productsCancelToken?.cancel();
    final cancelToken = SearchCancellation();
    _productsCancelToken = cancelToken;

    state = state.copyWith(
      phase: SearchPhase.results,
      isProductsLoading: reset,
      isPaginating: !reset,
      clearProductsError: reset,
      clearPaginationError: !reset,
      products: reset ? [] : state.products,
      stores: reset ? const [] : state.stores,
      clearNextCursor: reset,
    );

    try {
      final page = await _requestPage(
        spec.forCustomerSearch(),
        cursor: reset ? null : state.nextCursor,
        includeFacets: reset,
        cancelToken: cancelToken,
      );
      if (!ref.mounted ||
          cancelToken.isCancelled ||
          _productsCancelToken != cancelToken) {
        return;
      }

      final List<SearchProductModel> combined;
      if (reset) {
        combined = page.products;
      } else {
        final existingIds = state.products.map((p) => p.id).toSet();
        final newItems = page.products.where(
          (p) => !existingIds.contains(p.id),
        );
        combined = [...state.products, ...newItems];
      }

      state = state.copyWith(
        products: combined,
        // A store catalog never lists other stores.
        stores: reset && fixedStoreId == null ? page.stores : state.stores,
        nextCursor: page.nextCursor,
        clearNextCursor: page.nextCursor == null,
        hasMore: page.hasMore,
        facets: reset && page.facets != null ? page.facets : state.facets,
        committedSpec: reset && page.effectiveSort != spec.sort
            ? spec.copyWith(sort: page.effectiveSort)
            : state.committedSpec,
        isProductsLoading: false,
        isPaginating: false,
      );
    } catch (e) {
      if (!ref.mounted ||
          cancelToken.isCancelled ||
          _productsCancelToken != cancelToken) {
        return;
      }
      if (reset) {
        state = state.copyWith(
          isProductsLoading: false,
          // Typed network failures say what happened; anything else stays
          // generic, never raw backend text.
          productsError: e is AppError
              ? '${e.title}. ${e.message}'
              : 'Unable to load products. Please try again.',
        );
      } else {
        state = state.copyWith(
          isPaginating: false,
          paginationError: 'Failed to load more products.',
        );
      }
    }
  }

  Future<void> loadMore() async {
    if (state.isPaginating ||
        state.isProductsLoading ||
        !state.hasMore ||
        state.nextCursor == null) {
      return;
    }
    if (state.committedSpec == null) return;
    await _executeSearch(state.committedSpec!, reset: false);
  }

  Future<void> retry() async {
    if (state.committedSpec == null) return;
    if (state.products.isEmpty) {
      await _executeSearch(state.committedSpec!, reset: true);
    } else {
      await loadMore();
    }
  }

  Future<void> setSort(String newSort) async {
    if (state.committedSpec == null || state.committedSpec!.sort == newSort) {
      return;
    }
    final updated = state.committedSpec!
        .copyWith(sort: newSort)
        .forCustomerSearch();
    state = state.copyWith(committedSpec: updated);
    await _executeSearch(updated, reset: true);
  }

  Future<void> applyFilters(SearchSpec newSpec) async {
    newSpec = _withCurrentCoordinates(newSpec).forCustomerSearch();
    state = state.copyWith(committedSpec: newSpec);
    await _executeSearch(newSpec, reset: true);
  }

  Future<void> resetFilters() async {
    if (state.committedSpec == null) return;
    final cleared = SearchSpec(
      storeId: fixedStoreId,
      query: state.committedSpec!.query,
      sort: 'recommended',
      radiusKm: state.committedSpec!.radiusKm,
      lat: state.committedSpec!.lat,
      lng: state.committedSpec!.lng,
    );
    state = state.copyWith(committedSpec: cleared);
    await _executeSearch(cleared, reset: true);
  }

  Future<void> removeFilterTag(String type, [String? value]) async {
    if (state.committedSpec == null) return;
    var spec = state.committedSpec!;
    switch (type) {
      case 'store':
        if (fixedStoreId != null) return;
        spec = spec.copyWith(clearStore: true);
        break;
      case 'category':
        spec = spec.copyWith(clearCategory: true);
        break;
      case 'fashionGroup':
        spec = spec.copyWith(clearFashionGroup: true);
        break;
      case 'brand':
        if (value != null) {
          spec = spec.copyWith(
            brands: spec.brands.where((b) => b != value).toList(),
          );
        }
        break;
      case 'price':
        spec = spec.copyWith(clearPrice: true);
        break;
      case 'size':
        if (value != null) {
          spec = spec.copyWith(
            sizes: spec.sizes.where((s) => s != value).toList(),
          );
        }
        break;
      case 'color':
        if (value != null) {
          spec = spec.copyWith(
            colors: spec.colors.where((c) => c != value).toList(),
          );
        }
        break;
      case 'rating':
        spec = spec.copyWith(clearRating: true);
        break;
      case 'open':
        spec = spec.copyWith(openStoresOnly: false);
        break;
      case 'inStock':
        spec = spec.copyWith(inStockOnly: false);
        break;
    }
    state = state.copyWith(committedSpec: spec);
    await _executeSearch(spec, reset: true);
  }
}
