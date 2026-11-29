import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/orders/domain/models/orders_api_contract.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_list_entry.dart';
import 'package:wearnow_customer/features/orders/domain/orders_failure.dart';

Map<String, dynamic> rpcOrder({String status = 'placed'}) => {
  'id': 'synthetic-order',
  'order_reference': 'MY-SYNTHETIC',
  'store_id': 'synthetic-store',
  'store_name': 'TEST ONLY Boutique',
  'status': status,
  'status_label': status,
  'fulfillment': 'home_delivery',
  'placed_at': '2026-11-09T10:00:00Z',
  'currency': 'INR',
  'subtotal_paise': 150000,
  'delivery_fee_paise': 10000,
  'tax_paise': 8668,
  'total_payable_paise': 160000,
  'payment_method': 'cash_on_delivery',
  'payment_status': 'pending_collection',
  'cancellation': {'requested': false},
  'charges': {
    'fulfillment_fee_paise': 10000,
    'tax_paise': 8668,
    'cgst_paise': 4335,
    'sgst_paise': 4333,
    'igst_paise': 0,
    'tax_included': true,
  },
  'items': [
    {
      'id': 'synthetic-item',
      'product_id': 'p',
      'offer_id': 'o',
      'variant_id': null,
      'name': 'TEST ONLY dress',
      'quantity': 1,
      'unit_price_paise': 150000,
      'line_total_paise': 150000,
      'tax_paise': 7143,
      'cgst_paise': 3572,
      'sgst_paise': 3571,
      'igst_paise': 0,
    },
  ],
  'events': [
    {
      'id': 'event',
      'from_status': null,
      'to_status': 'placed',
      'label': 'Placed',
      'actor_type': 'customer',
      'created_at': '2026-11-09T10:00:00Z',
    },
  ],
};

