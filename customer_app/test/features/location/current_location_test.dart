import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/auth/data/repositories/preview_auth_repository.dart';
import 'package:wearnow_customer/features/auth/domain/models/auth_user.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/location/data/current_location_service.dart';
import 'package:wearnow_customer/features/location/data/models/location_model.dart';
import 'package:wearnow_customer/features/location/data/shopping_area_options.dart';
import 'package:wearnow_customer/features/location/presentation/controllers/current_location_controller.dart';
import 'package:wearnow_customer/features/location/presentation/controllers/location_controller.dart';
import 'package:wearnow_customer/features/location/presentation/controllers/location_state.dart';
import 'package:wearnow_customer/features/location/presentation/shopping_location_screen.dart';
import 'package:wearnow_customer/features/nearby_stores/data/search_nearby_stores_repository.dart';
import 'package:wearnow_customer/features/nearby_stores/domain/nearby_stores_repository.dart';
import 'package:wearnow_customer/features/nearby_stores/presentation/nearby_stores_controller.dart';
import 'package:wearnow_customer/features/search/domain/models/store_filters.dart';
import 'package:wearnow_customer/features/search/domain/models/search_cancellation.dart';
import 'package:wearnow_customer/features/search/domain/repositories/search_repository.dart';

/// Scriptable stand-in for the device. Coordinates are synthetic (Chennai).
class FakePlatform implements DeviceLocationPlatform {
  FakePlatform({
    this.service = true,
    this.permission = DeviceLocationPermission.granted,
    this.requestResult = DeviceLocationPermission.granted,
    this.position = const DevicePosition(
      latitude: 13.04187,
      longitude: 80.23412,
      accuracyMeters: 25,
    ),
    this.approximate = false,
    this.positionError,
  });
  bool service, approximate;
  DeviceLocationPermission permission, requestResult;
  DevicePosition position;
  Object? positionError;
  DevicePosition? lastKnown;
  int lastKnownReads = 0;
  Completer<void>? gate;
  int serviceChecks = 0, permissionChecks = 0, requests = 0, fixes = 0;
  int appSettings = 0, locationSettings = 0;
  Duration? lastTimeLimit;

  @override
  Future<bool> isServiceEnabled() async {
    serviceChecks++;
    return service;
  }

  @override
  Future<DeviceLocationPermission> checkPermission() async {
    permissionChecks++;
    return permission;
  }

  @override
  Future<DeviceLocationPermission> requestPermission() async {
    requests++;
    return permission = requestResult;
  }

  @override
  Future<DevicePosition> currentPosition(Duration timeLimit) async {
    fixes++;
    lastTimeLimit = timeLimit;
    await gate?.future;
    if (positionError != null) throw positionError!;
    return position;
  }

  @override
  Future<DevicePosition?> lastKnownPosition() async {
    lastKnownReads++;
    return lastKnown;
  }

  @override
  Future<bool> isApproximateOnly() async => approximate;
  @override
  Future<bool> openAppSettings() async {
    appSettings++;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    locationSettings++;
    return true;
  }
}

class _Auth extends PreviewAuthRepository {
  final changes = StreamController<AuthUser?>.broadcast(sync: true);
  AuthUser? user;
  @override
  AuthUser? get currentUser => user;
  @override
  Stream<AuthUser?> get authStateChanges => changes.stream;
  void change(String? id) {
    user = id == null ? null : AuthUser(id: id);
    changes.add(user);
  }
}

class _Nearby implements NearbyStoresRepository {
  final calls = <(double?, double?)>[];
  @override
  Future<List<StoreModel>> getNearbyStores({double? lat, double? lng}) async {
    calls.add((lat, lng));
    return const [];
  }
}

