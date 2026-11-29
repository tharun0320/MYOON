import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wearnow_customer/features/orders/presentation/providers/orders_provider.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/auth/domain/repositories/auth_repository.dart';
import 'package:wearnow_customer/features/orders/data/stage3_orders_repository.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_list_entry.dart';

void main() {
  test(
    'configured authentication cannot load fictional order records',
    () async {
      final container = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(_Connected())],
      );
      addTearDown(container.dispose);
      expect(await container.read(ordersEntriesProvider(true).future), isEmpty);
    },
  );
  test(
    'dispatch and later stages cannot cancel; missing event times stay absent',
    () async {
      final rows = await Stage3OrdersRepository().getOrders();
      expect(rows[2].cancellationNeedsReview, true);
      expect(rows.last.canCancelPreview, false);
      for (final status in [
        OrderListStatus.readyForDispatch,
        OrderListStatus.readyForDelivery,
        OrderListStatus.shipped,
        OrderListStatus.outForDelivery,
        OrderListStatus.delivered,
        OrderListStatus.cancelled,
        OrderListStatus.unknown,
      ]) {
        final record = OrderListEntry(
          id: 'eligibility',
          storeId: 'store',
          storeName: 'Sample',
          status: status,
          statusLabel: status.name,
          items: const [],
          fulfillment: rows.first.fulfillment,
          isSample: true,
        );
        expect(record.canCancelPreview, false);
      }
      expect(rows.first.events.map((e) => e.label), [
        'Placed',
        'Confirmed',
        'Packing',
        'Ready for Delivery',
        'Out for Delivery',
        'Delivered',
      ]);
      expect(rows.first.events.skip(1).every((e) => e.timeLabel == null), true);
    },
  );
  test('instant cancellation moves a whole preview order to Past', () async {
    final repo = Stage3OrdersRepository();
    final before = await repo.getOrders();
    await repo.cancel(before.first.id, 'Ordered by mistake');
    final after = await repo.getOrders();
    expect(after.first.status, OrderListStatus.cancelled);
    expect(after.first.cancellationReason, 'Ordered by mistake');
    expect(after.first.items, before.first.items);
    expect(OrdersProjection(after, OrdersTab.past).past.length, 2);
  });
  test('packing requests review without falsely cancelling', () async {
    final repo = Stage3OrdersRepository();
    await repo.cancel('MY-PREVIEW-003', 'Changed my mind');
    final order = (await repo.getOrders())[2];
    expect(order.cancellationRequested, true);
    expect(order.status.isPast, false);
  });
  test('delivered cancellation and blank reason are rejected', () async {
    final repo = Stage3OrdersRepository();
    await expectLater(
      repo.cancel('MY-PREVIEW-004', 'Changed my mind'),
      throwsStateError,
    );
    await expectLater(repo.cancel('MY-PREVIEW-001', ''), throwsArgumentError);
  });
  test('failed preview submission preserves order and can retry', () async {
    final repo = Stage3OrdersRepository(failNextCancellation: true);
    await expectLater(
      repo.cancel('MY-PREVIEW-001', 'Changed my mind'),
      throwsStateError,
    );
    expect((await repo.getOrders()).first.status, OrderListStatus.placed);
    await repo.cancel('MY-PREVIEW-001', 'Changed my mind');
    expect((await repo.getOrders()).first.status, OrderListStatus.cancelled);
  });
}

class _Connected extends ConnectedAuthRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
