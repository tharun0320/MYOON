import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/location/presentation/controllers/location_controller.dart';
import 'package:wearnow_customer/features/location/presentation/controllers/location_state.dart';
import 'package:wearnow_customer/features/location/presentation/shopping_location_screen.dart';
import 'package:wearnow_customer/features/location/data/shopping_area_options.dart';
import 'package:wearnow_customer/features/location/data/models/location_model.dart';

Future<void> settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(seconds: 1));
}

void main() {
  test(
    'initial state; dev areas are labelled Preview with Chennai centres',
    () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(locationControllerProvider), isA<LocationInitial>());
      final areas = c.read(shoppingAreaOptionsProvider);
      expect(areas.map((a) => a.area), ['T. Nagar', 'Anna Nagar', 'Adyar']);
      for (final a in areas) {
        expect(a.isPreview, isTrue);
        expect(a.displayAddress, endsWith(' · Preview'));
        expect(a.hasCoordinates, isTrue);
        // Within Chennai, so distances stay local.
        expect(a.latitude, inInclusiveRange(12.9, 13.2));
        expect(a.longitude, inInclusiveRange(80.1, 80.3));
        expect(LocationModel.fromJson(a.toJson()), a);
      }
    },
  );

  test('invalid coordinates never count', () {
    for (final (lat, lng) in [
      (null, 80.2),
      (13.0, null),
      (double.nan, 80.2),
      (91.0, 80.2),
      (13.0, 181.0),
    ]) {
      expect(
        LocationModel(latitude: lat, longitude: lng).hasCoordinates,
        isFalse,
        reason: '($lat, $lng)',
      );
    }
  });
  testWidgets(
    'Home selection, change, cancel, navigation retention and reset',
    (t) async {
      await t.pumpWidget(const ProviderScope(child: CustomerApp()));
      await settle(t);
      final c = ProviderScope.containerOf(t.element(find.byType(CustomerApp)));
      final r = c.read(appRouterProvider)..go('/home');
      await settle(t);
      await t.tap(find.text('Set shopping location'));
      await settle(t);
      expect(find.byType(ShoppingLocationScreen), findsOneWidget);
      expect(c.read(locationControllerProvider), isA<LocationInitial>());
      await t.tap(find.text('T. Nagar, Chennai · Preview'));
      await settle(t);
      await t.scrollUntilVisible(find.text('Confirm Manual Location'), 200);
      await settle(t);
      await t.tap(find.text('Confirm Manual Location'));
      await settle(t);
      expect(find.text('T. Nagar, Chennai · Preview'), findsOneWidget);
      final selected = c.read(locationControllerProvider);
      for (final p in [
        '/search',
        '/categories',
        '/nearby-stores',
        '/nearby-products',
        '/home',
      ]) {
        r.go(p);
        await settle(t);
        expect(c.read(locationControllerProvider), same(selected));
      }
      await t.tap(find.text('T. Nagar, Chennai · Preview'));
      await settle(t);
      await t.scrollUntilVisible(find.text('Adyar, Chennai · Preview'), 200);
      await settle(t);
      await t.tap(find.text('Adyar, Chennai · Preview'));
      await settle(t);
      await t.tap(find.byTooltip('Back'));
      await settle(t);
      expect(c.read(locationControllerProvider), same(selected));
      r.push('/shopping-location');
      await settle(t);
      await t.scrollUntilVisible(
        find.text('Anna Nagar, Chennai · Preview'),
        200,
      );
      await settle(t);
      await t.tap(find.text('Anna Nagar, Chennai · Preview'));
      await settle(t);
      await t.scrollUntilVisible(find.text('Confirm Manual Location'), 200);
      await settle(t);
      await t.tap(find.text('Confirm Manual Location'));
      await settle(t);
      expect(
        (c.read(locationControllerProvider) as LocationSelected).location.area,
        'Anna Nagar',
      );
      r.push('/shopping-location');
      await settle(t);
      await t.scrollUntilVisible(find.text('Browse without a location'), 200);
      await settle(t);
      await t.tap(find.text('Browse without a location'));
      await settle(t);
      expect(c.read(locationControllerProvider), isA<LocationInitial>());
    },
  );
  for (final scale in [1.0, 2.0, 3.0]) {
    testWidgets('unavailable areas and 320dp at $scale', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 568);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      await t.pumpWidget(
        ProviderScope(
          overrides: [shoppingAreaOptionsProvider.overrideWithValue([])],
          child: MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: const ShoppingLocationScreen(),
            ),
          ),
        ),
      );
      // Release has no preview areas: GPS replaces the dead manual picker.
      await t.scrollUntilVisible(find.text('Browse without a location'), 200);
      await settle(t);
      expect(find.text('Use Current Location'), findsOneWidget);
      expect(
        find.textContaining('Shopping areas are unavailable'),
        findsNothing,
      );
      expect(find.text('Confirm Manual Location'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
