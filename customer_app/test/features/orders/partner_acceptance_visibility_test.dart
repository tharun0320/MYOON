import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/orders/data/delivery_assignment_preview.dart';
import 'package:wearnow_customer/features/orders/data/stage3_orders_repository.dart';
import 'package:wearnow_customer/features/orders/domain/models/delivery_partner_contact.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/order_details_screen.dart';
import 'package:wearnow_customer/features/orders/presentation/widgets/delivery_partner_contact_card.dart';

void main() {
  test(
    'fixtures never preauthorize a partner from order confirmation',
    () async {
      expect(
        (await Stage3OrdersRepository().getOrders()).every(
          (o) => o.deliveryPartner == null,
        ),
        true,
      );
    },
  );
  testWidgets(
    'customer reacts to A acceptance, refusal of B, revocation and B reassignment',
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
      expect(find.text('Waiting for delivery partner'), findsOneWidget);
      expect(find.byKey(const Key('delivery-call')), findsNothing);
      final controller = container.read(
        deliveryAssignmentPreviewProvider.notifier,
      );
      controller.accept('Partner A');
      await t.pumpAndSettle();
      expect(find.text('Partner A'), findsOneWidget);
      expect(controller.accept('Partner B'), 'Delivery already assigned');
      await t.pumpAndSettle();
      expect(find.text('Partner B'), findsNothing);
      expect(find.byKey(const Key('delivery-call')), findsOneWidget);
      expect(find.byKey(const Key('delivery-message')), findsOneWidget);
      controller.unassign();
      await t.pumpAndSettle();
      expect(find.text('Partner A'), findsNothing);
      expect(find.text('Waiting for delivery partner'), findsOneWidget);
      controller.accept('Partner B');
      await t.pumpAndSettle();
      expect(find.text('Partner B'), findsOneWidget);
      expect(find.text('Partner A'), findsNothing);
      expect(find.text('Confirmed'), findsWidgets);
      expect(find.text('Sample Delivery Timeline'), findsOneWidget);
      expect(find.text('Accept Partner A'), findsNothing);
    },
  );
  testWidgets(
    'unavailable assignment cannot leave a name or avatar on the card',
    (t) async {
      final base = (await Stage3OrdersRepository().getOrders())[1];
      final unavailable = DeliveryPartnerContact(
        orderId: base.id,
        assignmentId: 'test-assignment',
        authorized: true,
        state: DeliveryAssignmentState.unavailable,
        name: 'Former partner',
        avatarUrl: 'https://example.invalid/never-requested.png',
        phoneNumber: '+919999999999',
        callAvailable: true,
        messageAvailable: true,
        isPreview: true,
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DeliveryPartnerContactCard(
              order: base.withDeliveryPartner(unavailable),
              onSupport: () {},
            ),
          ),
        ),
      );
      expect(find.text('Former partner'), findsNothing);
      expect(find.byType(Image), findsNothing);
      expect(find.byKey(const Key('delivery-call')), findsNothing);
      expect(find.byKey(const Key('delivery-message')), findsNothing);
      expect(find.text('Waiting for delivery partner'), findsOneWidget);
    },
  );
}
