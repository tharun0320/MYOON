import '../../../../core/commerce/commerce_models.dart';
import '../../../checkout/domain/checkout_models.dart';
import 'delivery_partner_contact.dart';
import 'order_list_entry.dart';

Map<String, dynamic> _map(Object? value) {
  if (value is! Map<String, dynamic>) {
    throw const FormatException('Invalid order response');
  }
  return value;
}

String _text(Map<String, dynamic> value, String key) {
  final result = value[key];
  if (result is! String || result.trim().isEmpty) {
    throw const FormatException('Invalid order field');
  }
  return result;
}

int _integer(Object? value) {
  if (value is! int || value < 0 || value > 9007199254740991) {
    throw const FormatException('Invalid order amount');
  }
  return value;
}

String? _optionalText(Object? value) {
  if (value == null) return null;
  if (value is! String) {
    throw const FormatException('Invalid optional order field');
  }
  return value;
}

DateTime? _date(Object? value) {
  if (value == null) return null;
  if (value is! String || DateTime.tryParse(value) == null) {
    throw const FormatException('Invalid order timestamp');
  }
  return DateTime.parse(value);
}

/// Exact 012 list envelope. No totals are calculated from current catalog data.
class OrdersPage {
  OrdersPage({
    required List<OrderListEntry> orders,
    required this.limit,
    required this.offset,
    required this.totalCount,
  }) : orders = List.unmodifiable(orders);
  factory OrdersPage.fromJson(Map<String, dynamic> json) {
    final rows = json['orders'];
    final pagination = _map(json['pagination']);
    if (rows is! List) throw const FormatException('Invalid order list');
    final limit = _integer(pagination['limit']);
    final offset = _integer(pagination['offset']);
    final total = _integer(pagination['total_count']);
    if (limit < 1 ||
        limit > 100 ||
        rows.length > limit ||
        offset + rows.length > total && rows.isNotEmpty) {
      throw const FormatException('Invalid order pagination');
    }
    final entries = rows
        .map((e) => OrderApiSnapshot.fromJson(_map(e)).entry)
        .toList();
    if (entries.map((e) => e.id).toSet().length != entries.length) {
      throw const FormatException('Duplicate order');
    }
    return OrdersPage(
      orders: entries,
      limit: limit,
      offset: offset,
      totalCount: total,
    );
  }
  final List<OrderListEntry> orders;
  final int limit, offset, totalCount;
  int get nextOffset => offset + orders.length;
  bool get hasMore => orders.isNotEmpty && nextOffset < totalCount;
}

class OrdersDetails {
  const OrdersDetails(this.snapshot);
  factory OrdersDetails.fromJson(Map<String, dynamic> json) {
    if (!json.containsKey('order')) {
      throw const FormatException('Missing order envelope');
    }
    return OrdersDetails(
      json['order'] == null
          ? null
          : OrderApiSnapshot.fromJson(_map(json['order'])),
    );
  }
  final OrderApiSnapshot? snapshot;
  OrderListEntry? get order => snapshot?.entry;
}

/// `order_payments.payment_status` (011 COD values + 021 refund values).
enum OrderPaymentState {
  pendingCollection,
  collected,
  voided,
  reconciled,
  refundPending,
  refunded,
  unknown,
}

/// `order_payments.payment_method` (011 COD + 021 online instruments).
/// [unknown] is a well-formed but undocumented future value.
enum OrderPaymentMethodCode {
  cashOnDelivery,
  onlineUpi,
  onlineCard,
  onlineNetbanking,
  onlineWallet,
  onlineGeneric,
  unknown;

  static OrderPaymentMethodCode parse(String value) => switch (value) {
    'cash_on_delivery' => cashOnDelivery,
    'online_upi' => onlineUpi,
    'online_card' => onlineCard,
    'online_netbanking' => onlineNetbanking,
    'online_wallet' => onlineWallet,
    'online_generic' => onlineGeneric,
    _ => unknown,
  };

  CheckoutPaymentMethod? get checkoutMethod => switch (this) {
    cashOnDelivery => CheckoutPaymentMethod.cashOnDelivery,
    unknown => null,
    _ => CheckoutPaymentMethod.online,
  };
}

