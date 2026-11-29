import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/categories/data/repositories/preview_categories_repository.dart';
import 'package:wearnow_customer/features/categories/domain/models/category_card_model.dart';
import 'package:wearnow_customer/features/categories/domain/repositories/categories_repository.dart';
import 'package:wearnow_customer/features/categories/presentation/providers/categories_providers.dart';

class ErrorCategoriesRepository implements CategoriesRepository {
  @override
  Future<List<CategoryCardModel>> getCategories() =>
      Future.error(Exception('Network error'));
}

void main() {
  group('CategoriesController', () {
    test('loads the categories successfully on mount', () async {
      final container = ProviderContainer(
        overrides: [
          categoriesRepositoryProvider.overrideWithValue(
            const PreviewCategoriesRepository(),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Initial state is loading
      final initial = container.read(categoriesControllerProvider);
      expect(initial.isLoading, isTrue);

      // Await loading completion
      await container
          .read(categoriesControllerProvider.notifier)
          .loadCategories();

      final loaded = container.read(categoriesControllerProvider);
      expect(loaded.isLoading, isFalse);
      expect(loaded.hasError, isFalse);
      expect(loaded.categories.length, 6);
    });

    test('selectCategory updates selectedCategoryName in state', () async {
      final container = ProviderContainer(
        overrides: [
          categoriesRepositoryProvider.overrideWithValue(
            const PreviewCategoriesRepository(),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(categoriesControllerProvider.notifier)
          .loadCategories();
      container
          .read(categoriesControllerProvider.notifier)
          .selectCategory('Womenswear');

      expect(
        container.read(categoriesControllerProvider).selectedCategoryName,
        'Womenswear',
      );
    });

    test('sets error message when repository fails', () async {
      final container = ProviderContainer(
        overrides: [
          categoriesRepositoryProvider.overrideWithValue(
            ErrorCategoriesRepository(),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(categoriesControllerProvider.notifier)
          .loadCategories();

      final state = container.read(categoriesControllerProvider);
      expect(state.isLoading, isFalse);
      expect(state.hasError, isTrue);
      expect(state.errorMessage, isNotNull);
    });
  });
}
