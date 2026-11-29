import '../../../../core/dev/dev_failure_simulation.dart';
import '../../domain/models/category_card_model.dart';
import '../../domain/repositories/categories_repository.dart';

/// Debug-only wrapper that lets the Categories grid fail on request.
class DevFailureCategoriesRepository implements CategoriesRepository {
  const DevFailureCategoriesRepository(this._repository, this._config);

  final CategoriesRepository _repository;
  final DevFailureConfig Function() _config;

  @override
  Future<List<CategoryCardModel>> getCategories() => _config().run(
    DevFailureTarget.categories,
    _repository.getCategories,
    const [],
  );
}
