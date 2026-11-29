import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/orders/data/stage3_orders_repository.dart';
import 'package:wearnow_customer/features/orders/data/delivery_assignment_preview.dart';
import 'package:wearnow_customer/features/orders/domain/models/orders_api_contract.dart';
import 'package:wearnow_customer/features/orders/domain/orders_failure.dart';
import 'package:wearnow_customer/features/orders/presentation/providers/orders_provider.dart';
import 'package:wearnow_customer/features/auth/data/repositories/preview_auth_repository.dart';
import 'package:wearnow_customer/features/auth/domain/models/auth_user.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_list_entry.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/order_tracking_screen.dart';

class _Auth extends PreviewAuthRepository {
  final events = StreamController<AuthUser?>.broadcast(sync: true);
  AuthUser? user;
  @override
  AuthUser? get currentUser => user;
  @override
  Stream<AuthUser?> get authStateChanges => events.stream;
  void switchTo(String? id) {
    user = id == null ? null : AuthUser(id: id);
    events.add(user);
  }
}

class _SlowPage extends Stage3OrdersRepository {
  _SlowPage() : super(includeAllStages: true);
  final pending = Completer<OrdersPage>();
  bool fail = false;
  bool delayInitial = false;
  @override
  Future<OrdersPage> getPage({int limit = 20, int offset = 0}) {
    if (offset > 0 || delayInitial) {
      if (fail) {
        fail = false;
        throw const OrdersFailure(OrdersFailureKind.connection);
      }
      return pending.future;
    }
    return super.getPage(limit: limit, offset: offset);
  }
}

class _SlowCancellation extends Stage3OrdersRepository {
  final pending = Completer<OrderCancellationResult>();
  @override
  Future<OrderCancellationResult> cancelOrder(String id, String reason) =>
      pending.future;
}

class _FailedDetail extends Stage3OrdersRepository {
  int calls = 0;
  @override
  Future<OrderListEntry?> getOrder(String id) async {
    if (calls++ == 0) throw const OrdersFailure(OrdersFailureKind.connection);
    return super.getOrder(id);
  }
}

