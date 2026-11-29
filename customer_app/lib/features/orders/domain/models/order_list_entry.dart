import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../../../../core/commerce/commerce_models.dart';
import '../../../checkout/domain/checkout_models.dart';
import 'delivery_partner_contact.dart';

enum OrdersTab { all, active, past }

enum OrderListStatus {
  inTransit,
  active,
  confirmed,
  preparing,
  packing,
  readyForDispatch,
  readyForDelivery,
  shipped,
  outForDelivery,
  placed,
  pending,
  delivered,
  cancelled,
  unknown;

  bool get isPast => this == delivered || this == cancelled;
  int get priority => switch (this) {
    inTransit || active || confirmed => 1,
    preparing ||
    packing ||
    readyForDispatch ||
    readyForDelivery ||
    shipped => 2,
    outForDelivery => 3,
    placed || pending => 4,
    delivered => 5,
    cancelled => 6,
    unknown => 99,
  };

  int? get progressStep => switch (this) {
    confirmed => 1,
    preparing || packing => 2,
    readyForDispatch || readyForDelivery || shipped => 3,
    outForDelivery => 3,
    delivered => 4,
    placed || pending => 0,
    _ => null,
  };
}

/// Historical order-item snapshot, independent of the current shopping catalog.
@immutable
class OrderListItem {
  const OrderListItem({
    required this.productId,
    required this.storeId,
    required this.name,
    required this.quantity,
    this.image,
    this.size,
    this.color,
    this.unitPrice,
    this.recordedLineTotal,
  });
  final String productId, storeId, name;
  final String? image, size, color;
  final int quantity;
  final Money? unitPrice, recordedLineTotal;
  Money? get lineTotal =>
      recordedLineTotal ??
      (unitPrice == null
          ? null
          : Money(
              currency: unitPrice!.currency,
              unitMinor: jsonInteger(unitPrice!.multiply(quantity)),
            ));
}

enum OrderEventState { completed, current, upcoming }

@immutable
class OrderEventSnapshot {
  const OrderEventSnapshot({
    required this.id,
    required this.label,
    required this.state,
    this.timeLabel,
  });
  final String id, label;
  final OrderEventState state;
  final String? timeLabel;
}

/// Optional historical charge breakdown. Null means not supplied, never zero.
@immutable
class HistoricalOrderCharges {
  const HistoricalOrderCharges({
    this.fulfillmentFee,
    this.tax,
    this.otherCharges,
    this.discount,
    this.taxIncluded = false,
  });
  final Money? fulfillmentFee, tax, otherCharges, discount;
  final bool taxIncluded;
}

@immutable
class OrderCourier {
  const OrderCourier({required this.name, this.avatar});
  final String name;
  final String? avatar;
}

@immutable
class OrderListEntry {
  OrderListEntry({
    required this.id,
    required this.storeId,
    required this.storeName,
    required this.status,
    required this.statusLabel,
    required List<OrderListItem> items,
    required this.fulfillment,
    this.dateLabel,
    this.placedAt,
    this.storeAddress,
    this.estimatedDelivery,
    this.total,
    this.courier,
    this.deliveryPartner,
    this.paymentStatus,
    this.paymentMethod,
    this.deliveryAddress,
    this.charges,
    List<OrderEventSnapshot> events = const [],
    this.isSample = false,
    this.cancellationReason,
    this.cancellationRequested = false,
    this.cancelledAt,
    this.cancellationActor,
  }) : items = List.unmodifiable(items),
       events = List.unmodifiable(events) {
    if (id.trim().isEmpty ||
        storeId.trim().isEmpty ||
        this.items.any(
          (item) => item.storeId != storeId || item.quantity < 1,
        )) {
      throw ArgumentError('Each order must belong to one boutique');
    }
  }
  final String id, storeId, storeName, statusLabel;
  final OrderListStatus status;
  final List<OrderListItem> items;
  final FulfillmentMethod fulfillment;
  final String? dateLabel, storeAddress, estimatedDelivery, paymentStatus;
  final DateTime? placedAt;
  final Money? total;
  final OrderCourier? courier;
  final DeliveryPartnerContact? deliveryPartner;
  final bool isSample;
  final CheckoutPaymentMethod? paymentMethod;
  final DeliveryAddress? deliveryAddress;
  final HistoricalOrderCharges? charges;
  final List<OrderEventSnapshot> events;
  final String? cancellationReason;
  final bool cancellationRequested;
  final DateTime? cancelledAt;
  final String? cancellationActor;

  bool get isCancelledByCustomer =>
      cancellationActor?.trim().toLowerCase() == 'customer';

  bool get canTrackDelivery =>
      !status.isPast &&
      status != OrderListStatus.placed &&
      status != OrderListStatus.pending &&
      status != OrderListStatus.unknown &&
      fulfillment == FulfillmentMethod.homeDelivery &&
      (deliveryPartner?.assignmentId.trim().isNotEmpty ?? false) &&
      deliveryPartner?.orderId == id &&
      deliveryPartner?.authorized == true &&
      (!(deliveryPartner?.isPreview ?? false) || (kDebugMode && isSample)) &&
      deliveryPartner?.state == DeliveryAssignmentState.available &&
      deliveryPartner?.trackingAvailable == true;

