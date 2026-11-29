import '../models/category_card_model.dart';

abstract class CategoriesRepository {
  Future<List<CategoryCardModel>> getCategories();
}
