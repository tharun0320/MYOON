import 'package:flutter/foundation.dart';

import '../../home/data/models/home_metadata.dart';
import '../../home/data/models/store_model.dart';

enum StoreListingSort {
  recommended('Recommended'),
  distance('Nearest first'),
  rating('Highest rated'),
  reviews('Most reviewed');

  const StoreListingSort(this.label);
  final String label;
}

/// Use exactly the provenance-aware fields supported by the approved StoreCard.
double? listingDistance(StoreModel store) {
  final distance = store.distanceKm;
  return distance != null && distance.isFinite && distance >= 0
      ? distance
      : null;
}

double? listingRating(StoreModel store) {
  final summary = store.ratingSummary;
  final rating = summary?.averageRating;
  return (summary?.source == HomeDataSource.demo ||
              summary?.source == HomeDataSource.verified) &&
          (summary?.ratingCount ?? 0) > 0 &&
          rating != null &&
          rating.isFinite &&
          rating >= 0 &&
          rating <= 5
      ? rating
      : null;
}

StoreOpenState listingOpenState(StoreModel store) =>
    store.openStatus?.source == HomeDataSource.demo ||
        store.openStatus?.source == HomeDataSource.verified
    ? store.openStatus!.status
    : StoreOpenState.unknown;

@immutable
class StoreListingFilters {
  const StoreListingFilters({
    this.sort = StoreListingSort.recommended,
    this.category,
    this.minRating,
    this.openOnly = false,
  });

  final StoreListingSort sort;
  final String? category;
  final double? minRating;
  final bool openOnly;

  int get activeCount => [
    category != null,
    minRating != null,
    openOnly,
  ].where((active) => active).length;

  StoreListingFilters copyWith({
    StoreListingSort? sort,
    String? category,
    bool clearCategory = false,
    double? minRating,
    bool clearRating = false,
    bool? openOnly,
  }) => StoreListingFilters(
    sort: sort ?? this.sort,
    category: clearCategory ? null : category ?? this.category,
    minRating: clearRating ? null : minRating ?? this.minRating,
    openOnly: openOnly ?? this.openOnly,
  );

  List<StoreModel> apply(List<StoreModel> stores, {String query = ''}) {
    final q = query.trim().toLowerCase();
    final result = stores.where((store) {
      final rating = listingRating(store);
      return store.id.trim().isNotEmpty &&
          (q.isEmpty ||
              '${store.name} ${store.category}'.toLowerCase().contains(q)) &&
          (category == null || store.category == category) &&
          (minRating == null || rating != null && rating >= minRating!) &&
          (!openOnly || listingOpenState(store) == StoreOpenState.open);
    }).toList();
    // Explicit original-position tie-break preserves source order, including
    // missing values. No unknown distance/rating is treated as zero.
    final order = {for (var i = 0; i < stores.length; i++) stores[i].id: i};
    int nullableCompare(num? a, num? b, {bool descending = false}) {
      if (a == null) return b == null ? 0 : 1;
      if (b == null) return -1;
      return descending ? b.compareTo(a) : a.compareTo(b);
    }

    result.sort((a, b) {
      final difference = switch (sort) {
        StoreListingSort.recommended => 0,
        StoreListingSort.distance => nullableCompare(
          listingDistance(a),
          listingDistance(b),
        ),
        StoreListingSort.rating => nullableCompare(
          listingRating(a),
          listingRating(b),
          descending: true,
        ),
        StoreListingSort.reviews => nullableCompare(
          listingRating(a) == null ? null : a.ratingSummary!.ratingCount,
          listingRating(b) == null ? null : b.ratingSummary!.ratingCount,
          descending: true,
        ),
      };
      return difference == 0
          ? order[a.id]!.compareTo(order[b.id]!)
          : difference;
    });
    return result;
  }
}
