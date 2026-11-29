import 'package:flutter/foundation.dart';

import '../../checkout/domain/checkout_models.dart';
import '../../../core/commerce/commerce_models.dart';
import '../domain/models/order_list_entry.dart';
import '../domain/models/orders_api_contract.dart';
import '../domain/orders_failure.dart';

import '../domain/repositories/orders_repository.dart';

/// Fictional development fixtures only; no network, cart or payment operations.
class Stage3OrdersRepository implements PagedOrdersRepository {
  Stage3OrdersRepository({
    this.failNextCancellation = false,
    this.includeAllStages = false,
    this.empty = false,
    this.failNextLoad = false,
  });
  bool failNextCancellation;
  bool failNextLoad;
  final bool includeAllStages, empty;
  List<OrderListEntry>? _orders;
  @override
  Future<List<OrderListEntry>> getOrders() async {
    if (!kDebugMode) throw StateError('Order samples are development-only');
    if (failNextLoad) {
      failNextLoad = false;
      throw const OrdersFailure(OrdersFailureKind.connection);
    }
    if (empty) return const [];
    return List.unmodifiable(_orders ??= _fixtures());
  }

  @override
  Future<OrdersPage> getPage({int limit = 20, int offset = 0}) async {
    if (limit < 1 || limit > 100 || offset < 0) {
      throw const OrdersFailure(OrdersFailureKind.invalidInput);
    }
    final orders = await getOrders();
    return OrdersPage(
      orders: orders.skip(offset).take(limit).toList(),
      limit: limit,
      offset: offset,
      totalCount: orders.length,
    );
  }

  @override
  Future<OrderListEntry?> getOrder(String id) async =>
      (await getOrders()).where((e) => e.id == id).firstOrNull;

  @override
  Future<OrderCancellationResult> cancelOrder(String id, String reason) async {
    final order = await getOrder(id);
    if (reason.trim().isEmpty) {
      throw const OrdersFailure(OrdersFailureKind.invalidInput);
    }
    if (order?.status == OrderListStatus.cancelled) {
      return OrderCancellationResult(
        OrderCancellationStatus.alreadyCancelled,
        id,
      );
    }
    if (order?.cancellationRequested == true) {
      return OrderCancellationResult(
        OrderCancellationStatus.alreadyPending,
        id,
      );
    }
    if (order == null || !order.canCancelPreview) {
      throw const OrdersFailure(OrdersFailureKind.orderState);
    }
    try {
      await cancel(id, reason);
    } on StateError {
      throw const OrdersFailure(OrdersFailureKind.connection);
    }
    return OrderCancellationResult(
      order.cancellationNeedsReview
          ? OrderCancellationStatus.requested
          : OrderCancellationStatus.cancelled,
      id,
    );
  }

  Future<void> cancel(String id, String reason) async {
    if (reason.trim().isEmpty) {
      throw ArgumentError('Select a cancellation reason');
    }
    final orders = await getOrders();
    final index = orders.indexWhere((o) => o.id == id);
    if (index < 0 || !orders[index].canCancelPreview) {
      throw StateError('Cancellation is unavailable for this preview order');
    }
    if (failNextCancellation) {
      failNextCancellation = false;
      throw StateError(
        'Preview request failed. No order changed. Please retry.',
      );
    }
    _orders = [...orders]
      ..[index] = orders[index].withCancellation(
        reason,
        DateTime(2026, 11, 9, 10, 30),
        actor: 'customer',
      );
  }

  List<OrderListEntry> _fixtures() => [
    for (final (i, status, label) in [
      (1, OrderListStatus.placed, 'Placed'),
      (2, OrderListStatus.confirmed, 'Confirmed'),
      (3, OrderListStatus.packing, 'Packing'),
      (4, OrderListStatus.delivered, 'Delivered'),
      if (includeAllStages) ...[
        (5, OrderListStatus.readyForDelivery, 'Ready for Delivery'),
        (6, OrderListStatus.outForDelivery, 'Out for Delivery'),
        (7, OrderListStatus.cancelled, 'Cancelled'),
      ],
    ])
      OrderListEntry(
        id: 'MY-PREVIEW-00$i',
        storeId: 'preview-boutique',
        storeName: 'MYOON Sample Boutique',
        status: status,
        statusLabel: label,
        placedAt: DateTime(2026, 11, 9, 10),
        dateLabel: '9 Nov 2026 · 10:00 AM',
        fulfillment: FulfillmentMethod.homeDelivery,
        isSample: true,
        paymentStatus: status == OrderListStatus.delivered
            ? 'Collected · preview only'
            : status == OrderListStatus.cancelled
            ? 'Voided · preview only'
            : 'Pending collection · preview only',
        paymentMethod: CheckoutPaymentMethod.cashOnDelivery,
        deliveryAddress: const DeliveryAddress(
          name: 'Preview Customer',
          line1: 'TEST ONLY — Example Lane',
          city: 'Chennai',
          region: 'Tamil Nadu',
          postalCode: '600018',
          phone: '9999999999',
        ),
        total: const Money(currency: 'INR', unitMinor: 160000),
        charges: const HistoricalOrderCharges(
          taxIncluded: true,
          fulfillmentFee: Money(currency: 'INR', unitMinor: 10000),
          tax: Money(currency: 'INR', unitMinor: 8668),
        ),
        items: const [
          OrderListItem(
            productId: 'preview-dress',
            storeId: 'preview-boutique',
            name: 'Sample Blue Kurta',
            image: 'assets/images/products/kurta_blue.jpg',
            quantity: 1,
            size: 'M',
            color: 'Blue',
            unitPrice: Money(currency: 'INR', unitMinor: 150000),
          ),
        ],
        events: [
          for (final (step, name) in [
            (0, 'Placed'),
            (1, 'Confirmed'),
            (2, 'Packing'),
            (3, 'Ready for Delivery'),
            (4, 'Out for Delivery'),
            (5, 'Delivered'),
          ].where((e) => status != OrderListStatus.cancelled || e.$1 == 0))
            OrderEventSnapshot(
              id: 'step-$step',
              label: name,
              state:
                  step <
                      (i == 4
                          ? 5
                          : i == 5
                          ? 3
                          : i == 6
                          ? 4
                          : i - 1)
                  ? OrderEventState.completed
                  : step ==
                        (i == 4
                            ? 5
                            : i == 5
                            ? 3
                            : i == 6
                            ? 4
                            : i - 1)
                  ? OrderEventState.current
                  : OrderEventState.upcoming,
              timeLabel: step == 0 ? '9 Nov 2026 · 10:00 AM' : null,
            ),
          if (status == OrderListStatus.cancelled)
            const OrderEventSnapshot(
              id: 'cancelled',
              label: 'Cancelled',
              state: OrderEventState.current,
              timeLabel: '9 Nov 2026 · 10:30 AM',
            ),
        ],
      ),
  ];
}
