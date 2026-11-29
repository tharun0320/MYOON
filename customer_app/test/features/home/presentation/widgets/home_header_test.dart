import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/core/theme/app_dimensions.dart';
import 'package:wearnow_customer/features/home/presentation/widgets/home_header.dart';
import 'package:wearnow_customer/features/location/data/models/location_model.dart';
import 'package:wearnow_customer/features/location/presentation/controllers/location_controller.dart';
import 'package:wearnow_customer/features/location/presentation/controllers/location_state.dart';

void main() {
  group('HomeHeader Shopping Location Component', () {
    testWidgets(
      'renders downward chevron immediately after "Set shopping location" with correct style and spacing',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: ProviderScope(child: Scaffold(body: HomeHeader())),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Verify right-facing chevron is NOT present
        expect(find.byIcon(LucideIcons.chevronRight), findsNothing);
        expect(find.byIcon(Icons.chevron_right), findsNothing);

        // 2. Verify downward chevron is present
        final chevronFinder = find.byIcon(LucideIcons.chevronDown);
        expect(chevronFinder, findsOneWidget);

        // 3. Verify the 18 dp chevron uses the shared icon accent.
        final iconWidget = tester.widget<Icon>(chevronFinder);
        expect(iconWidget.size, 18.0);
        expect(iconWidget.color, AppColors.secondary);

        // 4. Verify text and heading are preserved
        expect(find.text('SHOPPING LOCATION'), findsOneWidget);
        final textFinder = find.text('Set shopping location');
        expect(textFinder, findsOneWidget);
        expect(find.byIcon(LucideIcons.mapPin), findsOneWidget);

        // 5. Verify spacing and horizontal ordering (text followed by 4-6px spacing, then chevron)
        final textRect = tester.getRect(textFinder);
        final chevronRect = tester.getRect(chevronFinder);

        // Chevron is to the right of text
        expect(chevronRect.left, greaterThan(textRect.right));
        // Gap is between 4 and 6 px
        final gap = chevronRect.left - textRect.right;
        expect(gap, closeTo(AppSpacing.xxs, 0.5));

        // 6. Verify vertical centering (centers should be closely aligned vertically)
        expect(
          (textRect.center.dy - chevronRect.center.dy).abs(),
          lessThan(2.0),
        );
      },
    );

    testWidgets(
      'entire shopping location section is clickable and navigates to /shopping-location',
      (tester) async {
        String? pushedRoute;
        final router = GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) => const Scaffold(body: HomeHeader()),
            ),
            GoRoute(
              path: '/shopping-location',
              builder: (context, state) {
                pushedRoute = '/shopping-location';
                return const Scaffold(body: Text('Shopping Location Screen'));
              },
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(child: MaterialApp.router(routerConfig: router)),
        );
        await tester.pumpAndSettle();

        // Tap on the text
        await tester.tap(find.text('Set shopping location'));
        await tester.pumpAndSettle();

        expect(pushedRoute, '/shopping-location');
        expect(find.text('Shopping Location Screen'), findsOneWidget);
      },
    );

    testWidgets(
      'renders cleanly without overflow on very small screen with long address',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer(
          overrides: [
            locationControllerProvider.overrideWith(
              () => _FakeLocationController(
                LocationSelected(
                  const LocationModel(
                    address: '123 Very Long Boutique Boulevard, T. Nagar, Chennai, Tamil Nadu 600017',
                    city: 'Chennai',
                  ),
                ),
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: Scaffold(body: HomeHeader())),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byIcon(LucideIcons.chevronDown), findsOneWidget);
      },
    );
  });
}

class _FakeLocationController extends LocationController {
  _FakeLocationController(this._initialState);
  final LocationState _initialState;

  @override
  LocationState build() => _initialState;
}
