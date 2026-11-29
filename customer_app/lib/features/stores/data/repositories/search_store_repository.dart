import '../../../home/data/models/store_model.dart';
import '../../../search/domain/repositories/search_repository.dart';
import '../../domain/repositories/store_repository.dart';

/// Store lookup by identity over the already-deployed `search_stores` contract,
/// so a store opens even when it is not in Home's carousel.
///
/// `search_stores` has no id filter, so this pages the store list (50 per call,
/// bounded by the server's offset cap and the reported total) until the id is
/// found. A missing or deleted store is simply absent and yields null. A
/// dedicated `get_store(p_store_id uuid, p_lat, p_lng)` RPC returning one
/// `StoreModel` JSON object would replace the scan; it is intentionally not
/// assumed here because no hosted change is approved.
class SearchStoreRepository implements StoreRepository {
  const SearchStoreRepository(this.search, {this.coordinates});

  final SearchRepository search;
  final ({double lat, double lng})? Function()? coordinates;

  static const pageSize = 50;
  static const maxOffset = 1000;

  @override
  Future<StoreModel?> getById(String storeId) async {
    final id = storeId.trim();
    if (id.isEmpty) return null;
    final point = coordinates?.call();
    var offset = 0;
    while (offset <= maxOffset) {
      final page = await search.searchStores(
        lat: point?.lat,
        lng: point?.lng,
        offset: offset,
        limit: pageSize,
      );
      for (final store in page.stores) {
        if (store.id == id) return store;
      }
      final next = page.nextOffset;
      if (next == null || next <= offset) return null;
      offset = next;
    }
    return null;
  }
}
