import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/models/location_model.dart';
import 'location_state.dart';

final locationControllerProvider =
    NotifierProvider<LocationController, LocationState>(LocationController.new);

class LocationController extends Notifier<LocationState> {
  // Default preview location: T. Nagar, Chennai
  static const defaultPreviewLocation = LocationModel(
    latitude: 13.0418,
    longitude: 80.2341,
    area: 'T. Nagar',
    city: 'Chennai',
    address: 'Usman Road, T. Nagar, Chennai, Tamil Nadu',
  );

  @override
  LocationState build() {
    // Defence in depth: the configured app already recreates the root scope
    // per identity. A shopping location (possibly from GPS) must never
    // survive logout or an account switch.
    try {
      final auth = ref.watch(authRepositoryProvider);
      var identity = auth.currentUser?.id;
      final subscription = auth.authStateChanges.listen(
        (user) {
          if (user?.id == identity) return;
          identity = user?.id;
          if (ref.mounted) state = const LocationInitial();
        },
        onError: (Object _, StackTrace _) {
          if (ref.mounted) state = const LocationInitial();
        },
      );
      ref.onDispose(subscription.cancel);
    } catch (_) {
      // Auth unavailable (e.g. isolated tests): nothing to follow.
    }
    return const LocationInitial();
  }

  void selectLocation(LocationModel location) {
    state = LocationSelected(location);
  }

  void resetLocation() {
    state = const LocationInitial();
  }
}
