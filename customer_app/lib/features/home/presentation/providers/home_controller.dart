import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_error.dart';
import '../../../../core/errors/section_status.dart';
import '../../data/repositories/home_repository.dart';
import '../../data/repositories/home_section_source.dart';
import 'home_state.dart';
import 'home_category_tabs.dart';
import '../../data/models/store_model.dart';
import '../../../location/presentation/controllers/location_controller.dart';
import '../../../location/presentation/controllers/location_state.dart';
import '../../../wishlist/presentation/providers/wishlist_provider.dart';

final homeControllerProvider = NotifierProvider<HomeController, HomeState>(() {
  return HomeController();
});

enum HomeSection { overview, stores, products }

class HomeController extends Notifier<HomeState> {
  static const requestTimeout = Duration(seconds: 20);

  late HomeSectionSource _source;
  final Map<HomeSection, int> _revisions = {};
  final Map<HomeSection, (Object, Future<void>)> _inFlight = {};
  bool _disposed = false;
  Timer? _statusRefreshTimer;

  @override
  HomeState build() {
    final repository = ref.watch(homeRepositoryProvider);
    _source = repository is HomeSectionSource
        ? repository as HomeSectionSource
        : WholeHomeSectionSource(repository);
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _revisions.clear();
      _inFlight.clear();
      _statusRefreshTimer?.cancel();
    });

    // Listen to location changes; if location updates, refresh home data
    ref.listen(locationControllerProvider, (previous, next) {
      if ((next is LocationSelected || next is LocationResolved) &&
          next != previous) {
        unawaited(_loadAll(preserveContent: false));
      }
    });

    Future.microtask(() => _loadAll(preserveContent: false));
    return const HomeState();
  }

  Future<void> _loadAll({required bool preserveContent}) async {
    if (_disposed) return;
    _statusRefreshTimer?.cancel();
    await Future.wait([
      for (final section in HomeSection.values)
        _load(section, preserveContent: preserveContent),
    ]);
  }

  /// Starts one section's read-only request. A matching request already in
  /// flight is reused; a newer one makes any older response be ignored.
  Future<void> _load(
    HomeSection section, {
    required bool preserveContent,
    bool silent = false,
  }) {
    if (_disposed) return Future.value();
    final location = _coordinates();
    final key = (state.selectedCategoryId, location.$1, location.$2);
    final pending = _inFlight[section];
    if (pending != null && pending.$1 == key) return pending.$2;

    final revision = (_revisions[section] ?? 0) + 1;
    _revisions[section] = revision;
    if (!silent) {
      state = _withStatus(section, SectionStatus.loading, preserveContent);
    }

    final request = _fetch(section, revision, location);
    _inFlight[section] = (key, request);
    return request.whenComplete(() {
      if (_inFlight[section]?.$2 == request) _inFlight.remove(section);
    });
  }

  (double?, double?) _coordinates() {
    final locState = ref.read(locationControllerProvider);
    if (locState is LocationSelected && locState.location.hasCoordinates) {
      return (locState.location.latitude, locState.location.longitude);
    }
    if (locState is LocationResolved && locState.location.hasCoordinates) {
      return (locState.location.latitude, locState.location.longitude);
    }
    return (null, null);
  }

  Future<void> _fetch(
    HomeSection section,
    int revision,
    (double?, double?) location,
  ) async {
    final selected = state.selectedCategoryId;
    final group = selected == 'all' ? null : selected;
    final (lat, lng) = location;
    bool outdated() => _disposed || _revisions[section] != revision;
    try {
      switch (section) {
        case HomeSection.overview:
          final data = await _source
              .getOverview(lat: lat, lng: lng, fashionGroup: group)
              .timeout(requestTimeout);
          if (outdated()) return;
          state = state.copyWith(
            overviewStatus: SectionStatus.idle,
            banners: data.banners,
            categories: data.categories,
          );
        case HomeSection.stores:
          final stores = await _source
              .getNearbyStores(lat: lat, lng: lng, fashionGroup: group)
              .timeout(requestTimeout);
          if (outdated()) return;
          state = state.copyWith(
            storesStatus: SectionStatus.idle,
            nearbyStores: stores,
          );
          _scheduleStatusRefresh(stores);
        case HomeSection.products:
          final products = await _source
              .getFeaturedProducts(lat: lat, lng: lng, fashionGroup: group)
              .timeout(requestTimeout);
          if (outdated()) return;
          state = state.copyWith(
            productsStatus: SectionStatus.idle,
            trendingProducts: products,
            recommendedProducts: const [],
          );
          ref
              .read(wishlistProvider.notifier)
              .initialize(
                products.where((p) => p.isWishlisted).map((p) => p.id).toList(),
              );
      }
    } catch (error, stack) {
      if (outdated()) return;
      final appError = AppError.from(error);
      logAppError('home.${section.name}', appError, stack);
      state = _withStatus(section, SectionStatus(error: appError), true);
    }
  }

  HomeState _withStatus(
    HomeSection section,
    SectionStatus status,
    bool preserveContent,
  ) => switch (section) {
    HomeSection.overview => state.copyWith(overviewStatus: status),
    HomeSection.stores => state.copyWith(
      storesStatus: status,
      nearbyStores: preserveContent ? null : const [],
    ),
    HomeSection.products => state.copyWith(
      productsStatus: status,
      trendingProducts: preserveContent ? null : const [],
    ),
  };

  /// Pull to refresh or full-screen retry. Current content stays visible, so
  /// a failure can keep it on screen, marked as possibly out of date.
  Future<void> refresh() => _loadAll(preserveContent: true);

  /// Development simulator only: a changed scenario must not reuse a request
  /// started under the old one. Its late response is ignored as outdated.
  void abandonRequests() => _inFlight.clear();

  /// Re-runs only the section that failed.
  Future<void> retrySection(HomeSection section) =>
      _load(section, preserveContent: true);

  void _scheduleStatusRefresh(List<StoreModel> stores) {
    _statusRefreshTimer?.cancel();
    final refreshSeconds = stores
        .map((store) => store.openStatus?.refreshAfterSeconds)
        .whereType<int>()
        .where((seconds) => seconds >= 1 && seconds <= 60)
        .fold<int?>(null, (shortest, seconds) {
          if (shortest == null || seconds < shortest) return seconds;
          return shortest;
        });
    if (refreshSeconds == null || _disposed) return;
    _statusRefreshTimer = Timer(
      Duration(seconds: refreshSeconds),
      () => unawaited(
        _load(HomeSection.stores, preserveContent: true, silent: true),
      ),
    );
  }

  void selectCategory(String categoryId) {
    if (categoryId == state.selectedCategoryId ||
        !homeCategoryTabs.any((tab) => tab.id == categoryId)) {
      return;
    }
    state = state.copyWith(selectedCategoryId: categoryId);
    unawaited(_loadAll(preserveContent: false));
  }

  void toggleProductFavorite(String productId) {
    unawaited(
      ref
          .read(wishlistProvider.notifier)
          .toggleWishlist(productId, onError: (_) {}),
    );
  }
}
