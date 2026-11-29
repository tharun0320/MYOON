import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/orders/data/stage3_orders_repository.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_list_entry.dart';
import 'package:wearnow_customer/features/orders/domain/orders_failure.dart';

void main() {
  test(
    'full offline scenario covers seven statuses with stable pagination',
    () async {
      final repo = Stage3OrdersRepository(includeAllStages: true);
      final first = await repo.getPage(limit: 3, offset: 0);
      final second = await repo.getPage(limit: 3, offset: first.nextOffset);
      final third = await repo.getPage(limit: 3, offset: second.nextOffset);
      expect({...first.orders, ...second.orders, ...third.orders}.length, 7);
      expect(third.hasMore, false);
      expect(
        (await repo.getOrders()).map((e) => e.status).toSet(),
        containsAll([
          OrderListStatus.placed,
          OrderListStatus.confirmed,
          OrderListStatus.packing,
          OrderListStatus.readyForDelivery,
          OrderListStatus.outForDelivery,
          OrderListStatus.delivered,
          OrderListStatus.cancelled,
        ]),
      );
      expect(await repo.getOrder('missing'), isNull);
    },
  );
  test(
    'offline cancellation uses exact typed review/instant semantics',
    () async {
      final repo = Stage3OrdersRepository();
      final request = await repo.cancelOrder(
        'MY-PREVIEW-003',
        'Changed my mind',
      );
      expect(request.needsReview, true);
      expect(
        (await repo.getOrder('MY-PREVIEW-003'))!.status,
        OrderListStatus.packing,
      );
      final cancelled = await repo.cancelOrder(
        'MY-PREVIEW-001',
        'Changed my mind',
      );
      expect(cancelled.needsReview, false);
      expect(
        (await repo.cancelOrder(
          'MY-PREVIEW-001',
          'Changed my mind',
        )).status.name,
        'alreadyCancelled',
      );
    },
  );
  test(
    'retry policy preserves UUID and stops permanent/unsafe failures',
    () async {
      const policy = OrdersRetryPolicy();
      const id = '00000000-0000-4000-8000-000000000001';
      final ids = <String?>[];
      final value = await policy.run(
        (requestId) async {
          ids.add(requestId);
          if (ids.length < 3) {
            throw const OrdersFailure(OrdersFailureKind.serialization);
          }
          return 42;
        },
        safety: OrdersOperationSafety.provenRequestIdempotency,
        requestId: id,
        wait: (_) async {},
      );
      expect(value, 42);
      expect(ids, [id, id, id]);
      for (final kind in [
        OrdersFailureKind.orderState,
        OrdersFailureKind.authorization,
      ]) {
        var calls = 0;
        await expectLater(
          policy.run(
            (_) async {
              calls++;
              throw OrdersFailure(kind);
            },
            safety: OrdersOperationSafety.readOnly,
            wait: (_) async {},
          ),
          throwsA(isA<OrdersFailure>()),
        );
        expect(calls, 1);
      }
      var calls = 0;
      await expectLater(
        policy.run(
          (_) async {
            calls++;
            throw const OrdersFailure(OrdersFailureKind.connection);
          },
          safety: OrdersOperationSafety.unsafeMutation,
          wait: (_) async {},
        ),
        throwsA(isA<OrdersFailure>()),
      );
      expect(calls, 1);
    },
  );
  test(
    'transient retries stop at three attempts and timeout stays private',
    () async {
      var calls = 0;
      await expectLater(
        const OrdersRetryPolicy().run(
          (_) async {
            calls++;
            throw TimeoutException('secret request content');
          },
          safety: OrdersOperationSafety.readOnly,
          wait: (_) async {},
        ),
        throwsA(
          isA<OrdersFailure>()
              .having((e) => e.kind, 'kind', OrdersFailureKind.timeout)
              .having(
                (e) => e.message.contains('secret'),
                'safe message',
                false,
              ),
        ),
      );
      expect(calls, 3);
      await expectLater(
        const OrdersRetryPolicy().run(
          (_) async {
            calls++;
            return 1;
          },
          safety: OrdersOperationSafety.provenRequestIdempotency,
          requestId: 'invalid',
        ),
        throwsA(isA<OrdersFailure>()),
      );
      expect(calls, 3);
    },
  );
}
