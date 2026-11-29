import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/nearby_stores_journey.dart';

void main() {
  testWidgets(
    'actual See all, sorted list, safe selection and Home scroll restoration',
    (t) async {
      t.view.physicalSize = const Size(412, 915);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await nearbyStoresJourney(t);
    },
  );
}
