import 'package:flutter/foundation.dart';

enum HomeDataSource {
  demo,
  verified,
  unknown;

  static HomeDataSource parse(Object? value) => switch (value) {
    'DEMO' || 'demo' => demo,
    'VERIFIED' || 'verified' => verified,
    _ => unknown,
  };

  String get jsonValue => switch (this) {
    demo => 'DEMO',
    verified => 'VERIFIED',
    unknown => 'UNKNOWN',
  };
}

enum StoreOpenState {
  open,
  closed,
  unknown;

  static StoreOpenState parse(Object? value) => switch (value) {
    'OPEN' || 'open' => open,
    'CLOSED' || 'closed' => closed,
    _ => unknown,
  };

  String get jsonValue => switch (this) {
    open => 'OPEN',
    closed => 'CLOSED',
    unknown => 'UNKNOWN',
  };
}

enum HomeBannerActionType {
  homeCollection,
  product,
  unknown;

  static HomeBannerActionType parse(Object? value) => switch (value) {
    'HOME_COLLECTION' || 'homeCollection' => homeCollection,
    'PRODUCT' || 'product' => product,
    _ => unknown,
  };

  String get jsonValue => switch (this) {
    homeCollection => 'HOME_COLLECTION',
    product => 'PRODUCT',
    unknown => 'UNKNOWN',
  };
}

@immutable
class RatingSummary {
  final double? averageRating;
  final int ratingCount;
  final HomeDataSource? source;

  const RatingSummary({this.averageRating, this.ratingCount = 0, this.source});

  factory RatingSummary.fromJson(Map<String, dynamic> json) => RatingSummary(
    averageRating: (json['averageRating'] as num?)?.toDouble(),
    ratingCount: (json['ratingCount'] as num?)?.toInt() ?? 0,
    source: json['source'] != null
        ? HomeDataSource.parse(json['source'])
        : null,
  );

  Map<String, dynamic> toJson() => {
    if (averageRating != null) 'averageRating': averageRating,
    'ratingCount': ratingCount,
    if (source != null) 'source': source!.jsonValue,
  };
}

@immutable
class StoreOpenStatus {
  final StoreOpenState status;
  final DateTime? evaluatedAt;
  final String? timeZone;
  final HomeDataSource? source;
  final int? refreshAfterSeconds;

  const StoreOpenStatus({
    this.status = StoreOpenState.unknown,
    this.evaluatedAt,
    this.timeZone,
    this.source,
    this.refreshAfterSeconds,
  });

  factory StoreOpenStatus.fromJson(Map<String, dynamic> json) =>
      StoreOpenStatus(
        status: StoreOpenState.parse(json['status']),
        evaluatedAt: json['evaluatedAt'] != null
            ? DateTime.tryParse(json['evaluatedAt'].toString())
            : null,
        timeZone: json['timeZone'] as String?,
        source: json['source'] != null
            ? HomeDataSource.parse(json['source'])
            : null,
        refreshAfterSeconds: (json['refreshAfterSeconds'] as num?)?.toInt(),
      );

  Map<String, dynamic> toJson() => {
    'status': status.jsonValue,
    if (evaluatedAt != null) 'evaluatedAt': evaluatedAt!.toIso8601String(),
    if (timeZone != null) 'timeZone': timeZone,
    if (source != null) 'source': source!.jsonValue,
    if (refreshAfterSeconds != null) 'refreshAfterSeconds': refreshAfterSeconds,
  };
}

@immutable
class HomeBannerAction {
  final HomeBannerActionType type;
  final String? fashionGroup;
  final String? productId;

  const HomeBannerAction({
    required this.type,
    this.fashionGroup,
    this.productId,
  });

  factory HomeBannerAction.fromJson(Map<String, dynamic> json) =>
      HomeBannerAction(
        type: HomeBannerActionType.parse(json['type']),
        fashionGroup: json['fashionGroup'] as String?,
        productId: json['productId'] as String?,
      );

  Map<String, dynamic> toJson() => {
    'type': type.jsonValue,
    if (fashionGroup != null) 'fashionGroup': fashionGroup,
    if (productId != null) 'productId': productId,
  };
}
