import 'package:flutter/foundation.dart';

import '../../../home/data/models/store_model.dart';
import 'search_product_model.dart';

@immutable
class SearchFacetCategory {
  final String id;
  final String name;
  final String? fashionGroup;

  const SearchFacetCategory({
    required this.id,
    required this.name,
    this.fashionGroup,
  });

  factory SearchFacetCategory.fromJson(Map<String, dynamic> json) =>
      SearchFacetCategory(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        fashionGroup: json['fashionGroup'] as String?,
      );
}

@immutable
class SearchFacetOption {
  final String value;
  final String label;
  final String? hex;
  final String? group;

  const SearchFacetOption({
    required this.value,
    required this.label,
    this.hex,
    this.group,
  });

  factory SearchFacetOption.fromJson(Map<String, dynamic> json) =>
      SearchFacetOption(
        value: json['value'] as String? ?? '',
        label: json['label'] as String? ?? '',
        hex: json['hex'] as String?,
        group: json['group'] as String?,
      );
}

@immutable
class SearchFacetPriceRange {
  final String currency;
  final int minUnitMinor;
  final int maxUnitMinor;

  const SearchFacetPriceRange({
    required this.currency,
    required this.minUnitMinor,
    required this.maxUnitMinor,
  });

  factory SearchFacetPriceRange.fromJson(Map<String, dynamic> json) =>
      SearchFacetPriceRange(
        currency: json['currency'] as String? ?? 'INR',
        minUnitMinor: json['minUnitMinor'] as int? ?? 0,
        maxUnitMinor: json['maxUnitMinor'] as int? ?? 0,
      );
}

@immutable
class SearchFacetsModel {
  final List<SearchFacetCategory> categories;
  final List<String> fashionGroups;
  final List<SearchFacetOption> brands;
  final List<SearchFacetOption> sizes;
  final List<SearchFacetOption> colors;
  final List<SearchFacetOption> stores, subCategories, productTypes;

  /// What the backend can genuinely filter on; a filter stays disabled until
  /// its capability is true.
  final bool verifiedRatings, verifiedStoreHours, verifiedInventory;
  final Map<String, dynamic> truncated;
  final SearchFacetPriceRange? priceRange;

  const SearchFacetsModel({
    this.categories = const [],
    this.fashionGroups = const [],
    this.brands = const [],
    this.sizes = const [],
    this.colors = const [],
    this.priceRange,
    this.stores = const [],
    this.subCategories = const [],
    this.productTypes = const [],
    this.verifiedRatings = false,
    this.verifiedStoreHours = false,
    this.verifiedInventory = false,
    this.truncated = const {},
  });

  factory SearchFacetsModel.fromJson(Map<String, dynamic> json) {
    List<SearchFacetOption> options(String name) => (json[name] as List? ?? [])
        .map(
          (v) =>
              SearchFacetOption.fromJson(Map<String, dynamic>.from(v as Map)),
        )
        .toList();
    final capabilities = json['capabilities'] as Map? ?? {};
    return SearchFacetsModel(
      stores: options('stores'),
      fashionGroups: (json['fashionGroups'] as List? ?? [])
          .whereType<String>()
          .toList(),
      subCategories: options('subCategories'),
      productTypes: options('productTypes'),
      verifiedRatings: capabilities['verifiedRatings'] == true,
      verifiedStoreHours: capabilities['verifiedStoreHours'] == true,
      verifiedInventory: capabilities['verifiedInventory'] == true,
      truncated: Map<String, dynamic>.from(json['truncated'] as Map? ?? {}),
      categories: (json['categories'] as List<dynamic>? ?? [])
          .map((c) => SearchFacetCategory.fromJson(c as Map<String, dynamic>))
          .toList(),
      brands: (json['brands'] as List<dynamic>? ?? [])
          .map((b) => SearchFacetOption.fromJson(b as Map<String, dynamic>))
          .toList(),
      sizes: (json['sizes'] as List<dynamic>? ?? [])
          .map((s) => SearchFacetOption.fromJson(s as Map<String, dynamic>))
          .toList(),
      colors: (json['colors'] as List<dynamic>? ?? [])
          .map((c) => SearchFacetOption.fromJson(c as Map<String, dynamic>))
          .toList(),
      priceRange: json['priceRange'] != null
          ? SearchFacetPriceRange.fromJson(
              json['priceRange'] as Map<String, dynamic>,
            )
          : null,
    );
  }
}

@immutable
class SearchPageModel {
  final List<SearchProductModel> products;

  /// Approved stores matching a text search (first page only).
  final List<StoreModel> stores;
  final String? nextCursor;
  final bool hasMore;
  final String effectiveSort;
  final SearchFacetsModel? facets;

  const SearchPageModel({
    required this.products,
    this.stores = const [],
    this.nextCursor,
    required this.hasMore,
    this.effectiveSort = 'newest',
    this.facets,
  });
}
