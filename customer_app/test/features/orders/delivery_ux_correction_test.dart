import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/orders/data/delivery_assignment_preview.dart';
import 'package:wearnow_customer/features/orders/data/stage3_orders_repository.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_list_entry.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_models.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/order_details_screen.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/orders_screen.dart';
import 'package:wearnow_customer/features/orders/presentation/widgets/delivery_partner_contact_card.dart';

void main() {
  test('partner interface has no default customer route', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final router = container.read(appRouterProvider);
    expect(
      router.configuration
          .findMatch(Uri.parse('/orders/MY-PREVIEW-002/delivery-map'))
          .isError,
      !const bool.fromEnvironment('MYOON_DELIVERY_MAP_PREVIEW'),
    );
    expect(
      router.configuration
          .findMatch(Uri.parse('/delivery-assignment/preview'))
          .isError,
      true,
    );
    expect(
      router.configuration
          .findMatch(Uri.parse('/developer/delivery-partner-preview'))
          .isError,
      !const bool.fromEnvironment('MYOON_DELIVERY_PARTNER_PREVIEW'),
    );
  });
  testWidgets('customer Orders offers no partner selection entry', (t) async {
    await t.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: OrdersScreen(previewSamples: true)),
      ),
    );
    await t.pump();
    await t.pump();
    expect(find.text('Preview delivery assignment'), findsNothing);
    expect(find.text('Accept Partner A'), findsNothing);
    expect(find.text('Accept Partner B'), findsNothing);
  });
  testWidgets(
    'timeline remains before and after assignment; status is independent',
    (t) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: true),
              child: OrderDetailsScreen(
                orderId: 'MY-PREVIEW-002',
                previewSamples: true,
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Sample Delivery Timeline'), findsOneWidget);
      expect(find.byKey(const Key('delivery-call')), findsNothing);
      final controller = container.read(
        deliveryAssignmentPreviewProvider.notifier,
      )..accept('Partner A');
      await t.pumpAndSettle();
      expect(find.text('Sample Delivery Timeline'), findsOneWidget);
      expect(find.text('Confirmed'), findsWidgets);
      expect(find.text('Partner A'), findsOneWidget);
      expect(find.text('Track Delivery'), findsNothing);
      expect(find.text('Accept Partner A'), findsNothing);
      final card = t.getTopLeft(find.byKey(const Key('delivery-partner-card')));
      final heading = t.getTopLeft(find.text('Sample Delivery Timeline'));
      expect(card.dy, greaterThan(heading.dy));
      controller.unassign();
      await t.pumpAndSettle();
      expect(find.text('Partner A'), findsNothing);
      expect(find.byKey(const Key('delivery-call')), findsNothing);
      expect(find.text('Track Delivery'), findsNothing);
      expect(find.text('Sample Delivery Timeline'), findsOneWidget);
    },
  );
  testWidgets('ready unassigned order says Waiting for delivery partner', (
    t,
  ) async {
    final record = OrderListEntry(
      id: 'ready',
      storeId: 's',
      storeName: 'Synthetic',
      status: OrderListStatus.readyForDelivery,
      statusLabel: 'Ready for Delivery',
      items: const [],
      fulfillment: FulfillmentMethod.homeDelivery,
      isSample: true,
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DeliveryPartnerContactCard(order: record, onSupport: () {}),
        ),
      ),
    );
    expect(find.text('Waiting for delivery partner'), findsOneWidget);
    expect(find.byKey(const Key('delivery-call')), findsNothing);
    expect(find.text('Help & Support'), findsOneWidget);
  });
  test('mock assignment never advances order lifecycle', () async {
    final repo = Stage3OrdersRepository();
    final before = await repo.getOrders();
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container
        .read(deliveryAssignmentPreviewProvider.notifier)
        .accept('Partner A');
    final after = await repo.getOrders();
    expect(after[1].status, before[1].status);
    expect(after[1].events, before[1].events);
  });
}
