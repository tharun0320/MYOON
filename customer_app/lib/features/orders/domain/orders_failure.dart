import 'dart:async';

enum OrdersFailureKind {
  authentication,
  authorization,
  invalidInput,
  orderState,
  serialization,
  deadlock,
  timeout,
  connection,
  invalidResponse,
  accountChanged,

  /// The Orders RPCs are not deployed on the connected backend (PGRST202/404).
  unavailable,
  unknown,
}

/// Contains only allowlisted diagnostics, never server messages or request bodies.
class OrdersFailure implements Exception {
  const OrdersFailure(this.kind);
  final OrdersFailureKind kind;
  factory OrdersFailure.fromResponse({int? httpStatus, String? code}) {
    final mapped = switch (code) {
      '42501' =>
        httpStatus == 401
            ? OrdersFailureKind.authentication
            : OrdersFailureKind.authorization,
      '22023' => OrdersFailureKind.invalidInput,
      '55000' => OrdersFailureKind.orderState,
      '40001' => OrdersFailureKind.serialization,
      '40P01' => OrdersFailureKind.deadlock,
      _ => switch (httpStatus) {
        401 => OrdersFailureKind.authentication,
        403 => OrdersFailureKind.authorization,
        400 => OrdersFailureKind.invalidInput,
        _ => OrdersFailureKind.unknown,
      },
    };
    return OrdersFailure(mapped);
  }
  bool get transient => {
    OrdersFailureKind.serialization,
    OrdersFailureKind.deadlock,
    OrdersFailureKind.timeout,
    OrdersFailureKind.connection,
  }.contains(kind);
  String get message => switch (kind) {
    OrdersFailureKind.authentication =>
      'Please sign in again to view your orders.',
    OrdersFailureKind.authorization =>
      'This order action is not available to your account.',
    OrdersFailureKind.invalidInput =>
      'Please check the order information and try again.',
    OrdersFailureKind.orderState =>
      'The order has changed. Refresh its details before continuing.',
    OrdersFailureKind.serialization ||
    OrdersFailureKind.deadlock => 'The order is being updated. Please retry.',
    OrdersFailureKind.timeout =>
      'The request timed out. Refresh to check its latest state.',
    OrdersFailureKind.connection =>
      'Unable to connect. Please check your connection.',
    OrdersFailureKind.invalidResponse =>
      'Order information could not be read. Please refresh.',
    OrdersFailureKind.accountChanged =>
      'Your account changed. Please reload your orders.',
    OrdersFailureKind.unavailable =>
      'Order history is not available yet. No purchases have been changed.',
    OrdersFailureKind.unknown =>
      'Orders could not be loaded. Please try again.',
  };
  @override
  String toString() => message;
}

enum OrdersOperationSafety {
  readOnly,
  provenRequestIdempotency,
  unsafeMutation,
}

/// Transport-independent preparation only. No network adapter is registered.
class OrdersRetryPolicy {
  const OrdersRetryPolicy();
  Future<T> run<T>(
    Future<T> Function(String? requestId) action, {
    required OrdersOperationSafety safety,
    String? requestId,
    Future<void> Function(int retry)? wait,
  }) async {
    if (safety == OrdersOperationSafety.provenRequestIdempotency &&
        !RegExp(r'^[a-fA-F0-9]{8}-(?:[a-fA-F0-9]{4}-){3}[a-fA-F0-9]{12}$')
            .hasMatch(requestId ?? '')) {
      throw const OrdersFailure(OrdersFailureKind.invalidInput);
    }
    for (var attempt = 0; ; attempt++) {
      try {
        return await action(requestId);
      } on OrdersFailure catch (error) {
        if (!error.transient ||
            safety == OrdersOperationSafety.unsafeMutation ||
            attempt >= 2) {
          rethrow;
        }
        await (wait?.call(attempt + 1) ??
            Future<void>.delayed(Duration(milliseconds: 150 * (attempt + 1))));
      } on TimeoutException {
        // Normalize timeout without retaining arbitrary exception messages.
        if (safety == OrdersOperationSafety.unsafeMutation || attempt >= 2) {
          throw const OrdersFailure(OrdersFailureKind.timeout);
        }
        await (wait?.call(attempt + 1) ??
            Future<void>.delayed(Duration(milliseconds: 150 * (attempt + 1))));
      }
    }
  }
}
