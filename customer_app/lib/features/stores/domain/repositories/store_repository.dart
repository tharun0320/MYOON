import '../../../home/data/models/store_model.dart';

abstract interface class StoreRepository {
  Future<StoreModel?> getById(String storeId);
}
