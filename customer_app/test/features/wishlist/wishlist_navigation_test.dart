import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/wishlist_journey.dart';

void main() {
  testWidgets(
    'normal Home save, Wishlist, Product Details, back, remove and scroll restoration',
    (t) async {
      t.view.physicalSize = const Size(412, 915);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await wishlistJourney(t);
    },
  );
}
