import '../../home/data/models/store_model.dart';

abstract interface class NearbyStoresRepository {
  Future<List<StoreModel>> getNearbyStores({double? lat, double? lng});
}
