import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';

void main() {
  group('PreviewHomeRepository', () {
    const repository = PreviewHomeRepository();

    test(
      'returns default initial data when no fashionGroup is provided',
      () async {
        final homeData = await repository.getHomeData();

        expect(homeData.banners, isNotEmpty);
        expect(homeData.categories, isNotEmpty);
        expect(homeData.nearbyStores, isNotEmpty);
        expect(homeData.featuredProducts, isNotEmpty);
        expect(homeData.nearbyStores.length, greaterThanOrEqualTo(4));
        expect(homeData.featuredProducts.length, greaterThanOrEqualTo(6));
      },
    );

    test('returns full data when fashionGroup is "all"', () async {
      final homeData = await repository.getHomeData(fashionGroup: 'all');

      expect(homeData.nearbyStores.length, greaterThanOrEqualTo(4));
      expect(homeData.featuredProducts.length, greaterThanOrEqualTo(6));
    });

    test(
      'filters stores and products by category when fashionGroup is provided',
      () async {
        final womensData = await repository.getHomeData(
          fashionGroup: 'womenswear',
        );

        expect(womensData.featuredProducts, isNotEmpty);
        for (final product in womensData.featuredProducts) {
          expect(product.fashionGroups.contains('womenswear'), isTrue);
        }
        for (final store in womensData.nearbyStores) {
          expect(store.fashionGroups.contains('womenswear'), isTrue);
        }

        final mensData = await repository.getHomeData(fashionGroup: 'menswear');
        expect(mensData.featuredProducts, isNotEmpty);
        for (final product in mensData.featuredProducts) {
          expect(product.fashionGroups.contains('menswear'), isTrue);
        }
      },
    );
  });
}
