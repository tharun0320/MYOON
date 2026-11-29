import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/orders/data/delivery_assignment_preview.dart';
import 'package:wearnow_customer/features/orders/data/stage3_orders_repository.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_list_entry.dart';
import 'package:wearnow_customer/features/orders/presentation/providers/orders_provider.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/order_details_screen.dart';

void main() {
  for (final (label, status, assigned) in [
    ('Confirmed assigned', OrderListStatus.confirmed, true),
    ('Confirmed unassigned', OrderListStatus.confirmed, false),
    ('Packing', OrderListStatus.packing, false),
    ('Ready for Delivery', OrderListStatus.readyForDelivery, false),
    ('Out for Delivery', OrderListStatus.outForDelivery, true),
    ('Delivered', OrderListStatus.delivered, false),
    ('Cancelled', OrderListStatus.cancelled, false),
    ('Cancellation Requested', OrderListStatus.packing, false),
  ]) {
    testWidgets('restored $label at 320dp', (t) async {
      t.view.physicalSize = const Size(320, 740);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final base = (await Stage3OrdersRepository().getOrders())[1];
      final record = OrderListEntry(
        id: base.id,
        storeId: base.storeId,
        storeName: base.storeName,
        status: status,
        statusLabel: label,
        items: base.items,
        fulfillment: base.fulfillment,
        total: base.total,
        charges: base.charges,
        events: base.events,
        isSample: true,
        cancellationRequested: label == 'Cancellation Requested',
        cancellationReason: status == OrderListStatus.cancelled
            ? 'Ordered by mistake'
            : null,
      );
      final container = ProviderContainer(
        overrides: [
          orderDetailsProvider((id: base.id, sample: true))
              .overrideWith((ref) async => record),
        ],
      );
      addTearDown(container.dispose);
      if (assigned) {
        container
            .read(deliveryAssignmentPreviewProvider.notifier)
            .accept('Partner A');
      }
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: OrderDetailsScreen(orderId: base.id, previewSamples: true),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Track Delivery'), findsNothing);
      expect(find.text('Accept Partner A'), findsNothing);
      expect(
        find.byKey(const Key('delivery-call')),
        assigned ? findsOneWidget : findsNothing,
      );
      await t.scrollUntilVisible(find.text('Help & Support'), 250);
      expect(t.takeException(), isNull);
      expect(
        find.text('Cancel Order'),
        record.canCancelPreview ? findsOneWidget : findsNothing,
      );
      if (record.canCancelPreview) {
        expect(
          t.getTopLeft(find.text('Cancel Order')).dy,
          greaterThan(
            t.getTopLeft(find.byKey(const Key('delivery-partner-card'))).dy,
          ),
        );
      }
      if (status == OrderListStatus.readyForDelivery) {
        expect(find.text('Waiting for delivery partner'), findsOneWidget);
      }
    });
  }
}