void main() {
  test('RPC list preserves authoritative snapshots and pagination', () {
    final page = OrdersPage.fromJson({
      'orders': [rpcOrder()],
      'pagination': {'limit': 1, 'offset': 0, 'total_count': 2},
    });
    expect(page.hasMore, true);
    expect(page.nextOffset, 1);
    expect(page.orders.single.total!.unitMinor, 160000);
    final snapshot = OrdersDetails.fromJson({'order': rpcOrder()}).snapshot!;
    expect(snapshot.subtotalPaise, 150000);
    expect(snapshot.orderReference, 'MY-SYNTHETIC');
    expect(snapshot.auditEvents.single.toStatus, 'placed');
    expect(
      page.orders.single.items.single.recordedLineTotal!.unitMinor,
      150000,
    );
    expect(() => page.orders.clear(), throwsUnsupportedError);
  });
  test('details envelope null is not-found; malformed amounts fail closed', () {
    expect(OrdersDetails.fromJson({'order': null}).order, isNull);
    expect(
      () => OrdersDetails.fromJson({
        'order': {...rpcOrder(), 'total_payable_paise': 1.5},
      }),
      throwsFormatException,
    );
    expect(() => OrdersDetails.fromJson({}), throwsFormatException);
  });
  test('six stages plus legacy shipped and unknown statuses are safe', () {
    final entry = OrdersDetails.fromJson({
      'order': rpcOrder(status: 'out_for_delivery'),
    }).order!;
    expect(entry.events.map((e) => e.label), [
      'Placed',
      'Confirmed',
      'Packing',
      'Ready for Delivery',
      'Out for Delivery',
      'Delivered',
    ]);
    expect(entry.events[4].state, OrderEventState.current);
    final unknown = OrdersDetails.fromJson({
      'order': rpcOrder(status: 'FUTURE_STATUS'),
    }).order!;
    expect(unknown.status, OrderListStatus.unknown);
    expect(unknown.canCancelPreview, false);
    expect(
      OrdersDetails.fromJson({'order': rpcOrder(status: 'shipped')})
          .order!
          .status,
      OrderListStatus.shipped,
    );
  });
  test('contact requires active order-bound authorized assignment', () {
    final contact = {
      'order_id': 'synthetic-order',
      'assignment_id': 'a',
      'state': 'available',
      'authorized': true,
      'name': 'TEST ONLY Rider',
      'phone_number': '+919999999999',
      'call_available': true,
      'message_available': false,
      'tracking_available': true,
      'is_preview': false,
    };
    for (final status in ['placed', 'confirmed', 'delivered', 'cancelled']) {
      expect(
        OrdersDetails.fromJson({
          'order': {...rpcOrder(status: status), 'delivery_partner': contact},
        }).order!.deliveryPartner,
        isNull,
      );
    }
    final entry = OrdersDetails.fromJson({
      'order': {
        ...rpcOrder(status: 'ready_for_delivery'),
        'delivery_partner': contact,
      },
    }).order!;
    expect(entry.deliveryPartner!.canCall, true);
    expect(entry.deliveryPartner!.canMessage, false);
    expect(
      OrdersDetails.fromJson({
        'order': {
          ...rpcOrder(status: 'out_for_delivery'),
          'delivery_partner': {...contact, 'order_id': 'foreign'},
        },
      }).order!.deliveryPartner,
      isNull,
    );
  });
  test('cancelled timeline stops and cancellation response is typed', () {
    final entry = OrdersDetails.fromJson({
      'order': {
        ...rpcOrder(status: 'cancelled'),
        'cancellation': {
          'requested': false,
          'actor': 'customer',
          'reason': 'TEST ONLY',
        },
      },
    }).order!;
    expect(entry.events.last.label, 'Cancelled');
    expect(entry.events.any((e) => e.label == 'Delivered'), false);
    expect(
      OrderCancellationResult.fromJson({
        'status': 'CANCELLATION_REQUESTED',
        'order_id': 'synthetic-order',
        'request_id': 'r',
      }).needsReview,
      true,
    );
  });
  for (final code in ['42501', '22023', '55000', '40001', '40P01']) {
    test('typed SQLSTATE $code is safely mapped', () {
      final error = OrdersFailure.fromResponse(httpStatus: 500, code: code);
      expect(error.message, isNotEmpty);
      expect(error.transient, ['40001', '40P01'].contains(code));
      expect(error.toString().contains('secret'), false);
    });
  }
  test('COD receipt parses only completed collector contract', () {
    final receipt = CodCollectionReceipt.fromJson({
      'status': 'COMPLETED',
      'order_id': 'o',
      'receipt_id': 'r',
      'amount_paise': 160000,
      'collected_at': '2026-11-09T11:00:00Z',
      'order_status': 'delivered',
      'payment_status': 'collected',
    });
    expect(receipt.amountPaise, 160000);
    expect(
      () => CodCollectionReceipt.fromJson({'status': 'NOT_FOUND'}),
      throwsFormatException,
    );
  });
  test('malformed optional fields fail with safe FormatException', () {
    for (final field in ['store_address']) {
      expect(
        () => OrdersDetails.fromJson({
          'order': {...rpcOrder(), field: 123},
        }),
        throwsFormatException,
      );
    }
    expect(
      () => OrdersPage.fromJson({
        'orders': [rpcOrder(), rpcOrder()],
        'pagination': {'limit': 2, 'offset': 0, 'total_count': 2},
      }),
      throwsFormatException,
    );
  });
  test('all seven backend statuses and cancellation eligibility are exact', () {
    for (final status in [
      'placed',
      'confirmed',
      'packing',
      'ready_for_delivery',
      'out_for_delivery',
      'delivered',
      'cancelled',
    ]) {
      final snapshot = OrdersDetails.fromJson({
        'order': rpcOrder(status: status),
      }).snapshot!;
      expect(snapshot.entry.status, isNot(OrderListStatus.unknown));
      expect(snapshot.cancellationEligibility, switch (status) {
        'placed' || 'confirmed' => CancellationEligibility.immediate,
        'packing' => CancellationEligibility.requestReview,
        _ => CancellationEligibility.unavailable,
      });
    }
    expect(
      OrdersFailure.fromResponse(httpStatus: 401).kind,
      OrdersFailureKind.authentication,
    );
    expect(
      OrdersFailure.fromResponse(httpStatus: 403).kind,
      OrdersFailureKind.authorization,
    );
    expect(
      OrdersFailure.fromResponse(
        httpStatus: 599,
        code: 'secret-token-never-print',
      ).toString().contains('secret'),
      false,
    );
  });
}
