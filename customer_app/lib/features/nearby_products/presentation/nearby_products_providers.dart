import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../home/data/repositories/home_repository.dart';
import '../../search/data/repositories/preview_search_repository.dart';
import '../../search/data/repositories/unavailable_search_repository.dart';
import '../../search/domain/repositories/search_repository.dart';
import '../../search/presentation/providers/search_providers.dart';
import '../../search/presentation/providers/search_controller.dart';
import '../../search/presentation/providers/search_state.dart';

/// A replaceable repository scope over the existing catalog, never a second
/// fixture list. The preview uses products belonging to nearby-preview stores.
final nearbyProductsRepositoryProvider = Provider<SearchRepository>((ref) {
  // Live: the controller sends the customer's coordinates and the database
  // orders by distance. Release without a backend: a controlled unavailable
  // error, never preview data.
  if (ref.watch(searchUsesLiveBackendProvider)) {
    return ref.watch(searchRepositoryProvider);
  }
  if (ref.watch(catalogPreviewAllowedProvider)) {
    return PreviewSearchRepository.nearby(ref.watch(homeRepositoryProvider));
  }
  return const UnavailableSearchRepository();
});

/// Reuse Search's request, filtering, cancellation and pagination pipeline with
/// separate state: browsing Nearby must not change a previous Search session.
final nearbyProductsControllerProvider =
    NotifierProvider.autoDispose<SearchController, SearchState>(
      () => SearchController(
        repositoryProvider: nearbyProductsRepositoryProvider,
      ),
    );
