import '../../core/commerce/commerce_models.dart';

enum PaymentMethod { upi, card, netBanking, cod }

/// Presentation states, not new database statuses. Timeout/cancellation describe
/// client experience and never assert a backend attempt was voided.
enum PaymentStage {
  initiated,
  awaitingAction,
  pendingVerification,
  verifiedSuccess,
  failed,
  customerCancelled,
  timedOut,
  refundPending,
  refundProcessing,
  refunded,
  codSelected,
}

enum PaymentScenario { success, failure, cancellation, timeout, refund }

class PaymentFailure implements Exception {
  const PaymentFailure();
  @override
  String toString() => 'Payment preview unavailable. No transaction was made.';
}

class PaymentSnapshot {
  const PaymentSnapshot({
    required this.id,
    required this.quoteId,
    required this.requestId,
    required this.method,
    required this.stage,
    required this.amount,
    this.isPreview = true,
  });
  final String id, quoteId, requestId;
  final PaymentMethod method;
  final PaymentStage stage;
  final Money amount;
  final bool isPreview;
  PaymentSnapshot at(PaymentStage stage) => PaymentSnapshot(
    id: id,
    quoteId: quoteId,
    requestId: requestId,
    method: method,
    stage: stage,
    amount: amount,
    isPreview: isPreview,
  );
}

abstract interface class PaymentRepository {
  // No caller-controlled authoritative amounts, gateway keys or provider tokens.
  Future<PaymentSnapshot> initiate({
    required String quoteId,
    required String requestId,
    required PaymentMethod method,
  });
  Future<PaymentSnapshot> refresh(String attemptId);
  Future<PaymentSnapshot> clientCallback(String attemptId);
  Future<PaymentSnapshot> cancel(String attemptId);
}

/// Deterministic local simulation. Never import as a live payment transport.
class OfflinePaymentRepository implements PaymentRepository {
  OfflinePaymentRepository({this.scenario = PaymentScenario.success});
  final PaymentScenario scenario;
  final _attempts = <String, PaymentSnapshot>{};
  final _requests = <String, String>{};
  @override
  Future<PaymentSnapshot> initiate({
    required String quoteId,
    required String requestId,
    required PaymentMethod method,
  }) async {
    if (quoteId.trim().isEmpty ||
        !RegExp(r'^[a-fA-F0-9]{8}-(?:[a-fA-F0-9]{4}-){3}[a-fA-F0-9]{12}$')
            .hasMatch(requestId)) {
      throw const PaymentFailure();
    }
    final old = _requests[requestId];
    if (old != null) {
      final a = _attempts[old]!;
      if (a.quoteId != quoteId || a.method != method) {
        throw const PaymentFailure();
      }
      return a;
    }
    final id = 'offline-payment-${_attempts.length + 1}';
    final a = PaymentSnapshot(
      id: id,
      quoteId: quoteId,
      requestId: requestId,
      method: method,
      stage: method == PaymentMethod.cod
          ? PaymentStage.codSelected
          : PaymentStage.initiated,
      // Synthetic repository fixture. NEVER replaces Checkout's server quote.
      amount: const Money(currency: 'INR', unitMinor: 160000),
    );
    _requests[requestId] = id;
    _attempts[id] = a;
    return a;
  }

  PaymentSnapshot _read(String id) =>
      _attempts[id] ?? (throw const PaymentFailure());
  PaymentSnapshot _set(PaymentSnapshot a, PaymentStage s) =>
      _attempts[a.id] = a.at(s);
  @override
  Future<PaymentSnapshot> clientCallback(String id) async {
    final a = _read(id);
    if (a.method == PaymentMethod.cod ||
        a.stage != PaymentStage.awaitingAction &&
            a.stage != PaymentStage.initiated) {
      return a;
    }
    return _set(a, PaymentStage.pendingVerification);
  }

  @override
  Future<PaymentSnapshot> cancel(String id) async {
    final a = _read(id);
    if ({
      PaymentStage.initiated,
      PaymentStage.awaitingAction,
    }.contains(a.stage)) {
      return _set(a, PaymentStage.customerCancelled);
    }
    return a; // Once pending, reconcile instead of assuming cancellation succeeded.
  }

  @override
  Future<PaymentSnapshot> refresh(String id) async {
    final a = _read(id);
    final next = switch (a.stage) {
      PaymentStage.initiated => PaymentStage.awaitingAction,
      PaymentStage.awaitingAction => switch (scenario) {
        PaymentScenario.cancellation => PaymentStage.customerCancelled,
        PaymentScenario.timeout => PaymentStage.timedOut,
        _ => PaymentStage.pendingVerification,
      },
      PaymentStage.pendingVerification => switch (scenario) {
        PaymentScenario.failure => PaymentStage.failed,
        PaymentScenario.refund => PaymentStage.refundPending,
        _ => PaymentStage.verifiedSuccess,
      },
      PaymentStage.refundPending => PaymentStage.refundProcessing,
      PaymentStage.refundProcessing => PaymentStage.refunded,
      PaymentStage.timedOut => PaymentStage.pendingVerification,
      _ => a.stage,
    };
    return _set(a, next);
  }
}