/// Customer-facing payment label, independent of fulfilment status. Only a
/// documented method + documented state may produce a settled ("Paid" /
/// "Collected") label; anything undocumented falls back to "unavailable".
String orderPaymentLabel(
  OrderPaymentMethodCode method,
  OrderPaymentState state,
) {
  final online = method.checkoutMethod == CheckoutPaymentMethod.online;
  if (method == OrderPaymentMethodCode.unknown) return 'Status unavailable';
  return switch (state) {
    OrderPaymentState.pendingCollection =>
      online ? 'Payment pending' : 'Pending collection',
    OrderPaymentState.collected ||
    OrderPaymentState.reconciled => online ? 'Paid' : 'Collected',
    OrderPaymentState.voided => 'Voided',
    OrderPaymentState.refundPending => 'Refund pending',
    OrderPaymentState.refunded => 'Refunded',
    OrderPaymentState.unknown => 'Status unavailable',
  };
}

enum CancellationEligibility { immediate, requestReview, unavailable }

class OrderItemApiSnapshot {
  const OrderItemApiSnapshot({
    required this.item,
    required this.id,
    required this.offerId,
    this.variantId,
    this.hsnCode,
    required this.taxPaise,
  });
  final OrderListItem item;
  final String id, offerId;
  final String? variantId, hsnCode;
  final int taxPaise;
}

class OrderApiSnapshot {
  OrderApiSnapshot({
    required this.entry,
    required List<OrderItemApiSnapshot> items,
    required this.paymentState,
    required this.paymentMethodCode,
    required this.cgstPaise,
    required this.sgstPaise,
    required this.igstPaise,
    required this.orderReference,
    required this.subtotalPaise,
    required List<OrderStatusApiEvent> auditEvents,
    this.cancellationRequestStatus,
  }) : items = List.unmodifiable(items),
       auditEvents = List.unmodifiable(auditEvents);
  final OrderListEntry entry;
  final List<OrderItemApiSnapshot> items;
  final OrderPaymentState paymentState;
  final OrderPaymentMethodCode paymentMethodCode;
  final int cgstPaise, sgstPaise, igstPaise;
  final String? cancellationRequestStatus;
  final String orderReference;
  final int subtotalPaise;
  final List<OrderStatusApiEvent> auditEvents;

