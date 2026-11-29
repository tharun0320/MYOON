import '../../../../core/dev/dev_failure_simulation.dart';
import '../models/home_data.dart';
import '../models/product_model.dart';
import '../models/store_model.dart';
import 'home_repository.dart';
import 'home_section_source.dart';

/// Debug-only wrapper that lets Home's sections fail on request. Other
/// features reading [getHomeData] keep receiving the wrapped preview data.
class DevFailureHomeRepository implements HomeRepository, HomeSectionSource {
  DevFailureHomeRepository(this._repository, this._config)
    : _source = WholeHomeSectionSource(_repository);

  final HomeRepository _repository;
  final HomeSectionSource _source;
  final DevFailureConfig Function() _config;

  @override
  Future<HomeData> getHomeData({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) => _repository.getHomeData(lat: lat, lng: lng, fashionGroup: fashionGroup);

  @override
  Future<HomeOverview> getOverview({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) {
    final config = _config();
    final real = _source.getOverview(
      lat: lat,
      lng: lng,
      fashionGroup: fashionGroup,
    );
    // The overview only fails with the whole of Home.
    if (config.target != DevFailureTarget.everything) return real;
    return config.run(DevFailureTarget.everything, () => real, (
      banners: const [],
      categories: const [],
    ));
  }

  @override
  Future<List<StoreModel>> getNearbyStores({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) => _config().run(
    DevFailureTarget.homeStores,
    () =>
        _source.getNearbyStores(lat: lat, lng: lng, fashionGroup: fashionGroup),
    const [],
  );

  @override
  Future<List<ProductModel>> getFeaturedProducts({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) => _config().run(
    DevFailureTarget.homeProducts,
    () => _source.getFeaturedProducts(
      lat: lat,
      lng: lng,
      fashionGroup: fashionGroup,
    ),
    const [],
  );
}
