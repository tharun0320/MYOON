import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_error.dart';
import '../../../home/data/models/store_model.dart';
import '../../domain/models/search_cancellation.dart';
import '../../domain/models/store_filters.dart';
import 'search_providers.dart';

/// Stores-tab results: their own query snapshot, filters, pagination and
/// errors, independent of product results so neither tab resets the other.
final storeSearchControllerProvider =
    NotifierProvider.autoDispose<StoreSearchController, StoreSearchState>(
      StoreSearchController.new,
    );

@immutable
class StoreSearchState {
  const StoreSearchState({
    this.query,
    this.lat,
    this.lng,
    this.filters = const StoreFilters(),
    this.stores = const [],
    this.total = 0,
    this.matchedTotal = 0,
    this.capabilities = const StoreFilterCapabilities(),
    this.nextOffset,
    this.isLoading = false,
    this.isPaginating = false,
    this.error,
    this.paginationError,
  });

  final String? query;
  final double? lat, lng;
  final StoreFilters filters;
  final List<StoreModel> stores;

  /// Matches after the store filters, and before them.
  final int total, matchedTotal;
  final StoreFilterCapabilities capabilities;
  final int? nextOffset;
  final bool isLoading, isPaginating;
  final String? error, paginationError;

  bool get hasMore => nextOffset != null;

  StoreSearchState copyWith({
    StoreFilters? filters,
    List<StoreModel>? stores,
    int? total,
    int? matchedTotal,
    StoreFilterCapabilities? capabilities,
    int? nextOffset,
    bool clearNextOffset = false,
    bool? isLoading,
    bool? isPaginating,
    String? error,
    bool clearError = false,
    String? paginationError,
    bool clearPaginationError = false,
  }) => StoreSearchState(
    query: query,
    lat: lat,
    lng: lng,
    filters: filters ?? this.filters,
    stores: stores ?? this.stores,
    total: total ?? this.total,
    matchedTotal: matchedTotal ?? this.matchedTotal,
    capabilities: capabilities ?? this.capabilities,
    nextOffset: clearNextOffset ? null : nextOffset ?? this.nextOffset,
    isLoading: isLoading ?? this.isLoading,
    isPaginating: isPaginating ?? this.isPaginating,
    error: clearError ? null : error ?? this.error,
    paginationError: clearPaginationError
        ? null
        : paginationError ?? this.paginationError,
  );
}

class StoreSearchController extends Notifier<StoreSearchState> {
  static const pageSize = 20;
  SearchCancellation? _token;
  SearchCancellation? _countToken;

  @override
  StoreSearchState build() {
    ref.onDispose(() {
      _token?.cancel();
      _countToken?.cancel();
    });
    return const StoreSearchState();
  }

  /// A new committed query or location. A different query starts with no
  /// store filters; the same query with a new location keeps them.
  Future<void> search({String? query, double? lat, double? lng}) async {
    final text = query?.trim();
    if (text == null || text.isEmpty) {
      clear();
      return;
    }
    final filters = text == state.query ? state.filters : const StoreFilters();
    state = StoreSearchState(query: text, lat: lat, lng: lng, filters: filters);
    await _load(reset: true, facets: true);
  }

  /// Store-scoped catalogs and filter-only searches list no stores.
  void clear() {
    _token?.cancel();
    state = const StoreSearchState();
  }

  Future<void> applyFilters(StoreFilters filters) async {
    if (state.query == null || filters == state.filters) return;
    state = state.copyWith(filters: filters);
    await _load(reset: true, facets: false);
  }

  Future<void> clearFilters() => applyFilters(const StoreFilters());

  Future<void> loadMore() async {
    if (state.isLoading || state.isPaginating || !state.hasMore) return;
    await _load(reset: false, facets: false);
  }

  Future<void> retry() => state.stores.isEmpty
      ? _load(reset: true, facets: state.matchedTotal == 0)
      : loadMore();

  /// Live "Show Results (n)" count for a draft in the filter sheet; null when
  /// superseded by a newer draft or unavailable.
  Future<int?> countFor(StoreFilters filters) async {
    _countToken?.cancel();
    final token = _countToken = SearchCancellation();
    if (state.query == null) return null;
    try {
      final page = await ref
          .read(searchRepositoryProvider)
          .searchStores(
            search: state.query,
            lat: state.lat,
            lng: state.lng,
            filters: filters,
            limit: 1,
            cancelToken: token,
          );
      return token.isCancelled ? null : page.total;
    } catch (_) {
      return null;
    }
  }

  Future<void> _load({required bool reset, required bool facets}) async {
    _token?.cancel();
    final token = _token = SearchCancellation();
    final snapshot = state;
    state = state.copyWith(
      isLoading: reset,
      isPaginating: !reset,
      clearError: reset,
      clearPaginationError: true,
      stores: reset ? const [] : null,
      clearNextOffset: reset,
    );
    try {
      final page = await ref
          .read(searchRepositoryProvider)
          .searchStores(
            search: snapshot.query,
            lat: snapshot.lat,
            lng: snapshot.lng,
            filters: snapshot.filters,
            offset: reset ? 0 : snapshot.nextOffset ?? 0,
            limit: pageSize,
            includeFacets: facets,
            cancelToken: token,
          );
      if (!ref.mounted || token.isCancelled || _token != token) return;
      final known = {for (final s in state.stores) s.id};
      state = state.copyWith(
        stores: reset
            ? page.stores
            : [
                ...state.stores,
                for (final s in page.stores)
                  if (!known.contains(s.id)) s,
              ],
        total: page.total,
        matchedTotal: page.matchedTotal,
        capabilities: page.capabilities,
        nextOffset: page.nextOffset,
        clearNextOffset: page.nextOffset == null,
        // Nearest without a usable location falls back on the server.
        filters: page.effectiveSort == snapshot.filters.sort
            ? null
            : snapshot.filters.copyWith(sort: page.effectiveSort),
        isLoading: false,
        isPaginating: false,
      );
    } catch (e) {
      if (!ref.mounted || token.isCancelled || _token != token) return;
      state = reset
          ? state.copyWith(
              isLoading: false,
              error: e is AppError
                  ? '${e.title}. ${e.message}'
                  : 'Unable to load stores. Please try again.',
            )
          : state.copyWith(
              isPaginating: false,
              paginationError: 'Failed to load more stores.',
            );
    }
  }
}