  /// Advisory UI eligibility; the eventual RPC remains authoritative.
  CancellationEligibility get cancellationEligibility =>
      entry.cancellationRequested
      ? CancellationEligibility.unavailable
      : switch (entry.status) {
          OrderListStatus.placed ||
          OrderListStatus.confirmed => CancellationEligibility.immediate,
          OrderListStatus.packing => CancellationEligibility.requestReview,
          _ => CancellationEligibility.unavailable,
        };
  factory OrderApiSnapshot.fromJson(Map<String, dynamic> json) {
    final id = _text(json, 'id'), store = _text(json, 'store_id');
    final currency = _text(json, 'currency');
    if (currency != 'INR' || json['fulfillment'] != 'home_delivery') {
      throw const FormatException('Unsupported order contract');
    }
    // Both payment fields are always supplied by format_order (coalesced);
    // a missing or non-string value is malformed, an unknown string is not.
    final method = OrderPaymentMethodCode.parse(_text(json, 'payment_method'));
    final payment = switch (_text(json, 'payment_status')) {
      'pending_collection' => OrderPaymentState.pendingCollection,
      'collected' => OrderPaymentState.collected,
      'voided' => OrderPaymentState.voided,
      'reconciled' => OrderPaymentState.reconciled,
      'refund_pending' => OrderPaymentState.refundPending,
      'refunded' => OrderPaymentState.refunded,
      _ => OrderPaymentState.unknown,
    };
    final status = switch (json['status']) {
      'placed' => OrderListStatus.placed,
      'confirmed' => OrderListStatus.confirmed,
      'packing' => OrderListStatus.packing,
      'ready_for_delivery' => OrderListStatus.readyForDelivery,
      'out_for_delivery' => OrderListStatus.outForDelivery,
      'delivered' => OrderListStatus.delivered,
      'cancelled' => OrderListStatus.cancelled,
      'shipped' => OrderListStatus.shipped,
      _ => OrderListStatus.unknown,
    };
    Money amount(Object? value) =>
        Money(currency: currency, unitMinor: _integer(value));
    final rawItems = json['items'];
    if (rawItems is! List) throw const FormatException('Invalid order items');
    final items = rawItems.map((raw) {
      final item = _map(raw);
      final quantity = _integer(item['quantity']);
      if (quantity < 1) throw const FormatException('Invalid order quantity');
      return OrderItemApiSnapshot(
        id: _text(item, 'id'),
        offerId: _text(item, 'offer_id'),
        variantId: _optionalText(item['variant_id']),
        hsnCode: _optionalText(item['hsn_code']),
        taxPaise: _integer(item['tax_paise']),
        item: OrderListItem(
          productId: _text(item, 'product_id'),
          storeId: store,
          name: _text(item, 'name'),
          quantity: quantity,
          image: _optionalText(item['image']),
          size: _optionalText(item['size']),
          color: _optionalText(item['color']),
          unitPrice: amount(item['unit_price_paise']),
          recordedLineTotal: amount(item['line_total_paise']),
        ),
      );
    }).toList();
    final charges = _map(json['charges']);
    final cancel = _map(json['cancellation']);
    final contact = json['delivery_partner'];
    DeliveryPartnerContact? partner;
    if (contact is Map<String, dynamic> &&
        {
          OrderListStatus.readyForDelivery,
          OrderListStatus.outForDelivery,
        }.contains(status) &&
        contact['order_id'] == id &&
        contact['authorized'] == true &&
        contact['state'] == 'available' &&
        contact['assignment_id'] is String &&
        (contact['assignment_id'] as String).trim().isNotEmpty) {
      partner = DeliveryPartnerContact(
        orderId: id,
        assignmentId: contact['assignment_id'] as String,
        name: _optionalText(contact['name']),
        phoneNumber: _optionalText(contact['phone_number']),
        authorized: true,
        state: DeliveryAssignmentState.available,
        callAvailable: contact['call_available'] == true,
        messageAvailable: contact['message_available'] == true,
        trackingAvailable: contact['tracking_available'] == true,
        isPreview: contact['is_preview'] == true,
      );
    }
    final address = json['delivery_address'];
    final entry = OrderListEntry(
      id: id,
      storeId: store,
      storeName: _text(json, 'store_name'),
      status: status,
      statusLabel: status == OrderListStatus.unknown
          ? 'Status unavailable'
          : _text(json, 'status_label'),
      items: items.map((e) => e.item).toList(),
      fulfillment: FulfillmentMethod.homeDelivery,
      placedAt: _date(json['placed_at']),
      storeAddress: _optionalText(json['store_address']),
      total: amount(json['total_payable_paise']),
      paymentMethod: method.checkoutMethod,
      // Customer-facing COD label. Never inferred from fulfilment status.
      paymentStatus: orderPaymentLabel(method, payment),
      deliveryPartner: partner,
      deliveryAddress: address == null
          ? null
          : DeliveryAddress(
              name: _text(_map(address), 'recipient_name'),
              phone: _text(_map(address), 'contact_mobile'),
              line1: _text(_map(address), 'line1'),
              line2: _optionalText(_map(address)['line2']) ?? '',
              city: _text(_map(address), 'city'),
              region: _text(_map(address), 'state'),
              postalCode: _text(_map(address), 'postal_code'),
            ),
      charges: HistoricalOrderCharges(
        fulfillmentFee: amount(charges['fulfillment_fee_paise']),
        tax: amount(charges['tax_paise']),
        taxIncluded: charges['tax_included'] == true,
      ),
      cancellationRequested: cancel['requested'] == true,
      cancellationActor: _optionalText(cancel['actor']),
      cancellationReason: _optionalText(cancel['reason']),
      cancelledAt: _date(cancel['cancelled_at']),
      events: _timeline(status, json['events']),
    );
    // Validate authoritative fields even when not all are displayed by the UI.
    _integer(json['delivery_fee_paise']);
    _integer(json['tax_paise']);
    return OrderApiSnapshot(
      entry: entry,
      items: items,
      paymentState: payment,
      paymentMethodCode: method,
      cgstPaise: _integer(charges['cgst_paise']),
      sgstPaise: _integer(charges['sgst_paise']),
      igstPaise: _integer(charges['igst_paise']),
      subtotalPaise: _integer(json['subtotal_paise']),
      orderReference: _text(json, 'order_reference'),
      auditEvents: (json['events'] as List)
          .map((e) => OrderStatusApiEvent.fromJson(_map(e)))
          .toList(),
      cancellationRequestStatus: _optionalText(cancel['request_status']),
    );
  }
}

/// The immutable historical events supplied by 012, separate from six UI steps.
class OrderStatusApiEvent {
  const OrderStatusApiEvent({
    required this.id,
    required this.toStatus,
    required this.actorType,
    required this.createdAt,
    this.fromStatus,
    this.notes,
  });
  factory OrderStatusApiEvent.fromJson(Map<String, dynamic> json) =>
      OrderStatusApiEvent(
        id: _text(json, 'id'),
        toStatus: _text(json, 'to_status'),
        fromStatus: _optionalText(json['from_status']),
        actorType: _text(json, 'actor_type'),
        createdAt:
            _date(json['created_at']) ??
            (throw const FormatException('Missing event time')),
        notes: _optionalText(json['notes']),
      );
  final String id, toStatus, actorType;
  final String? fromStatus, notes;
  final DateTime createdAt;
}

