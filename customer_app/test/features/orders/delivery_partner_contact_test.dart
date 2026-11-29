import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/orders/domain/models/delivery_partner_contact.dart';

void main() {
  test('fictional preview contact never exposes a native destination', () {
    const preview = DeliveryPartnerContact(
      orderId: 'a',
      assignmentId: 'b',
      authorized: true,
      state: DeliveryAssignmentState.available,
      phoneNumber: '+919999999999',
      callAvailable: true,
      messageAvailable: true,
      isPreview: true,
    );
    expect(preview.canCall, true);
    for (final action in DeliveryContactAction.values) {
      expect(() => preview.destination(action), throwsStateError);
    }
  });
  const contact = DeliveryPartnerContact(
    orderId: 'order-a',
    assignmentId: 'assignment-a',
    state: DeliveryAssignmentState.available,
    authorized: true,
    phoneNumber: '+919999999999',
    callAvailable: true,
    messageAvailable: true,
  );
  test(
    'valid authorized contact prepares explicit dialer and SMS destinations',
    () {
      expect(contact.canCall, true);
      expect(contact.destination(DeliveryContactAction.call).scheme, 'tel');
      expect(contact.destination(DeliveryContactAction.message).scheme, 'sms');
    },
  );
  test('unavailable, unauthorized and malformed numbers fail closed', () {
    for (final value in [
      const DeliveryPartnerContact(
        orderId: 'a',
        assignmentId: 'b',
        phoneNumber: '+919999999999',
      ),
      const DeliveryPartnerContact(
        orderId: 'a',
        assignmentId: 'b',
        authorized: true,
        state: DeliveryAssignmentState.available,
        phoneNumber: 'tel:+123?body=unsafe',
        callAvailable: true,
      ),
    ]) {
      expect(value.canCall, false);
      expect(
        () => value.destination(DeliveryContactAction.call),
        throwsStateError,
      );
    }
  });
  test('per-channel permissions are independent', () {
    const value = DeliveryPartnerContact(
      orderId: 'a',
      assignmentId: 'b',
      authorized: true,
      state: DeliveryAssignmentState.available,
      phoneNumber: '+919999999999',
      messageAvailable: true,
    );
    expect(value.canCall, false);
    expect(value.canMessage, true);
  });
}
