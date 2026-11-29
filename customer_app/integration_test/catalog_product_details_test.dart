import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/catalog_product_journey.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Pixel 8 normal catalog navigation and nine screenshots', (
    tester,
  ) async {
    var converted = false;
    await catalogProductJourney(
      tester,
      capture: (name) async {
        if (!converted) {
          await binding.convertFlutterSurfaceToImage();
          converted = true;
          await tester.pump(const Duration(milliseconds: 300));
        }
        // ignore: avoid_print
        print('Capturing normal catalog: $name');
        // Android's screenshot bridge waits for a newly acquired image frame.
        // Keep frames arriving even when consecutive captures show a static UI.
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
