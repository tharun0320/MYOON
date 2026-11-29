import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/home/data/models/home_data.dart';
import 'package:wearnow_customer/features/home/data/repositories/home_repository.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/home/presentation/providers/home_controller.dart';
import 'package:wearnow_customer/features/wishlist/presentation/providers/wishlist_provider.dart';

class FailingHomeRepository implements HomeRepository {
  @override
  Future<HomeData> getHomeData({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async {
    throw Exception('Simulated network failure');
  }
}

void main() {
  group('HomeController', () {
    test('initial load fetches home fixtures successfully', () async {
      final container = ProviderContainer(
        overrides: [
          homeRepositoryProvider.overrideWithValue(
            const PreviewHomeRepository(),
          ),
        ],
      );
      addTearDown(container.dispose);

      while (container.read(homeControllerProvider).isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      final state = container.read(homeControllerProvider);
      expect(state.isLoading, isFalse);
      expect(state.hasError, isFalse);
      expect(state.banners, isNotEmpty);
      expect(state.categories, isNotEmpty);
      expect(state.nearbyStores, isNotEmpty);
      expect(state.trendingProducts, isNotEmpty);
      expect(state.selectedCategoryId, 'all');
    });

    test('selectCategory updates selectedCategoryId and reloads', () async {
      final container = ProviderContainer(
        overrides: [
          homeRepositoryProvider.overrideWithValue(
            const PreviewHomeRepository(),
          ),
        ],
      );
      addTearDown(container.dispose);

      while (container.read(homeControllerProvider).isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      container
          .read(homeControllerProvider.notifier)
          .selectCategory('womenswear');
      expect(
        container.read(homeControllerProvider).selectedCategoryId,
        'womenswear',
      );

      while (container.read(homeControllerProvider).isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      final state = container.read(homeControllerProvider);
      expect(state.selectedCategoryId, 'womenswear');
      expect(state.filteredProducts, isNotEmpty);
      for (final p in state.filteredProducts) {
        expect(p.fashionGroups.contains('womenswear'), isTrue);
      }
    });

    test('toggleProductFavorite delegates to the shared wishlist', () async {
      final container = ProviderContainer(
        overrides: [
          homeRepositoryProvider.overrideWithValue(
            const PreviewHomeRepository(),
          ),
        ],
      );
      addTearDown(container.dispose);

      while (container.read(homeControllerProvider).isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      final initialProduct = container
          .read(homeControllerProvider)
          .trendingProducts
          .first;
      final initialWishlisted = container
          .read(wishlistProvider)
          .contains(initialProduct.id);

      container
          .read(homeControllerProvider.notifier)
          .toggleProductFavorite(initialProduct.id);

      final updatedProduct = container
          .read(homeControllerProvider)
          .trendingProducts
          .first;
      expect(
        container.read(wishlistProvider).contains(initialProduct.id),
        !initialWishlisted,
      );
      expect(updatedProduct, same(initialProduct));
    });

    test('captures error state when repository fails', () async {
      final container = ProviderContainer(
        overrides: [
          homeRepositoryProvider.overrideWithValue(FailingHomeRepository()),
        ],
      );
      addTearDown(container.dispose);

      while (container.read(homeControllerProvider).isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      final state = container.read(homeControllerProvider);
      expect(state.isLoading, isFalse);
      expect(state.hasError, isTrue);
      // The raw exception text never reaches state or the UI.
      expect(state.errorMessage, 'Please try again.');
    });
  });
}
