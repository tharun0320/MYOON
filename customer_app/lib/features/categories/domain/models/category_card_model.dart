import 'package:flutter/widgets.dart';

@immutable
class CategoryCardModel {
  final String id;
  final String name;
  final String slug;
  final int count;
  final String? imageAsset;
  final String? imageUrl;
  final Alignment objectAlignment;
  final List<String> subcategories;

  /// Catalog fashion group the category stands for (womenswear, menswear,
  /// ...). Search filters by the category id; products belong through their
  /// category or this group, never through words in their names.
  final String? fashionGroup;

  const CategoryCardModel({
    required this.id,
    required this.name,
    required this.slug,
    required this.count,
    this.imageAsset,
    this.imageUrl,
    this.objectAlignment = Alignment.center,
    this.subcategories = const [],
    this.fashionGroup,
  });

  /// A published row of public.categories (read under RLS). No product
  /// count is carried: catalog-wide counts are not supported yet.
  static CategoryCardModel? fromCatalogRow(Map<String, dynamic> row) {
    final id = row['id'];
    final name = row['name'];
    final slug = row['slug'];
    final group = row['fashion_group'];
    if (id is! String || name is! String || slug is! String) return null;
    if (id.isEmpty || name.trim().isEmpty || slug.isEmpty) return null;
    final image = row['image_url'];
    return CategoryCardModel(
      id: id,
      name: name.trim(),
      slug: slug,
      count: 0,
      imageUrl: image is String && image.trim().isNotEmpty
          ? image.trim()
          : null,
      fashionGroup: group is String ? group : null,
    );
  }

  factory CategoryCardModel.fromJson(Map<String, dynamic> json) {
    final alignStr = json['objectAlignment'] as String?;
    Alignment align = Alignment.center;
    if (alignStr == 'topCenter' || alignStr == 'center top') {
      align = Alignment.topCenter;
    }

    return CategoryCardModel(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      slug: json['slug'] as String? ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
      imageAsset: json['imageAsset'] as String?,
      imageUrl: json['imageUrl'] as String?,
      objectAlignment: align,
      subcategories:
          (json['subcategories'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
      fashionGroup: json['fashionGroup'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'slug': slug,
    'count': count,
    if (imageAsset != null) 'imageAsset': imageAsset,
    if (imageUrl != null) 'imageUrl': imageUrl,
    'objectAlignment': objectAlignment == Alignment.topCenter
        ? 'topCenter'
        : 'center',
    'subcategories': subcategories,
    if (fashionGroup != null) 'fashionGroup': fashionGroup,
  };

  CategoryCardModel copyWith({
    String? id,
    String? name,
    String? slug,
    int? count,
    String? imageAsset,
    String? imageUrl,
    Alignment? objectAlignment,
    List<String>? subcategories,
  }) {
    return CategoryCardModel(
      id: id ?? this.id,
      name: name ?? this.name,
      slug: slug ?? this.slug,
      count: count ?? this.count,
      imageAsset: imageAsset ?? this.imageAsset,
      imageUrl: imageUrl ?? this.imageUrl,
      objectAlignment: objectAlignment ?? this.objectAlignment,
      subcategories: subcategories ?? this.subcategories,
      fashionGroup: fashionGroup,
    );
  }
}
