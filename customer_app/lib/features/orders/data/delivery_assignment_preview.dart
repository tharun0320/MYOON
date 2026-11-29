import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/models/delivery_partner_contact.dart';
import '../presentation/providers/orders_access_provider.dart';

/// In-memory demonstration, not a lock or a real multi-device claim guarantee.
class DeliveryAssignmentPreview extends Notifier<String?> {
  final Set<String> _declined = {};
  @override
  String? build() {
    ref.watch(ordersPreviewAllowedProvider);
    _declined.clear();
    return null;
  }

  String accept(String partner) {
    if (!kDebugMode || !ref.read(ordersPreviewAllowedProvider)) {
      throw StateError('Preview unavailable');
    }
    if (!{'Partner A', 'Partner B'}.contains(partner)) {
      throw ArgumentError('Unknown preview partner');
    }
    if (state != null) {
      return state == partner
          ? 'Already accepted by you'
          : 'Delivery already assigned';
    }
    if (_declined.contains(partner)) return 'Request declined';
    state = partner;
    return 'Delivery assigned to $partner · preview only';
  }

  void decline(String partner) {
    if (!kDebugMode || !ref.read(ordersPreviewAllowedProvider)) {
      throw StateError('Preview unavailable');
    }
    _declined.add(partner);
    ref.notifyListeners();
  }

  bool declined(String partner) => _declined.contains(partner);
  void unassign() {
    state = null;
    _declined.clear();
  }

  DeliveryPartnerContact? contact(String orderId) =>
      !ref.read(ordersPreviewAllowedProvider) ||
          state == null ||
          orderId != 'MY-PREVIEW-002'
      ? null
      : DeliveryPartnerContact(
          orderId: orderId,
          assignmentId: 'preview-assignment',
          name: state,
          state: DeliveryAssignmentState.available,
          authorized: true,
          phoneNumber: '+919999999999',
          callAvailable: true,
          messageAvailable: true,
          isPreview: true,
          trackingAvailable: true,
        );
}

final deliveryAssignmentPreviewProvider =
    NotifierProvider<DeliveryAssignmentPreview, String?>(
      DeliveryAssignmentPreview.new,
    );