  OrderListEntry withDeliveryPartner(DeliveryPartnerContact? partner) =>
      OrderListEntry(
        id: id,
        storeId: storeId,
        storeName: storeName,
        status: status,
        statusLabel: statusLabel,
        items: items,
        fulfillment: fulfillment,
        dateLabel: dateLabel,
        placedAt: placedAt,
        storeAddress: storeAddress,
        estimatedDelivery: estimatedDelivery,
        total: total,
        courier: courier,
        deliveryPartner: partner,
        paymentStatus: paymentStatus,
        paymentMethod: paymentMethod,
        deliveryAddress: deliveryAddress,
        charges: charges,
        events: events,
        isSample: isSample,
        cancellationReason: cancellationReason,
        cancellationRequested: cancellationRequested,
        cancelledAt: cancelledAt,
        cancellationActor: cancellationActor,
      );

  bool get canCancelPreview =>
      isSample &&
      !cancellationRequested &&
      {
        OrderListStatus.placed,
        OrderListStatus.confirmed,
        OrderListStatus.preparing,
        OrderListStatus.packing,
      }.contains(status);
  bool get cancellationNeedsReview =>
      status == OrderListStatus.preparing || status == OrderListStatus.packing;

  OrderListEntry withCancellation(
    String reason,
    DateTime at, {
    String? actor = 'customer',
  }) {
    final isCust = actor?.trim().toLowerCase() == 'customer';
    final formattedTime = DateFormat('d MMM yyyy · h:mm a')
        .format(at.toLocal());

    final precedingEvents = events
        .where(
          (e) =>
              e.state == OrderEventState.completed ||
              e.state == OrderEventState.current,
        )
        .where(
          (e) =>
              e.id != 'cancelled' && !e.label.toLowerCase().contains('cancel'),
        )
        .map(
          (e) => OrderEventSnapshot(
            id: e.id,
            label: e.label,
            state: OrderEventState.completed,
            timeLabel: e.timeLabel,
          ),
        )
        .toList();

    return OrderListEntry(
      id: id,
      storeId: storeId,
      storeName: storeName,
      status: cancellationNeedsReview ? status : OrderListStatus.cancelled,
      statusLabel: cancellationNeedsReview
          ? 'Cancellation Requested'
          : 'Cancelled',
      items: items,
      fulfillment: fulfillment,
      dateLabel: dateLabel,
      placedAt: placedAt,
      storeAddress: storeAddress,
      courier: courier,
      deliveryPartner: deliveryPartner,
      estimatedDelivery: estimatedDelivery,
      total: total,
      paymentStatus: paymentStatus,
      paymentMethod: paymentMethod,
      deliveryAddress: deliveryAddress,
      charges: charges,
      isSample: isSample,
      cancellationReason: reason,
      cancellationRequested: cancellationNeedsReview,
      cancelledAt: cancellationNeedsReview ? null : at,
      cancellationActor: cancellationNeedsReview
          ? actor
          : (actor ?? 'customer'),
      events: cancellationNeedsReview
          ? [
              ...events.where((e) => e.state == OrderEventState.completed),
              for (final _ in events.where(
                (e) => e.state == OrderEventState.current,
              ))
                OrderEventSnapshot(
                  id: 'cancellation_requested',
                  label: 'Cancellation Requested',
                  state: OrderEventState.current,
                  timeLabel: formattedTime,
                ),
            ]
          : [
              ...precedingEvents,
              OrderEventSnapshot(
                id: 'cancelled',
                label: isCust ? 'Cancelled by customer' : 'Cancelled',
                state: OrderEventState.current,
                timeLabel: formattedTime,
              ),
            ],
    );
  }
}

/// WN_UI tab filtering and status-priority/newest-first sorting.
class OrdersProjection {
  OrdersProjection(List<OrderListEntry> orders, OrdersTab tab) {
    allCount = orders.length;
    activeCount = orders.where((order) => !order.status.isPast).length;
    pastCount = allCount - activeCount;
    final indexed = orders.indexed
        .where(
          (entry) => switch (tab) {
            OrdersTab.all => true,
            OrdersTab.active => !entry.$2.status.isPast,
            OrdersTab.past => entry.$2.status.isPast,
          },
        )
        .toList();
    indexed.sort((a, b) {
      final priority = a.$2.status.priority.compareTo(b.$2.status.priority);
      if (priority != 0) return priority;
      final date = (b.$2.placedAt?.millisecondsSinceEpoch ?? 0).compareTo(
        a.$2.placedAt?.millisecondsSinceEpoch ?? 0,
      );
      return date != 0 ? date : a.$1.compareTo(b.$1);
    });
    final filtered = indexed.map((entry) => entry.$2).toList();
    active = List.unmodifiable(
      tab == OrdersTab.past
          ? <OrderListEntry>[]
          : filtered.where((order) => !order.status.isPast),
    );
    past = List.unmodifiable(filtered.where((order) => order.status.isPast));
  }
  late final int allCount, activeCount, pastCount;
  late final List<OrderListEntry> active, past;
}

String ordersMoneyLabel(Money amount) {
  if (amount.currency != 'USD') return amount.formatted;
  final value = amount.formatted.substring(4);
  return '\$$value${amount.unitMinor % 100 == 0 ? '.00' : ''}';
}
