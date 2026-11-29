import '../../../../core/errors/app_error.dart';
import '../../../home/data/models/store_model.dart';
import '../../domain/repositories/store_repository.dart';

/// Release-safe stand-in when no live catalog is configured: no synthetic data.
class UnavailableStoreRepository implements StoreRepository {
  const UnavailableStoreRepository();

  @override
  Future<StoreModel?> getById(String storeId) => Future.error(
    const AppError(
      AppErrorKind.serviceUnavailable,
      causeType: 'CatalogNotConfigured',
    ),
  );
}
