import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:wearnow_customer/app/app.dart';

import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/app/navigation/customer_navigation_shell.dart';
import 'package:wearnow_customer/app/navigation/customer_tabs.dart';
import 'package:wearnow_customer/app/navigation/navigation_access.dart';

import 'package:wearnow_customer/app/navigation/original_bottom_navigation_bar.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/login_screen.dart';
import 'package:wearnow_customer/features/categories/presentation/screens/categories_screen.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<ProviderContainer> openHome(WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: CustomerApp()));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CustomerApp)),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('debug_explore_home_button')),
    );
    await tester.tap(find.byKey(const Key('debug_explore_home_button')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    return container;
  }

  test('original frontend tab order, labels and icons are preserved', () {
    expect(customerTabs.map((tab) => tab.label), [
      'Home',
      'Categories',
      'Stylist AI',
      'Orders',
      'Account',
    ]);
    expect(customerTabs.map((tab) => tab.icon), [
      LucideIcons.home,
      LucideIcons.layoutGrid,
      LucideIcons.sparkles,
      LucideIcons.shoppingBag,
      LucideIcons.user,
    ]);
    expect(customerTabs.map((tab) => tab.branchIndex), [0, 1, 2, 3, 4]);
  });

  test(
    'release and profile builds deny all shopping links, including deep links',
    () {
      for (final tab in customerTabs) {
        for (final path in [tab.path, '${tab.path}/example']) {
          expect(
            navigationPreviewRedirect(path, isDebugBuild: false),
            '/login',
          );
          expect(navigationPreviewRedirect(path, isDebugBuild: true), isNull);
        }
      }
      for (final path in ['/checkout', '/checkout/store-nungam-02']) {
        expect(navigationPreviewRedirect(path, isDebugBuild: false), '/login');
        expect(navigationPreviewRedirect(path, isDebugBuild: true), isNull);
      }
      for (final path in ['/login', '/login/phone', '/login/email']) {
        expect(navigationPreviewRedirect(path, isDebugBuild: false), isNull);
      }
    },
  );

  testWidgets('Home shell selects Home and never authenticates', (
    tester,
  ) async {
    final container = await openHome(tester);
    expect(find.byType(CustomerNavigationShell), findsOneWidget);
    expect(find.byType(HomeScreen), findsOneWidget);
    final bar = tester.widget<OriginalBottomNavigationBar>(
      find.byType(OriginalBottomNavigationBar),
    );
    expect(bar.currentIndex, 0);
    expect(bar.activeOrdersCount, 0);
    final semantics = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.byKey(const ValueKey('nav-tab-home'))),
      matchesSemantics(
        label: 'Home',
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
        hasTapAction: true,
      ),
    );
    semantics.dispose();
    expect(container.read(authRepositoryProvider).currentUser, isNull);
    expect(
      GoRouterState.of(tester.element(find.byType(HomeScreen))).uri.path,
      '/home',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('unimplemented taps keep Home, scroll state and bar mounted', (
    tester,
  ) async {
    final container = await openHome(tester);
    final home = tester.state(find.byType(HomeScreen));
    final barElement = tester.element(find.byType(OriginalBottomNavigationBar));
    final scroll = find
        .descendant(
          of: find.byType(HomeScreen),
          matching: find.byType(SingleChildScrollView),
        )
        .first;
    await tester.drag(scroll, const Offset(0, -350));
    await tester.pump(const Duration(milliseconds: 500));
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: scroll, matching: find.byType(Scrollable)).first,
        )
        .position;
    final offset = position.pixels;
    expect(offset, greaterThan(0));
    for (final tab in customerTabs.where((t) => t.branchIndex == null)) {
      await tester.tap(find.byKey(ValueKey('nav-tab-${tab.id}')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.text('${tab.label}: Screen not implemented yet'),
        findsOneWidget,
      );
      expect(
        GoRouterState.of(tester.element(find.byType(HomeScreen))).uri.path,
        '/home',
      );
      expect(tester.state(find.byType(HomeScreen)), same(home));
      expect(
        tester.element(find.byType(OriginalBottomNavigationBar)),
        same(barElement),
      );
      expect(position.pixels, closeTo(offset, .1));
      expect(
        tester
            .widget<OriginalBottomNavigationBar>(
              find.byType(OriginalBottomNavigationBar),
            )
            .currentIndex,
        0,
      );
    }
    await tester.tap(find.byKey(const ValueKey('nav-tab-home')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(position.pixels, 0);
    expect(tester.state(find.byType(HomeScreen)), same(home));
    container.read(appRouterProvider).pop();
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(OriginalBottomNavigationBar), findsNothing);
    expect(container.read(authRepositoryProvider).currentUser, isNull);
  });

  testWidgets(
    'Categories tab switches branch, selects tab and preserves state',
    (tester) async {
      await openHome(tester);
      expect(find.byType(HomeScreen), findsOneWidget);

      // Tap Categories tab
      await tester.tap(find.byKey(const ValueKey('nav-tab-categories')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(CategoriesScreen), findsOneWidget);
      final bar = tester.widget<OriginalBottomNavigationBar>(
        find.byType(OriginalBottomNavigationBar),
      );
      expect(bar.currentIndex, 1);

      // Tap Home tab
      await tester.tap(find.byKey(const ValueKey('nav-tab-home')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(
        tester
            .widget<OriginalBottomNavigationBar>(
              find.byType(OriginalBottomNavigationBar),
            )
            .currentIndex,
        0,
      );
    },
  );

  testWidgets('original ring rotates and honors reduced motion', (
    tester,
  ) async {
    await openHome(tester);
    final ring = find.byKey(const ValueKey('active-nav-ring'));
    final animation = tester.widget<RotationTransition>(ring).turns;
    final initial = animation.value;
    await tester.pump(const Duration(milliseconds: 500));
    expect(animation.value, closeTo((initial + .125) % 1, .01));
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(animation.value, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('original badge remains optional and selected indicator slides', (
    tester,
  ) async {
    Widget bar(int index, int count) => MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: OriginalBottomNavigationBar(
            currentIndex: index,
            activeOrdersCount: count,
            onTap: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpWidget(bar(0, 0));
    final indicator = find.byKey(const ValueKey('active-nav-indicator'));
    final homeX = tester.getTopLeft(indicator).dx;
    await tester.pumpWidget(bar(3, 2));
    await tester.pump(const Duration(milliseconds: 160));
    final midX = tester.getTopLeft(indicator).dx;
    expect(midX, greaterThan(homeX));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.getTopLeft(indicator).dx, greaterThan(midX));
    expect(find.text('2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final scenario in [
    (size: const Size(412, 915), scale: 1.0, inset: 24.0),
    (size: const Size(320, 568), scale: 1.0, inset: 48.0),
    (size: const Size(320, 568), scale: 1.5, inset: 24.0),
    (size: const Size(915, 412), scale: 1.5, inset: 24.0),
  ]) {
    testWidgets(
      'bar stays fixed above system navigation without content overlap: $scenario',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = scenario.size;
        tester.view.padding = FakeViewPadding(bottom: scenario.inset);
        tester.platformDispatcher.textScaleFactorTestValue = scenario.scale;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await openHome(tester);
        final bar = find.byType(OriginalBottomNavigationBar);
        final original = tester.getRect(bar);
        expect(original.height, 70);
        expect(original.left, 14);
        expect(original.right, scenario.size.width - 14);
        expect(original.bottom, scenario.size.height - scenario.inset - 12);
        expect(
          tester.getRect(find.byType(HomeScreen)).bottom,
          lessThanOrEqualTo(original.top - 12),
        );
        final scroll = find
            .descendant(
              of: find.byType(HomeScreen),
              matching: find.byType(SingleChildScrollView),
            )
            .first;
        await tester.drag(scroll, const Offset(0, -600));
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.getRect(bar), original);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
