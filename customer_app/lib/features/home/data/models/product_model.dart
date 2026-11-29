import 'package:flutter/foundation.dart';

import 'home_metadata.dart';

@immutable
class StoreSnippet {
  final String id;
  final String name;

  const StoreSnippet({required this.id, required this.name});

  factory StoreSnippet.fromJson(Map<String, dynamic> json) => StoreSnippet(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
}

@immutable
class ProductModel {
  final String id;
  final String name;
  final String imageUrl;
  final String brand;
  final double price;
  final double? originalPrice;
  final String currency;
  final bool isWishlisted;
  final String category;
  final String subCategory;
  final String? categoryId;
  final String? categorySlug;
  final String? genderTarget;
  final List<String> fashionGroups;
  final List<String> styleTags;
  final String? productType;
  final String? brandTier;
  final bool isSeedData;
  final bool isDemoData;
  final RatingSummary? ratingSummary;
  final double? rating;
  final int? reviewCount;
  final double? distanceKm;
  final StoreSnippet store;

  const ProductModel({
    required this.id,
    required this.name,
    required this.imageUrl,
    required this.brand,
    required this.price,
    this.originalPrice,
    required this.currency,
    required this.isWishlisted,
    required this.category,
    required this.subCategory,
    this.categoryId,
    this.categorySlug,
    this.genderTarget,
    this.fashionGroups = const [],
    this.styleTags = const [],
    this.productType,
    this.brandTier,
    this.isSeedData = false,
    this.isDemoData = false,
    this.ratingSummary,
    this.rating,
    this.reviewCount,
    this.distanceKm,
    required this.store,
  });

  factory ProductModel.fromJson(Map<String, dynamic> json) {
    final rawStore = json['store'];
    final storeSnippet = rawStore is Map
        ? StoreSnippet.fromJson(Map<String, dynamic>.from(rawStore))
        : const StoreSnippet(id: '', name: '');

    return ProductModel(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      imageUrl: json['imageUrl'] as String? ?? '',
      brand: json['brand'] as String? ?? '',
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      originalPrice: (json['originalPrice'] as num?)?.toDouble(),
      currency: json['currency'] as String? ?? 'INR',
      isWishlisted: json['isWishlisted'] as bool? ?? false,
      category: json['category'] as String? ?? '',
      subCategory: json['subCategory'] as String? ?? '',
      categoryId: json['categoryId'] as String?,
      categorySlug: json['categorySlug'] as String?,
      genderTarget: json['genderTarget'] as String?,
      fashionGroups:
          (json['fashionGroups'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
      styleTags:
          (json['styleTags'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
      productType: json['productType'] as String?,
      brandTier: json['brandTier'] as String?,
      isSeedData: json['isSeedData'] as bool? ?? false,
      isDemoData: json['isDemoData'] as bool? ?? false,
      ratingSummary: json['ratingSummary'] != null
          ? RatingSummary.fromJson(
              Map<String, dynamic>.from(json['ratingSummary'] as Map),
            )
          : (json['rating'] != null
                ? RatingSummary(
                    averageRating: (json['rating'] as num?)?.toDouble(),
                    ratingCount: (json['reviewCount'] as num?)?.toInt() ?? 0,
                    source: HomeDataSource.demo,
                  )
                : null),
      rating: (json['rating'] as num?)?.toDouble(),
      reviewCount: (json['reviewCount'] as num?)?.toInt(),
      distanceKm: (json['distanceKm'] as num?)?.toDouble(),
      store: storeSnippet,
    );
  }

  ProductModel copyWith({
    String? id,
    String? name,
    String? imageUrl,
    String? brand,
    double? price,
    double? originalPrice,
    String? currency,
    bool? isWishlisted,
    String? category,
    String? subCategory,
    String? categoryId,
    String? categorySlug,
    String? genderTarget,
    List<String>? fashionGroups,
    List<String>? styleTags,
    String? productType,
    String? brandTier,
    bool? isSeedData,
    bool? isDemoData,
    RatingSummary? ratingSummary,
    double? rating,
    int? reviewCount,
    double? distanceKm,
    StoreSnippet? store,
  }) {
    return ProductModel(
      id: id ?? this.id,
      name: name ?? this.name,
      imageUrl: imageUrl ?? this.imageUrl,
      brand: brand ?? this.brand,
      price: price ?? this.price,
      originalPrice: originalPrice ?? this.originalPrice,
      currency: currency ?? this.currency,
      isWishlisted: isWishlisted ?? this.isWishlisted,
      category: category ?? this.category,
      subCategory: subCategory ?? this.subCategory,
      categoryId: categoryId ?? this.categoryId,
      categorySlug: categorySlug ?? this.categorySlug,
      genderTarget: genderTarget ?? this.genderTarget,
      fashionGroups: fashionGroups ?? this.fashionGroups,
      styleTags: styleTags ?? this.styleTags,
      productType: productType ?? this.productType,
      brandTier: brandTier ?? this.brandTier,
      isSeedData: isSeedData ?? this.isSeedData,
      isDemoData: isDemoData ?? this.isDemoData,
      ratingSummary: ratingSummary ?? this.ratingSummary,
      rating: rating ?? this.rating,
      reviewCount: reviewCount ?? this.reviewCount,
      distanceKm: distanceKm ?? this.distanceKm,
      store: store ?? this.store,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'imageUrl': imageUrl,
    'brand': brand,
    'price': price,
    if (originalPrice != null) 'originalPrice': originalPrice,
    'currency': currency,
    'isWishlisted': isWishlisted,
    'category': category,
    'subCategory': subCategory,
    if (categoryId != null) 'categoryId': categoryId,
    if (categorySlug != null) 'categorySlug': categorySlug,
    if (genderTarget != null) 'genderTarget': genderTarget,
    'fashionGroups': fashionGroups,
    'styleTags': styleTags,
    if (productType != null) 'productType': productType,
    if (brandTier != null) 'brandTier': brandTier,
    'isSeedData': isSeedData,
    'isDemoData': isDemoData,
    if (ratingSummary != null) 'ratingSummary': ratingSummary!.toJson(),
    if (rating != null) 'rating': rating,
    if (reviewCount != null) 'reviewCount': reviewCount,
    if (distanceKm != null) 'distanceKm': distanceKm,
    'store': store.toJson(),
  };
}
