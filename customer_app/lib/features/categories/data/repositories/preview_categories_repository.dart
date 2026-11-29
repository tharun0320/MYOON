import '../../domain/models/category_card_model.dart';
import '../../domain/repositories/categories_repository.dart';
import '../fixtures/categories_preview_fixtures.dart';

class PreviewCategoriesRepository implements CategoriesRepository {
  final Duration simulatedDelay;

  const PreviewCategoriesRepository({this.simulatedDelay = Duration.zero});

  @override
  Future<List<CategoryCardModel>> getCategories() async {
    if (simulatedDelay > Duration.zero) {
      await Future.delayed(simulatedDelay);
    }
    return CategoriesPreviewFixtures.categories;
  }
}
