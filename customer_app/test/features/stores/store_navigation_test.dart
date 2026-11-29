import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/store_details_journey.dart';

void main() {
  testWidgets(
    'all four store entry points, scoped catalogs, nested back and shared wishlist',
    (t) async {
      t.view.physicalSize = const Size(412, 915);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await storeDetailsJourney(t);
    },
  );
}
