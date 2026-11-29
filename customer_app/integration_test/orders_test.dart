import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/app/navigation/original_bottom_navigation_bar.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/categories/presentation/screens/categories_screen.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/orders/presentation/providers/orders_provider.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/orders_screen.dart';
import 'package:wearnow_customer/features/orders/presentation/widgets/orders_cards.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_list_entry.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Pixel 8 WN_UI Orders tab, samples, filters and branch state', (
    tester,
  ) async {
    var converted = false;
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> shot(String name) async {
      expect(tester.takeException(), isNull);
      ScaffoldMessenger.of(tester.element(find.byType(Scaffold).last))
          .removeCurrentSnackBar();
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

    Finder scroll() => find
        .descendant(
          of: find.byType(OrdersScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    Future<void> reveal(Finder target) async {
      await tester.scrollUntilVisible(target, 120, scrollable: scroll());
      await settle();
    }

    Future<void> top() async {
      tester.state<ScrollableState>(scroll()).position.jumpTo(0);
      await settle();
    }

    entry.main();
    await settle();
    await tester.tap(find.byKey(const Key('debug_explore_home_button')));
    await settle();
    final home = tester.state(find.byType(HomeScreen));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    final savedCart = container.read(cartControllerProvider);
    await tester.tap(find.byKey(const ValueKey('nav-tab-orders')));
    await settle();
    expect(find.byType(OrdersScreen), findsOneWidget);
    expect(find.text('No orders here yet'), findsOneWidget);
    expect(
      tester
          .widget<OriginalBottomNavigationBar>(
            find.byType(OriginalBottomNavigationBar),
          )
          .currentIndex,
      3,
    );
    await shot('01_orders_initial_empty');
    await tester.tap(find.text('Explore Boutiques'));
    await settle();
    expect(tester.state(find.byType(HomeScreen)), same(home));

    // Explicitly opt into the original WN_UI sample fixtures for visual review.
    container.read(appRouterProvider).go('/orders?preview=sample');
    await settle();
    expect(
      find.text('Development preview · sample orders, not purchases'),
      findsOneWidget,
    );
    final snapshotOrders = await container.read(
      ordersEntriesProvider(true).future,
    );
    await tester.runAsync(() async {
      final context = tester.element(find.byType(OrdersScreen));
      final urls = <String>{
        for (final order in snapshotOrders) ...[
          if (order.courier?.avatar != null) order.courier!.avatar!,
          for (final item in order.items)
            if (item.image != null) item.image!,
        ],
      };
      await Future.wait(
        urls.map(
          (url) => precacheImage(
            NetworkImage(url),
            context,
            onError: (_, _) {},
          ).timeout(const Duration(seconds: 15), onTimeout: () {}),
        ),
      );
    });
    await settle();
    await shot('02_orders_sample_all');
    await tester.tap(find.byTooltip('Call courier'));
    await settle();
    expect(find.textContaining('No contact was initiated'), findsOneWidget);
    ScaffoldMessenger.of(tester.element(find.byType(OrdersScreen)))
        .removeCurrentSnackBar();
    await tester.tap(find.byKey(const ValueKey('orders-tab-active')));
    await settle();
    expect(find.byType(WnOrderCard), findsNothing);
    await shot('03_orders_active');
    await tester.tap(find.byKey(const ValueKey('orders-tab-past')));
    await settle();
    expect(find.byType(WnActiveOrderCard), findsNothing);
    await shot('04_orders_past');
    await reveal(find.text('Reorder'));
    await tester.tap(find.text('Reorder'));
    await settle();
    expect(
      find.textContaining('Your saved boutique carts are unchanged'),
      findsOneWidget,
    );
    expect(container.read(cartControllerProvider), same(savedCart));
    ScaffoldMessenger.of(tester.element(find.byType(OrdersScreen)))
        .removeCurrentSnackBar();
    await top();
    await tester.tap(find.byKey(const ValueKey('orders-tab-all')));
    await settle();

    final ordersState = tester.state(find.byType(OrdersScreen));
    await tester.tap(find.byKey(const ValueKey('nav-tab-categories')));
    await settle();
    final categories = tester.state(find.byType(CategoriesScreen));
    await tester.tap(find.byKey(const ValueKey('nav-tab-home')));
    await settle();
    expect(tester.state(find.byType(HomeScreen)), same(home));
    await tester.tap(find.byKey(const ValueKey('nav-tab-orders')));
    await settle();
    expect(tester.state(find.byType(OrdersScreen)), same(ordersState));
    expect(
      tester.state(find.byType(CategoriesScreen, skipOffstage: false)),
      same(categories),
    );
    expect(container.read(ordersTabProvider), OrdersTab.all);

    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await settle();
    await shot('05_orders_large_text');
    await reveal(find.text('Reorder'));
    await shot('06_orders_scrolled');
    final position = tester.state<ScrollableState>(scroll()).position;
    final offset = position.pixels;
    await tester.tap(find.byKey(const ValueKey('nav-tab-home')));
    await settle();
    await tester.tap(find.byKey(const ValueKey('nav-tab-orders')));
    await settle();
    expect(position.pixels, closeTo(offset, .1));
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await settle();
    container.read(appRouterProvider).go('/orders');
    await settle();
    expect(find.text('No orders here yet'), findsOneWidget);
    await shot('07_orders_empty_tab_selected');
    expect(container.read(cartControllerProvider), same(savedCart));
    expect(tester.takeException(), isNull);
  });
}
