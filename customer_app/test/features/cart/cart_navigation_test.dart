import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/cart_journey.dart';

void main() {
  testWidgets(
    'normal Cart journey, variants, two stores, checkout boundary and back state',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = const Size(412, 915);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await cartJourney(t);
    },
  );
}
