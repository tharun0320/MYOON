enum RiderTrackingStatus {
  unavailable,
  awaitingAssignment,
  active,
  stale,
  ended,
}

/// Future authorized rider feed payload; never derived from order history.
class RiderTrackingSnapshot {
  RiderTrackingSnapshot({
    required this.orderId,
    this.assignmentId,
    this.riderId,
    this.latitude,
    this.longitude,
    this.updatedAt,
    this.status = RiderTrackingStatus.unavailable,
  }) {
    if (orderId.trim().isEmpty ||
        (latitude == null) != (longitude == null) ||
        (latitude != null && (!latitude!.isFinite || latitude!.abs() > 90)) ||
        (longitude != null &&
            (!longitude!.isFinite || longitude!.abs() > 180))) {
      throw ArgumentError('Invalid rider tracking payload');
    }
    if (status == RiderTrackingStatus.active &&
        (assignmentId == null ||
            assignmentId!.trim().isEmpty ||
            riderId == null ||
            riderId!.trim().isEmpty ||
            latitude == null ||
            updatedAt == null)) {
      throw ArgumentError(
        'Active location needs assignment, rider and timestamp',
      );
    }
  }
  final String orderId;
  final String? assignmentId, riderId;
  final double? latitude, longitude;
  final DateTime? updatedAt;
  final RiderTrackingStatus status;
  bool get hasLocation => latitude != null && longitude != null;
}
