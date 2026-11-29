import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/errors/app_error.dart';
import '../../../home/data/models/store_model.dart';
import '../../../home/data/repositories/supabase_home_repository.dart';
import '../../domain/models/search_cancellation.dart';
import '../../domain/models/search_page_model.dart';
import '../../domain/models/search_product_model.dart';
import '../../domain/models/search_suggestion_model.dart';
import '../../domain/models/store_filters.dart';
import '../../domain/repositories/search_repository.dart';
import '../../presentation/providers/search_price.dart';

/// Live Search from the development backend. Off unless the build passes the
/// approved Supabase development configuration and
/// `--dart-define=MYOON_SEARCH_BACKEND=true` (set once the search migration
/// is applied to that project).
abstract final class SearchBackendConfig {
  static const enabled =
      bool.fromEnvironment('MYOON_SEARCH_BACKEND') &&
      bool.fromEnvironment('WEARNOW_NEW_DEV_AUTH_APPROVED');
}

/// Signature of the read-only calls Search needs; production passes
/// `SupabaseClient.rpc`, tests pass a fake.
typedef SearchRpc = Future<Object?> Function(
  String function,
  Map<String, Object?> params,
);

/// Database-wide Search through `public.search_catalog`, `public.search_stores`
/// and `public.search_suggestions` (proposals 004 and 005).
/// Public catalog data only, read under row-level security with the
/// publishable key; the catalog is never downloaded for on-device filtering.
class SupabaseSearchRepository implements SearchRepository {
  SupabaseSearchRepository(
    this._rpc, {
    this.timeout = const Duration(seconds: 10),
  });

  SupabaseSearchRepository.client(
    SupabaseClient client, {
    Duration timeout = const Duration(seconds: 10),
  }) : this(
         (function, params) => client.rpc(function, params: params),
         timeout: timeout,
       );

  factory SupabaseSearchRepository.fromConfiguredClient() =>
      SupabaseSearchRepository.client(Supabase.instance.client);

  final SearchRpc _rpc;
  final Duration timeout;

  static const _maxQueryLength = 100;
  static const _sorts = {'price_asc', 'price_desc', 'newest', 'nearest'};

