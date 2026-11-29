import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/navigation/original_bottom_navigation_bar.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/core/widgets/app_search_bar.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/main.dart' as entry;

/// Myoon bottom navigation and Home journey: five tabs, Search/Cart/store
/// access, system back and larger text. Preview data only.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Myoon tabs, Home entry points, back and text scale', (
    tester,
  ) async {
    var converted = false;
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      await Future<void>.delayed(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> shot(String name) async {
      expect(tester.takeException(), isNull, reason: name);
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

    // Top match: the debug entry pushes Home over Login, so the base URI stays
    // /login while Home is the visible branch.
    String path() =>
        container(tester)
            .read(appRouterProvider)
            .routerDelegate
            .currentConfiguration
            .last
            .matchedLocation;
    int selected() => tester
        .widget<OriginalBottomNavigationBar>(
          find.byType(OriginalBottomNavigationBar),
        )
        .currentIndex;

    entry.main();
    await settle();
    await tester.tap(find.byKey(const Key('debug_explore_home_button')));
    await settle();
    await settle();
    await shot('01_home');

    for (final (i, id, route) in [
      (1, 'categories', '/categories'),
      (2, 'ai', '/stylist'),
      (3, 'orders', '/orders'),
      (4, 'account', '/account'),
      (0, 'home', '/home'),
    ]) {
      await tester.tap(find.byKey(ValueKey('nav-tab-$id')));
      await settle();
      expect(selected(), i, reason: id);
      expect(path(), route);
      await shot('02_tab_$id');
    }

    // Search from the Home bar, then Android back returns to Home.
    await tester.tap(
      find.descendant(
        of: find.byType(HomeScreen),
        matching: find.byType(AppSearchBar),
      ),
    );
    await settle();
    expect(path(), '/search');
    await shot('03_search_from_home');
    await binding.handlePopRoute();
    await settle();
    expect(path(), '/home');
    expect(selected(), 0);

    // Cart from the Home header.
    await tester.tap(
      find
          .descendant(
            of: find.byType(HomeScreen),
            matching: find.byIcon(LucideIcons.shoppingCart),
          )
          .first,
    );
    await settle();
    expect(path(), '/cart');
    await shot('04_cart_from_home');
    await binding.handlePopRoute();
    await settle();
    expect(path(), '/home');

    // Existing in-memory notification inbox; no notification delivery backend.
    await tester.tap(
      find
          .descendant(
            of: find.byType(HomeScreen),
            matching: find.byIcon(LucideIcons.bell),
          )
          .first,
    );
    await settle();
    expect(path(), '/notifications');
    await shot('04_notifications_from_home');
    await binding.handlePopRoute();
    await settle();
    expect(path(), '/home');

    // Store card opens Store Details; back restores Home.
    final store = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('store-card-'),
    );
    await tester.ensureVisible(store.first);
    await settle();
    await tester.tap(store.first);
    await settle();
    expect(path(), startsWith('/store'));
    await shot('05_store_from_home');
    await binding.handlePopRoute();
    await settle();
    expect(path(), '/home');

    // A tab root keeps the debug Login entry beneath it, so system back has a
    // route to pop rather than closing the app. Recorded, not pressed.
    await tester.tap(find.byKey(const ValueKey('nav-tab-orders')));
    await settle();
    debugPrint(
      'MYOON_NAV orders root canPop='
      '${container(tester).read(appRouterProvider).canPop()}',
    );
    await shot('06_orders_tab');

    container(tester).read(appRouterProvider).go('/home');
    await settle();
    for (final scale in [1.3, 1.5]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await settle();
      await shot('07_home_text_${scale.toString().replaceAll('.', '_')}x');
    }
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await settle();
  });
}

ProviderContainer container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(CustomerApp)));
