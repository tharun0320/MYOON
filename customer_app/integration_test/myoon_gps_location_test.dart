import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wearnow_customer/core/config/supabase_config.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/features/location/presentation/controllers/location_controller.dart';
import 'package:wearnow_customer/features/location/presentation/controllers/location_state.dart';
import 'package:wearnow_customer/features/location/presentation/shopping_location_screen.dart';
import 'package:wearnow_customer/features/nearby_stores/presentation/nearby_stores_controller.dart';
import 'package:wearnow_customer/features/nearby_stores/presentation/nearby_stores_screen.dart';
import 'package:wearnow_customer/features/search/data/repositories/supabase_search_repository.dart';

/// GPS shopping location on the Pixel 8 EMULATOR only, in **profile** mode
/// (kDebugMode == false: release providers, no preview areas). Real
/// `geolocator` plugin + live, read-only `search_stores` (publishable key, no
/// session). The device state is prepared by adb before each run:
///   granted / approximate / denied: fresh install (permission not asked yet),
///     `adb emu geo fix 80.2341 13.0418`, and a host helper that answers the
///     system dialog ("While using the app" / "Approximate" / "Don't allow").
///   services_off: `adb shell cmd location set-location-enabled false`.
/// A genuine timeout is not reproducible here (the emulator GNSS keeps
/// reporting its last fix); it is covered by unit and widget tests.
/// Select with `--dart-define=MYOON_GPS_SCENARIO=<name>`.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const scenario = String.fromEnvironment('MYOON_GPS_SCENARIO');

  Future<void> settle(WidgetTester t, [int seconds = 15]) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (DateTime.now().isBefore(end)) {
      await t.pump(const Duration(milliseconds: 250));
      if (!t.binding.hasScheduledFrame &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty) {
        break;
      }
    }
    await t.pump(const Duration(milliseconds: 400));
  }

  var converted = false;
  Future<void> capture(WidgetTester t, String name) async {
    if (!converted) {
      await binding.convertFlutterSurfaceToImage();
      converted = true;
      await t.pump(const Duration(milliseconds: 300));
    }
    final frames = Timer.periodic(const Duration(milliseconds: 100), (_) {
      binding.scheduleFrame();
    });
    try {
      await binding
          .takeScreenshot('${scenario}_$name')
          .timeout(const Duration(seconds: 30));
    } finally {
      frames.cancel();
    }
  }

  testWidgets('GPS shopping location: $scenario', (t) async {
    expect(kDebugMode, isFalse, reason: 'run with --profile');
    expect([
      'granted',
      'approximate',
      'denied',
      'services_off',
    ], contains(scenario));
    const config = SupabaseDevelopmentConfig.environment();
    config.validate();
    await Supabase.initialize(
      url: config.url,
      publishableKey: config.publishableKey,
      debug: false,
    );

    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(
          path: '/home',
          builder: (c, s) => const Scaffold(body: Center(child: Text('HOME'))),
        ),
        GoRoute(
          path: '/shopping-location',
          builder: (c, s) => const ShoppingLocationScreen(),
        ),
        GoRoute(
          path: '/nearby-stores',
          builder: (c, s) => NearbyStoresScreen(onOpenStore: (_) {}),
        ),
        GoRoute(path: '/cart', builder: (c, s) => const SizedBox()),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          theme: AppTheme.development,
          routerConfig: router,
        ),
      ),
    );
    final container = ProviderScope.containerOf(
      t.element(find.byType(MaterialApp)),
    );
    container.listen(locationControllerProvider, (_, _) {});
    router.push('/shopping-location');
    await settle(t, 3);
    expect(find.text('Use Current Location'), findsOneWidget);
    expect(find.textContaining('Development preview'), findsNothing);
    await capture(t, '01_location_screen');

    await t.tap(find.text('Use Current Location'));
    // The OS dialog (answered by the host helper) and the fix take real time.
    final end = DateTime.now().add(const Duration(seconds: 40));
    while (DateTime.now().isBefore(end)) {
      await t.pump(const Duration(milliseconds: 500));
      final s = container.read(locationControllerProvider);
      if (s is LocationSelected ||
          find
              .byKey(const ValueKey('current-location-failure'))
              .evaluate()
              .isNotEmpty) {
        break;
      }
    }
    await settle(t, 3);
    final state = container.read(locationControllerProvider);
    debugPrint(
      'MYOON_GPS $scenario state=${state.runtimeType} texts=${[for (final e in find.descendant(of: find.byKey(const ValueKey('current-location-failure')), matching: find.byType(Text)).evaluate()) (e.widget as Text).data]}',
    );

    switch (scenario) {
      case 'granted' || 'approximate':
        expect(state, isA<LocationSelected>());
        final loc = (state as LocationSelected).location;
        debugPrint(
          'MYOON_GPS $scenario fix=${loc.latitude},${loc.longitude} '
          'label=${loc.displayAddress} preview=${loc.isPreview}',
        );
        expect(loc.isPreview, isFalse);
        // Emulator fix is T. Nagar (13.0418, 80.2341), rounded to 3 dp;
        // an approximate grant may be offset by the OS (~2 km).
        expect(
          loc.latitude!,
          closeTo(13.0418, scenario == 'granted' ? 0.002 : 0.05),
        );
        expect(
          loc.longitude!,
          closeTo(80.2341, scenario == 'granted' ? 0.002 : 0.05),
        );
        expect(
          loc.displayAddress,
          scenario == 'granted'
              ? 'Current location'
              : 'Approximate current location',
        );
        expect(find.text('HOME'), findsOneWidget, reason: 'returns after fix');
      case 'denied':
        expect(state, isA<LocationInitial>());
        expect(
          find.textContaining('Location permission was not granted'),
          findsOneWidget,
        );
        await capture(t, '02_denied_message');
      case 'services_off':
        expect(state, isA<LocationInitial>());
        expect(
          find.textContaining('Location services are turned off'),
          findsOneWidget,
        );
        expect(find.text('Open Location Settings'), findsOneWidget);
        await capture(t, '02_services_off_message');
    }

    // Nearby Stores through the live search_stores pipeline.
    router.go('/nearby-stores');
    await settle(t);
    for (var i = 0; i < 40 && find.byType(StoreCard).evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
    final ns = container.read(nearbyStoresControllerProvider);
    debugPrint(
      'MYOON_GPS $scenario nearbyState loading=${ns.isLoading} error=${ns.error} count=${ns.stores.length}',
    );
    expect(find.byType(StoreCard), findsWidgets);
    final stores = container.read(nearbyStoresControllerProvider).stores;
    final distances = [for (final s in stores) s.distanceKm];
    debugPrint(
      'MYOON_GPS $scenario nearby=${[for (final s in stores) '${s.id}:${s.distanceKm}']}',
    );
    if (state is LocationSelected) {
      final known = distances.whereType<double>().toList();
      expect(known, isNotEmpty, reason: 'verified stores get distances');
      expect(known, orderedEquals([...known]..sort()), reason: 'nearest first');
      // Stores without verified coordinates come last and show no distance.
      final firstNull = distances.indexOf(null);
      if (firstNull >= 0) {
        expect(distances.skip(firstNull).every((d) => d == null), isTrue);
      }
    } else {
      expect(
        distances.every((d) => d == null),
        isTrue,
        reason: 'no location: recommended order, no distances',
      );
    }
    await capture(t, '03_nearby_stores');

    // Cross-check with a direct read-only RPC using the same coordinates.
    if (state is LocationSelected) {
      late List<String> direct;
      await t.runAsync(() async {
        final page =
            await SupabaseSearchRepository.client(Supabase.instance.client)
                .searchStores(
                  lat: state.location.latitude,
                  lng: state.location.longitude,
                  limit: 50,
                );
        direct = [for (final s in page.stores) '${s.id}:${s.distanceKm}'];
      });
      debugPrint('MYOON_GPS $scenario direct_recommended=$direct');
    }
    expect(t.takeException(), isNull);
  });
}
