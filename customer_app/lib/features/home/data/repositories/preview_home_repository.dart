import '../fixtures/home_preview_fixtures.dart';
import '../models/home_data.dart';
import 'home_repository.dart';

class PreviewHomeRepository implements HomeRepository {
  const PreviewHomeRepository();

  @override
  Future<HomeData> getHomeData({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async {
    // Simulate brief network delay for smooth UI transition
    await Future<void>.delayed(const Duration(milliseconds: 100));

    if (fashionGroup == null || fashionGroup == 'all') {
      return HomePreviewFixtures.initialHomeData;
    }

    final filteredStores = HomePreviewFixtures.stores
        .where((s) => s.fashionGroups.contains(fashionGroup))
        .toList();

    final filteredProducts = HomePreviewFixtures.products
        .where((p) => p.fashionGroups.contains(fashionGroup))
        .toList();

    return HomeData(
      banners: HomePreviewFixtures.banners,
      categories: HomePreviewFixtures.categories,
      nearbyStores: filteredStores,
      featuredProducts: filteredProducts,
    );
  }
}
