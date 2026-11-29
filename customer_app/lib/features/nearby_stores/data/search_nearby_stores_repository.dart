import '../../home/data/models/store_model.dart';
import '../../search/domain/models/store_filters.dart';
import '../../search/domain/repositories/search_repository.dart';
import '../domain/nearby_stores_repository.dart';

/// Live nearby stores from the existing `search_stores` contract. Ordered by
/// distance only when a verified customer location exists; otherwise the
/// server's recommended order, with no distance shown or invented.
class SearchNearbyStoresRepository implements NearbyStoresRepository {
  const SearchNearbyStoresRepository(this.search);
  final SearchRepository search;

  @override
  Future<List<StoreModel>> getNearbyStores({double? lat, double? lng}) async {
    final located = lat != null && lng != null;
    final page = await search.searchStores(
      lat: located ? lat : null,
      lng: located ? lng : null,
      filters: StoreFilters(
        sort: located ? StoreSort.nearest : StoreSort.recommended,
      ),
      limit: 50,
    );
    return page.stores;
  }
}
