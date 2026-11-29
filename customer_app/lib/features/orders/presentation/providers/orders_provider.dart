import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../../../auth/domain/repositories/auth_repository.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/stage3_orders_repository.dart';
import '../../data/supabase_orders_repository.dart';
import '../../domain/models/order_list_entry.dart';
import '../../domain/repositories/orders_repository.dart';
import '../../domain/models/orders_api_contract.dart';
import '../../domain/orders_failure.dart';
import 'orders_access_provider.dart';
export 'orders_access_provider.dart';

final ordersBackendEnabledProvider = Provider<bool>(
  (ref) => OrdersBackendConfig.enabled,
);

final ordersRpcProvider = Provider<OrdersRpc>(
  (ref) =>
      (function, params) =>
          Supabase.instance.client.rpc(function, params: params),
);

/// Live reads only when the opt-in flag is on, Auth is configured and a
/// customer is signed in. Rebuilt on every account change, so feeds and
/// details never keep another account's orders.
final ordersRepositoryProvider = Provider<OrdersRepository>((ref) {
  // Flag off (the default) keeps the pre-existing behaviour with no auth reads.
  if (!ref.watch(ordersBackendEnabledProvider)) {
    return const EmptyOrdersRepository();
  }
  final auth = ref.watch(authRepositoryProvider);
  if (!auth.isConfigured) return const EmptyOrdersRepository();
  final userId = ref.watch(ordersAccountProvider);
  if (userId == null) return const EmptyOrdersRepository();
  return SupabaseOrdersRepository(
    rpc: ref.watch(ordersRpcProvider),
    currentUserId: () => auth.currentUser?.id,
    userId: userId,
  );
});
final sampleOrdersRepositoryProvider = Provider.autoDispose<OrdersRepository>((
  ref,
) {
  // Recreate all local fixture mutations after any auth transition.
  ref.watch(ordersPreviewAllowedProvider);
  return Stage3OrdersRepository(includeAllStages: true);
});
final ordersPageSizeProvider = Provider<int>((ref) => 20);

class OrdersFeedState {
  OrdersFeedState({
    required List<OrderListEntry> orders,
    required this.nextOffset,
    required this.hasMore,
    this.loadingMore = false,
    this.loadMoreFailure,
  }) : orders = List.unmodifiable(orders);
  final List<OrderListEntry> orders;
  final int nextOffset;
  final bool hasMore, loadingMore;
  final OrdersFailure? loadMoreFailure;
}

final ordersFeedProvider = AsyncNotifierProvider.autoDispose
    .family<OrdersFeedController, OrdersFeedState, bool>(
      OrdersFeedController.new,
      retry: (count, error) => null,
    );

class OrdersFeedController extends AsyncNotifier<OrdersFeedState> {
  OrdersFeedController(this.sample);
  final bool sample;
  int _generation = 0;
  bool _built = false;
  bool _paging = false;
  late OrdersRepository _repository;
  @override
  Future<OrdersFeedState> build() async {
    _generation++;
    _paging = false;
    ref.onDispose(() => _generation++);
    if (_built) {
      state = AsyncData(
        OrdersFeedState(orders: const [], nextOffset: 0, hasMore: false),
      );
      state = const AsyncLoading();
    }
    _built = true;
    if (sample && !ref.watch(ordersPreviewAllowedProvider)) {
      return OrdersFeedState(orders: const [], nextOffset: 0, hasMore: false);
    }
    _repository = ref.watch(
      sample ? sampleOrdersRepositoryProvider : ordersRepositoryProvider,
    );
    if (_repository is! EmptyOrdersRepository) ref.watch(ordersAccountProvider);
    final limit = ref.watch(ordersPageSizeProvider);
    final page = await _readPage(_repository, limit, 0);
    return OrdersFeedState(
      orders: page.orders,
      nextOffset: page.nextOffset,
      hasMore: page.hasMore,
    );
  }

