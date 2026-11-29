import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../home/data/repositories/home_repository.dart';
import '../../data/repositories/local_recent_searches_repository.dart';
import '../../data/repositories/preview_search_repository.dart';
import '../../data/repositories/supabase_search_repository.dart';
import '../../data/repositories/unavailable_search_repository.dart';
import '../../domain/repositories/recent_searches_repository.dart';
import '../../domain/repositories/search_repository.dart';

/// Live Search reads the configured Supabase development catalog; otherwise
/// the debug-only preview adapter filters the Home catalog on the device.
final searchUsesLiveBackendProvider = Provider<bool>(
  (ref) => SearchBackendConfig.enabled,
);

/// Whether on-device preview catalog adapters may be used when no live catalog
/// is configured. Only debug builds; release builds get a controlled
/// unavailable state instead of synthetic data. Overridable so tests can
/// exercise the release branch (where `kDebugMode` is always true).
final catalogPreviewAllowedProvider = Provider<bool>((ref) => kDebugMode);

final searchRepositoryProvider = Provider<SearchRepository>((ref) {
  if (ref.watch(searchUsesLiveBackendProvider)) {
    return SupabaseSearchRepository.fromConfiguredClient();
  }
  if (ref.watch(catalogPreviewAllowedProvider)) {
    return PreviewSearchRepository(ref.watch(homeRepositoryProvider));
  }
  return const UnavailableSearchRepository();
});
final recentSearchesRepositoryProvider = Provider<RecentSearchesRepository>(
  (ref) => LocalRecentSearchesRepository(),
);

/// True only while the on-device preview adapters actually serve the catalog,
/// so "preview" labels never appear over live data or an unavailable state.
final catalogUsesPreviewProvider = Provider<bool>(
  (ref) =>
      !ref.watch(searchUsesLiveBackendProvider) &&
      ref.watch(catalogPreviewAllowedProvider),
);
