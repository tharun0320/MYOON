import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/navigation/original_bottom_navigation_bar.dart';
import 'package:wearnow_customer/app/navigation/customer_tabs.dart';
import 'package:wearnow_customer/app/navigation/navigation_access.dart';
import 'package:wearnow_customer/core/widgets/app_search_bar.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/home/data/models/home_data.dart';
import 'package:wearnow_customer/features/home/data/fixtures/home_preview_fixtures.dart';
import 'package:wearnow_customer/features/home/data/repositories/home_repository.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_controller.dart';
import 'package:wearnow_customer/features/search/presentation/screens/search_screen.dart';

class PendingHomeRepository implements HomeRepository {
  final first = Completer<HomeData>();
  int calls = 0;
  @override
  Future<HomeData> getHomeData({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async =>
      // The first Products and Stores requests both wait, then fail together.
      calls++ < 2 ? first.future : HomePreviewFixtures.initialHomeData;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  Finder getField() => find
      .descendant(
        of: find.byType(AppSearchBar),
        matching: find.byType(TextField),
      )
      .first;
  Future<void> open(WidgetTester t) async {
    await t.pumpWidget(
      const ProviderScope(child: MaterialApp(home: SearchScreen())),
    );
    await t.pumpAndSettle();
  }

  Future<void> query(WidgetTester t, String term) async {
    await t.enterText(getField(), term);
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
  }

  testWidgets(
    'original field autofocus, suggestions, submit, clear and recents',
    (t) async {
      await open(t);
      expect(t.widget<TextField>(getField()).focusNode!.hasFocus, isTrue);
      expect(
        find.text('Your recent searches will appear here'),
        findsOneWidget,
      );
      await t.enterText(getField(), 'silk');
      await t.pumpAndSettle();
      expect(find.text('SUGGESTIONS'), findsOneWidget);
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pumpAndSettle();
      expect(find.byType(ProductCard), findsWidgets);
      expect(t.widget<TextField>(getField()).focusNode!.hasFocus, isFalse);
      await t.tap(find.byKey(const ValueKey('clear_btn')));
      await t.pumpAndSettle();
      expect(find.text('RECENT SEARCHES'), findsOneWidget);
      await t.tap(find.text('silk'));
      await t.pumpAndSettle();
      expect(find.byType(ProductCard), findsWidgets);
      await t.tap(find.byKey(const ValueKey('clear_btn')));
      await t.pumpAndSettle();
      await t.tap(find.text('Clear all'));
      await t.pumpAndSettle();
      expect(
        find.text('Your recent searches will appear here'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'store suggestion scopes products; unimplemented product stays safe',
    (t) async {
      await open(t);
      await t.enterText(getField(), 'Moksha');
      await t.pumpAndSettle();
      expect(find.text('NEARBY STORES'), findsOneWidget);
      await t.ensureVisible(find.text('Moksha Designer Studio'));
      await t.tap(find.text('Moksha Designer Studio'));
      await t.pumpAndSettle();
      final container = ProviderScope.containerOf(
        t.element(find.byType(SearchScreen)),
      );
      expect(
        container
            .read(searchControllerProvider)
            .products
            .every((p) => p.product.store.name == 'Moksha Designer Studio'),
        isTrue,
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await t.tap(find.byType(ProductCard).first);
      await t.pump();
      expect(
        find.text('Product Details: Screen not implemented yet'),
        findsOneWidget,
      );
      expect(find.byType(SearchScreen), findsOneWidget);
      expect(container.read(authRepositoryProvider).currentUser, isNull);
    },
  );

  testWidgets(
    'recent-search header retains original inline Clear all on a phone',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(412, 915);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      await open(t);
      await query(t, 'silk');
      await t.tap(find.byKey(const ValueKey('clear_btn')));
      await t.pumpAndSettle();
      expect(
        t.getCenter(find.text('Clear all')).dy,
        closeTo(t.getCenter(find.text('RECENT SEARCHES')).dy, 1),
      );
      expect(t.getTopLeft(find.text('RECENT SEARCHES')).dx, 38);
      expect(t.getTopRight(find.text('Clear all')).dx, 388);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'filters and sorting use copied sheet; empty state and reset work',
    (t) async {
      await open(t);
      await query(t, 'silk');
      await t.tap(find.text('Filters'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('accordion-sort')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Price: Low to High'));
      await t.tap(find.text('Price: Low to High'));
      await t.pumpAndSettle();
      await t.tap(find.text('Show Results'));
      await t.pumpAndSettle();
      final container = ProviderScope.containerOf(
        t.element(find.byType(SearchScreen)),
      );
      final prices = container
          .read(searchControllerProvider)
          .products
          .map((p) => p.money!.unitMinor)
          .toList();
      expect(prices, [...prices]..sort());
      await query(t, 'no-such-garment-xyz');
      expect(find.text('No products match your search'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Home opens root Search, back retains scroll and original five tabs',
    (t) async {
      await t.pumpWidget(const ProviderScope(child: CustomerApp()));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('debug_explore_home_button')));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      final homeState = t.state(find.byType(HomeScreen));
      final scroll = find
          .descendant(
            of: find.byType(HomeScreen),
            matching: find.byType(SingleChildScrollView),
          )
          .first;
      await t.drag(scroll, const Offset(0, -150));
      await t.pump(const Duration(milliseconds: 500));
      final position = t
          .state<ScrollableState>(
            find
                .descendant(of: scroll, matching: find.byType(Scrollable))
                .first,
          )
          .position;
      final before = position.pixels;
      // Invoke the same callback after scrolling; header may be outside viewport.
      t.widget<HomeScreen>(find.byType(HomeScreen)).onOpenSearch!();
      await t.pumpAndSettle();
      expect(find.byType(SearchScreen), findsOneWidget);
      expect(find.byType(OriginalBottomNavigationBar), findsNothing);
      await t.tap(find.bySemanticsLabel('Go back'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(t.state(find.byType(HomeScreen)), same(homeState));
      expect(position.pixels, closeTo(before, .1));
      expect(find.byType(OriginalBottomNavigationBar), findsOneWidget);
      expect(customerTabs.map((tab) => tab.label), [
        'Home',
        'Categories',
        'Stylist AI',
        'Orders',
        'Account',
      ]);
      expect(
        navigationPreviewRedirect('/search', isDebugBuild: false),
        '/login',
      );
      final container = ProviderScope.containerOf(
        t.element(find.byType(HomeScreen)),
      );
      expect(container.read(authRepositoryProvider).currentUser, isNull);
    },
  );

  testWidgets(
    'original loading and error views retry without a service or session',
    (t) async {
      final home = PendingHomeRepository();
      await t.pumpWidget(
        ProviderScope(
          overrides: [homeRepositoryProvider.overrideWithValue(home)],
          child: const MaterialApp(home: SearchScreen(initialQuery: 'silk')),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      final container = ProviderScope.containerOf(
        t.element(find.byType(SearchScreen)),
      );
      expect(
        container.read(searchControllerProvider).isProductsLoading,
        isTrue,
      );
      expect(find.byType(ProductCard), findsNothing);
      home.first.completeError(StateError('Offline adapter failed for test'));
      await t.pumpAndSettle();
      expect(
        find.text('Unable to load products. Please try again.'),
        findsOneWidget,
      );
      await t.tap(find.text('Try again'));
      await t.pumpAndSettle();
      expect(find.byType(ProductCard), findsWidgets);
      expect(container.read(authRepositoryProvider).currentUser, isNull);
    },
  );

  for (final scenario in [
    (size: const Size(320, 568), scale: 1.5, keyboard: 240.0),
    (size: const Size(412, 915), scale: 2.0, keyboard: 340.0),
    (size: const Size(915, 412), scale: 1.5, keyboard: 180.0),
  ]) {
    testWidgets('Search layout handles text and keyboard: $scenario', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = scenario.size;
      t.view.viewInsets = FakeViewPadding(bottom: scenario.keyboard);
      t.platformDispatcher.textScaleFactorTestValue = scenario.scale;
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetViewInsets);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await open(t);
      expect(t.takeException(), isNull);
      await query(t, 'xyz-no-match');
      expect(find.text('No products match your search'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(find.byKey(const ValueKey('clear_btn')));
      await t.pumpAndSettle();
      expect(find.text('RECENT SEARCHES'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
