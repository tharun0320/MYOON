import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/nearby_products_journey.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Pixel 8 Nearby Products journey and screenshots', (t) async {
    var converted = false;
    await nearbyProductsJourney(
      t,
      capture: (name) async {
        if (!converted) {
          await binding.convertFlutterSurfaceToImage();
          converted = true;
          await t.pump(const Duration(milliseconds: 300));
        }
        // Fully repaint after modal and list changes before Android acquires its
        // ImageView frame; avoid retaining a transitional raster in a capture.
        await binding.reassembleApplication();
        await t.pump(const Duration(milliseconds: 300));
        final frames = Timer.periodic(const Duration(milliseconds: 100), (_) {
          binding.scheduleFrame();
        });
        try {
          await binding
              .takeScreenshot(name)
              .timeout(const Duration(seconds: 30));
        } finally {
          frames.cancel();
        }
      },
    );
  });
}
