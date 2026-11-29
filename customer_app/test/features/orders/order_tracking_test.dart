import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_models.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_list_entry.dart';
import 'package:wearnow_customer/features/orders/domain/models/rider_tracking.dart';
import 'package:wearnow_customer/features/orders/domain/repositories/orders_repository.dart';
import 'package:wearnow_customer/features/orders/presentation/providers/orders_provider.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/order_details_screen.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/order_tracking_screen.dart';

class TestOrders implements OrdersRepository {
  TestOrders(this.entries, {this.fail = false});
  final List<OrderListEntry> entries;
  final bool fail;
  @override
  Future<List<OrderListEntry>> getOrders() async {
    if (fail) throw StateError('Test error');
    return entries;
  }
}

OrderListEntry record({
  bool pickup = false,
  bool cancelled = false,
  bool missing = false,
}) => OrderListEntry(
  id: 'test-order',
  storeId: 'test-store',
  storeName: 'Test Boutique',
  status: cancelled ? OrderListStatus.cancelled : OrderListStatus.preparing,
  statusLabel: cancelled ? 'Cancelled' : 'Preparing',
  items: [],
  fulfillment: pickup
      ? FulfillmentMethod.storePickup
      : FulfillmentMethod.homeDelivery,
  events: missing
      ? []
      : [
          const OrderEventSnapshot(
            id: 'placed',
            label: 'Order Placed',
            state: OrderEventState.completed,
          ),
          const OrderEventSnapshot(
            id: 'confirmed',
            label: 'Confirmed',
            state: OrderEventState.completed,
          ),
          const OrderEventSnapshot(
            id: 'preparing',
            label: 'Preparing',
            state: OrderEventState.current,
          ),
          OrderEventSnapshot(
            id: pickup ? 'ready_for_pickup' : 'out_for_delivery',
            label: pickup ? 'Ready for Pickup' : 'Out for Delivery',
            state: OrderEventState.upcoming,
          ),
          OrderEventSnapshot(
            id: pickup ? 'picked_up' : 'delivered',
            label: pickup ? 'Picked Up' : 'Delivered',
            state: OrderEventState.upcoming,
          ),
        ],
);
Future<void> settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(seconds: 1));
}

Future<ProviderContainer> mount(
  WidgetTester t,
  OrdersRepository repo, {
  String path = '/orders/test-order/tracking',
}) async {
  await t.pumpWidget(
    ProviderScope(
      overrides: [ordersRepositoryProvider.overrideWithValue(repo)],
      child: const CustomerApp(),
    ),
  );
  await settle(t);
  final c = ProviderScope.containerOf(t.element(find.byType(CustomerApp)));
  c.read(appRouterProvider).go(path);
  await settle(t);
  return c;
}

void main() {
  test('future rider contract rejects invalid coordinates and incomplete assignment', () {
    expect(
      () => RiderTrackingSnapshot(orderId: 'a', latitude: 100, longitude: 80),
      throwsArgumentError,
    );
    expect(
      () => RiderTrackingSnapshot(orderId: 'a', latitude: 13),
      throwsArgumentError,
    );
    expect(
      () => RiderTrackingSnapshot(
        orderId: 'a',
        status: RiderTrackingStatus.active,
      ),
      throwsArgumentError,
    );
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final snap = c.read(riderTrackingProvider('test-order'));
    expect(snap.orderId, 'test-order');
    expect(snap.hasLocation, isFalse);
    expect(snap.status, RiderTrackingStatus.unavailable);
  });
  for (final pickup in [false, true]) {
    testWidgets(
      'supplied ${pickup ? 'pickup' : 'delivery'} stages and no fabricated times',
      (t) async {
        final semantics = t.ensureSemantics();

        await mount(t, TestOrders([record(pickup: pickup)]));
        expect(
          find.text(pickup ? 'Store pickup' : 'Live location unavailable'),
          findsOneWidget,
        );
        await t.scrollUntilVisible(
          find.text(pickup ? 'Picked Up' : 'Delivered'),
          200,
        );
        await settle(t);
        expect(
          find.text(pickup ? 'Ready for Pickup' : 'Out for Delivery'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(RegExp('Preparing, current')),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(RegExp('Confirmed, completed')),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            RegExp('${pickup ? 'Picked Up' : 'Delivered'}, upcoming'),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('10:'), findsNothing);
        semantics.dispose();
      },
    );
  }
  testWidgets('cancelled and missing events stay honest', (t) async {
    await mount(t, TestOrders([record(cancelled: true, missing: true)]));
    await t.scrollUntilVisible(find.text('No order events supplied'), 200);
    await settle(t);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.textContaining('No further progress'), findsOneWidget);
    expect(find.text('Delivered'), findsNothing);
  });
  testWidgets('unknown IDs, failed load and retry', (t) async {
    final c = await mount(t, TestOrders([]));
    expect(find.textContaining('Order not found.'), findsOneWidget);
    c.updateOverrides([
      ordersRepositoryProvider.overrideWithValue(TestOrders([], fail: true)),
    ]);
    await settle(t);
    expect(find.text('Tracking unavailable · Retry'), findsOneWidget);
    await t.tap(find.text('Tracking unavailable · Retry'));
    await settle(t);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'Details embeds supplied timeline without a second tracking page',
    (t) async {
      final c = await mount(
        t,
        TestOrders([record()]),
        path: '/orders/test-order',
      );
      expect(find.byType(OrderDetailsScreen), findsOneWidget);
      expect(find.text('Track Order'), findsNothing);
      await t.scrollUntilVisible(find.text('Delivery Timeline'), 200);
      await settle(t);
      expect(find.text('Delivery Timeline'), findsOneWidget);
      expect(find.byType(OrderTrackingScreen), findsNothing);
      expect(c.read(riderTrackingProvider('test-order')).hasLocation, isFalse);
    },
  );
  testWidgets('past order tracking shortcut opens existing Details', (t) async {
    await mount(
      t,
      TestOrders([record(cancelled: true, missing: true)]),
      path: '/orders',
    );
    await t.scrollUntilVisible(find.text('View Details'), 200);
    await settle(t);
    await t.tap(find.text('View Details'));
    await settle(t);
    expect(find.byType(OrderDetailsScreen), findsOneWidget);
    expect(find.text('Track Order'), findsNothing);
    await settle(t);
    expect(find.byType(OrderDetailsScreen), findsOneWidget);
  });
  for (final scale in [1.0, 2.0, 3.0]) {
    testWidgets('320dp tracking at $scale text', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 568);
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await mount(t, TestOrders([record(pickup: true)]));
      await t.scrollUntilVisible(find.text('Picked Up'), 200);
      await settle(t);
      expect(t.takeException(), isNull);
    });
  }
}
