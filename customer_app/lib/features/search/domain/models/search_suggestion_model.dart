import 'package:flutter/foundation.dart';

import '../../../home/data/models/store_model.dart';

enum SuggestionKind { phrase, brand, category, store }

enum SuggestionActionType { search, brand, category, store }

@immutable
class SuggestionAction {
  final SuggestionActionType type;
  final String? query;
  final String? value;
  final String? categoryId;
  final String? storeId;

  const SuggestionAction({
    required this.type,
    this.query,
    this.value,
    this.categoryId,
    this.storeId,
  });

  factory SuggestionAction.fromJson(Map<String, dynamic> json) {
    final typeStr = json['type'] as String? ?? 'search';
    final SuggestionActionType type = switch (typeStr) {
      'brand' => SuggestionActionType.brand,
      'category' => SuggestionActionType.category,
      'store' => SuggestionActionType.store,
      _ => SuggestionActionType.search,
    };
    return SuggestionAction(
      type: type,
      query: json['query'] as String?,
      value: json['value'] as String?,
      categoryId: json['categoryId'] as String?,
      storeId: json['storeId'] as String?,
    );
  }
}

@immutable
class SearchSuggestionItem {
  final SuggestionKind kind;
  final String label;
  final double? distanceKm;
  final SuggestionAction action;
  final bool isDemoData;

  /// Store identity for store suggestions (logo, rating, status, address),
  /// from the same StoreModel used by cards and Store Details.
  final StoreModel? store;

  const SearchSuggestionItem({
    required this.kind,
    required this.label,
    this.distanceKm,
    required this.action,
    this.isDemoData = false,
    this.store,
  });

  factory SearchSuggestionItem.fromJson(Map<String, dynamic> json) {
    final kindStr = json['kind'] as String? ?? 'phrase';
    final SuggestionKind kind = switch (kindStr) {
      'brand' => SuggestionKind.brand,
      'category' => SuggestionKind.category,
      'store' => SuggestionKind.store,
      _ => SuggestionKind.phrase,
    };

    final rawDistance = json['distanceKm'];
    final double? distanceKm = rawDistance != null
        ? (rawDistance as num).toDouble()
        : null;

    final actionMap = json['action'] as Map<String, dynamic>? ?? {};

    return SearchSuggestionItem(
      kind: kind,
      label: json['label'] as String? ?? '',
      distanceKm: distanceKm,
      action: SuggestionAction.fromJson(actionMap),
      isDemoData: json['isDemoData'] as bool? ?? false,
      store: json['store'] is Map
          ? StoreModel.fromJson(Map<String, dynamic>.from(json['store'] as Map))
          : null,
    );
  }
}
