import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/nearby_products_journey.dart';

void main() {
  testWidgets(
    'Home See all, sorting, wishlist, details and both scroll positions',
    (t) async {
      t.view.physicalSize = const Size(412, 915);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await nearbyProductsJourney(t);
    },
  );
}
