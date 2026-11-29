import 'package:flutter/foundation.dart';

import 'home_metadata.dart';

@immutable
class StoreModel {
  final String id;
  final String name;
  final String imageUrl;
  final String category;
  final List<String> fashionGroups;
  final bool isDemoData;
  final double? distanceKm;
  final bool? isOpen;
  final StoreOpenStatus? openStatus;
  final String address;
  final String? description;
  final HomeDataSource? descriptionSource;
  final RatingSummary? ratingSummary;
  final double? rating;
  final int? reviewCount;
  final double? latitude;
  final double? longitude;

  /// Store-supplied or client-approved logo (network URL or bundled asset).
  /// Never inferred from the brands a store sells; null shows the default
  /// storefront mark.
  final String? logoUrl;

  /// True only when a trusted source verified the store. Null/false never
  /// shows a verified badge; it is not inferred from logos or ratings.
  final bool? isVerified;

  const StoreModel({
    required this.id,
    required this.name,
    required this.imageUrl,
    required this.category,
    this.fashionGroups = const [],
    this.isDemoData = false,
    this.distanceKm,
    this.isOpen,
    this.openStatus,
    required this.address,
    this.description,
    this.descriptionSource,
    this.ratingSummary,
    this.rating,
    this.reviewCount,
    this.latitude,
    this.longitude,
    this.logoUrl,
    this.isVerified,
  });

  factory StoreModel.fromJson(Map<String, dynamic> json) => StoreModel(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    imageUrl: json['imageUrl'] as String? ?? '',
    category: json['category'] as String? ?? '',
    fashionGroups:
        (json['fashionGroups'] as List?)?.map((e) => e.toString()).toList() ??
        const [],
    isDemoData: json['isDemoData'] as bool? ?? false,
    distanceKm: (json['distanceKm'] as num?)?.toDouble(),
    isOpen: json['isOpen'] as bool?,
    openStatus: json['openStatus'] != null
        ? StoreOpenStatus.fromJson(
            Map<String, dynamic>.from(json['openStatus'] as Map),
          )
        : null,
    address: json['address'] as String? ?? '',
    description: json['description'] as String?,
    descriptionSource: json['descriptionSource'] == null
        ? null
        : HomeDataSource.parse(json['descriptionSource']),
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
    latitude: (json['latitude'] as num?)?.toDouble(),
    longitude: (json['longitude'] as num?)?.toDouble(),
    logoUrl: json['logoUrl'] as String?,
    isVerified: json['isVerified'] as bool?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'imageUrl': imageUrl,
    'category': category,
    'fashionGroups': fashionGroups,
    'isDemoData': isDemoData,
    if (distanceKm != null) 'distanceKm': distanceKm,
    if (isOpen != null) 'isOpen': isOpen,
    if (openStatus != null) 'openStatus': openStatus!.toJson(),
    'address': address,
    if (description != null) 'description': description,
    if (descriptionSource != null)
      'descriptionSource': descriptionSource!.jsonValue,
    if (ratingSummary != null) 'ratingSummary': ratingSummary!.toJson(),
    if (rating != null) 'rating': rating,
    if (reviewCount != null) 'reviewCount': reviewCount,
    if (latitude != null) 'latitude': latitude,
    if (logoUrl != null) 'logoUrl': logoUrl,
    if (isVerified != null) 'isVerified': isVerified,
    if (longitude != null) 'longitude': longitude,
  };
}