class _Search implements SearchRepository {
  double? lat, lng;
  StoreSort? sort;
  @override
  Future<StoreSearchPage> searchStores({
    String? search,
    double? lat,
    double? lng,
    StoreFilters filters = const StoreFilters(),
    int offset = 0,
    int limit = 20,
    bool includeFacets = false,
    SearchCancellation? cancelToken,
  }) async {
    this.lat = lat;
    this.lng = lng;
    sort = filters.sort;
    // Server order for "nearest": verified stores by distance, unverified last
    // with no distance (search_stores: distance_m asc nulls last).
    return const StoreSearchPage(
      stores: [
        StoreModel(
          id: 'near',
          name: 'TEST near',
          imageUrl: '',
          category: '',
          address: '',
          distanceKm: 1.2,
        ),
        StoreModel(
          id: 'unverified',
          name: 'TEST no coordinates',
          imageUrl: '',
          category: '',
          address: '',
        ),
      ],
      total: 2,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

Matcher _failure(CurrentLocationFailureKind kind) =>
    isA<CurrentLocationFailure>().having((f) => f.kind, 'kind', kind);

void main() {
  group('CurrentLocationService', () {
    test('granted precise fix is validated and rounded to ~110 m', () async {
      final p = FakePlatform();
      final r = await CurrentLocationService(p).locate();
      expect(r, isA<CurrentLocationFix>());
      final fix = r as CurrentLocationFix;
      expect(fix.latitude, 13.042);
      expect(fix.longitude, 80.234);
      expect(fix.approximate, isFalse);
      expect(p.requests, 0, reason: 'already granted: no prompt');
      expect(p.lastTimeLimit, const Duration(seconds: 15));
    });

    test('denied asks once (foreground) and reports denial', () async {
      final p = FakePlatform(
        permission: DeviceLocationPermission.denied,
        requestResult: DeviceLocationPermission.denied,
      );
      expect(
        await CurrentLocationService(p).locate(),
        _failure(CurrentLocationFailureKind.denied),
      );
      expect(p.requests, 1);
      expect(p.fixes, 0);
    });

    test('first-time prompt that is granted returns a fix', () async {
      final p = FakePlatform(permission: DeviceLocationPermission.denied);
      expect(
        await CurrentLocationService(p).locate(),
        isA<CurrentLocationFix>(),
      );
      expect(p.requests, 1);
    });

    test('permanently denied never re-prompts', () async {
      final p = FakePlatform(
        permission: DeviceLocationPermission.permanentlyDenied,
      );
      expect(
        await CurrentLocationService(p).locate(),
        _failure(CurrentLocationFailureKind.permanentlyDenied),
      );
      expect(p.requests, 0);
      expect(p.fixes, 0);
    });

    test('location services off stops before any permission prompt', () async {
      final p = FakePlatform(service: false);
      expect(
        await CurrentLocationService(p).locate(),
        _failure(CurrentLocationFailureKind.serviceDisabled),
      );
      expect(p.permissionChecks, 0);
      expect(p.requests, 0);
    });

    test('timeout is reported as timeout', () async {
      final p = FakePlatform(positionError: TimeoutException('synthetic'));
      expect(
        await CurrentLocationService(p).locate(),
        _failure(CurrentLocationFailureKind.timeout),
      );
    });

    test('timeout falls back only to a recent OS fix', () async {
      final now = DateTime(2026, 11, 12, 10);
      CurrentLocationService svc(FakePlatform p) =>
          CurrentLocationService(p, clock: () => now);
      final recent = FakePlatform(positionError: TimeoutException('synthetic'))
        ..lastKnown = DevicePosition(
          latitude: 13.0418,
          longitude: 80.2341,
          accuracyMeters: 5,
          timestamp: now.subtract(const Duration(seconds: 90)),
        );
      final fix = await svc(recent).locate();
      expect(fix, isA<CurrentLocationFix>());
      expect((fix as CurrentLocationFix).latitude, 13.042);
      final stale = FakePlatform(positionError: TimeoutException('synthetic'))
        ..lastKnown = DevicePosition(
          latitude: 13.0418,
          longitude: 80.2341,
          accuracyMeters: 5,
          timestamp: now.subtract(const Duration(minutes: 3)),
        );
      expect(
        await svc(stale).locate(),
        _failure(CurrentLocationFailureKind.timeout),
      );
      final undated = FakePlatform(positionError: TimeoutException('synthetic'))
        ..lastKnown = const DevicePosition(
          latitude: 13.0418,
          longitude: 80.2341,
          accuracyMeters: 5,
        );
      expect(
        await svc(undated).locate(),
        _failure(CurrentLocationFailureKind.timeout),
      );
      final inaccurate =
          FakePlatform(positionError: TimeoutException('synthetic'))
            ..lastKnown = DevicePosition(
              latitude: 13.0418,
              longitude: 80.2341,
              accuracyMeters: 50000,
              timestamp: now,
            );
      expect(
        await svc(inaccurate).locate(),
        _failure(CurrentLocationFailureKind.imprecise),
      );
    });

    test('approximate-only uses a cached coarse fix (≤15 min) first', () async {
      final now = DateTime(2026, 11, 12, 10);
      final p = FakePlatform(approximate: true)
        ..lastKnown = DevicePosition(
          latitude: 13.05,
          longitude: 80.24,
          accuracyMeters: 2000,
          timestamp: now.subtract(const Duration(minutes: 10)),
        );
      final fix = await CurrentLocationService(p, clock: () => now).locate();
      expect((fix as CurrentLocationFix).approximate, isTrue);
      expect(fix.latitude, 13.05);
      expect(p.fixes, 0, reason: 'no live wait for a throttled coarse update');
      // Older than 15 min: live request instead.
      p.lastKnown = DevicePosition(
        latitude: 13.05,
        longitude: 80.24,
        accuracyMeters: 2000,
        timestamp: now.subtract(const Duration(minutes: 20)),
      );
      await CurrentLocationService(p, clock: () => now).locate();
      expect(p.fixes, 1);
    });

    test('a live fix never consults the cache', () async {
      final p = FakePlatform();
      await CurrentLocationService(p).locate();
      expect(p.lastKnownReads, 0);
    });

    test('approximate grant or coarse fix is flagged approximate', () async {
      expect(
        (await CurrentLocationService(FakePlatform(approximate: true)).locate()
                as CurrentLocationFix)
            .approximate,
        isTrue,
      );
      final coarse = FakePlatform(
        position: const DevicePosition(
          latitude: 13.04,
          longitude: 80.23,
          accuracyMeters: 2500,
        ),
      );
      expect(
        (await CurrentLocationService(coarse).locate() as CurrentLocationFix)
            .approximate,
        isTrue,
      );
    });

    test('invalid or very imprecise fixes are rejected', () async {
      for (final (pos, kind) in [
        (
          const DevicePosition(
            latitude: 13,
            longitude: 80,
            accuracyMeters: 20000,
          ),
          CurrentLocationFailureKind.imprecise,
        ),
        (
          const DevicePosition(
            latitude: double.nan,
            longitude: 80,
            accuracyMeters: 10,
          ),
          CurrentLocationFailureKind.unavailable,
        ),
        (
          const DevicePosition(latitude: 0, longitude: 0, accuracyMeters: 10),
          CurrentLocationFailureKind.unavailable,
        ),
        (
          const DevicePosition(latitude: 95, longitude: 80, accuracyMeters: 10),
          CurrentLocationFailureKind.unavailable,
        ),
      ]) {
        expect(
          await CurrentLocationService(FakePlatform(position: pos)).locate(),
          _failure(kind),
        );
      }
    });

    test('unexpected platform errors become "unavailable"', () async {
      final p = FakePlatform(positionError: StateError('synthetic'));
      expect(
        await CurrentLocationService(p).locate(),
        _failure(CurrentLocationFailureKind.unavailable),
      );
    });
  });

  group('CurrentLocationRequestController', () {
    ProviderContainer container(FakePlatform p) {
      final c = ProviderContainer(
        overrides: [deviceLocationPlatformProvider.overrideWithValue(p)],
      );
      addTearDown(c.dispose);
      c.listen(currentLocationRequestProvider, (_, _) {});
      return c;
    }

    test(
      'a fix becomes the session shopping location (not a preview)',
      () async {
        final c = container(FakePlatform());
        expect(
          await c
              .read(currentLocationRequestProvider.notifier)
              .useCurrentLocation(),
          isTrue,
        );
        final state = c.read(locationControllerProvider) as LocationSelected;
        expect(state.location.latitude, 13.042);
        expect(state.location.longitude, 80.234);
        expect(state.location.isPreview, isFalse);
        expect(state.location.displayAddress, 'Current location');
        expect(c.read(currentLocationRequestProvider).failure, isNull);
      },
    );

    test('approximate fix is labelled approximate', () async {
      final c = container(FakePlatform(approximate: true));
      await c
          .read(currentLocationRequestProvider.notifier)
          .useCurrentLocation();
      expect(
        (c.read(
          locationControllerProvider,
        ) as LocationSelected).location.displayAddress,
        'Approximate current location',
      );
    });

    test(
      'failure keeps an existing choice; none means recommended order',
      () async {
        final p = FakePlatform(
          permission: DeviceLocationPermission.denied,
          requestResult: DeviceLocationPermission.denied,
        );
        final c = container(p);
        expect(
          await c
              .read(currentLocationRequestProvider.notifier)
              .useCurrentLocation(),
          isFalse,
        );
        expect(c.read(locationControllerProvider), isA<LocationInitial>());
        const chosen = LocationModel(
          latitude: 13.08,
          longitude: 80.21,
          area: 'Anna Nagar',
          city: 'Chennai',
          isPreview: true,
        );
        c.read(locationControllerProvider.notifier).selectLocation(chosen);
        await c
            .read(currentLocationRequestProvider.notifier)
            .useCurrentLocation();
        expect(
          (c.read(locationControllerProvider) as LocationSelected).location,
          chosen,
        );
        expect(
          c.read(currentLocationRequestProvider).failure,
          CurrentLocationFailureKind.denied,
        );
      },
    );

    test('double taps run a single request', () async {
      final p = FakePlatform()..gate = Completer<void>();
      final c = container(p);
      final n = c.read(currentLocationRequestProvider.notifier);
      final first = n.useCurrentLocation();
      expect(await n.useCurrentLocation(), isFalse);
      expect(c.read(currentLocationRequestProvider).locating, isTrue);
      p.gate!.complete();
      expect(await first, isTrue);
      expect(p.fixes, 1);
    });

    test('leaving the screen mid-request discards the late fix', () async {
      final p = FakePlatform()..gate = Completer<void>();
      final c = ProviderContainer(
        overrides: [deviceLocationPlatformProvider.overrideWithValue(p)],
      );
      addTearDown(c.dispose);
      final keepLocation = c.listen(locationControllerProvider, (_, _) {});
      addTearDown(keepLocation.close);
      final sub = c.listen(currentLocationRequestProvider, (_, _) {});
      final pending = c
          .read(currentLocationRequestProvider.notifier)
          .useCurrentLocation();
      sub.close();
      await Future<void>.delayed(Duration.zero);
      p.gate!.complete();
      expect(await pending, isFalse);
      expect(c.read(locationControllerProvider), isA<LocationInitial>());
    });

    test('settings shortcuts open the right OS page', () async {
      final p = FakePlatform();
      final c = container(p);
      final n = c.read(currentLocationRequestProvider.notifier);
      await n.openSettingsFor(CurrentLocationFailureKind.serviceDisabled);
      await n.openSettingsFor(CurrentLocationFailureKind.permanentlyDenied);
      expect(p.locationSettings, 1);
      expect(p.appSettings, 1);
    });
  });

  group('session isolation', () {
    test('logout and account switch clear a GPS shopping location', () async {
      final auth = _Auth()..change('user-a');
      addTearDown(auth.changes.close);
      final c = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          deviceLocationPlatformProvider.overrideWithValue(FakePlatform()),
        ],
      );
      addTearDown(c.dispose);
      c.listen(locationControllerProvider, (_, _) {});
      c.listen(currentLocationRequestProvider, (_, _) {});
      await c
          .read(currentLocationRequestProvider.notifier)
          .useCurrentLocation();
      expect(c.read(locationControllerProvider), isA<LocationSelected>());
      auth.change('user-b');
      expect(c.read(locationControllerProvider), isA<LocationInitial>());
      await c
          .read(currentLocationRequestProvider.notifier)
          .useCurrentLocation();
      auth.change(null);
      expect(c.read(locationControllerProvider), isA<LocationInitial>());
    });
  });

  group('catalog wiring', () {
    test(
      'GPS coordinates reach Nearby Stores; none → recommended order',
      () async {
        final nearby = _Nearby();
        final c = ProviderContainer(
          overrides: [
            deviceLocationPlatformProvider.overrideWithValue(FakePlatform()),
            nearbyStoresRepositoryProvider.overrideWithValue(nearby),
          ],
        );
        addTearDown(c.dispose);
        c.listen(nearbyStoresControllerProvider, (_, _) {});
        c.listen(currentLocationRequestProvider, (_, _) {});
        await Future<void>.delayed(Duration.zero);
        expect(nearby.calls.last, (null, null));
        await c
            .read(currentLocationRequestProvider.notifier)
            .useCurrentLocation();
        await Future<void>.delayed(Duration.zero);
        expect(nearby.calls.last, (13.042, 80.234));
      },
    );

    test(
      'live nearby search sorts nearest and keeps unverified distances empty',
      () async {
        final search = _Search();
        final stores = await SearchNearbyStoresRepository(search)
            .getNearbyStores(lat: 13.042, lng: 80.234);
        expect((search.lat, search.lng), (13.042, 80.234));
        expect(search.sort, StoreSort.nearest);
        expect(stores.map((s) => s.distanceKm), [1.2, null]);
        await SearchNearbyStoresRepository(search).getNearbyStores();
        expect((search.lat, search.lng), (null, null));
        expect(search.sort, StoreSort.recommended);
      },
    );
  });

  group('ShoppingLocationScreen', () {
    Future<FakePlatform> pump(
      WidgetTester t, {
      FakePlatform? platform,
      List<LocationModel> areas = const [],
    }) async {
      final p = platform ?? FakePlatform();
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            deviceLocationPlatformProvider.overrideWithValue(p),
            shoppingAreaOptionsProvider.overrideWithValue(areas),
          ],
          child: MaterialApp.router(
            theme: AppTheme.development,
            routerConfig: GoRouter(
              initialLocation: '/shopping-location',
              routes: [
                GoRoute(
                  path: '/home',
                  builder: (_, _) => const Scaffold(body: Text('HOME')),
                ),
                GoRoute(
                  path: '/shopping-location',
                  builder: (_, _) => const ShoppingLocationScreen(),
                ),
              ],
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      return p;
    }

    testWidgets('release layout: GPS action, privacy note, no dead manual UI', (
      t,
    ) async {
      final p = await pump(t);
      expect(find.text('Use Current Location'), findsOneWidget);
      expect(find.textContaining('not saved to your account'), findsOneWidget);
      expect(find.textContaining('Development preview'), findsNothing);
      expect(find.textContaining('GPS is not connected'), findsNothing);
      expect(find.text('SELECT MANUALLY'), findsNothing);
      expect(find.text('Confirm Manual Location'), findsNothing);
      expect(find.text('Browse without a location'), findsOneWidget);
      // Opening the screen never touches location or prompts.
      expect(p.serviceChecks + p.permissionChecks + p.requests, 0);
    });

    testWidgets('debug areas keep the manual picker next to GPS', (t) async {
      await pump(
        t,
        areas: const [
          LocationModel(
            latitude: 13.04,
            longitude: 80.23,
            area: 'T. Nagar',
            city: 'Chennai',
            isPreview: true,
          ),
        ],
      );
      expect(find.text('Use Current Location'), findsOneWidget);
      expect(find.text('SELECT MANUALLY'), findsOneWidget);
      expect(find.textContaining('Development preview'), findsOneWidget);
    });

    testWidgets('tap shows progress then applies the fix', (t) async {
      final p = FakePlatform()..gate = Completer<void>();
      await pump(t, platform: p);
      await t.tap(find.byKey(const ValueKey('use-current-location')));
      await t.pump();
      expect(find.text('Finding your location…'), findsOneWidget);
      final button = t.widget<ButtonStyleButton>(
        find.byKey(const ValueKey('use-current-location')),
      );
      expect(button.onPressed, isNull);
      final c = ProviderScope.containerOf(
        t.element(find.byType(ShoppingLocationScreen)),
      );
      p.gate!.complete();
      await t.pumpAndSettle();
      expect(c.read(locationControllerProvider), isA<LocationSelected>());
      // A successful fix returns to the previous screen (Home here).
      expect(find.text('HOME'), findsOneWidget);
    });

    for (final (name, platform, message, action) in [
      (
        'denied',
        FakePlatform(
          permission: DeviceLocationPermission.denied,
          requestResult: DeviceLocationPermission.denied,
        ),
        'Location permission was not granted',
        null,
      ),
      (
        'permanently denied',
        FakePlatform(permission: DeviceLocationPermission.permanentlyDenied),
        'Location permission is blocked',
        'Open App Settings',
      ),
      (
        'services off',
        FakePlatform(service: false),
        'Location services are turned off',
        'Open Location Settings',
      ),
      (
        'timeout',
        FakePlatform(positionError: TimeoutException('synthetic')),
        'could not be found in time',
        null,
      ),
    ]) {
      testWidgets('$name shows guidance and keeps browsing available', (
        t,
      ) async {
        await pump(t, platform: platform);
        await t.tap(find.byKey(const ValueKey('use-current-location')));
        await t.pumpAndSettle();
        expect(find.textContaining(message), findsOneWidget);
        expect(find.text('Browse without a location'), findsOneWidget);
        expect(find.text('Use Current Location'), findsOneWidget);
        if (action == null) {
          expect(find.textContaining('Open '), findsNothing);
        } else {
          await t.tap(find.text(action));
          await t.pump();
          expect(platform.appSettings + platform.locationSettings, 1);
        }
      });
    }

    for (final scale in [1.0, 2.0]) {
      testWidgets('320 dp at ${scale}x has no overflow with an error shown', (
        t,
      ) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(320, 568);
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.view.resetPhysicalSize);
        final p = FakePlatform(service: false);
        await t.pumpWidget(
          ProviderScope(
            overrides: [
              deviceLocationPlatformProvider.overrideWithValue(p),
              shoppingAreaOptionsProvider.overrideWithValue(const []),
            ],
            child: MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  size: const Size(320, 568),
                  textScaler: TextScaler.linear(scale),
                ),
                child: const ShoppingLocationScreen(),
              ),
            ),
          ),
        );
        await t.pump();
        await t.scrollUntilVisible(
          find.byKey(const ValueKey('use-current-location')),
          100,
        );
        await t.tap(find.byKey(const ValueKey('use-current-location')));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      });
    }
  });
}