void main() {
  testWidgets('tracking Retry retries direct paged details', (t) async {
    final repo = _FailedDetail();
    await t.pumpWidget(
      ProviderScope(
        overrides: [sampleOrdersRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(
          home: OrderTrackingScreen(
            orderId: 'MY-PREVIEW-001',
            previewSamples: true,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(repo.calls, 1);
    await t.tap(find.text('Tracking unavailable · Retry'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(repo.calls, 2);
    expect(t.takeException(), isNull);
  });
  test('refresh discards an overlapping old page', () async {
    final repo = _SlowPage();
    final c = ProviderContainer(
      overrides: [
        sampleOrdersRepositoryProvider.overrideWithValue(repo),
        ordersPageSizeProvider.overrideWithValue(3),
      ],
    );
    addTearDown(c.dispose);
    final sub = c.listen(ordersEntriesProvider(true), (_, _) {});
    addTearDown(sub.close);
    await c.read(ordersEntriesProvider(true).future);
    final feed = c.read(ordersFeedProvider(true).notifier);
    final loading = feed.loadMore();
    expect(c.read(ordersFeedProvider(true)).value!.loadingMore, true);
    await feed.refresh();
    repo.pending.complete(
      await Stage3OrdersRepository(includeAllStages: true)
          .getPage(limit: 3, offset: 3),
    );
    await loading;
    expect((await c.read(ordersEntriesProvider(true).future)).length, 3);
  });
  test('failed page retains previous rows and can retry explicitly', () async {
    final repo = _SlowPage()..fail = true;
    final c = ProviderContainer(
      overrides: [
        sampleOrdersRepositoryProvider.overrideWithValue(repo),
        ordersPageSizeProvider.overrideWithValue(3),
      ],
    );
    addTearDown(c.dispose);
    final sub = c.listen(ordersEntriesProvider(true), (_, _) {});
    addTearDown(sub.close);
    await c.read(ordersEntriesProvider(true).future);
    final feed = c.read(ordersFeedProvider(true).notifier);
    await feed.loadMore();
    expect(c.read(ordersFeedProvider(true)).value!.orders.length, 3);
    expect(
      c.read(ordersFeedProvider(true)).value!.loadMoreFailure!.kind,
      OrdersFailureKind.connection,
    );
    repo.pending.complete(
      await Stage3OrdersRepository(includeAllStages: true)
          .getPage(limit: 3, offset: 3),
    );
    await feed.loadMore();
    expect(c.read(ordersFeedProvider(true)).value!.orders.length, 6);
  });
  test(
    'failed initial load has no automatic retry and explicit refresh recovers',
    () async {
      final c = ProviderContainer(
        overrides: [
          sampleOrdersRepositoryProvider.overrideWithValue(
            Stage3OrdersRepository(failNextLoad: true),
          ),
        ],
      );
      addTearDown(c.dispose);
      final sub = c.listen(ordersEntriesProvider(true), (_, _) {});
      addTearDown(sub.close);
      await expectLater(
        c.read(ordersEntriesProvider(true).future),
        throwsA(isA<OrdersFailure>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(c.read(ordersEntriesProvider(true)).hasError, true);
      await c.read(ordersFeedProvider(true).notifier).refresh();
      expect((await c.read(ordersEntriesProvider(true).future)).length, 4);
    },
  );
  test(
    'autoDispose ignores a late load after the last subscriber leaves',
    () async {
      final repo = _SlowPage()..delayInitial = true;
      final c = ProviderContainer(
        overrides: [sampleOrdersRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(c.dispose);
      final sub = c.listen(ordersEntriesProvider(true), (_, _) {});
      await Future<void>.delayed(Duration.zero);
      sub.close();
      await c.pump();
      await c.pump();
      expect(c.exists(ordersFeedProvider(true)), false);
      repo.pending.complete(await Stage3OrdersRepository().getPage());
      await Future<void>.delayed(Duration.zero);
    },
  );
  test('assignment and fixture mutations reset across login/logout', () async {
    final auth = _Auth();
    addTearDown(auth.events.close);
    final c = ProviderContainer(
      overrides: [authRepositoryProvider.overrideWithValue(auth)],
    );
    addTearDown(c.dispose);
    final sub = c.listen(ordersEntriesProvider(true), (_, _) {});
    addTearDown(sub.close);
    await c.read(ordersEntriesProvider(true).future);
    c.read(deliveryAssignmentPreviewProvider.notifier).accept('Partner A');
    final state = c.read(deliveryAssignmentPreviewProvider.notifier);
    expect(state.contact('MY-PREVIEW-002'), isNotNull);
    auth.switchTo('synthetic-A');
    await c.pump();
    expect(
      c
          .read(deliveryAssignmentPreviewProvider.notifier)
          .contact('MY-PREVIEW-002'),
      isNull,
    );
    auth.switchTo(null);
    await c.pump();
    expect(c.read(deliveryAssignmentPreviewProvider), isNull);
  });
  test('account switch cannot publish in-flight cancellation result', () async {
    final auth = _Auth();
    addTearDown(auth.events.close);
    final repo = _SlowCancellation();
    final c = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        sampleOrdersRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(c.dispose);
    final sub = c.listen(
      ordersCancellationProvider('MY-PREVIEW-001'),
      (_, _) {},
    );
    addTearDown(sub.close);
    final pending = c
        .read(ordersCancellationProvider('MY-PREVIEW-001').notifier)
        .submit('Changed my mind');
    final assertion = expectLater(pending, throwsA(isA<OrdersFailure>()));
    auth.switchTo('synthetic-B');
    await c.pump();
    repo.pending.complete(
      const OrderCancellationResult(
        OrderCancellationStatus.cancelled,
        'MY-PREVIEW-001',
      ),
    );
    await assertion;
    expect(c.read(ordersCancellationProvider('MY-PREVIEW-001')).value, isNull);
  });
}