  Future<OrdersPage> _readPage(
    OrdersRepository repo,
    int limit,
    int offset,
  ) async {
    try {
      if (repo is PagedOrdersRepository) {
        return await repo.getPage(limit: limit, offset: offset);
      }
      final entries = await repo.getOrders();
      // Legacy list-only injections have already supplied their complete list.
      return OrdersPage(
        orders: entries,
        limit: entries.isEmpty ? limit : entries.length,
        offset: 0,
        totalCount: entries.length,
      );
    } on OrdersFailure {
      rethrow;
    } catch (_) {
      throw const OrdersFailure(OrdersFailureKind.unknown);
    }
  }

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null || !current.hasMore || _paging) return;
    _paging = true;
    final generation = _generation;
    final repo = _repository;
    state = AsyncData(
      OrdersFeedState(
        orders: current.orders,
        nextOffset: current.nextOffset,
        hasMore: true,
        loadingMore: true,
      ),
    );
    try {
      final page = await _readPage(
        repo,
        ref.read(ordersPageSizeProvider),
        current.nextOffset,
      );
      if (!ref.mounted || generation != _generation) return;
      if (page.offset != current.nextOffset ||
          (page.hasMore && page.nextOffset <= current.nextOffset)) {
        throw const OrdersFailure(OrdersFailureKind.invalidResponse);
      }
      final merged = {
        for (final order in current.orders) order.id: order,
        for (final order in page.orders) order.id: order,
      };
      state = AsyncData(
        OrdersFeedState(
          orders: merged.values.toList(),
          nextOffset: page.nextOffset,
          hasMore: page.hasMore,
        ),
      );
    } catch (error) {
      if (ref.mounted && generation == _generation) {
        state = AsyncData(
          OrdersFeedState(
            orders: current.orders,
            nextOffset: current.nextOffset,
            hasMore: current.hasMore,
            loadMoreFailure: error is OrdersFailure
                ? error
                : const OrdersFailure(OrdersFailureKind.unknown),
          ),
        );
      }
    } finally {
      if (generation == _generation) _paging = false;
    }
  }

  Future<void> refresh() async {
    ref.invalidate(orderDetailsProvider);
    ref.invalidateSelf();
    await future;
  }
}

final ordersEntriesProvider = FutureProvider.autoDispose
    .family<List<OrderListEntry>, bool>((ref, sample) {
      return ref
          .watch(ordersFeedProvider(sample).future)
          .then((value) => value.orders);
    }, retry: (count, error) => null);
final ordersTabProvider = NotifierProvider<OrdersTabController, OrdersTab>(
  OrdersTabController.new,
);

typedef OrderDetailsKey = ({String id, bool sample});
final orderDetailsProvider = FutureProvider.autoDispose
    .family<OrderListEntry?, OrderDetailsKey>((ref, key) async {
      if (key.sample && !ref.watch(ordersPreviewAllowedProvider)) return null;
      final repo = ref.watch(
        key.sample ? sampleOrdersRepositoryProvider : ordersRepositoryProvider,
      );
      if (repo is! EmptyOrdersRepository) {
        ref.watch(ordersAccountProvider);
      }
      try {
        if (repo is PagedOrdersRepository) return await repo.getOrder(key.id);
        // Legacy injection reuses its one complete list. A paged repository's
        // direct details RPC never waits for history or pagination to succeed.
        final orders = await ref.watch(
          ordersEntriesProvider(key.sample).future,
        );
        return orders.where((order) => order.id == key.id).firstOrNull;
      } on OrdersFailure {
        rethrow;
      } catch (_) {
        throw const OrdersFailure(OrdersFailureKind.unknown);
      }
    }, retry: (count, error) => null);

final ordersCancellationProvider = AsyncNotifierProvider.autoDispose
    .family<OrdersCancellationController, OrderCancellationResult?, String>(
      OrdersCancellationController.new,
      retry: (count, error) => null,
    );

class OrdersCancellationController
    extends AsyncNotifier<OrderCancellationResult?> {
  OrdersCancellationController(this.orderId);
  final String orderId;
  int _generation = 0;
  bool _busy = false;
  bool _built = false;
  @override
  OrderCancellationResult? build() {
    ref.watch(ordersPreviewAllowedProvider);
    ref.watch(ordersAccountProvider);
    _generation++;
    _busy = false;
    ref.onDispose(() => _generation++);
    if (_built) state = const AsyncData(null);
    _built = true;
    return null;
  }

  Future<void> submit(String reason) async {
    if (_busy) return;
    if (!ref.read(ordersPreviewAllowedProvider)) {
      throw const OrdersFailure(OrdersFailureKind.authorization);
    }
    final repo = ref.read(sampleOrdersRepositoryProvider);
    if (repo is! PagedOrdersRepository) {
      throw const OrdersFailure(OrdersFailureKind.orderState);
    }
    final generation = _generation;
    _busy = true;
    state = const AsyncLoading();
    try {
      // 013 does not accept a client UUID. Never automatically retry this mutation.
      final result = await repo.cancelOrder(orderId, reason);
      if (!ref.mounted ||
          generation != _generation ||
          !ref.read(ordersPreviewAllowedProvider)) {
        throw const OrdersFailure(OrdersFailureKind.accountChanged);
      }
      state = AsyncData(result);
      ref.invalidate(orderDetailsProvider((id: orderId, sample: true)));
      ref.invalidate(ordersFeedProvider(true));
      ref.invalidate(ordersEntriesProvider(true));
    } catch (error, stack) {
      if (ref.mounted && generation == _generation) {
        state = AsyncError(
          error is OrdersFailure
              ? error
              : const OrdersFailure(OrdersFailureKind.unknown),
          stack,
        );
      }
      rethrow;
    } finally {
      if (generation == _generation) _busy = false;
    }
  }
}

class OrdersTabController extends Notifier<OrdersTab> {
  @override
  OrdersTab build() => OrdersTab.all;
  void select(OrdersTab tab) => state = tab;
}
