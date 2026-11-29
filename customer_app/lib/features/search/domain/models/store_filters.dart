import 'package:flutter/foundation.dart';

import '../../../home/data/models/home_metadata.dart';
import '../../../home/data/models/store_model.dart';

/// Store sorts the Stores tab offers. Highest Rated is deliberately not one.
enum StoreSort {
  recommended('recommended'),
  nearest('nearest');

  const StoreSort(this.apiValue);
  final String apiValue;

  static StoreSort fromApi(Object? value) =>
      value == 'nearest' ? StoreSort.nearest : StoreSort.recommended;
}

/// Stores-tab filters, kept apart from product filters. A missing distance,
/// rating or open status never passes a filter that needs it, and is never
/// estimated. The live backend applies them in `search_stores`; [apply] is
/// the same rule for the on-device preview and tests.
@immutable
class StoreFilters {
  const StoreFilters({
    this.sort = StoreSort.recommended,
    this.category,
    this.maxDistanceKm,
    this.minRating,
    this.openOnly = false,
  });

  final StoreSort sort;
  final String? category;
  final double? maxDistanceKm;
  final double? minRating;
  final bool openOnly;

  static const distanceOptions = [1.0, 3.0, 5.0, 10.0];
  static const ratingOptions = [4.0, 4.5];

  static double? validDistanceOf(StoreModel store) {
    final km = store.distanceKm;
    return km != null && km.isFinite && km >= 0 ? km : null;
  }

  int get activeCount => [
    sort != StoreSort.recommended,
    category != null,
    maxDistanceKm != null,
    minRating != null,
    openOnly,
  ].where((active) => active).length;

  StoreFilters copyWith({
    StoreSort? sort,
    String? category,
    bool clearCategory = false,
    double? maxDistanceKm,
    bool clearDistance = false,
    double? minRating,
    bool clearRating = false,
    bool? openOnly,
  }) => StoreFilters(
    sort: sort ?? this.sort,
    category: clearCategory ? null : category ?? this.category,
    maxDistanceKm: clearDistance ? null : maxDistanceKm ?? this.maxDistanceKm,
    minRating: clearRating ? null : minRating ?? this.minRating,
    openOnly: openOnly ?? this.openOnly,
  );

  /// A rating counts only from a trusted source with at least one review.
  static double? ratingOf(StoreModel store) {
    final summary = store.ratingSummary;
    final trusted =
        summary?.source == HomeDataSource.demo ||
        summary?.source == HomeDataSource.verified;
    if (!trusted || (summary?.ratingCount ?? 0) <= 0) return null;
    return summary?.averageRating;
  }

  /// Open only when a trusted source says so; unknown is not open.
  static bool isVerifiedOpen(StoreModel store) {
    final status = store.openStatus;
    final trusted =
        status?.source == HomeDataSource.demo ||
        status?.source == HomeDataSource.verified;
    return trusted && status?.status == StoreOpenState.open;
  }

  static bool hasKnownStatus(StoreModel store) {
    final status = store.openStatus;
    return (status?.source == HomeDataSource.demo ||
            status?.source == HomeDataSource.verified) &&
        status?.status != StoreOpenState.unknown;
  }

  List<StoreModel> apply(List<StoreModel> stores) {
    final filtered = [
      for (final s in stores)
        if ((category == null || s.category.trim() == category) &&
            (maxDistanceKm == null ||
                (validDistanceOf(s) != null &&
                    validDistanceOf(s)! <= maxDistanceKm!)) &&
            (minRating == null ||
                (ratingOf(s) != null && ratingOf(s)! >= minRating!)) &&
            (!openOnly || isVerifiedOpen(s)))
          s,
    ];
    if (sort == StoreSort.nearest) {
      // List.sort is not stable; the index keeps equal distances in order.
      final order = {for (final (i, s) in filtered.indexed) s.id: i};
      filtered.sort((a, b) {
        final byDistance = (validDistanceOf(a) ?? double.infinity).compareTo(
          validDistanceOf(b) ?? double.infinity,
        );
        return byDistance != 0
            ? byDistance
            : order[a.id]!.compareTo(order[b.id]!);
      });
    }
    return filtered;
  }

  @override
  bool operator ==(Object other) =>
      other is StoreFilters &&
      other.sort == sort &&
      other.category == category &&
      other.maxDistanceKm == maxDistanceKm &&
      other.minRating == minRating &&
      other.openOnly == openOnly;

  @override
  int get hashCode =>
      Object.hash(sort, category, maxDistanceKm, minRating, openOnly);
}

/// What the stores matching the current query can genuinely be filtered on,
/// before any store filter is applied.
@immutable
class StoreFilterCapabilities {
  const StoreFilterCapabilities({
    this.categories = const [],
    this.distances = false,
    this.ratings = false,
    this.openStatus = false,
  });

  StoreFilterCapabilities.from(List<StoreModel> stores)
    : categories = ({
        for (final s in stores)
          if (s.category.trim().isNotEmpty) s.category.trim(),
      }.toList()..sort()),
      distances = stores.any((s) => StoreFilters.validDistanceOf(s) != null),
      ratings = stores.any((s) => StoreFilters.ratingOf(s) != null),
      openStatus = stores.any(StoreFilters.hasKnownStatus);

  factory StoreFilterCapabilities.fromJson(Map<String, dynamic> json) =>
      StoreFilterCapabilities(
        categories: [
          for (final c in (json['categories'] as List? ?? const []))
            if (c is String && c.trim().isNotEmpty) c.trim(),
        ],
        distances: json['distances'] == true,
        ratings: json['ratings'] == true,
        openStatus: json['openStatus'] == true,
      );

  final List<String> categories;
  final bool distances, ratings, openStatus;
}

/// One page of store results with the store filters applied.
@immutable
class StoreSearchPage {
  const StoreSearchPage({
    required this.stores,
    required this.total,
    this.nextOffset,
    this.effectiveSort = StoreSort.recommended,
    this.capabilities,
    this.matchedTotal,
  });

  final List<StoreModel> stores;

  /// Stores matching the query and the store filters.
  final int total;
  final int? nextOffset;
  final StoreSort effectiveSort;

  /// Present when facets were requested: what the query's stores support,
  /// and how many matched before the store filters.
  final StoreFilterCapabilities? capabilities;
  final int? matchedTotal;

  bool get hasMore => nextOffset != null;

  /// Filters and pages an already-matched list on the device (preview mode
  /// and tests), with the same rules as the `search_stores` RPC.
  factory StoreSearchPage.local(
    List<StoreModel> matched,
    StoreFilters filters, {
    int offset = 0,
    int limit = 20,
    bool includeFacets = false,
  }) {
    final hasDistances = matched.any(
      (s) => StoreFilters.validDistanceOf(s) != null,
    );
    final effective = filters.sort == StoreSort.nearest && !hasDistances
        ? filters.copyWith(sort: StoreSort.recommended)
        : filters;
    final filtered = effective.apply(matched);
    final start = offset.clamp(0, filtered.length);
    final end = (start + limit).clamp(start, filtered.length);
    return StoreSearchPage(
      stores: filtered.sublist(start, end),
      total: filtered.length,
      nextOffset: end < filtered.length ? end : null,
      effectiveSort: effective.sort,
      capabilities: includeFacets
          ? StoreFilterCapabilities.from(matched)
          : null,
      matchedTotal: includeFacets ? matched.length : null,
    );
  }
}
