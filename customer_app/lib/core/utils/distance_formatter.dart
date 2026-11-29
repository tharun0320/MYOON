class DistanceFormatter {
  /// Distance for the start of a label: "Under 100 m", "800 m", "2.1 km".
  /// Very short distances read as "Under 100 m" rather than "0 m".
  static String? format(double? distanceKm) {
    if (distanceKm == null || !distanceKm.isFinite || distanceKm < 0) {
      return null;
    }
    if (distanceKm < 0.1) return 'Under 100 m';
    if (distanceKm < 1.0) {
      final meters = (distanceKm * 1000).round();
      return '$meters m';
    }
    return '${distanceKm.toStringAsFixed(1)} km';
  }

  /// [format] with a 100 m display minimum for the ProductCard label.
  static String? formatInline(double? distanceKm) {
    if (distanceKm != null && distanceKm >= 0 && distanceKm < 0.1) {
      return '100 m';
    }
    return format(distanceKm);
  }
}
