import 'package:flutter/foundation.dart';

import 'banner_model.dart';
import 'category_model.dart';
import 'product_model.dart';
import 'store_model.dart';

@immutable
class HomeData {
  final List<BannerModel> banners;
  final List<CategoryModel> categories;
  final List<ProductModel> featuredProducts;
  final List<StoreModel> nearbyStores;

  const HomeData({
    required this.banners,
    required this.categories,
    required this.featuredProducts,
    required this.nearbyStores,
  });

  factory HomeData.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'] is Map ? json['data'] as Map : json;

    return HomeData(
      banners:
          (rawData['banners'] as List?)
              ?.map(
                (e) =>
                    BannerModel.fromJson(Map<String, dynamic>.from(e as Map)),
              )
              .toList() ??
          const [],
      categories:
          (rawData['categories'] as List?)
              ?.map(
                (e) =>
                    CategoryModel.fromJson(Map<String, dynamic>.from(e as Map)),
              )
              .toList() ??
          const [],
      featuredProducts:
          (rawData['featuredProducts'] as List?)
              ?.map(
                (e) =>
                    ProductModel.fromJson(Map<String, dynamic>.from(e as Map)),
              )
              .toList() ??
          const [],
      nearbyStores:
          (rawData['nearbyStores'] as List?)
              ?.map(
                (e) => StoreModel.fromJson(Map<String, dynamic>.from(e as Map)),
              )
              .toList() ??
          const [],
    );
  }

  Map<String, dynamic> toJson() => {
    'banners': banners.map((e) => e.toJson()).toList(),
    'categories': categories.map((e) => e.toJson()).toList(),
    'featuredProducts': featuredProducts.map((e) => e.toJson()).toList(),
    'nearbyStores': nearbyStores.map((e) => e.toJson()).toList(),
  };
}
