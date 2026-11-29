import '../../../../core/errors/app_error.dart';
import '../../../../core/errors/section_status.dart';
import 'home_category_tabs.dart';
import '../../data/models/category_model.dart';
import '../../data/models/product_model.dart';
import '../../data/models/store_model.dart';
import '../../data/models/banner_model.dart';

class HomeState {
  final SectionStatus overviewStatus;
  final SectionStatus storesStatus;
  final SectionStatus productsStatus;
  final List<BannerModel> banners;
  final List<CategoryModel> categories;
  final List<StoreModel> nearbyStores;
  final List<ProductModel> trendingProducts;
  final List<ProductModel> recommendedProducts;
  final String selectedCategoryId;

  const HomeState({
    this.overviewStatus = SectionStatus.loading,
    this.storesStatus = SectionStatus.loading,
    this.productsStatus = SectionStatus.loading,
    this.banners = const [],
    this.categories = const [],
    this.nearbyStores = const [],
    this.trendingProducts = const [],
    this.recommendedProducts = const [],
    this.selectedCategoryId = 'all',
  });

  bool get isLoading =>
      overviewStatus.isLoading ||
      storesStatus.isLoading ||
      productsStatus.isLoading;

  /// Set only when every section failed and there is nothing to show; a
  /// partial failure stays inside its own section.
  AppError? get blockingError {
    final nothingToShow =
        banners.isEmpty && nearbyStores.isEmpty && trendingProducts.isEmpty;
    if (!nothingToShow || isLoading) return null;
    if (!overviewStatus.hasError ||
        !storesStatus.hasError ||
        !productsStatus.hasError) {
      return null;
    }
    return storesStatus.error;
  }

  bool get hasError => blockingError != null;
  String? get errorMessage => blockingError?.message;

  bool get isOffline => [
    overviewStatus,
    storesStatus,
    productsStatus,
  ].any((status) => status.error?.kind == AppErrorKind.offline);

  bool get isSessionExpired => [
    overviewStatus,
    storesStatus,
    productsStatus,
  ].any((status) => status.error?.kind == AppErrorKind.unauthorized);

  /// Earlier results stayed on screen after a section's refresh failed.
  bool get hasStaleContent =>
      (storesStatus.hasError && nearbyStores.isNotEmpty) ||
      (productsStatus.hasError && trendingProducts.isNotEmpty);

  List<CategoryModel> get selectedBackendCategories {
    for (final tab in homeCategoryTabs) {
      if (tab.id == selectedCategoryId) return tab.resolve(categories);
    }
    return const [];
  }

  // These lists are filtered by the backend before its result limit. Flutter
  // never guesses membership from names, brands, prices, or featured products.
  List<StoreModel> get filteredStores => nearbyStores;
  List<ProductModel> get filteredProducts => trendingProducts;

  HomeState copyWith({
    SectionStatus? overviewStatus,
    SectionStatus? storesStatus,
    SectionStatus? productsStatus,
    List<BannerModel>? banners,
    List<CategoryModel>? categories,
    List<StoreModel>? nearbyStores,
    List<ProductModel>? trendingProducts,
    List<ProductModel>? recommendedProducts,
    String? selectedCategoryId,
  }) {
    return HomeState(
      overviewStatus: overviewStatus ?? this.overviewStatus,
      storesStatus: storesStatus ?? this.storesStatus,
      productsStatus: productsStatus ?? this.productsStatus,
      banners: banners ?? this.banners,
      categories: categories ?? this.categories,
      nearbyStores: nearbyStores ?? this.nearbyStores,
      trendingProducts: trendingProducts ?? this.trendingProducts,
      recommendedProducts: recommendedProducts ?? this.recommendedProducts,
      selectedCategoryId: selectedCategoryId ?? this.selectedCategoryId,
    );
  }
}
