import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/orders/data/stage3_orders_repository.dart';
import 'package:wearnow_customer/features/orders/domain/models/orders_api_contract.dart';
import 'package:wearnow_customer/features/orders/presentation/providers/orders_provider.dart';
import 'package:wearnow_customer/features/auth/data/repositories/preview_auth_repository.dart';
import 'package:wearnow_customer/features/auth/domain/models/auth_user.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';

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

class _Delayed extends Stage3OrdersRepository {
  _Delayed() : super(includeAllStages: true);
  final pending = Completer<OrdersPage>();
  int calls = 0;
  @override
  Future<OrdersPage> getPage({int limit = 20, int offset = 0}) {
    calls++;
    return pending.future;
  }
}

class _FailPage extends Stage3OrdersRepository {
  @override
  Future<OrdersPage> getPage({int limit = 20, int offset = 0}) async =>
      throw const FormatException('synthetic unavailable page');
}

void main() {
  test('direct details remain available when history loading fails', () async {
    final c = ProviderContainer(
      overrides: [
        sampleOrdersRepositoryProvider.overrideWithValue(_FailPage()),
      ],
    );
    addTearDown(c.dispose);
    final sub = c.listen(ordersEntriesProvider(true), (_, _) {});
    addTearDown(sub.close);
    await expectLater(
      c.read(ordersEntriesProvider(true).future),
      throwsA(anything),
    );
    expect(
      (await c.read(
        orderDetailsProvider((id: 'MY-PREVIEW-001', sample: true)).future,
      ))!.id,
      'MY-PREVIEW-001',
    );
  });
  test(
    'paged provider deduplicates load-more and refresh resets offset',
    () async {
      final c = ProviderContainer(
        overrides: [
          sampleOrdersRepositoryProvider.overrideWithValue(
            Stage3OrdersRepository(includeAllStages: true),
          ),
          ordersPageSizeProvider.overrideWithValue(3),
        ],
      );
      addTearDown(c.dispose);
      final sub = c.listen(ordersEntriesProvider(true), (_, _) {});
      addTearDown(sub.close);
      expect((await c.read(ordersEntriesProvider(true).future)).length, 3);
      final feed = c.read(ordersFeedProvider(true).notifier);
      await Future.wait([feed.loadMore(), feed.loadMore()]);
      expect((await c.read(ordersEntriesProvider(true).future)).length, 6);
      await feed.refresh();
      expect((await c.read(ordersEntriesProvider(true).future)).length, 3);
    },
  );
  test('direct detail lookup works beyond first page', () async {
    final c = ProviderContainer(
      overrides: [
        sampleOrdersRepositoryProvider.overrideWithValue(
          Stage3OrdersRepository(includeAllStages: true),
        ),
        ordersPageSizeProvider.overrideWithValue(1),
      ],
    );
    addTearDown(c.dispose);
    expect(
      (await c.read(
        orderDetailsProvider((id: 'MY-PREVIEW-006', sample: true)).future,
      ))!.id,
      'MY-PREVIEW-006',
    );
  });
  test(
    'login clears preview, rejects stale completion and clears on logout',
    () async {
      final auth = _Auth();
      addTearDown(auth.events.close);
      final repo = _Delayed();
      final c = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          sampleOrdersRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(c.dispose);
      final sub = c.listen(ordersEntriesProvider(true), (_, _) {});
      addTearDown(sub.close);
      await Future<void>.delayed(Duration.zero);
      expect(c.read(ordersEntriesProvider(true)).isLoading, true);
      auth.switchTo('synthetic-account');
      await Future<void>.delayed(Duration.zero);
      repo.pending.complete(await Stage3OrdersRepository().getPage());
      expect(await c.read(ordersEntriesProvider(true).future), isEmpty);
      auth.switchTo(null);
      await Future<void>.delayed(Duration.zero);
      expect(
        c.read(ordersCancellationProvider('MY-PREVIEW-001')).value,
        isNull,
      );
    },
  );
  test(
    'default normal repository remains empty with no preview opt-in',
    () async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(await c.read(ordersEntriesProvider(false).future), isEmpty);
    },
  );
  test(
    'cancellation goes through provider and refreshes preview only',
    () async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final sub = c.listen(ordersEntriesProvider(true), (_, _) {});
      addTearDown(sub.close);
      await c.read(ordersEntriesProvider(true).future);
      await c
          .read(ordersCancellationProvider('MY-PREVIEW-001').notifier)
          .submit('Changed my mind');
      final entries = await c.read(ordersEntriesProvider(true).future);
      expect(entries.first.cancellationReason, 'Changed my mind');
    },
  );
}
