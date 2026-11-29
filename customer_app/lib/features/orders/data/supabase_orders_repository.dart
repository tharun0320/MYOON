import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthException, PostgrestException;

import '../../../core/errors/network_exception_stub.dart'
    if (dart.library.io) '../../../core/errors/network_exception_io.dart';
import '../domain/models/order_list_entry.dart';
import '../domain/models/orders_api_contract.dart';
import '../domain/orders_failure.dart';
import '../domain/repositories/orders_repository.dart';

/// Live Orders reads are opt-in and default off. Requires the approved
/// development Auth project as well; neither flag deploys or creates anything.
abstract final class OrdersBackendConfig {
  static const bool enabled =
      bool.fromEnvironment('MYOON_ORDERS_BACKEND') &&
      bool.fromEnvironment('WEARNOW_NEW_DEV_AUTH_APPROVED');
}

typedef OrdersRpc = Future<dynamic> Function(
  String function,
  Map<String, dynamic> params,
);

final _uuid = RegExp(r'^[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$');

/// Account-bound, read-only adapter for Proposal 012 `orders_list` and
/// `order_details`. Identity comes from the existing Supabase session; the
/// server derives the customer from `auth.uid()` and no user id is sent.
///
/// Deliberately exposes no creation, payment, cancellation or rider operation:
/// [cancelOrder] always refuses without contacting the backend.
class SupabaseOrdersRepository implements PagedOrdersRepository {
  SupabaseOrdersRepository({
    required this.rpc,
    required this.currentUserId,
    required this.userId,
    this.timeout = const Duration(seconds: 12),
    this.retry = const OrdersRetryPolicy(),
    this.retryWait,
  });

  final OrdersRpc rpc;
  final String? Function() currentUserId;
  final String userId;
  final Duration timeout;
  final OrdersRetryPolicy retry;
  final Future<void> Function(int retry)? retryWait;

  void _checkIdentity() {
    if (userId.isEmpty || currentUserId() != userId) {
      throw const OrdersFailure(OrdersFailureKind.accountChanged);
    }
  }

  /// One bounded read. Only transient failures of these STABLE, lock-free
  /// reads are retried (at most twice); mutations never use this path.
  Future<Map<String, dynamic>> _read(
    String function,
    Map<String, dynamic> params,
  ) => retry.run(
    (_) async {
      _checkIdentity();
      final Object? response;
      try {
        response = await rpc(function, params).timeout(timeout);
      } catch (error) {
        throw mapOrdersBackendError(error);
      }
      // A response that arrives after logout or an account switch is dropped.
      _checkIdentity();
      if (response is! Map<String, dynamic>) {
        throw const OrdersFailure(OrdersFailureKind.invalidResponse);
      }
      return response;
    },
    safety: OrdersOperationSafety.readOnly,
    wait: retryWait,
  );

  @override
  Future<OrdersPage> getPage({int limit = 20, int offset = 0}) async {
    if (limit < 1 || limit > 100 || offset < 0) {
      throw const OrdersFailure(OrdersFailureKind.invalidInput);
    }
    final json = await _read('orders_list', {
      'p_limit': limit,
      'p_offset': offset,
    });
    final OrdersPage page;
    try {
      page = OrdersPage.fromJson(json);
    } on FormatException {
      throw const OrdersFailure(OrdersFailureKind.invalidResponse);
    }
    if (page.limit != limit || page.offset != offset) {
      throw const OrdersFailure(OrdersFailureKind.invalidResponse);
    }
    return page;
  }

  @override
  Future<List<OrderListEntry>> getOrders() async => (await getPage()).orders;

  @override
  Future<OrderListEntry?> getOrder(String id) async {
    final trimmed = id.trim();
    // Non-UUID ids (e.g. preview fixtures) can never be backend orders.
    if (!_uuid.hasMatch(trimmed)) return null;
    final requested = trimmed.toLowerCase();
    final json = await _read('order_details', {'p_order_id': requested});
    final OrderListEntry? order;
    try {
      order = OrdersDetails.fromJson(json).order;
    } on FormatException {
      throw const OrdersFailure(OrdersFailureKind.invalidResponse);
    }
    if (order != null && order.id.toLowerCase() != requested) {
      throw const OrdersFailure(OrdersFailureKind.invalidResponse);
    }
    return order;
  }

  /// Stage 2A is read-only: customer cancellation (013) is not activated.
  @override
  Future<OrderCancellationResult> cancelOrder(String id, String reason) =>
      Future.error(const OrdersFailure(OrdersFailureKind.authorization));
}

/// Maps transport/PostgREST errors to allowlisted kinds. Server messages,
/// details and hints are never retained or shown.
OrdersFailure mapOrdersBackendError(Object error) {
  if (error is OrdersFailure) return error;
  if (error is TimeoutException) {
    return const OrdersFailure(OrdersFailureKind.timeout);
  }
  if (error is AuthException) {
    return const OrdersFailure(OrdersFailureKind.authentication);
  }
  if (error is PostgrestException) {
    return OrdersFailure(switch (error.code) {
      // Function/schema missing from the schema cache: not deployed.
      'PGRST202' ||
      'PGRST106' ||
      '42883' ||
      '404' => OrdersFailureKind.unavailable,
      // JWT missing/expired/invalid, or 012's "Sign in required".
      'PGRST301' ||
      'PGRST302' ||
      'PGRST303' ||
      '401' ||
      '42501' => OrdersFailureKind.authentication,
      '403' => OrdersFailureKind.authorization,
      '22023' || '22P02' || '400' => OrdersFailureKind.invalidInput,
      '40001' => OrdersFailureKind.serialization,
      '40P01' => OrdersFailureKind.deadlock,
      // statement_timeout (8 s for authenticated) and pool acquisition timeout.
      '57014' || 'PGRST003' || '504' => OrdersFailureKind.timeout,
      'PGRST000' ||
      'PGRST001' ||
      'PGRST002' ||
      '502' ||
      '503' => OrdersFailureKind.connection,
      _ => OrdersFailureKind.unknown,
    });
  }
  // package:http wraps socket failures in a type implementing SocketException.
  if (isNetworkUnreachable(error)) {
    return const OrdersFailure(OrdersFailureKind.connection);
  }
  if (error is FormatException) {
    return const OrdersFailure(OrdersFailureKind.invalidResponse);
  }
  return const OrdersFailure(OrdersFailureKind.unknown);
}