const _stages = [
  'placed',
  'confirmed',
  'packing',
  'ready_for_delivery',
  'out_for_delivery',
  'delivered',
];
const _labels = [
  'Placed',
  'Confirmed',
  'Packing',
  'Ready for Delivery',
  'Out for Delivery',
  'Delivered',
];
List<OrderEventSnapshot> _timeline(OrderListStatus status, Object? raw) {
  if (raw is! List) throw const FormatException('Invalid order events');
  final events = raw.map(_map).toList();
  for (final e in events) {
    _text(e, 'id');
    _text(e, 'to_status');
    _date(e['created_at']);
  }
  if (status == OrderListStatus.cancelled) {
    return [
      for (final e in events.where(
        (e) =>
            _stages.contains(e['to_status']) && e['to_status'] != 'delivered',
      ))
        OrderEventSnapshot(
          id: _text(e, 'id'),
          label: _labels[_stages.indexOf(e['to_status'] as String)],
          state: OrderEventState.completed,
          timeLabel: e['created_at'] as String?,
        ),
      OrderEventSnapshot(
        id: 'cancelled',
        label: 'Cancelled',
        state: OrderEventState.current,
        timeLabel:
            events
                    .where((e) => e['to_status'] == 'cancelled')
                    .lastOrNull?['created_at']
                as String?,
      ),
    ];
  }
  final index = switch (status) {
    OrderListStatus.placed => 0,
    OrderListStatus.confirmed => 1,
    OrderListStatus.packing => 2,
    OrderListStatus.readyForDelivery || OrderListStatus.shipped => 3,
    OrderListStatus.outForDelivery => 4,
    OrderListStatus.delivered => 5,
    _ => -1,
  };
  return [
    for (var i = 0; i < _stages.length; i++)
      OrderEventSnapshot(
        id: _stages[i],
        label: _labels[i],
        state: i < index
            ? OrderEventState.completed
            : i == index
            ? OrderEventState.current
            : OrderEventState.upcoming,
        timeLabel:
            events
                    .where((e) => e['to_status'] == _stages[i])
                    .lastOrNull?['created_at']
                as String?,
      ),
  ];
}

enum OrderCancellationStatus {
  cancelled,
  alreadyCancelled,
  requested,
  alreadyPending,
}

class OrderCancellationResult {
  const OrderCancellationResult(this.status, this.orderId, {this.requestId});
  factory OrderCancellationResult.fromJson(Map<String, dynamic> json) =>
      OrderCancellationResult(
        switch (json['status']) {
          'CANCELLED' => OrderCancellationStatus.cancelled,
          'ALREADY_CANCELLED' => OrderCancellationStatus.alreadyCancelled,
          'CANCELLATION_REQUESTED' => OrderCancellationStatus.requested,
          'CANCELLATION_REQUEST_ALREADY_PENDING' =>
            OrderCancellationStatus.alreadyPending,
          _ => throw const FormatException('Unknown cancellation result'),
        },
        _text(json, 'order_id'),
        requestId: _optionalText(json['request_id']),
      );
  final OrderCancellationStatus status;
  final String orderId;
  final String? requestId;
  bool get needsReview =>
      status == OrderCancellationStatus.requested ||
      status == OrderCancellationStatus.alreadyPending;
}

/// 019's receipt lookup is collector-scoped, NOT a customer receipt API. Parsing
/// is prepared for contract tests only; no customer provider invokes that RPC.
class CodCollectionReceipt {
  const CodCollectionReceipt({
    required this.orderId,
    required this.receiptId,
    required this.amountPaise,
    required this.collectedAt,
  });
  factory CodCollectionReceipt.fromJson(Map<String, dynamic> json) {
    if (json['status'] != 'COMPLETED' ||
        json['order_status'] != 'delivered' ||
        json['payment_status'] != 'collected') {
      throw const FormatException('Invalid COD receipt');
    }
    return CodCollectionReceipt(
      orderId: _text(json, 'order_id'),
      receiptId: _text(json, 'receipt_id'),
      amountPaise: _integer(json['amount_paise']),
      collectedAt:
          _date(json['collected_at']) ??
          (throw const FormatException('Missing collection time')),
    );
  }
  final String orderId, receiptId;
  final int amountPaise;
  final DateTime collectedAt;
}
