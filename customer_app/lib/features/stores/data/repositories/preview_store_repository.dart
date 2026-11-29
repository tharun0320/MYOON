import 'package:flutter/foundation.dart';

import '../../../home/data/models/store_model.dart';
import '../../../home/data/repositories/home_repository.dart';
import '../../domain/repositories/store_repository.dart';

/// Canonical store identity comes from Home's existing catalog, including the
/// same objects used by Categories, Nearby Stores and Product Details.
class PreviewStoreRepository implements StoreRepository {
  const PreviewStoreRepository(this.catalog);
  final HomeRepository catalog;

  @override
  Future<StoreModel?> getById(String storeId) async {
    if (!kDebugMode) throw UnsupportedError('Store preview is debug-only');
    if (storeId.trim().isEmpty) return null;
    final data = await catalog.getHomeData();
    return data.nearbyStores.where((store) => store.id == storeId).firstOrNull;
  }
}
