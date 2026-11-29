import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_error.dart';
import '../../home/data/models/store_model.dart';
import '../../home/data/repositories/home_repository.dart';
import '../../location/presentation/controllers/location_controller.dart';
import '../../location/presentation/controllers/location_state.dart';
import '../../search/presentation/providers/search_providers.dart';
import '../data/preview_nearby_stores_repository.dart';
import '../data/search_nearby_stores_repository.dart';
import '../data/unavailable_nearby_stores_repository.dart';
import '../domain/nearby_stores_repository.dart';
import '../domain/store_listing_filters.dart';

/// Live `search_stores` when the backend is configured; debug-only preview
/// otherwise; a controlled unavailable error in release (never preview data).
final nearbyStoresRepositoryProvider = Provider<NearbyStoresRepository>((ref) {
  if (ref.watch(searchUsesLiveBackendProvider)) {
    return SearchNearbyStoresRepository(ref.watch(searchRepositoryProvider));
  }
  if (ref.watch(catalogPreviewAllowedProvider)) {
    return PreviewNearbyStoresRepository(ref.watch(homeRepositoryProvider));
  }
  return const UnavailableNearbyStoresRepository();
});
final nearbyStoresControllerProvider =
    NotifierProvider.autoDispose<NearbyStoresController, NearbyStoresState>(
      NearbyStoresController.new,
    );

class NearbyStoresState {
  const NearbyStoresState({
    this.stores = const [],
    this.isLoading = true,
    this.error,
    this.query = '',
    this.filters = const StoreListingFilters(),
    this.selectedStoreId,
  });
  final List<StoreModel> stores;
  final bool isLoading;
  final String? error;
  final String query;
  final StoreListingFilters filters;
  final String? selectedStoreId;

  List<StoreModel> get visibleStores => filters.apply(stores, query: query);
  NearbyStoresState copyWith({
    List<StoreModel>? stores,
    bool? isLoading,
    String? error,
    bool clearError = false,
    String? query,
    StoreListingFilters? filters,
    String? selectedStoreId,
  }) => NearbyStoresState(
    stores: stores ?? this.stores,
    isLoading: isLoading ?? this.isLoading,
    error: clearError ? null : error ?? this.error,
    query: query ?? this.query,
    filters: filters ?? this.filters,
    selectedStoreId: selectedStoreId ?? this.selectedStoreId,
  );
}

class NearbyStoresController extends Notifier<NearbyStoresState> {
  int _revision = 0;

  @override
  NearbyStoresState build() {
    ref.onDispose(() => _revision++);
    ref.listen(locationControllerProvider, (_, next) => unawaited(load()));
    Future.microtask(load);
    return const NearbyStoresState();
  }

  Future<void> load() async {
    if (!ref.mounted) return;
    final revision = ++_revision;
    state = state.copyWith(isLoading: true, clearError: true);
    final location = switch (ref.read(locationControllerProvider)) {
      LocationSelected(:final location) => location,
      LocationResolved(:final location) => location,
      _ => null,
    };
    final valid = location != null && location.hasCoordinates;
    try {
      final stores = await ref
          .read(nearbyStoresRepositoryProvider)
          .getNearbyStores(
            lat: valid ? location.latitude : null,
            lng: valid ? location.longitude : null,
          );
      if (!ref.mounted || revision != _revision) return;
      state = state.copyWith(
        stores: List.unmodifiable(stores),
        isLoading: false,
      );
    } catch (e) {
      if (!ref.mounted || revision != _revision) return;
      state = state.copyWith(
        isLoading: false,
        // Typed failures (offline, timeout, unavailable catalog) say what
        // happened; anything else stays generic, never raw backend text.
        error: e is AppError
            ? '${e.title}. ${e.message}'
            : 'Unable to load nearby stores. Please try again.',
      );
    }
  }

  void setQuery(String query) => state = state.copyWith(query: query);
  void applyFilters(StoreListingFilters filters) =>
      state = state.copyWith(filters: filters);
  void reset() =>
      state = state.copyWith(query: '', filters: const StoreListingFilters());

  bool selectStore(String id) {
    if (id.trim().isEmpty || !state.visibleStores.any((s) => s.id == id)) {
      return false;
    }
    state = state.copyWith(selectedStoreId: id);
    return true;
  }
}
