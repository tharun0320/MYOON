import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/app/navigation/original_bottom_navigation_bar.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_list_entry.dart';
import 'package:wearnow_customer/features/orders/presentation/providers/orders_provider.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/orders_screen.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/order_details_screen.dart';
import 'package:wearnow_customer/features/orders/presentation/widgets/order_details_sections.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Pixel 8 normal Orders card to historical Details and back', (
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

    Future<void> reveal(Finder target) async {
      await tester.ensureVisible(target);
      await settle();
    }

    Future<void> back() async {
      await tester.tap(find.byTooltip('Back to Orders'));
      await settle();
    }

    entry.main();
    await settle();
    await tester.tap(find.byKey(const Key('debug_explore_home_button')));
    await settle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    await container
        .read(cartControllerProvider.notifier)
        .add('prod-chennai-01', const CartOptions(size: 'M', color: 'Red'));
    await container
        .read(cartControllerProvider.notifier)
        .add('prod-chennai-02', const CartOptions(size: 'M'));
    final cartBefore = container.read(cartControllerProvider);
    await tester.tap(find.byKey(const ValueKey('nav-tab-orders')));
    await settle();
    expect(find.byType(OrdersScreen), findsOneWidget);
    container.read(appRouterProvider).go('/orders?preview=sample');
    await settle();
    final samples = await container.read(ordersEntriesProvider(true).future);
    await tester.runAsync(() async {
      final context = tester.element(find.byType(OrdersScreen));
      final urls = <String>{
        for (final order in samples) ...[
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
    final ordersState = tester.state(find.byType(OrdersScreen));
    final ordersScroll = tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(OrdersScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;
    final savedOffset = ordersScroll.pixels;
    // Normal active card tap, not a direct Details route.
    await tester.tap(find.text('Out for Delivery'));
    await settle();
    expect(find.byType(OrderDetailsScreen), findsOneWidget);
    expect(find.text('Sample order #WN-89241'), findsOneWidget);
    expect(find.text('Vogue Studio SoHo'), findsOneWidget);
    expect(find.text('Color: Charcoal Black · Size: M'), findsOneWidget);
    await shot('01_details_header_boutique');
    await reveal(find.byType(OrderDetailsItems));
    await shot('02_historical_products');
    await reveal(find.byKey(const Key('order-details-payment-status')));
    await shot('03_fulfillment_payment');
    await reveal(find.byType(OrderDetailsSummary));
    await shot('04_recorded_summary');
    await reveal(find.byType(OrderEventsTimeline));
    await shot('05_sample_timeline');
    expect(find.text('Est. 10:45 AM'), findsOneWidget);
    await tester.tap(find.byTooltip('Call courier'));
    await settle();
    expect(find.textContaining('No contact was initiated'), findsOneWidget);
    ScaffoldMessenger.of(tester.element(find.byType(OrderDetailsScreen)))
        .removeCurrentSnackBar();
    await back();
    expect(tester.state(find.byType(OrdersScreen)), same(ordersState));
    expect(ordersScroll.pixels, closeTo(savedOffset, .1));
    expect(container.read(ordersTabProvider), OrdersTab.all);
    expect(
      tester
          .widget<OriginalBottomNavigationBar>(
            find.byType(OriginalBottomNavigationBar),
          )
          .currentIndex,
      3,
    );
    await tester.tap(find.byKey(const ValueKey('orders-tab-past')));
    await settle();
    await tester.tap(find.text('Sole Vault Tribeca'));
    await settle();
    expect(find.text('Sample order #WN-78190'), findsOneWidget);
    expect(find.text('Payment status not supplied'), findsOneWidget);
    expect(find.text('No order events supplied'), findsOneWidget);
    await shot('06_past_order_details');
    await back();
    expect(container.read(ordersTabProvider), OrdersTab.past);
    container
        .read(appRouterProvider)
        .push('/orders/missing-record?preview=sample');
    await settle();
    expect(find.text('Order not found'), findsOneWidget);
    await shot('07_order_not_found');
    await back();
    await tester.tap(find.byKey(const ValueKey('orders-tab-all')));
    await settle();
    await tester.tap(find.text('Out for Delivery'));
    await settle();
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await settle();
    await shot('08_details_large_text');
    await reveal(find.byType(OrderEventsTimeline));
    await shot('09_timeline_large_text');
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await settle();
    await back();
    expect(container.read(cartControllerProvider), same(cartBefore));
    expect(container.read(authRepositoryProvider).currentUser, isNull);
    expect(tester.takeException(), isNull);
  });
}
