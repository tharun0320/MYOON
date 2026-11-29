import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models/location_model.dart';

/// Development choices only, still labelled Preview. Coordinates are the
/// approximate public centre of each Chennai locality (owner approved,
/// 5 November 2026), so distances are measured from the area centre, not the
/// customer. No delivery coverage is implied.
final shoppingAreaOptionsProvider = Provider<List<LocationModel>>(
  (ref) => kDebugMode
      ? const [
          LocationModel(
            area: 'T. Nagar',
            city: 'Chennai',
            latitude: 13.0418,
            longitude: 80.2341,
            isPreview: true,
          ),
          LocationModel(
            area: 'Anna Nagar',
            city: 'Chennai',
            latitude: 13.0850,
            longitude: 80.2101,
            isPreview: true,
          ),
          LocationModel(
            area: 'Adyar',
            city: 'Chennai',
            latitude: 13.0012,
            longitude: 80.2565,
            isPreview: true,
          ),
        ]
      : const [],
);
