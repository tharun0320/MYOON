import '../../../core/errors/app_error.dart';
import '../../home/data/models/store_model.dart';
import '../domain/nearby_stores_repository.dart';

/// Release-safe stand-in when no live catalog is configured: no synthetic data.
class UnavailableNearbyStoresRepository implements NearbyStoresRepository {
  const UnavailableNearbyStoresRepository();

  @override
  Future<List<StoreModel>> getNearbyStores({double? lat, double? lng}) =>
      Future.error(
        const AppError(
          AppErrorKind.serviceUnavailable,
          causeType: 'CatalogNotConfigured',
        ),
      );
}