  /// Collapses whitespace and bounds the query the same way the RPC does.
  static String? normalizeQuery(String? query) {
    final text = (query ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
    if (text.isEmpty) return null;
    final terms = text.split(' ').take(8).join(' ');
    return terms.length > _maxQueryLength
        ? terms.substring(0, _maxQueryLength).trim()
        : terms;
  }

  Map<String, Object?> _point(double? lat, double? lng) {
    final valid =
        lat != null &&
        lng != null &&
        lat.isFinite &&
        lng.isFinite &&
        lat.abs() <= 90 &&
        lng.abs() <= 180;
    return {'p_lat': valid ? lat : null, 'p_lng': valid ? lng : null};
  }

  Future<Map<String, dynamic>> _call(
    String function,
    Map<String, Object?> params,
    SearchCancellation? token,
  ) async {
    token?.throwIfCancelled();
    try {
      final payload = await _rpc(function, params).timeout(timeout);
      token?.throwIfCancelled();
      if (payload is! Map) {
        throw AppError(
          AppErrorKind.malformedResponse,
          causeType: 'SearchPayload:$function',
        );
      }
      return Map<String, dynamic>.from(payload);
    } on PostgrestException catch (error) {
      throw SupabaseHomeRepository.mapPostgrestError(error);
    } on TimeoutException {
      throw const AppError(AppErrorKind.timeout, causeType: 'SearchTimeout');
    } on StateError {
      rethrow; // Cancelled: the controller ignores it.
    } catch (error) {
      throw AppError.from(error);
    }
  }

  static List<Map<String, dynamic>> _maps(Object? value, String field) {
    if (value is! List) {
      throw AppError(
        AppErrorKind.malformedResponse,
        causeType: 'SearchPayload:$field',
      );
    }
    return [
      for (final item in value)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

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
    final normalized = normalizeQuery(query);
    if (normalized == null) return const [];
    final payload = await _call('search_suggestions', {
      'p_query': normalized,
      ..._point(lat, lng),
      'p_store_id': storeId,
      'p_limit': limit.clamp(1, 20),
    }, cancelToken);
    final brands = payload['brands'];
    if (brands is! List) {
      throw const AppError(
        AppErrorKind.malformedResponse,
        causeType: 'SearchPayload:brands',
      );
    }
    final stores = _maps(payload['stores'], 'stores').map(StoreModel.fromJson);
    return [
      for (final p in _maps(payload['products'], 'products'))
        if ((p['name'] as String? ?? '').isNotEmpty)
          SearchSuggestionItem(
            kind: SuggestionKind.phrase,
            label: p['name'] as String,
            isDemoData: p['isDemoData'] == true,
            action: SuggestionAction(
              type: SuggestionActionType.search,
              query: p['name'] as String,
            ),
          ),
      for (final brand in brands.whereType<String>())
        SearchSuggestionItem(
          kind: SuggestionKind.brand,
          label: brand,
          action: SuggestionAction(
            type: SuggestionActionType.brand,
            value: brand,
          ),
        ),
      for (final c in _maps(payload['categories'], 'categories'))
        if ((c['id'] as String? ?? '').isNotEmpty)
          SearchSuggestionItem(
            kind: SuggestionKind.category,
            label: c['name'] as String? ?? '',
            action: SuggestionAction(
              type: SuggestionActionType.category,
              categoryId: c['id'] as String,
            ),
          ),
      for (final s in stores)
        if (s.id.isNotEmpty)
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
    // Sizes, colours and radius have no catalog data: never sent, so they
    // can never empty a result. The UI does not offer them.
    final offset = int.tryParse(cursor ?? '') ?? 0;
    final categories = {...?categoryIds, ?categoryId}.toList();
    final groups = {
      ...?fashionGroups,
      if (fashionGroup != null && fashionGroup != 'all') fashionGroup,
    }.toList();
    final query = normalizeQuery(search);
    final payload = await _call('search_catalog', {
      'p_query': query,
      ..._point(lat, lng),
      'p_store_id': storeId,
      'p_category_ids': categories.isEmpty ? null : categories,
      'p_fashion_groups': groups.isEmpty ? null : groups,
      'p_brands': brands == null || brands.isEmpty ? null : brands,
      'p_min_price_paise': minPrice == null
          ? null
          : SearchPrice.parse(minPrice),
      'p_max_price_paise': maxPrice == null
          ? null
          : SearchPrice.parse(maxPrice),
      'p_in_stock_only': inStockOnly == true,
      'p_open_now_only': openStoresOnly == true,
      'p_min_rating': minRating,
      'p_sort': _sorts.contains(sort) ? sort : 'relevance',
      'p_offset': offset.clamp(0, 1000),
      'p_limit': limit.clamp(1, 50),
      // The Stores tab pages stores itself through search_stores.
      'p_include_stores': false,
      'p_include_facets': includeFacets,
    }, cancelToken);
    final hasMore = payload['hasMore'];
    if (hasMore is! bool) {
      throw const AppError(
        AppErrorKind.malformedResponse,
        causeType: 'SearchPayload:hasMore',
      );
    }
    final next = payload['nextOffset'];
    final effective = payload['effectiveSort'];
    final facets = payload['facets'];
    return SearchPageModel(
      products: [
        for (final p in _maps(payload['products'], 'products'))
          SearchProductModel.fromJson(p),
      ],
      stores: [
        for (final s in _maps(payload['stores'] ?? const [], 'stores'))
          StoreModel.fromJson(s),
      ],
      hasMore: hasMore && next is int,
      nextCursor: hasMore && next is int ? '$next' : null,
      effectiveSort: effective is String && _sorts.contains(effective)
          ? effective
          : 'recommended',
      facets: facets is Map
          ? SearchFacetsModel.fromJson(Map<String, dynamic>.from(facets))
          : null,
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
    final point = _point(lat, lng);
    final km = filters.maxDistanceKm;
    final rating = filters.minRating;
    final category = filters.category?.trim();
    final payload = await _call('search_stores', {
      'p_query': normalizeQuery(search),
      ...point,
      'p_category': category == null || category.isEmpty ? null : category,
      'p_max_distance_km': km != null && km > 0 && km <= 100 ? km : null,
      'p_min_rating': rating != null && rating >= 1 && rating <= 5
          ? rating
          : null,
      'p_open_now_only': filters.openOnly,
      'p_sort': filters.sort.apiValue,
      'p_offset': offset.clamp(0, 1000),
      'p_limit': limit.clamp(1, 50),
      'p_include_facets': includeFacets,
    }, cancelToken);
    final total = payload['total'];
    final hasMore = payload['hasMore'];
    if (total is! int || hasMore is! bool) {
      throw const AppError(
        AppErrorKind.malformedResponse,
        causeType: 'SearchPayload:storeTotal',
      );
    }
    final next = payload['nextOffset'];
    final facets = payload['facets'];
    final facetMap = facets is Map ? Map<String, dynamic>.from(facets) : null;
    final matched = facetMap?['total'];
    return StoreSearchPage(
      stores: [
        for (final s in _maps(payload['stores'], 'stores'))
          StoreModel.fromJson(s),
      ],
      total: total,
      nextOffset: hasMore && next is int ? next : null,
      effectiveSort: StoreSort.fromApi(payload['effectiveSort']),
      capabilities: facetMap == null
          ? null
          : StoreFilterCapabilities.fromJson(facetMap),
      matchedTotal: matched is int ? matched : null,
    );
  }
}
