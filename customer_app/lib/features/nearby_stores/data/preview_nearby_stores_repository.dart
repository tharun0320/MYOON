import 'package:flutter/foundation.dart';

import '../../home/data/models/store_model.dart';
import '../../home/data/repositories/home_repository.dart';
import '../domain/nearby_stores_repository.dart';

/// Adapter over Home's complete nearby-preview store scope. No second catalog,
/// geographic calculation, fabricated hours or radius is introduced here.
class PreviewNearbyStoresRepository implements NearbyStoresRepository {
  const PreviewNearbyStoresRepository(this.homeRepository);

  final HomeRepository homeRepository;

  @override
  Future<List<StoreModel>> getNearbyStores({double? lat, double? lng}) async {
    if (!kDebugMode) throw UnsupportedError('Nearby Stores is debug-only');
    return (await homeRepository.getHomeData(lat: lat, lng: lng)).nearbyStores;
  }
}
