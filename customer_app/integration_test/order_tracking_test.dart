import 'package:flutter/widgets.dart';
import 'package:wearnow_customer/features/orders/data/fixtures/wn_ui_orders_fixture.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_list_entry.dart';
import 'package:wearnow_customer/features/orders/domain/repositories/orders_repository.dart';
import 'package:wearnow_customer/features/orders/presentation/providers/orders_provider.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_models.dart';

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';

import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Order tracking delivery, pickup and missing order', (
    tester,
  ) async {
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 500));
    }

    var converted = false;
    Future<void> shot(String name) async {
      expect(tester.takeException(), isNull);
      if (!converted) {
        await binding.convertFlutterSurfaceToImage();
        converted = true;
      }
      await binding.reassembleApplication();
      await tester.pump(const Duration(milliseconds: 350));
      final timer = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => binding.scheduleFrame(),
      );
      try {
        await binding.takeScreenshot(name);
      } finally {
        timer.cancel();
      }
    }

    entry.main();
    await settle();
    final samples = await const WnUiSampleOrdersRepository().getOrders();
    final pickup = OrderListEntry(
      id: 'DEV-PICKUP',
      storeId: 'dev-pickup',
      storeName: 'Development pickup fixture',
      status: OrderListStatus.preparing,
      statusLabel: 'Preparing',
      items: [],
      fulfillment: FulfillmentMethod.storePickup,
      isSample: true,
      events: const [
        OrderEventSnapshot(
          id: 'placed',
          label: 'Order Placed',
          state: OrderEventState.completed,
        ),
        OrderEventSnapshot(
          id: 'confirmed',
          label: 'Confirmed',
          state: OrderEventState.completed,
        ),
        OrderEventSnapshot(
          id: 'preparing',
          label: 'Preparing',
          state: OrderEventState.current,
        ),
        OrderEventSnapshot(
          id: 'ready_for_pickup',
          label: 'Ready for Pickup',
          state: OrderEventState.upcoming,
        ),
        OrderEventSnapshot(
          id: 'picked_up',
          label: 'Picked Up',
          state: OrderEventState.upcoming,
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('tracking-test-scope'),
        overrides: [
          sampleOrdersRepositoryProvider.overrideWithValue(
            _TrackingFixtures([...samples]),
          ),
        ],
        child: const CustomerApp(),
      ),
    );
    await settle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CustomerApp)),
    );
    final router = container.read(appRouterProvider);
    router.go('/orders?preview=sample');
    await settle();
    await tester.tap(find.text('Out for Delivery'));
    await settle();
    await tester.tap(find.text('Track Order'));
    await settle();
    await shot('01_delivery_tracking');
    await tester.scrollUntilVisible(find.text('Delivered'), 200);
    await settle();
    await shot('02_delivery_timeline');
    await tester.tap(find.byTooltip('Back to Order Details'));
    await settle();
    expect(find.text('Track Order'), findsOneWidget);
    (container.read(sampleOrdersRepositoryProvider) as _TrackingFixtures).orders
        .add(pickup);
    container.invalidate(ordersEntriesProvider(true));
    await settle();
    router.go('/orders/DEV-PICKUP?preview=sample');
    await settle();
    await tester.tap(find.text('Track Order'));
    await settle();
    await shot('03_pickup_tracking');
    await tester.scrollUntilVisible(find.text('Picked Up'), 200);
    await settle();
    await shot('04_pickup_timeline');
    router.go('/orders/no-such-order/tracking');
    await settle();
    expect(find.textContaining('Order not found.'), findsOneWidget);
    await shot('05_missing_order');
    expect(container.read(authRepositoryProvider).currentUser, isNull);
  });
}

class _TrackingFixtures implements OrdersRepository {
  const _TrackingFixtures(this.orders);
  final List<OrderListEntry> orders;
  @override
  Future<List<OrderListEntry>> getOrders() async => orders;
}
