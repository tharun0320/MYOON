import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/core/dev/dev_failure_simulation.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/login_screen.dart';
import 'package:wearnow_customer/main.dart' as entry;

/// Emulator journey through Home and Categories failure and recovery. Run with
/// --dart-define=WEARNOW_DEV_FAILURE_CONTROLS=true: preview data only.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Home and Categories failure and recovery', (tester) async {
    var converted = false;
    Future<void> settle([int seconds = 2]) async {
      for (var i = 0; i < seconds * 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    Future<void> shot(String name) async {
      expect(tester.takeException(), isNull);
      if (!converted) {
        await binding.convertFlutterSurfaceToImage();
        converted = true;
      }
      await binding.reassembleApplication();
      await tester.pump(const Duration(milliseconds: 300));
      final frames = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => binding.scheduleFrame(),
      );
      try {
        await binding.takeScreenshot(name).timeout(const Duration(seconds: 30));
      } finally {
        frames.cancel();
      }
    }

    /// Picks a scenario in the debug sheet, then closes the sheet.
    Future<void> simulate(
      DevFailureScenario scenario, [
      DevFailureTarget target = DevFailureTarget.everything,
    ]) async {
      final button = find.byKey(const Key('dev_failure_button'));
      await tester.tap(button.hitTestable().first);
      await settle(1);
      await tester.tap(find.byKey(Key('dev_target_${target.name}')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(Key('dev_scenario_${scenario.name}')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tapAt(const Offset(40, 80));
      await settle(2);
    }

    expect(DevFailureControls.enabled, isTrue);
    entry.main();
    await settle();
    expect(find.byType(LoginScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('debug_explore_home_button')));
    await settle();
    expect(find.text('Nearby Stores'), findsOneWidget);
    await shot('home-success');

    // One section failing leaves the others available, and retry recovers.
    await simulate(
      DevFailureScenario.serverUnavailable,
      DevFailureTarget.homeStores,
    );
    await shot('home-section-stale');
    await simulate(DevFailureScenario.empty, DevFailureTarget.homeStores);
    // The wording depends on whether a shopping area is selected.
    expect(
      find
              .text('Choose a shopping location to see nearby stores.')
              .evaluate()
              .length +
          find.text('No stores found nearby.').evaluate().length,
      1,
    );
    await shot('home-stores-empty');

    await simulate(
      DevFailureScenario.serverUnavailable,
      DevFailureTarget.homeStores,
    );
    expect(find.text('Couldn’t load nearby stores'), findsOneWidget);
    await shot('home-section-error');

    // Everything down, starting from nothing, across each kind of failure.
    final fullScreen = {
      DevFailureScenario.offline: 'You’re offline',
      DevFailureScenario.timeout: 'This is taking too long',
      DevFailureScenario.serverUnavailable: 'Service temporarily unavailable',
      DevFailureScenario.serverFailure: 'Something went wrong on our end',
      DevFailureScenario.notFound: 'Not found',
      DevFailureScenario.unexpected: 'Something went wrong',
    };
    await simulate(DevFailureScenario.empty);
    for (final entry in fullScreen.entries) {
      await simulate(entry.key);
      expect(find.text(entry.value), findsOneWidget);
      await shot('home-full-${entry.key.name}');
      await simulate(DevFailureScenario.empty);
    }

    // Recovery through the real retry path.
    await simulate(DevFailureScenario.success);
    expect(find.text('Nearby Stores'), findsOneWidget);
    await shot('home-recovered');

    // Categories, with the same controls.
    await tester.tap(find.text('Categories').last);
    await settle();
    expect(find.text('Explore Categories'), findsOneWidget);
    await shot('categories-success');

    await simulate(DevFailureScenario.empty, DevFailureTarget.categories);
    expect(find.text('No categories found'), findsOneWidget);
    await shot('categories-empty');

    await simulate(DevFailureScenario.notFound, DevFailureTarget.categories);
    expect(find.text('This is no longer available.'), findsOneWidget);
    expect(find.text('Try Again'), findsNothing);
    await shot('categories-404');

    await simulate(
      DevFailureScenario.serverUnavailable,
      DevFailureTarget.categories,
    );
    expect(find.text('Try Again'), findsOneWidget);
    expect(find.text('Explore Categories'), findsNothing);
    await shot('categories-503');

    await simulate(DevFailureScenario.success, DevFailureTarget.categories);
    expect(find.text('Explore Categories'), findsOneWidget);
    await shot('categories-recovered');

    await simulate(DevFailureScenario.unauthorized, DevFailureTarget.categories);
    expect(find.byType(AlertDialog), findsOneWidget);
    await shot('categories-session-expired');
    await tester.tap(find.text('Not now'));
    await settle(1);
    await simulate(DevFailureScenario.success);

    // Navigation still works from Categories after all of that.
    await tester.tap(find.text('Home').last);
    await settle();
    expect(find.text('Nearby Stores'), findsOneWidget);
  });
}
