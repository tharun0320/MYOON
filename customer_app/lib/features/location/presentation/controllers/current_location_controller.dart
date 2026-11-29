import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/current_location_service.dart';
import '../../data/models/location_model.dart';
import 'location_controller.dart';

final deviceLocationPlatformProvider = Provider<DeviceLocationPlatform>(
  (ref) => const GeolocatorDeviceLocationPlatform(),
);

final currentLocationServiceProvider = Provider<CurrentLocationService>(
  (ref) => CurrentLocationService(ref.watch(deviceLocationPlatformProvider)),
);

/// Status of the on-demand "Use Current Location" request only. The chosen
/// shopping location itself stays in [locationControllerProvider].
@immutable
class CurrentLocationRequestState {
  const CurrentLocationRequestState({this.locating = false, this.failure});
  final bool locating;
  final CurrentLocationFailureKind? failure;
}

final currentLocationRequestProvider =
    NotifierProvider.autoDispose<
      CurrentLocationRequestController,
      CurrentLocationRequestState
    >(CurrentLocationRequestController.new);

class CurrentLocationRequestController
    extends Notifier<CurrentLocationRequestState> {
  int _generation = 0;

  @override
  CurrentLocationRequestState build() {
    ref.onDispose(() => _generation++);
    return const CurrentLocationRequestState();
  }

  /// Returns true when a fix was applied. Failures leave any previously
  /// selected shopping location untouched (browse continues in recommended
  /// order when none exists). Coordinates stay in memory for this session:
  /// they are never written to Supabase or device storage.
  Future<bool> useCurrentLocation() async {
    if (state.locating) return false;
    final generation = ++_generation;
    state = const CurrentLocationRequestState(locating: true);
    final result = await ref.read(currentLocationServiceProvider).locate();
    if (!ref.mounted || generation != _generation) return false;
    switch (result) {
      case CurrentLocationFix():
        ref
            .read(locationControllerProvider.notifier)
            .selectLocation(
              LocationModel(
                latitude: result.latitude,
                longitude: result.longitude,
                area: result.approximate
                    ? 'Approximate current location'
                    : 'Current location',
              ),
            );
        state = const CurrentLocationRequestState();
        return true;
      case CurrentLocationFailure(:final kind):
        state = CurrentLocationRequestState(failure: kind);
        return false;
    }
  }

  Future<void> openSettingsFor(CurrentLocationFailureKind kind) async {
    final platform = ref.read(deviceLocationPlatformProvider);
    try {
      if (kind == CurrentLocationFailureKind.serviceDisabled) {
        await platform.openLocationSettings();
      } else {
        await platform.openAppSettings();
      }
    } catch (_) {
      // Settings unavailable: the on-screen message still explains the state.
    }
  }
}

String currentLocationFailureMessage(CurrentLocationFailureKind kind) =>
    switch (kind) {
      CurrentLocationFailureKind.serviceDisabled => 'Location services are turned off. Turn them on, or keep browsing in recommended order.',
      CurrentLocationFailureKind.denied => 'Location permission was not granted. You can keep browsing in recommended order.',
      CurrentLocationFailureKind.permanentlyDenied => 'Location permission is blocked for Myoon. Allow it in Settings, or keep browsing in recommended order.',
      CurrentLocationFailureKind.timeout => 'Your location could not be found in time. Try again, or keep browsing in recommended order.',
      CurrentLocationFailureKind.imprecise => 'Your location is not precise enough to sort nearby boutiques. Try again outdoors, or keep browsing.',
      CurrentLocationFailureKind.unavailable => 'Your location is unavailable right now. You can keep browsing in recommended order.',
    };
