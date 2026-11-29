import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// Foreground permission outcomes the app distinguishes. Background location
/// is never requested.
enum DeviceLocationPermission { granted, denied, permanentlyDenied }

/// A raw device fix before validation.
@immutable
class DevicePosition {
  const DevicePosition({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    this.timestamp,
  });
  final double latitude, longitude, accuracyMeters;

  /// When the platform recorded the fix (used to bound last-known fallback).
  final DateTime? timestamp;
}

/// Thin seam over the platform plugin so the decision logic is testable
/// without real GPS hardware.
abstract interface class DeviceLocationPlatform {
  Future<bool> isServiceEnabled();
  Future<DeviceLocationPermission> checkPermission();

  /// Shows the OS foreground ("while using the app") prompt.
  Future<DeviceLocationPermission> requestPermission();
  Future<DevicePosition> currentPosition(Duration timeLimit);

  /// The OS's cached fix, if any. Used only after a live request times out.
  Future<DevicePosition?> lastKnownPosition();

  /// True when the user granted only approximate (coarse) location.
  Future<bool> isApproximateOnly();
  Future<bool> openAppSettings();
  Future<bool> openLocationSettings();
}

enum CurrentLocationFailureKind {
  serviceDisabled,
  denied,
  permanentlyDenied,
  timeout,
  imprecise,
  unavailable,
}

sealed class CurrentLocationResult {
  const CurrentLocationResult();
}

@immutable
class CurrentLocationFix extends CurrentLocationResult {
  const CurrentLocationFix({
    required this.latitude,
    required this.longitude,
    required this.approximate,
    required this.accuracyMeters,
  });
  final double latitude, longitude, accuracyMeters;
  final bool approximate;
}

@immutable
class CurrentLocationFailure extends CurrentLocationResult {
  const CurrentLocationFailure(this.kind);
  final CurrentLocationFailureKind kind;
}

/// Requests a single foreground fix on demand. Nothing is stored or sent
/// anywhere by this class; callers decide what to do with the fix.
class CurrentLocationService {
  const CurrentLocationService(
    this.platform, {
    this.timeLimit = const Duration(seconds: 15),
    this.maxAccuracyMeters = 10000,
    this.maxCachedAge = const Duration(minutes: 2),
    this.maxApproximateCachedAge = const Duration(minutes: 15),
    this.clock = DateTime.now,
  });

  final DeviceLocationPlatform platform;
  final Duration timeLimit;

  /// Oldest OS-cached fix accepted after a live request times out.
  final Duration maxCachedAge;

  /// Oldest cached fix accepted when the customer granted only approximate
  /// location (already ~2 km imprecise; Android rate-limits coarse updates).
  final Duration maxApproximateCachedAge;
  final DateTime Function() clock;

  /// Fixes worse than this cannot meaningfully sort boutiques in a city.
  final double maxAccuracyMeters;

  /// About 110 m: enough for 0.1 km distance labels, without passing
  /// building-level precision to the catalog search.
  static double round(double value) => (value * 1000).roundToDouble() / 1000;

  Future<DevicePosition?> _recentLastKnown(Duration maxAge) async {
    try {
      final cached = await platform.lastKnownPosition();
      final at = cached?.timestamp;
      if (cached == null || at == null) return null;
      final age = clock().difference(at);
      return age >= const Duration(seconds: -5) && age <= maxAge
          ? cached
          : null;
    } catch (_) {
      return null;
    }
  }

