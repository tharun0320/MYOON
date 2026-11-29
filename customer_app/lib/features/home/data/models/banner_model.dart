import 'package:flutter/foundation.dart';

import 'home_metadata.dart';

@immutable
class BannerModel {
  final String id;
  final String title;
  final String imageUrl;
  final String? linkUrl;
  final HomeBannerAction? action;
  final bool isDemoData;
  final int position;

  const BannerModel({
    required this.id,
    required this.title,
    required this.imageUrl,
    this.linkUrl,
    this.action,
    this.isDemoData = false,
    required this.position,
  });

  factory BannerModel.fromJson(Map<String, dynamic> json) => BannerModel(
    id: json['id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    imageUrl: json['imageUrl'] as String? ?? '',
    linkUrl: json['linkUrl'] as String?,
    action: json['action'] != null
        ? HomeBannerAction.fromJson(
            Map<String, dynamic>.from(json['action'] as Map),
          )
        : null,
    isDemoData: json['isDemoData'] as bool? ?? false,
    position: (json['position'] as num?)?.toInt() ?? 0,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'imageUrl': imageUrl,
    if (linkUrl != null) 'linkUrl': linkUrl,
    if (action != null) 'action': action!.toJson(),
    'isDemoData': isDemoData,
    'position': position,
  };
}
