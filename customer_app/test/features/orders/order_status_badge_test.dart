import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_models.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_list_entry.dart';
import 'package:wearnow_customer/features/orders/presentation/widgets/order_details_sections.dart';
import 'package:wearnow_customer/features/orders/presentation/widgets/order_status_badge.dart';

void main() {
  group('OrderStatusBadge and OrderStatusStyle', () {
    test('all order statuses have exact specified brand/status colors and icons', () {
      // 1. Placed
      expect(OrderStatusStyle.placed.color, const Color(0xFF433B88));
      expect(OrderStatusStyle.placed.backgroundColor, const Color(0xFFEDEBFA));
      expect(OrderStatusStyle.placed.icon, LucideIcons.clipboardList);

      // 2. Confirmed
      expect(OrderStatusStyle.confirmed.color, const Color(0xFF18733D));
      expect(OrderStatusStyle.confirmed.backgroundColor, const Color(0xFFE5F4E8));
      expect(OrderStatusStyle.confirmed.icon, LucideIcons.circleCheck);

      // 3. Packing
      expect(OrderStatusStyle.packing.color, const Color(0xFF995800));
      expect(OrderStatusStyle.packing.backgroundColor, const Color(0xFFFFF1D6));
      expect(OrderStatusStyle.packing.icon, LucideIcons.package);

      // 4. Ready for Delivery
      expect(OrderStatusStyle.readyForDelivery.color, const Color(0xFF087C7C));
      expect(OrderStatusStyle.readyForDelivery.backgroundColor, const Color(0xFFDEF5F3));
      expect(OrderStatusStyle.readyForDelivery.icon, LucideIcons.packageCheck);

      // 5. Out for Delivery
      expect(OrderStatusStyle.outForDelivery.color, const Color(0xFF235DA6));
      expect(OrderStatusStyle.outForDelivery.backgroundColor, const Color(0xFFE5F0FD));
      expect(OrderStatusStyle.outForDelivery.icon, LucideIcons.truck);

      // 6. Delivered
      expect(OrderStatusStyle.delivered.color, const Color(0xFF116B49));
      expect(OrderStatusStyle.delivered.backgroundColor, const Color(0xFFDDF3E8));
      expect(OrderStatusStyle.delivered.icon, LucideIcons.circleCheck);

      // 7. Cancelled
      expect(OrderStatusStyle.cancelled.color, const Color(0xFFB42332));
      expect(OrderStatusStyle.cancelled.backgroundColor, const Color(0xFFFBE7E7));
      expect(OrderStatusStyle.cancelled.icon, LucideIcons.circleX);

      // 8. Cancellation Requested
      expect(OrderStatusStyle.cancellationRequested.color, const Color(0xFF995800));
      expect(OrderStatusStyle.cancellationRequested.backgroundColor, const Color(0xFFFFF1D6));
      expect(OrderStatusStyle.cancellationRequested.icon, LucideIcons.circleAlert);
    });

    test('AppColors defines matching status tokens', () {
      expect(AppColors.orderPlaced, const Color(0xFF433B88));
      expect(AppColors.orderPlacedBg, const Color(0xFFEDEBFA));
      expect(AppColors.orderConfirmed, const Color(0xFF18733D));
      expect(AppColors.orderConfirmedBg, const Color(0xFFE5F4E8));
      expect(AppColors.orderPacking, const Color(0xFF995800));
      expect(AppColors.orderPackingBg, const Color(0xFFFFF1D6));
      expect(AppColors.orderReadyForDelivery, const Color(0xFF087C7C));
      expect(AppColors.orderReadyForDeliveryBg, const Color(0xFFDEF5F3));
      expect(AppColors.orderOutForDelivery, const Color(0xFF235DA6));
      expect(AppColors.orderOutForDeliveryBg, const Color(0xFFE5F0FD));
      expect(AppColors.orderDelivered, const Color(0xFF116B49));
      expect(AppColors.orderDeliveredBg, const Color(0xFFDDF3E8));
      expect(AppColors.orderCancelled, const Color(0xFFB42332));
      expect(AppColors.orderCancelledBg, const Color(0xFFFBE7E7));
      expect(AppColors.orderCancellationRequested, const Color(0xFF995800));
      expect(AppColors.orderCancellationRequestedBg, const Color(0xFFFFF1D6));
    });

    test('legacy Shipped status resolves gracefully without crash', () {
      final style = OrderStatusStyle.forStatus(OrderListStatus.shipped);
      expect(style.color, const Color(0xFF235DA6));
      expect(style.backgroundColor, const Color(0xFFE5F0FD));
    });

    testWidgets('OrderStatusBadge renders both text and icon', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: OrderStatusBadge(
              status: OrderListStatus.confirmed,
              label: 'Confirmed',
            ),
          ),
        ),
      );

      expect(find.text('Confirmed'), findsOneWidget);
      expect(find.byIcon(LucideIcons.circleCheck), findsOneWidget);

      final container = tester.widget<Container>(find.byType(Container).first);
      final decoration = container.decoration as BoxDecoration;
      expect(decoration.color, const Color(0xFFE5F4E8));

      final textWidget = tester.widget<Text>(find.text('Confirmed'));
      expect(textWidget.style?.color, const Color(0xFF18733D));
    });

    testWidgets('Cancellation requested warning badge renders amber colors', (tester) async {
      final order = OrderListEntry(
        id: 'test-order-cancellation-req',
        storeId: 'store-1',
        storeName: 'Test Boutique',
        status: OrderListStatus.packing,
        statusLabel: 'Packing',
        items: const [
          OrderListItem(
            productId: 'p1',
            storeId: 'store-1',
            name: 'Item',
            quantity: 1,
          ),
        ],
        fulfillment: FulfillmentMethod.homeDelivery,
        cancellationRequested: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OrderStatusBadge.fromOrder(order),
          ),
        ),
      );

      expect(find.text('Cancellation Requested'), findsOneWidget);
      expect(find.byIcon(LucideIcons.circleAlert), findsOneWidget);

      final container = tester.widget<Container>(find.byType(Container).first);
      final decoration = container.decoration as BoxDecoration;
      expect(decoration.color, const Color(0xFFFFF1D6));

      final textWidget = tester.widget<Text>(find.text('Cancellation Requested'));
      expect(textWidget.style?.color, const Color(0xFF995800));
    });
  });

  group('OrderEventsTimeline refinement', () {
    testWidgets('cancelled order stops delivery timeline and shows cancellation event', (tester) async {
      final cancelledOrder = OrderListEntry(
        id: 'cancelled-order-test',
        storeId: 'store-1',
        storeName: 'Test Boutique',
        status: OrderListStatus.cancelled,
        statusLabel: 'Cancelled',
        items: const [],
        fulfillment: FulfillmentMethod.homeDelivery,
        events: const [
          OrderEventSnapshot(
            id: 'placed',
            label: 'Placed',
            state: OrderEventState.completed,
          ),
          OrderEventSnapshot(
            id: 'confirmed',
            label: 'Confirmed',
            state: OrderEventState.completed,
          ),
          OrderEventSnapshot(
            id: 'packing',
            label: 'Packing',
            state: OrderEventState.upcoming,
          ),
          OrderEventSnapshot(
            id: 'ready',
            label: 'Ready for Delivery',
            state: OrderEventState.upcoming,
          ),
          OrderEventSnapshot(
            id: 'out_for_delivery',
            label: 'Out for Delivery',
            state: OrderEventState.upcoming,
          ),
          OrderEventSnapshot(
            id: 'delivered',
            label: 'Delivered',
            state: OrderEventState.upcoming,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: OrderEventsTimeline(order: cancelledOrder),
            ),
          ),
        ),
      );

      expect(find.text('Placed'), findsOneWidget);
      expect(find.text('Confirmed'), findsOneWidget);
      expect(find.text('Cancelled'), findsOneWidget);

      // Future steps must be stopped and NOT shown
      expect(find.text('Packing'), findsNothing);
      expect(find.text('Ready for Delivery'), findsNothing);
      expect(find.text('Out for Delivery'), findsNothing);
      expect(find.text('Delivered'), findsNothing);
    });

    testWidgets('Shipped is filtered out from timeline for legacy events', (tester) async {
      final legacyOrder = OrderListEntry(
        id: 'legacy-order-test',
        storeId: 'store-1',
        storeName: 'Test Boutique',
        status: OrderListStatus.shipped,
        statusLabel: 'Shipped',
        items: const [],
        fulfillment: FulfillmentMethod.homeDelivery,
        events: const [
          OrderEventSnapshot(
            id: 'placed',
            label: 'Placed',
            state: OrderEventState.completed,
          ),
          OrderEventSnapshot(
            id: 'confirmed',
            label: 'Confirmed',
            state: OrderEventState.completed,
          ),
          OrderEventSnapshot(
            id: 'packing',
            label: 'Packing',
            state: OrderEventState.completed,
          ),
          OrderEventSnapshot(
            id: 'ready',
            label: 'Ready for Delivery',
            state: OrderEventState.completed,
          ),
          OrderEventSnapshot(
            id: 'shipped',
            label: 'Shipped',
            state: OrderEventState.completed,
          ),
          OrderEventSnapshot(
            id: 'out_for_delivery',
            label: 'Out for Delivery',
            state: OrderEventState.current,
          ),
          OrderEventSnapshot(
            id: 'delivered',
            label: 'Delivered',
            state: OrderEventState.upcoming,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: OrderEventsTimeline(order: legacyOrder),
            ),
          ),
        ),
      );

      // Shipped must NOT appear
      expect(find.text('Shipped'), findsNothing);

      // All other steps must appear
      expect(find.text('Placed'), findsOneWidget);
      expect(find.text('Confirmed'), findsOneWidget);
      expect(find.text('Packing'), findsOneWidget);
      expect(find.text('Ready for Delivery'), findsOneWidget);
      expect(find.text('Out for Delivery'), findsOneWidget);
      expect(find.text('Delivered'), findsOneWidget);
    });

    testWidgets('Scenario 1: Cancelled immediately after Placed', (tester) async {
      final initialOrder = OrderListEntry(
        id: 'cancel-after-placed',
        storeId: 'store-1',
        storeName: 'Test Boutique',
        status: OrderListStatus.placed,
        statusLabel: 'Placed',
        items: const [],
        fulfillment: FulfillmentMethod.homeDelivery,
        isSample: true,
        events: const [
          OrderEventSnapshot(
            id: 'placed',
            label: 'Placed',
            state: OrderEventState.current,
            timeLabel: '9 Nov 2026 · 10:00 AM',
          ),
          OrderEventSnapshot(
            id: 'confirmed',
            label: 'Confirmed',
            state: OrderEventState.upcoming,
          ),
        ],
      );

      final cancelledOrder = initialOrder.withCancellation(
        'Ordered by mistake',
        DateTime(2026, 11, 10, 0, 8),
        actor: 'customer',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: OrderEventsTimeline(order: cancelledOrder),
            ),
          ),
        ),
      );

      // Heading must say Order Activity
      expect(find.text('Sample Order Activity'), findsOneWidget);

      // Placed should be completed
      expect(find.text('Placed'), findsOneWidget);
      expect(find.text('9 Nov 2026 · 10:00 AM'), findsOneWidget);

      // Cancelled by customer should be current
      expect(find.text('Cancelled by customer'), findsOneWidget);
      expect(find.text('10 Nov 2026 · 12:08 AM'), findsOneWidget);

      // Exactly one cancellation icon in the timeline node, none beside the label
      expect(find.byIcon(LucideIcons.circleX), findsOneWidget);

      // Upcoming steps must not appear
      expect(find.text('Confirmed'), findsNothing);
      expect(find.text('Packing'), findsNothing);
      expect(find.text('Delivered'), findsNothing);
    });

    testWidgets('Scenario 2: Cancelled after Confirmed', (tester) async {
      final initialOrder = OrderListEntry(
        id: 'cancel-after-confirmed',
        storeId: 'store-1',
        storeName: 'Test Boutique',
        status: OrderListStatus.confirmed,
        statusLabel: 'Confirmed',
        items: const [],
        fulfillment: FulfillmentMethod.homeDelivery,
        isSample: true,
        events: const [
          OrderEventSnapshot(
            id: 'placed',
            label: 'Placed',
            state: OrderEventState.completed,
            timeLabel: '9 Nov 2026 · 10:00 AM',
          ),
          OrderEventSnapshot(
            id: 'confirmed',
            label: 'Confirmed',
            state: OrderEventState.current,
            timeLabel: '9 Nov 2026 · 10:30 AM',
          ),
          OrderEventSnapshot(
            id: 'packing',
            label: 'Packing',
            state: OrderEventState.upcoming,
          ),
        ],
      );

      final cancelledOrder = initialOrder.withCancellation(
        'Changed my mind',
        DateTime(2026, 11, 10, 1, 15),
        actor: 'customer',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: OrderEventsTimeline(order: cancelledOrder),
            ),
          ),
        ),
      );

      expect(find.text('Sample Order Activity'), findsOneWidget);
      expect(find.text('Placed'), findsOneWidget);
      expect(find.text('Confirmed'), findsOneWidget);
      expect(find.text('Cancelled by customer'), findsOneWidget);
      expect(find.text('10 Nov 2026 · 1:15 AM'), findsOneWidget);

      // Subsequent steps must be absent
      expect(find.text('Packing'), findsNothing);
      expect(find.text('Ready for Delivery'), findsNothing);
      expect(find.text('Delivered'), findsNothing);
    });

    testWidgets('Scenario 3: Cancellation Requested during Packing', (tester) async {
      final initialOrder = OrderListEntry(
        id: 'cancel-req-packing',
        storeId: 'store-1',
        storeName: 'Test Boutique',
        status: OrderListStatus.packing,
        statusLabel: 'Packing',
        items: const [],
        fulfillment: FulfillmentMethod.homeDelivery,
        isSample: true,
        events: const [
          OrderEventSnapshot(
            id: 'placed',
            label: 'Placed',
            state: OrderEventState.completed,
            timeLabel: '9 Nov 2026 · 10:00 AM',
          ),
          OrderEventSnapshot(
            id: 'confirmed',
            label: 'Confirmed',
            state: OrderEventState.completed,
            timeLabel: '9 Nov 2026 · 10:30 AM',
          ),
          OrderEventSnapshot(
            id: 'packing',
            label: 'Packing',
            state: OrderEventState.current,
          ),
          OrderEventSnapshot(
            id: 'ready',
            label: 'Ready for Delivery',
            state: OrderEventState.upcoming,
          ),
        ],
      );

      final reqOrder = initialOrder.withCancellation(
        'Need to change size',
        DateTime(2026, 11, 10, 2, 0),
        actor: 'customer',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  OrderStatusBadge.fromOrder(reqOrder),
                  OrderEventsTimeline(order: reqOrder),
                ],
              ),
            ),
          ),
        ),
      );

      // Must say Cancellation Requested in badge and timeline, NOT Cancelled
      expect(find.text('Cancellation Requested'), findsNWidgets(2));
      expect(find.text('Cancelled'), findsNothing);
      expect(find.text('Cancelled by customer'), findsNothing);

      // Tracking title preserved for active order
      expect(find.text('Sample Delivery Timeline'), findsOneWidget);

      // Preceding events present
      expect(find.text('Placed'), findsOneWidget);
      expect(find.text('Confirmed'), findsOneWidget);
    });

    testWidgets('Scenario 4: Normal active order timeline', (tester) async {
      final activeOrder = OrderListEntry(
        id: 'active-order',
        storeId: 'store-1',
        storeName: 'Test Boutique',
        status: OrderListStatus.packing,
        statusLabel: 'Packing',
        items: const [],
        fulfillment: FulfillmentMethod.homeDelivery,
        isSample: true,
        events: const [
          OrderEventSnapshot(
            id: 'placed',
            label: 'Placed',
            state: OrderEventState.completed,
            timeLabel: '9 Nov 2026 · 10:00 AM',
          ),
          OrderEventSnapshot(
            id: 'confirmed',
            label: 'Confirmed',
            state: OrderEventState.completed,
          ),
          OrderEventSnapshot(
            id: 'packing',
            label: 'Packing',
            state: OrderEventState.current,
          ),
          OrderEventSnapshot(
            id: 'ready',
            label: 'Ready for Delivery',
            state: OrderEventState.upcoming,
          ),
          OrderEventSnapshot(
            id: 'out_for_delivery',
            label: 'Out for Delivery',
            state: OrderEventState.upcoming,
          ),
          OrderEventSnapshot(
            id: 'delivered',
            label: 'Delivered',
            state: OrderEventState.upcoming,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: OrderEventsTimeline(order: activeOrder),
            ),
          ),
        ),
      );

      expect(find.text('Sample Delivery Timeline'), findsOneWidget);
      expect(find.text('Placed'), findsOneWidget);
      expect(find.text('Confirmed'), findsOneWidget);
      expect(find.text('Packing'), findsOneWidget);
      expect(find.text('Ready for Delivery'), findsOneWidget);
      expect(find.text('Out for Delivery'), findsOneWidget);
      expect(find.text('Delivered'), findsOneWidget);
      expect(find.text('Cancelled'), findsNothing);
    });

    testWidgets('Scenario 5: Delivered order timeline', (tester) async {
      final deliveredOrder = OrderListEntry(
        id: 'delivered-order',
        storeId: 'store-1',
        storeName: 'Test Boutique',
        status: OrderListStatus.delivered,
        statusLabel: 'Delivered',
        items: const [],
        fulfillment: FulfillmentMethod.homeDelivery,
        isSample: true,
        events: const [
          OrderEventSnapshot(
            id: 'placed',
            label: 'Placed',
            state: OrderEventState.completed,
          ),
          OrderEventSnapshot(
            id: 'confirmed',
            label: 'Confirmed',
            state: OrderEventState.completed,
          ),
          OrderEventSnapshot(
            id: 'packing',
            label: 'Packing',
            state: OrderEventState.completed,
          ),
          OrderEventSnapshot(
            id: 'ready',
            label: 'Ready for Delivery',
            state: OrderEventState.completed,
          ),
          OrderEventSnapshot(
            id: 'out_for_delivery',
            label: 'Out for Delivery',
            state: OrderEventState.completed,
          ),
          OrderEventSnapshot(
            id: 'delivered',
            label: 'Delivered',
            state: OrderEventState.completed,
            timeLabel: '9 Nov 2026 · 6:00 PM',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  OrderStatusBadge.fromOrder(deliveredOrder),
                  OrderEventsTimeline(order: deliveredOrder),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Delivered'), findsNWidgets(2)); // Badge and timeline step
      expect(find.byIcon(LucideIcons.circleCheck), findsNWidgets(3)); // Badge + Confirmed + Delivered steps
      expect(find.text('Sample Delivery Timeline'), findsOneWidget);
    });

    testWidgets('Scenario 6: Missing timestamps or cancellation actor', (tester) async {
      final noTimestampOrder = OrderListEntry(
        id: 'no-timestamp-order',
        storeId: 'store-1',
        storeName: 'Test Boutique',
        status: OrderListStatus.cancelled,
        statusLabel: 'Cancelled',
        cancellationActor: null, // actor is unknown / not customer
        cancelledAt: null, // no timestamp
        items: const [],
        fulfillment: FulfillmentMethod.homeDelivery,
        events: const [
          OrderEventSnapshot(
            id: 'placed',
            label: 'Placed',
            state: OrderEventState.completed,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: OrderEventsTimeline(order: noTimestampOrder),
            ),
          ),
        ),
      );

      // When actor is not customer, label must be 'Cancelled', NOT 'Cancelled by customer'
      expect(find.text('Cancelled'), findsOneWidget);
      expect(find.text('Cancelled by customer'), findsNothing);

      // Preceding Placed event is present
      expect(find.text('Placed'), findsOneWidget);

      // No timestamps invented
      expect(find.textContaining('·'), findsNothing);
      expect(find.textContaining('AM'), findsNothing);
      expect(find.textContaining('PM'), findsNothing);
    });
  });
}
