import 'package:flutter/foundation.dart';

import '../../data/models/location_model.dart';

@immutable
abstract class LocationState {
  const LocationState();
}

class LocationInitial extends LocationState {
  const LocationInitial();
}

class LocationRequestingPermission extends LocationState {
  const LocationRequestingPermission();
}

class LocationPermissionDenied extends LocationState {
  const LocationPermissionDenied();
}

class LocationPermissionPermanentlyDenied extends LocationState {
  const LocationPermissionPermanentlyDenied();
}

class LocationServiceDisabled extends LocationState {
  const LocationServiceDisabled();
}

class LocationLocating extends LocationState {
  const LocationLocating();
}

class LocationResolved extends LocationState {
  final LocationModel location;
  const LocationResolved(this.location);
}

class LocationManualSelection extends LocationState {
  const LocationManualSelection();
}

class LocationSelected extends LocationState {
  final LocationModel location;
  const LocationSelected(this.location);
}

class LocationSaving extends LocationState {
  final LocationModel location;
  const LocationSaving(this.location);
}

class LocationError extends LocationState {
  final String message;
  const LocationError(this.message);
}
