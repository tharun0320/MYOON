import 'package:flutter/foundation.dart';

@immutable
class CategoryModel {
  final String id;
  final String name;
  final String slug;
  final String? fashionGroup;
  final int productCount;
  final String? imageUrl;

  const CategoryModel({
    required this.id,
    required this.name,
    required this.slug,
    this.fashionGroup,
    this.productCount = 0,
    this.imageUrl,
  });

  factory CategoryModel.fromJson(Map<String, dynamic> json) => CategoryModel(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    slug: json['slug'] as String? ?? '',
    fashionGroup: json['fashionGroup'] as String?,
    productCount: (json['productCount'] as num?)?.toInt() ?? 0,
    imageUrl: json['imageUrl'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'slug': slug,
    if (fashionGroup != null) 'fashionGroup': fashionGroup,
    'productCount': productCount,
    if (imageUrl != null) 'imageUrl': imageUrl,
  };
}
