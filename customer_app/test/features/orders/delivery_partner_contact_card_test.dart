import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_models.dart';
import 'package:wearnow_customer/features/orders/domain/models/delivery_partner_contact.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_list_entry.dart';
import 'package:wearnow_customer/features/orders/presentation/widgets/delivery_partner_contact_card.dart';
import 'package:wearnow_customer/features/orders/presentation/widgets/order_details_sections.dart';

class _Launcher implements DeliveryContactLauncher {
  final destinations = <Uri>[];
  @override
  Future<void> open(Uri destination) async => destinations.add(destination);
}

DeliveryPartnerContact contact({
  String orderId = 'order-a',
  String assignmentId = 'assignment-a',
  String? name = 'Sample Partner',
  String phone = '+919999999999',
  bool authorized = true,
  bool preview = true,
  bool call = true,
  bool message = true,
  DeliveryAssignmentState state = DeliveryAssignmentState.available,
}) => DeliveryPartnerContact(
  orderId: orderId,
  assignmentId: assignmentId,
  name: name,
  phoneNumber: phone,
  authorized: authorized,
  isPreview: preview,
  callAvailable: call,
  messageAvailable: message,
  state: state,
);

OrderListEntry order({
  DeliveryPartnerContact? partner,
  bool sample = true,
  OrderListStatus status = OrderListStatus.outForDelivery,
  FulfillmentMethod fulfillment = FulfillmentMethod.homeDelivery,
}) => OrderListEntry(
  id: 'order-a',
  storeId: 'store-a',
  storeName: 'Test Boutique',
  status: status,
  statusLabel: status.name,
  items: const [],
  fulfillment: fulfillment,
  isSample: sample,
  deliveryPartner: partner,
  courier: const OrderCourier(name: 'Legacy courier'),
);

void main() {
  testWidgets(
    'legacy tracking adapter cannot grant contact from courier name',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: OrderCourierRow(order: order())),
        ),
      );
      expect(find.text('Waiting for delivery partner'), findsOneWidget);
      expect(find.byKey(const Key('delivery-call')), findsNothing);
      expect(find.byKey(const Key('delivery-message')), findsNothing);
    },
  );
  Future<void> show(
    WidgetTester tester,
    OrderListEntry value, {
    DeliveryContactLauncher? launcher,
    VoidCallback? onSupport,
    double scale = 1,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: SingleChildScrollView(
              child: DeliveryPartnerContactCard(
                order: value,
                launcher: launcher,
                onSupport: onSupport ?? () {},
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('preview actions never invoke even an injected launcher', (
    t,
  ) async {
    final launcher = _Launcher();
    await show(t, order(partner: contact()), launcher: launcher);
    expect(find.text('Sample Partner'), findsOneWidget);
    expect(find.textContaining('PREVIEW CONTACT'), findsOneWidget);
    for (final key in ['delivery-call', 'delivery-message']) {
      await t.tap(find.byKey(Key(key)));
      await t.pump();
      expect(
        find.text('Preview only — no call or message was opened.'),
        findsOneWidget,
      );
      expect(launcher.destinations, isEmpty);
      await t.pump(const Duration(seconds: 5));
    }
  });

  testWidgets('missing and legacy name-only contacts show working support', (
    t,
  ) async {
    var support = 0;
    await show(t, order(), onSupport: () => support++);
    expect(find.text('Waiting for delivery partner'), findsOneWidget);
    expect(find.text('Legacy courier'), findsNothing);
    expect(find.byKey(const Key('delivery-call')), findsNothing);
    expect(find.byKey(const Key('delivery-message')), findsNothing);
    await t.tap(find.text('Help & Support'));
    expect(support, 1);
  });

  testWidgets(
    'unauthorized, unassigned, unavailable and invalid contacts fail closed',
    (t) async {
      for (final value in [
        contact(authorized: false),
        contact(orderId: 'another-order'),
        contact(assignmentId: ''),
        contact(phone: 'tel:+123?body=unsafe'),
        contact(state: DeliveryAssignmentState.unavailable),
        contact(state: DeliveryAssignmentState.unassigned),
      ]) {
        await show(t, order(partner: value));
        expect(find.byKey(const Key('delivery-call')), findsNothing);
        expect(find.byKey(const Key('delivery-message')), findsNothing);
        expect(find.text('Help & Support'), findsOneWidget);
      }
    },
  );

  testWidgets('preview contacts are not rendered on non-sample orders', (
    t,
  ) async {
    await show(t, order(partner: contact(), sample: false));
    expect(find.text('Sample Partner'), findsNothing);
    expect(find.byKey(const Key('delivery-call')), findsNothing);
  });

  testWidgets(
    'terminal orders and unsupported fulfilment hide contact actions',
    (t) async {
      for (final value in [
        order(partner: contact(), status: OrderListStatus.cancelled),
        order(partner: contact(), status: OrderListStatus.delivered),
        order(partner: contact(), status: OrderListStatus.unknown),
        order(partner: contact(), fulfillment: FulfillmentMethod.storePickup),
      ]) {
        await show(t, value);
        expect(find.byKey(const Key('delivery-call')), findsNothing);
        expect(find.byKey(const Key('delivery-message')), findsNothing);
      }
    },
  );

  testWidgets('channel availability and missing partner name are respected', (
    t,
  ) async {
    await show(t, order(partner: contact(call: false, name: null)));
    expect(find.byKey(const Key('delivery-call')), findsNothing);
    expect(find.byKey(const Key('delivery-message')), findsOneWidget);
    expect(find.text('Sample Partner'), findsNothing);
  });

  testWidgets(
    'normal mode without native integration explains availability safely',
    (t) async {
      await show(t, order(partner: contact(preview: false), sample: false));
      await t.tap(find.byKey(const Key('delivery-call')));
      await t.pump();
      expect(find.textContaining('not connected yet'), findsOneWidget);
    },
  );

  testWidgets(
    'future launcher receives only the explicitly tapped authorized channel',
    (t) async {
      final launcher = _Launcher();
      await show(
        t,
        order(partner: contact(preview: false), sample: false),
        launcher: launcher,
      );
      expect(launcher.destinations, isEmpty);
      await t.tap(find.byKey(const Key('delivery-message')));
      await t.pump();
      expect(launcher.destinations.single.scheme, 'sms');
      expect(launcher.destinations.single.query, isEmpty);
    },
  );

  testWidgets('brand actions and narrow large-text layout remain visible', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    for (final scale in [1.0, 2.0, 3.0]) {
      await show(
        t,
        order(
          partner: contact(
            name: 'A long supplied delivery partner name that wraps',
          ),
        ),
        scale: scale,
      );
      expect(t.takeException(), isNull);
    }
    final call = t.widget<FilledButton>(find.byKey(const Key('delivery-call')));
    expect(call.style!.backgroundColor!.resolve({}), AppColors.primary);
    final message = t.widget<OutlinedButton>(
      find.byKey(const Key('delivery-message')),
    );
    expect(message.style!.side!.resolve({})!.color, AppColors.secondary);
  });

  test('cancellation preserves the assignment snapshot without enabling terminal contact', () {
    final original = order(
      partner: contact(),
      status: OrderListStatus.confirmed,
    );
    final cancelled = original.withCancellation(
      'Ordered by mistake',
      DateTime(2026, 11, 10),
    );
    expect(cancelled.deliveryPartner, same(original.deliveryPartner));
    expect(cancelled.status, OrderListStatus.cancelled);
  });
}
