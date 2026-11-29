import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/app/navigation/original_bottom_navigation_bar.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/auth/domain/repositories/auth_repository.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/categories/presentation/screens/categories_screen.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/orders/data/fixtures/wn_ui_orders_fixture.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_list_entry.dart';
import 'package:wearnow_customer/features/orders/domain/repositories/orders_repository.dart';
import 'package:wearnow_customer/features/orders/presentation/providers/orders_provider.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/orders_screen.dart';
import 'package:wearnow_customer/features/orders/presentation/widgets/orders_cards.dart';
import 'package:wearnow_customer/features/orders/presentation/widgets/orders_components.dart';

class _Repository implements OrdersRepository {
  _Repository(this.orders);
  final List<OrderListEntry> orders;
  @override
  Future<List<OrderListEntry>> getOrders() async => orders;
}

class _PendingRepository implements OrdersRepository {
  final result = Completer<List<OrderListEntry>>();
  @override
  Future<List<OrderListEntry>> getOrders() => result.future;
}

void main() {
  late List<OrderListEntry> samples;
  setUpAll(
    () async => samples = await const WnUiSampleOrdersRepository().getOrders(),
  );

  Future<void> mount(
    WidgetTester tester, {
    List<OrderListEntry>? data,
    double scale = 1,
    OrdersRepository? repository,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sampleOrdersRepositoryProvider.overrideWithValue(
            repository ?? _Repository(data ?? samples),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.development,
          home: MediaQuery(
            data: MediaQueryData(
              size: tester.view.physicalSize / tester.view.devicePixelRatio,
              textScaler: TextScaler.linear(scale),
              disableAnimations: true,
            ),
            child: const OrdersScreen(previewSamples: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> reveal(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(
      target,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  test('WN_UI original sample snapshots remain labeled and unconverted', () {
    expect(samples.map((order) => order.id), ['WN-89241', 'WN-78190']);
    expect(samples.every((order) => order.isSample), isTrue);
    expect(samples.first.courier!.name, 'Marcus Vance');
    expect(samples.first.estimatedDelivery, '25 - 35 mins');
    expect(samples.last.total!.currency, 'USD');
    expect(ordersMoneyLabel(samples.last.total!), '\$165.00');
    expect(samples.every((order) => order.paymentStatus == null), isTrue);
    expect(
      samples.every(
        (order) => order.items.every((item) => item.storeId == order.storeId),
      ),
      isTrue,
    );
  });
  test('default repository has no customer orders', () async {
    expect(await const EmptyOrdersRepository().getOrders(), isEmpty);
  });
  test('source all, active and past filters preserve status priority', () {
    final all = OrdersProjection(samples.reversed.toList(), OrdersTab.all);
    expect((all.allCount, all.activeCount, all.pastCount), (2, 1, 1));
    expect(all.active.single.id, 'WN-89241');
    expect(all.past.single.id, 'WN-78190');
    expect(OrdersProjection(samples, OrdersTab.active).past, isEmpty);
    expect(OrdersProjection(samples, OrdersTab.past).active, isEmpty);
    expect(
      OrderListStatus.confirmed.priority,
      lessThan(OrderListStatus.outForDelivery.priority),
    );
    expect(OrderListStatus.cancelled.isPast, isTrue);
    expect(OrderListStatus.unknown.progressStep, isNull);
  });

  testWidgets(
    'original component structure, card information and sample labeling',
    (tester) async {
      await mount(tester);
      expect(find.text('My Orders'), findsOneWidget);
      expect(
        find.text('Development preview · sample orders, not purchases'),
        findsOneWidget,
      );
      expect(find.text('All (2)'), findsOneWidget);
      expect(find.text('Active (1)'), findsOneWidget);
      expect(find.text('Past (1)'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('active-order-WN-89241')),
        findsOneWidget,
      );
      expect(find.text('In Transit'), findsOneWidget);
      expect(find.textContaining('Sample order #WN-89241'), findsOneWidget);
      expect(find.text('View Details'), findsWidgets);
      await reveal(tester, find.byKey(const ValueKey('order-action-WN-78190')));
      expect(find.text('Sole Vault Tribeca'), findsOneWidget);
      expect(
        find.text('Sample order #WN-78190 · Aug 21, 2026'),
        findsOneWidget,
      );
      expect(find.text('Delivered'), findsOneWidget);
      expect(find.text('Retro High-Top Leather Sneakers'), findsOneWidget);
      expect(
        find.text('Size: US 10 · Color: Crimson Red / White · Qty: 1'),
        findsOneWidget,
      );
      expect(find.text('Total payable'), findsWidgets);
      expect(find.text('\$165.00'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('order-action-WN-78190')),
        findsOneWidget,
      );
      expect(find.byType(OrderSnapshotImage), findsWidgets);
    },
  );

  testWidgets(
    'long order references and dates wrap cleanly without splitting mid-date',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final longRefOrder = OrderListEntry(
        id: 'MY-PREVIEW-LONG-REFERENCE-2026-0099',
        storeId: samples.last.storeId,
        storeName: 'MYOON Sample Boutique',
        status: OrderListStatus.confirmed,
        statusLabel: 'Confirmed',
        dateLabel: '9 Nov 2026 · 10:00 AM',
        items: const [
          OrderListItem(
            productId: 'preview-dress',
            storeId: 'store-2',
            name: 'Sample Blue Kurta',
            image: 'assets/images/products/kurta_blue.jpg',
            size: 'M',
            color: 'Blue',
            quantity: 1,
          ),
        ],
        fulfillment: samples.last.fulfillment,
        isSample: true,
        total: samples.last.total,
      );
      await mount(tester, data: [longRefOrder]);
      expect(
        find.text('Sample order #MY-PREVIEW-LONG-REFERENCE-2026-0099'),
        findsOneWidget,
      );
      expect(find.text('9 Nov 2026 · 10:00 AM'), findsOneWidget);
      expect(find.text('Sample Blue Kurta'), findsOneWidget);
      expect(find.text('Size: M · Color: Blue · Qty: 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'debug preview controls stay unavailable in normal authenticated customer mode',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_ConnectedAuth()),
          ],
          child: MaterialApp(
            theme: AppTheme.development,
            home: const OrdersScreen(previewSamples: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Preview order success'), findsNothing);
      expect(
        find.text('Development preview · sample orders, not purchases'),
        findsNothing,
      );
      expect(find.text('No orders here yet'), findsOneWidget);
    },
  );

  testWidgets('source tabs filter active banner and past cards', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.byKey(const ValueKey('orders-tab-active')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('active-order-WN-89241')), findsOneWidget);
    expect(find.byType(WnOrderCard), findsOneWidget);
    expect(find.text('YOUR ORDERS'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('orders-tab-past')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('active-order-WN-89241')), findsNothing);
    expect(find.byType(WnOrderCard), findsOneWidget);
  });

  for (final (tab, label) in [
    (OrdersTab.all, 'No orders here yet'),
    (OrdersTab.active, 'No active orders yet'),
    (OrdersTab.past, 'No past orders yet'),
  ]) {
    testWidgets('WN_UI empty state for ${tab.name}', (tester) async {
      await mount(tester, data: []);
      await tester.tap(find.byKey(ValueKey('orders-tab-${tab.name}')));
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget);
      expect(
        find.text('Discover boutiques and styles from across India.'),
        findsOneWidget,
      );
      expect(find.text('Explore Boutiques'), findsOneWidget);
    });
  }

  testWidgets('loading skeleton and recoverable repository error', (
    tester,
  ) async {
    final repository = _PendingRepository();
    await mount(tester, repository: repository);
    expect(find.byType(OrdersLoadingSkeleton), findsOneWidget);
    repository.result.completeError(StateError('Test lookup failure'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Orders could not be loaded'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('Orders exposes details without courier or reorder mutations', (
    tester,
  ) async {
    await mount(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(OrdersScreen)),
    );
    final cart = container.read(cartControllerProvider);
    expect(find.byTooltip('Call courier'), findsNothing);
    expect(find.text('Reorder'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('orders-tab-past')));
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const ValueKey('order-action-WN-78190')));
    expect(find.text('View Details'), findsOneWidget);
    expect(container.read(cartControllerProvider), same(cart));
    expect(container.read(authRepositoryProvider).currentUser, isNull);
  });

  testWidgets(
    'Orders branch selects existing tab and retains Home, Categories and scroll',
    (tester) async {
      final longList = [
        for (var i = 0; i < 8; i++)
          OrderListEntry(
            id: 'test-order-$i',
            storeId: samples.last.storeId,
            storeName: samples.last.storeName,
            status: samples.last.status,
            statusLabel: samples.last.statusLabel,
            items: samples.last.items,
            fulfillment: samples.last.fulfillment,
            isSample: true,
            total: samples.last.total,
          ),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sampleOrdersRepositoryProvider.overrideWithValue(
              _Repository(longList),
            ),
          ],
          child: const CustomerApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('debug_explore_home_button')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final home = tester.state(find.byType(HomeScreen));
      final bar = tester.element(find.byType(OriginalBottomNavigationBar));
      await tester.tap(find.byKey(const ValueKey('nav-tab-categories')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final categories = tester.state(find.byType(CategoriesScreen));
      await tester.tap(find.byKey(const ValueKey('nav-tab-orders')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(OrdersScreen), findsOneWidget);
      expect(
        tester
            .widget<OriginalBottomNavigationBar>(
              find.byType(OriginalBottomNavigationBar),
            )
            .currentIndex,
        3,
      );
      await tester.tap(find.text('Explore Boutiques'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.state(find.byType(HomeScreen)), same(home));
      await tester.tap(find.byKey(const ValueKey('nav-tab-orders')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(OrdersScreen)),
      );
      container.read(appRouterProvider).go('/orders?preview=sample');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final ordersState = tester.state(find.byType(OrdersScreen));
      final scroll = find
          .descendant(
            of: find.byType(OrdersScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.drag(scroll, const Offset(0, -400));
      await tester.pump(const Duration(milliseconds: 500));
      final position = tester.state<ScrollableState>(scroll).position;
      final offset = position.pixels;
      expect(offset, greaterThan(0));
      for (final id in ['home', 'categories', 'orders']) {
        await tester.tap(find.byKey(ValueKey('nav-tab-$id')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
      }
      expect(tester.state(find.byType(OrdersScreen)), same(ordersState));
      expect(position.pixels, closeTo(offset, .1));
      expect(
        tester.state(find.byType(HomeScreen, skipOffstage: false)),
        same(home),
      );
      expect(
        tester.state(find.byType(CategoriesScreen, skipOffstage: false)),
        same(categories),
      );
      expect(
        tester.element(find.byType(OriginalBottomNavigationBar)),
        same(bar),
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in [
    const Size(320, 580),
    const Size(412, 915),
    const Size(800, 600),
  ]) {
    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets('Orders responsive at $size and $scale text', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await mount(tester, scale: scale);
        await reveal(
          tester,
          find.byKey(const ValueKey('order-action-WN-78190')),
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}

class _ConnectedAuth extends ConnectedAuthRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
