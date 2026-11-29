import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../location/presentation/controllers/location_controller.dart';
import '../../../location/presentation/controllers/location_state.dart';
import '../../../search/presentation/providers/search_providers.dart';
import '../../data/repositories/search_store_repository.dart';
import '../../data/repositories/unavailable_store_repository.dart';
import '../../../home/data/models/store_model.dart';
import '../../../home/data/repositories/home_repository.dart';
import '../../../search/presentation/providers/search_controller.dart';
import '../../../search/presentation/providers/search_state.dart';
import '../../data/repositories/preview_store_repository.dart';
import '../../domain/repositories/store_repository.dart';

/// Live catalog when Search's backend is configured; the debug-only preview
/// otherwise; and a controlled unavailable state in release without a backend.
/// Release builds never read synthetic preview stores.
final storeRepositoryProvider = Provider<StoreRepository>((ref) {
  if (ref.watch(searchUsesLiveBackendProvider)) {
    return SearchStoreRepository(
      ref.watch(searchRepositoryProvider),
      coordinates: () {
        final location = switch (ref.read(locationControllerProvider)) {
          LocationSelected(:final location) => location,
          LocationResolved(:final location) => location,
          _ => null,
        };
        final lat = location?.latitude;
        final lng = location?.longitude;
        return location != null &&
                location.hasCoordinates &&
                lat != null &&
                lng != null
            ? (lat: lat, lng: lng)
            : null;
      },
    );
  }
  if (ref.watch(catalogPreviewAllowedProvider)) {
    return PreviewStoreRepository(ref.watch(homeRepositoryProvider));
  }
  return const UnavailableStoreRepository();
});

/// No automatic retry: Riverpod would otherwise retry typed failures (offline,
/// unavailable catalog) for ~40 s behind a spinner. The screen shows the
/// error at once with an explicit "Try again", as Orders does.
final storeDetailsProvider = FutureProvider.autoDispose
    .family<StoreModel?, String>(
      (ref, id) => ref.watch(storeRepositoryProvider).getById(id),
      retry: (count, error) => null,
    );

/// One session per pushed page preserves a previous catalog even when a product
/// opens another page for the very same store higher in the navigator stack.
typedef StoreCatalogSession = ({String storeId, Object page});
final storeCatalogControllerProvider = NotifierProvider.autoDispose
    .family<SearchController, SearchState, StoreCatalogSession>(
      (session) => SearchController(fixedStoreId: session.storeId),
    );
