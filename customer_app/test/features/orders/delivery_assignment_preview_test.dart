import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/orders/data/delivery_assignment_preview.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/delivery_map_screen.dart';
import 'package:wearnow_customer/features/orders/presentation/providers/orders_provider.dart';
import 'package:wearnow_customer/features/orders/data/stage3_orders_repository.dart';
import 'package:wearnow_customer/features/orders/presentation/widgets/delivery_partner_contact_card.dart';

void main() {
  test('two partners, retries and unassignment use isolated preview state', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final controller = container.read(
      deliveryAssignmentPreviewProvider.notifier,
    );
    expect(controller.contact('MY-PREVIEW-002'), isNull);
    expect(controller.accept('Partner A'), contains('assigned to Partner A'));
    expect(controller.accept('Partner A'), 'Already accepted by you');
    expect(controller.accept('Partner B'), 'Delivery already assigned');
    expect(controller.contact('MY-PREVIEW-002')!.name, 'Partner A');
    controller.unassign();
    expect(controller.contact('MY-PREVIEW-002'), isNull);
    controller.decline('Partner A');
    expect(controller.accept('Partner A'), 'Request declined');
    expect(controller.accept('Partner B'), contains('assigned to Partner B'));
  });
  test(
    'tracking permission is order bound and suppressed for terminal states',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final controller = container.read(
        deliveryAssignmentPreviewProvider.notifier,
      )..accept('Partner A');
      final orders = await Stage3OrdersRepository().getOrders();
      for (final order in orders) {
        final assigned = order.withDeliveryPartner(
          controller.contact(order.id),
        );
        expect(
          assigned.canTrackDelivery,
          order.id == 'MY-PREVIEW-002',
        );
        expect(
          order
              .withDeliveryPartner(controller.contact('another-order'))
              .canTrackDelivery,
          false,
        );
      }
      final cancelled = orders[1]
          .withDeliveryPartner(controller.contact(orders[1].id))
          .withCancellation('Test', DateTime(2026));
      expect(cancelled.canTrackDelivery, false);
    },
  );
  testWidgets('available requests and two-partner feedback', (t) async {
    final orders = await Stage3OrdersRepository().getOrders();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          ordersEntriesProvider(true).overrideWith((ref) async => orders),
        ],
        child: const MaterialApp(home: DeliveryAssignmentPreviewScreen()),
      ),
    );
    await t.pump();
    await t.pump();
    expect(find.text('Available delivery request'), findsNWidgets(2));
    await t.tap(find.text('Accept Partner A'));
    await t.pump();
    expect(find.text('Delivery already assigned'), findsOneWidget);
    expect(find.text('Assigned to you · preview'), findsOneWidget);
    await t.tap(find.text('Unassign preview partner'));
    await t.pump();
    expect(find.text('Available delivery request'), findsNWidgets(2));
  });
  for (final size in [const Size(320, 640), const Size(412, 915)]) {
    testWidgets('tracking fallback, revocation and safe areas at $size', (
      t,
    ) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final orders = await Stage3OrdersRepository().getOrders();
      final container = ProviderContainer(
        overrides: [
          orderDetailsProvider((id: 'MY-PREVIEW-002', sample: true))
              .overrideWith((ref) async => orders[1]),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(
        deliveryAssignmentPreviewProvider.notifier,
      )..accept('Partner A');
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: DeliveryMapScreen(
              orderId: 'MY-PREVIEW-002',
                  sample: true,
            ),
          ),
        ),
      );
      await t.pump();
      await t.pump();
      expect(find.text('No GPS available'), findsOneWidget);
      expect(find.byType(DeliveryPartnerContactCard), findsOneWidget);
      await t.ensureVisible(find.byKey(const Key('delivery-call')));
      await t.tap(find.byKey(const Key('delivery-call')));
      await t.pump();
      expect(
        find.text('Preview only — no call or message was opened.'),
        findsOneWidget,
      );
      controller.unassign();
      await t.pump();
      expect(find.byKey(const Key('delivery-call')), findsNothing);
      expect(find.byKey(const Key('delivery-message')), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
