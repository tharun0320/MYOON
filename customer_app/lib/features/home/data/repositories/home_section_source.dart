import '../models/banner_model.dart';
import '../models/category_model.dart';
import '../models/home_data.dart';
import '../models/product_model.dart';
import '../models/store_model.dart';
import 'home_repository.dart';

typedef HomeOverview = ({
  List<BannerModel> banners,
  List<CategoryModel> categories,
});

/// Home loads its sections independently, so one failing does not take the
/// others down. All calls are safe, read-only requests.
abstract interface class HomeSectionSource {
  Future<HomeOverview> getOverview({
    double? lat,
    double? lng,
    String? fashionGroup,
  });
  Future<List<StoreModel>> getNearbyStores({
    double? lat,
    double? lng,
    String? fashionGroup,
  });
  Future<List<ProductModel>> getFeaturedProducts({
    double? lat,
    double? lng,
    String? fashionGroup,
  });
}

/// Serves the sections from a repository that returns all of Home at once.
/// Sections asking for the same data at the same time share one request.
class WholeHomeSectionSource implements HomeSectionSource {
  WholeHomeSectionSource(this._repository);

  final HomeRepository _repository;
  (double?, double?, String?)? _pendingKey;
  Future<HomeData>? _pending;

  Future<HomeData> _load(double? lat, double? lng, String? fashionGroup) {
    final key = (lat, lng, fashionGroup);
    final pending = _pending;
    if (pending != null && _pendingKey == key) return pending;
    final request = _repository.getHomeData(
      lat: lat,
      lng: lng,
      fashionGroup: fashionGroup,
    );
    _pendingKey = key;
    _pending = request;
    void clear() {
      if (identical(_pending, request)) {
        _pending = null;
        _pendingKey = null;
      }
    }

    request.then((_) => clear(), onError: (Object _, StackTrace _) => clear());
    return request;
  }

  @override
  Future<HomeOverview> getOverview({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async {
    final data = await _load(lat, lng, fashionGroup);
    return (banners: data.banners, categories: data.categories);
  }

  @override
  Future<List<StoreModel>> getNearbyStores({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async => (await _load(lat, lng, fashionGroup)).nearbyStores;

  @override
  Future<List<ProductModel>> getFeaturedProducts({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async => (await _load(lat, lng, fashionGroup)).featuredProducts;
}