  Future<CurrentLocationResult> locate() async {
    try {
      if (!await platform.isServiceEnabled()) {
        return const CurrentLocationFailure(
          CurrentLocationFailureKind.serviceDisabled,
        );
      }
      var permission = await platform.checkPermission();
      if (permission == DeviceLocationPermission.denied) {
        permission = await platform.requestPermission();
      }
      switch (permission) {
        case DeviceLocationPermission.denied:
          return const CurrentLocationFailure(
            CurrentLocationFailureKind.denied,
          );
        case DeviceLocationPermission.permanentlyDenied:
          return const CurrentLocationFailure(
            CurrentLocationFailureKind.permanentlyDenied,
          );
        case DeviceLocationPermission.granted:
          break;
      }
      bool approximate;
      try {
        approximate = await platform.isApproximateOnly();
      } catch (_) {
        approximate = false;
      }
      // Android throttles live updates for approximate-only apps; the OS's
      // cached coarse fix is the normal answer there, so try it first.
      DevicePosition? position = approximate
          ? await _recentLastKnown(maxApproximateCachedAge)
          : null;
      if (position == null) {
        try {
          position = await platform.currentPosition(timeLimit);
        } on TimeoutException {
          // No fresh fix in time (e.g. indoors). Accept the OS's last fix
          // only when it is recent; never an old one.
          final cached = await _recentLastKnown(
            approximate ? maxApproximateCachedAge : maxCachedAge,
          );
          if (cached == null) rethrow;
          position = cached;
        }
      }
      final lat = position.latitude, lng = position.longitude;
      final accuracy = position.accuracyMeters;
      if (!lat.isFinite ||
          !lng.isFinite ||
          lat.abs() > 90 ||
          lng.abs() > 180 ||
          (lat == 0 && lng == 0)) {
        return const CurrentLocationFailure(
          CurrentLocationFailureKind.unavailable,
        );
      }
      if (!accuracy.isFinite || accuracy < 0 || accuracy > maxAccuracyMeters) {
        return const CurrentLocationFailure(
          CurrentLocationFailureKind.imprecise,
        );
      }
      return CurrentLocationFix(
        latitude: round(lat),
        longitude: round(lng),
        accuracyMeters: accuracy,
        // A coarse grant or a coarse fix both mean "approximate".
        approximate: approximate || accuracy > 1000,
      );
    } on TimeoutException {
      return const CurrentLocationFailure(CurrentLocationFailureKind.timeout);
    } on LocationServiceDisabledException {
      return const CurrentLocationFailure(
        CurrentLocationFailureKind.serviceDisabled,
      );
    } on PermissionDeniedException {
      return const CurrentLocationFailure(CurrentLocationFailureKind.denied);
    } catch (_) {
      return const CurrentLocationFailure(
        CurrentLocationFailureKind.unavailable,
      );
    }
  }
}

/// Production adapter over the maintained `geolocator` plugin.
class GeolocatorDeviceLocationPlatform implements DeviceLocationPlatform {
  const GeolocatorDeviceLocationPlatform();

  static DeviceLocationPermission _map(LocationPermission p) => switch (p) {
    LocationPermission.whileInUse ||
    LocationPermission.always => DeviceLocationPermission.granted,
    LocationPermission.deniedForever =>
      DeviceLocationPermission.permanentlyDenied,
    _ => DeviceLocationPermission.denied,
  };

  @override
  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();
  @override
  Future<DeviceLocationPermission> checkPermission() async =>
      _map(await Geolocator.checkPermission());
  @override
  Future<DeviceLocationPermission> requestPermission() async =>
      _map(await Geolocator.requestPermission());
  @override
  Future<DevicePosition> currentPosition(Duration timeLimit) async {
    final p = await Geolocator.getCurrentPosition(
      locationSettings: defaultTargetPlatform == TargetPlatform.android
          // Platform LocationManager: no Google Play services "Location
          // Accuracy" resolution dialog, so [timeLimit] measures the fix
          // itself rather than how long a customer spends on a system dialog.
          ? AndroidSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: timeLimit,
              forceLocationManager: true,
            )
          : LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: timeLimit,
            ),
    );
    return DevicePosition(
      latitude: p.latitude,
      longitude: p.longitude,
      accuracyMeters: p.accuracy,
      timestamp: p.timestamp,
    );
  }

  @override
  Future<DevicePosition?> lastKnownPosition() async {
    final p = await Geolocator.getLastKnownPosition(
      forceAndroidLocationManager:
          defaultTargetPlatform == TargetPlatform.android,
    );
    return p == null
        ? null
        : DevicePosition(
            latitude: p.latitude,
            longitude: p.longitude,
            accuracyMeters: p.accuracy,
            timestamp: p.timestamp,
          );
  }

  @override
  Future<bool> isApproximateOnly() async =>
      await Geolocator.getLocationAccuracy() == LocationAccuracyStatus.reduced;
  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();
  @override
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}
