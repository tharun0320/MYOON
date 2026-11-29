import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/app/navigation/navigation_access.dart';
import 'package:wearnow_customer/core/commerce/commerce_models.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_models.dart';
import 'package:wearnow_customer/features/orders/data/fixtures/wn_ui_orders_fixture.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_list_entry.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_details_amounts.dart';
import 'package:wearnow_customer/features/orders/domain/repositories/orders_repository.dart';
import 'package:wearnow_customer/features/orders/presentation/providers/orders_provider.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/orders_screen.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/order_details_screen.dart';
import 'package:wearnow_customer/features/orders/presentation/widgets/order_details_sections.dart';

class _DetailsRepository implements OrdersRepository {
  _DetailsRepository(this.records);
  final List<OrderListEntry> records;
  int calls = 0;
  bool fail = false;
  Completer<List<OrderListEntry>>? pending;
  @override
  Future<List<OrderListEntry>> getOrders() async {
    calls++;
    if (pending != null) return pending!.future;
    if (fail) throw StateError('Test order lookup failure');
    return records;
  }
}

void main() {
  late List<OrderListEntry> samples;
  setUpAll(
    () async => samples = await const WnUiSampleOrdersRepository().getOrders(),
  );

  OrderListEntry historical({
    FulfillmentMethod fulfillment = FulfillmentMethod.homeDelivery,
  }) => OrderListEntry(
    id: 'test-historical-record',
    storeId: 'test-boutique',
    storeName: 'Snapshot Boutique',
    status: OrderListStatus.delivered,
    statusLabel: 'Delivered',
    dateLabel: 'Supplied order date',
    fulfillment: fulfillment,
    storeAddress: 'Supplied pickup address',
    deliveryAddress: const DeliveryAddress(
      name: 'Supplied recipient',
      line1: 'Supplied delivery address',
      city: 'Chennai',
    ),
    paymentMethod: CheckoutPaymentMethod.online,
    paymentStatus: 'Awaiting payment',
    total: const Money(currency: 'INR', unitMinor: 23500),
    charges: const HistoricalOrderCharges(
      fulfillmentFee: Money(currency: 'INR', unitMinor: 100),
      tax: Money(currency: 'INR', unitMinor: 20),
      otherCharges: Money(currency: 'INR', unitMinor: 0),
      discount: Money(currency: 'INR', unitMinor: 20),
    ),
    items: const [
      OrderListItem(
        productId: 'snapshot-product',
        storeId: 'test-boutique',
        name: 'Historical silk shirt',
        quantity: 2,
        size: 'L',
        color: 'Indigo',
        unitPrice: Money(currency: 'INR', unitMinor: 12345),
        recordedLineTotal: Money(currency: 'INR', unitMinor: 23400),
      ),
    ],
  );

  Future<GoRouter> mount(
    WidgetTester tester, {
    OrdersRepository? repository,
    String id = 'WN-89241',
    double scale = 1,
  }) async {
    final router = GoRouter(
      initialLocation: '/orders/$id',
      routes: [
        GoRoute(
          path: '/orders/:id',
          builder: (_, state) => OrderDetailsScreen(
            orderId: state.pathParameters['id']!,
            previewSamples: true,
          ),
        ),
        GoRoute(
          path: '/orders',
          builder: (_, _) => const Scaffold(body: Text('Orders fallback')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sampleOrdersRepositoryProvider.overrideWithValue(
            repository ?? _DetailsRepository(samples),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.development,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: true,
            ),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return router;
  }

  Future<void> reveal(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
  }

  test('detail lookup reuses the exact My Orders snapshot and one repository fetch', () async {
    final repository = _DetailsRepository(samples);
    final container = ProviderContainer(
      overrides: [sampleOrdersRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    final list = container.listen(ordersEntriesProvider(true), (_, _) {});
    final detail = container.listen(
      orderDetailsProvider((id: 'WN-89241', sample: true)),
      (_, _) {},
    );
    addTearDown(list.close);
    addTearDown(detail.close);
    final entry = await container.read(
      orderDetailsProvider((id: 'WN-89241', sample: true)).future,
    );
    expect(entry, same(samples.first));
    expect(repository.calls, 1);
  });
  test(
    'historical unit, explicit line snapshots, quantity and totals stay exact',
    () {
      final record = historical();
      final amounts = OrderDetailsAmounts.fromOrder(record);
      expect(record.items.single.unitPrice!.unitMinor, 12345);
      expect(record.items.single.lineTotal!.unitMinor, 23400);
      expect(amounts.subtotal!.unitMinor, 23400);
      expect(amounts.recordedTotal!.unitMinor, 23500);
      expect(amounts.charges!.fulfillmentFee!.unitMinor, 100);
      expect(record.paymentStatus, 'Awaiting payment');
      expect(record.status, OrderListStatus.delivered);
    },
  );
  test(
    'source timeline is sample-only and never completes the estimated delivery',
    () {
      expect(samples.first.isSample, isTrue);
      expect(samples.first.events.length, 5);
      expect(samples.first.events.last.state, OrderEventState.upcoming);
      expect(samples.first.events.last.timeLabel, 'Est. 10:45 AM');
      expect(samples.last.events, isEmpty);
      expect(samples.first.deliveryAddress, isNull);
      expect(samples.first.paymentMethod, isNull);
      expect(samples.first.paymentStatus, isNull);
    },
  );
  test('release/profile deny details URLs including sample IDs', () {
    expect(
      navigationPreviewRedirect('/orders/WN-89241', isDebugBuild: false),
      '/login',
    );
    expect(
      navigationPreviewRedirect('/orders/WN-89241', isDebugBuild: true),
      isNull,
    );
  });

  testWidgets(
    'supplied identity, boutique, historical products and sample labels',
    (tester) async {
      await mount(tester);
      expect(find.text('Order Details'), findsOneWidget);
      expect(find.text('Sample order #WN-89241'), findsOneWidget);
      expect(find.text('Vogue Studio SoHo'), findsOneWidget);
      expect(find.text('DEVELOPMENT PREVIEW · SAMPLE ORDER'), findsOneWidget);
      expect(find.text('Color: Charcoal Black · Size: M'), findsOneWidget);
      expect(find.text('Color: Warm Beige · Size: 32'), findsOneWidget);
      expect(find.text('\$245.00 each'), findsOneWidget);
      expect(find.text('Line total · \$175.00'), findsOneWidget);
      expect(find.text('Quantity: 1'), findsNWidgets(2));
      expect(find.text('Delivery address not supplied'), findsOneWidget);
      await reveal(tester, find.byType(OrderDetailsSummary));
      expect(find.text('Payment method not supplied'), findsOneWidget);
      expect(find.text('Payment status not supplied'), findsOneWidget);
      expect(find.text('Total payable'), findsOneWidget);
      expect(find.text('\$420.00'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'pickup address and separate payment status use supplied records',
    (tester) async {
      final record = historical(fulfillment: FulfillmentMethod.storePickup);
      await mount(
        tester,
        repository: _DetailsRepository([record]),
        id: record.id,
      );
      expect(find.text('Store Pickup'), findsOneWidget);
      expect(find.text('Supplied pickup address'), findsNWidgets(2));
      expect(find.text('Color: Indigo · Size: L'), findsOneWidget);
      expect(find.text('Quantity: 2'), findsOneWidget);
      expect(find.text('₹123.45 each'), findsOneWidget);
      expect(find.text('Line total · ₹234'), findsOneWidget);
      expect(find.text('Awaiting payment'), findsOneWidget);
      expect(find.text('Paid'), findsNothing);
      await reveal(tester, find.byType(OrderDetailsSummary));
      expect(find.text('Pickup fee'), findsOneWidget);
      expect(find.text('₹235'), findsOneWidget);
      expect(find.text('No order events supplied'), findsOneWidget);
    },
  );
  testWidgets(
    'provided delivery address is distinct from the boutique address',
    (tester) async {
      final record = historical();
      await mount(
        tester,
        repository: _DetailsRepository([record]),
        id: record.id,
      );
      expect(
        find.text('Supplied recipient, Supplied delivery address, Chennai'),
        findsOneWidget,
      );
      expect(find.text('Supplied pickup address'), findsOneWidget);
      expect(find.text('Home Delivery'), findsOneWidget);
    },
  );
  testWidgets(
    'missing optional product, fulfillment, payment and timeline information',
    (tester) async {
      final record = OrderListEntry(
        id: 'missing-fields',
        storeId: 'test-store',
        storeName: 'Test store',
        status: OrderListStatus.unknown,
        statusLabel: 'Status not supplied',
        items: const [],
        fulfillment: FulfillmentMethod.storePickup,
      );
      await mount(
        tester,
        repository: _DetailsRepository([record]),
        id: record.id,
      );
      expect(find.text('Order date not supplied'), findsOneWidget);
      expect(find.text('Product details not supplied'), findsOneWidget);
      expect(find.text('Pickup address not supplied'), findsOneWidget);
      await reveal(tester, find.byType(OrderEventsTimeline));
      expect(find.text('No order events supplied'), findsOneWidget);
      expect(find.text('Payment status not supplied'), findsOneWidget);
      expect(find.text('Order Placed'), findsNothing);
    },
  );
  testWidgets(
    'loading, retryable error and not-found states keep navigation available',
    (tester) async {
      final repository = _DetailsRepository(samples)
        ..pending = Completer<List<OrderListEntry>>();
      await mount(tester, repository: repository);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byTooltip('Back to Orders'), findsOneWidget);
      repository.pending!.completeError(StateError('Test failure'));
      await tester.pumpAndSettle();
      expect(find.text('Order details could not be loaded'), findsOneWidget);
      repository.pending = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Sample order #WN-89241'), findsOneWidget);
    },
  );
  testWidgets('unknown order ID has a proper not-found state', (tester) async {
    await mount(tester, id: 'does-not-exist');
    expect(find.byKey(const Key('order-details-not-found')), findsOneWidget);
    expect(find.text('Order not found'), findsOneWidget);
    await tester.tap(find.text('Back to Orders'));
    await tester.pumpAndSettle();
    expect(find.text('Orders fallback'), findsOneWidget);
  });

  testWidgets(
    'normal card tap and back preserve Orders filter, scroll, Cart and auth',
    (tester) async {
      final records = [
        for (var i = 0; i < 8; i++)
          OrderListEntry(
            id: 'test-history-$i',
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
              _DetailsRepository(records),
            ),
          ],
          child: const CustomerApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('debug_explore_home_button')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(CustomerApp)),
      );
      await tester.runAsync(() async {
        await container
            .read(cartControllerProvider.notifier)
            .add('prod-chennai-01', const CartOptions(size: 'M', color: 'Red'));
        await container
            .read(cartControllerProvider.notifier)
            .add('prod-chennai-02', const CartOptions(size: 'M'));
      });
      container.read(appRouterProvider).go('/orders?preview=sample');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.byKey(const ValueKey('orders-tab-past')));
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
      await tester.pump(const Duration(milliseconds: 400));
      final position = tester.state<ScrollableState>(scroll).position;
      final offset = position.pixels;
      expect(offset, greaterThan(0));
      final cart = container.read(cartControllerProvider);
      final target = find.byKey(const ValueKey('order-test-history-2'));
      await tester.ensureVisible(target);
      await tester.pump(const Duration(milliseconds: 400));
      final savedOffset = position.pixels;
      await tester.tap(
        find.descendant(of: target, matching: find.text('Sole Vault Tribeca')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(OrderDetailsScreen), findsOneWidget);
      expect(find.text('Sample order #test-history-2'), findsOneWidget);
      await tester.tap(find.byTooltip('Back to Orders'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.state(find.byType(OrdersScreen)), same(ordersState));
      expect(position.pixels, closeTo(savedOffset, .1));
      expect(container.read(ordersTabProvider), OrdersTab.past);
      expect(container.read(cartControllerProvider), same(cart));
      expect(cart.stores.length, 2);
      expect(container.read(authRepositoryProvider).currentUser, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in [
    const Size(320, 580),
    const Size(412, 915),
    const Size(800, 600),
  ]) {
    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets('Order Details fits $size at $scale text', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await mount(tester, scale: scale);
        await reveal(tester, find.byType(OrderEventsTimeline));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
