import 'package:flutter/foundation.dart';

enum DeliveryAssignmentState { unassigned, available, unavailable }

enum DeliveryContactAction { call, message }

/// Future order-scoped contact supplied by an authorized delivery assignment.
/// Historical courier names alone never authorize contacting a partner.
@immutable
class DeliveryPartnerContact {
  const DeliveryPartnerContact({
    required this.orderId,
    required this.assignmentId,
    this.state = DeliveryAssignmentState.unassigned,
    this.authorized = false,
    this.name,
    this.avatarUrl,
    this.phoneNumber,
    this.callAvailable = false,
    this.messageAvailable = false,
    this.isPreview = false,
    this.trackingAvailable = false,
  });

  final String orderId, assignmentId;
  final DeliveryAssignmentState state;
  final bool authorized, callAvailable, messageAvailable, isPreview;
  final String? name, avatarUrl, phoneNumber;
  final bool trackingAvailable;

  bool get isAvailable =>
      orderId.trim().isNotEmpty &&
      assignmentId.trim().isNotEmpty &&
      authorized &&
      state == DeliveryAssignmentState.available &&
      RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phoneNumber ?? '');

  bool get canCall => isAvailable && callAvailable;
  bool get canMessage => isAvailable && messageAvailable;

  Uri destination(DeliveryContactAction action) {
    if (isPreview ||
        !(action == DeliveryContactAction.call ? canCall : canMessage)) {
      throw StateError('Delivery contact is unavailable');
    }
    return Uri(
      scheme: action == DeliveryContactAction.call ? 'tel' : 'sms',
      path: phoneNumber!,
    );
  }
}

/// Integration seam only. No native launcher is installed in this MVP.
/// A future implementation must open the dialer/SMS composer, never send directly.
abstract interface class DeliveryContactLauncher {
  Future<void> open(Uri destination);
}
