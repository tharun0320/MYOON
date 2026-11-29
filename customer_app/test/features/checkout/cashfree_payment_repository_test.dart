import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/payments/cashfree_payment_repository.dart';
import 'package:wearnow_customer/features/payments/payment_repository.dart';

class FakeCashfreeSdkBridge implements CashfreeSdkBridge {
  CashfreeSdkSheetOutcome nextOutcome = CashfreeSdkSheetOutcome.verifyRequested;
  String? nextErrorCode;
  String? nextErrorMessage;
  int openCalls = 0;
  String? lastOrderId;
  String? lastSessionId;
  PaymentMethod? lastMethod;

  @override
  Future<CashfreeSdkSheetResult> openSandboxCheckout({
    required String providerOrderId,
    required String paymentSessionId,
    required PaymentMethod method,
  }) async {
    openCalls++;
    lastOrderId = providerOrderId;
    lastSessionId = paymentSessionId;
    lastMethod = method;
    return CashfreeSdkSheetResult(
      outcome: nextOutcome,
      providerOrderId: providerOrderId,
      errorCode: nextErrorCode,
      errorMessage: nextErrorMessage,
    );
  }
}

class FakeCashfreeBackendTransport implements CashfreeBackendTransport {
  final Map<String, CashfreeBackendAttemptDto> attemptsById =
      <String, CashfreeBackendAttemptDto>{};
  final Map<String, String> attemptIdByRequest = <String, String>{};
  final Map<String, String> ownerTokenByAttemptId = <String, String>{};

  int createOrderCalls = 0;
  int reconcileCalls = 0;
  int statusCalls = 0;
  bool failNextNetworkCall = false;

  int expectedTotalPaise = 232900;
  String nextReconcileStatus = 'pending_customer_action';
  String? nextRefundStatus;
  String? nextOrderId;

  void _checkNetwork() {
    if (failNextNetworkCall) {
      failNextNetworkCall = false;
      throw const PaymentFailure();
    }
  }

  void _checkOwner(String attemptId, String bearerToken) {
    final owner = ownerTokenByAttemptId[attemptId];
    if (owner == null || owner != bearerToken) {
      throw const PaymentFailure();
    }
  }

  @override
  Future<CashfreeBackendAttemptDto> createOrder({
    required String bearerToken,
    required String quoteId,
    required String requestId,
    required String paymentMethod,
  }) async {
    _checkNetwork();
    createOrderCalls++;
    final existingId = attemptIdByRequest[requestId];
    if (existingId != null) {
      _checkOwner(existingId, bearerToken);
      final existing = attemptsById[existingId]!;
      if (existing.quoteId != quoteId ||
          existing.paymentMethod != paymentMethod) {
        throw const PaymentFailure();
      }
      return existing;
    }

    final attemptId = 'cf-attempt-${attemptsById.length + 1}';
    final dto = CashfreeBackendAttemptDto(
      attemptId: attemptId,
      status: 'pending_customer_action',
      expectedTotalPaise: expectedTotalPaise,
      quoteId: quoteId,
      requestId: requestId,
      paymentMethod: paymentMethod,
      providerOrderId: 'cf_ord_${attemptsById.length + 1}',
      paymentSessionId: 'session_${attemptsById.length + 1}',
    );
    attemptsById[attemptId] = dto;
    attemptIdByRequest[requestId] = attemptId;
    ownerTokenByAttemptId[attemptId] = bearerToken;
    return dto;
  }

  @override
  Future<CashfreeBackendAttemptDto> fetchAttemptStatus({
    required String bearerToken,
    required String attemptId,
  }) async {
    _checkNetwork();
    statusCalls++;
    _checkOwner(attemptId, bearerToken);
    return attemptsById[attemptId]!;
  }

  @override
  Future<CashfreeBackendAttemptDto> reconcileAttempt({
    required String bearerToken,
    required String attemptId,
  }) async {
    _checkNetwork();
    reconcileCalls++;
    _checkOwner(attemptId, bearerToken);
    final current = attemptsById[attemptId]!;
    final updated = CashfreeBackendAttemptDto(
      attemptId: current.attemptId,
      status: nextReconcileStatus,
      expectedTotalPaise: current.expectedTotalPaise,
      quoteId: current.quoteId,
      requestId: current.requestId,
      paymentMethod: current.paymentMethod,
      providerOrderId: current.providerOrderId,
      paymentSessionId: current.paymentSessionId,
      providerPaymentId: 'cf_pay_999',
      orderId: nextOrderId,
      refundStatus: nextRefundStatus,
    );
    attemptsById[attemptId] = updated;
    return updated;
  }
}

void main() {
  const validQuoteId = '11111111-2222-4333-8444-555555555555';
  const validRequestId = 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee';

  group('Phase P4B2 CashfreeSandboxPaymentRepository — 14 Acceptance Scenarios', () {
    late FakeCashfreeBackendTransport transport;
    late FakeCashfreeSdkBridge sdkBridge;
    late String? activeToken;
    late CashfreeSandboxPaymentRepository repository;

    setUp(() {
      transport = FakeCashfreeBackendTransport();
      sdkBridge = FakeCashfreeSdkBridge();
      activeToken = 'jwt-customer-a';
      repository = CashfreeSandboxPaymentRepository(
        transport: transport,
        accessTokenProvider: () async => activeToken,
        sdkBridge: sdkBridge,
      );
    });

    test('Feature flag cashfreeSandboxEnabledProvider defaults to false', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(cashfreeSandboxEnabledProvider), isFalse);
      expect(kCashfreePinnedApiVersion, '2025-01-01');
      expect(kCashfreeRecommendedSdkVersion, '2.6.0+54');
    });

    test(
      'Direct Cashfree host is rejected by HttpCashfreeBackendTransport',
      () {
        expect(
          () => HttpCashfreeBackendTransport(
            baseUri: Uri.parse('https://sandbox.cashfree.com/pg'),
          ),
          throwsArgumentError,
        );
        expect(
          () => HttpCashfreeBackendTransport(
            baseUri: Uri.parse('https://api.cashfree.com/pg'),
          ),
          throwsArgumentError,
        );
      },
    );

    test(
      'Scenario 1: Successful UPI simulation requires server verification',
      () async {
        final initiated = await repository.initiate(
          quoteId: validQuoteId,
          requestId: validRequestId,
          method: PaymentMethod.upi,
        );
        expect(initiated.stage, PaymentStage.awaitingAction);
        expect(initiated.amount.unitMinor, 232900);
        expect(initiated.isPreview, isFalse);

        // SDK callback fires before webhook finishes -> must be pendingVerification, NOT verifiedSuccess.
        transport.nextReconcileStatus = 'pending_customer_action';
        final afterCallback = await repository.clientCallback(initiated.id);
        expect(afterCallback.stage, PaymentStage.pendingVerification);

        // Server confirms capture & creates order -> verifiedSuccess.
        transport.nextReconcileStatus = 'order_created';
        transport.nextOrderId = 'order-uuid-1';
        final verified = await repository.refresh(initiated.id);
        expect(verified.stage, PaymentStage.verifiedSuccess);
      },
    );

    test('Scenario 2: Failed payment transitions to failed only after server confirmation', () async {
      final initiated = await repository.initiate(
        quoteId: validQuoteId,
        requestId: validRequestId,
        method: PaymentMethod.card,
      );
      expect(initiated.stage, PaymentStage.awaitingAction);

      transport.nextReconcileStatus = 'failed';
      final failed = await repository.refresh(initiated.id);
      expect(failed.stage, PaymentStage.failed);
    });

    test('Scenario 3: Customer closes payment sheet NEVER fabricates cancellation or failure', () async {
      final initiated = await repository.initiate(
        quoteId: validQuoteId,
        requestId: validRequestId,
        method: PaymentMethod.upi,
      );
      expect(initiated.stage, PaymentStage.awaitingAction);

      // Customer dismisses sheet while backend attempt is still pending_customer_action.
      transport.nextReconcileStatus = 'pending_customer_action';
      final afterSheetClose = await repository.cancel(initiated.id);

      // Must NOT fabricate customerCancelled or failed!
      expect(afterSheetClose.stage, PaymentStage.awaitingAction);
      expect(afterSheetClose.stage, isNot(PaymentStage.customerCancelled));
      expect(afterSheetClose.stage, isNot(PaymentStage.failed));
    });

    test(
      'Scenario 4 & 5: Payment pending followed by late payment success',
      () async {
        final initiated = await repository.initiate(
          quoteId: validQuoteId,
          requestId: validRequestId,
          method: PaymentMethod.netBanking,
        );
        transport.nextReconcileStatus = 'authorized';
        final pending = await repository.clientCallback(initiated.id);
        expect(pending.stage, PaymentStage.pendingVerification);

        // Customer closes sheet while verification is pending -> still pendingVerification.
        transport.nextReconcileStatus = 'reconciliation_pending';
        final stillPending = await repository.cancel(initiated.id);
        expect(stillPending.stage, PaymentStage.pendingVerification);

        // Late bank confirmation arrives -> verifiedSuccess.
        transport.nextReconcileStatus = 'order_created';
        final lateSuccess = await repository.refresh(initiated.id);
        expect(lateSuccess.stage, PaymentStage.verifiedSuccess);
      },
    );

    test(
      'Scenario 6 & 7: Duplicate webhook state and delayed webhook recovery',
      () async {
        final initiated = await repository.initiate(
          quoteId: validQuoteId,
          requestId: validRequestId,
          method: PaymentMethod.upi,
        );
        transport.nextReconcileStatus = 'order_created';
        final first = await repository.refresh(initiated.id);
        final second = await repository.refresh(initiated.id);
        expect(first.stage, PaymentStage.verifiedSuccess);
        expect(second.stage, PaymentStage.verifiedSuccess);
        expect(second.id, first.id);
      },
    );

    test('Scenario 8: Incorrect payment amount maps to refundPending and never verifiedSuccess', () async {
      final initiated = await repository.initiate(
        quoteId: validQuoteId,
        requestId: validRequestId,
        method: PaymentMethod.upi,
      );
      // Backend detects amount mismatch and sets manual_review_required + requested refund.
      transport.nextReconcileStatus = 'manual_review_required';
      transport.nextRefundStatus = 'requested';
      final mismatched = await repository.refresh(initiated.id);
      expect(mismatched.stage, PaymentStage.refundPending);
      expect(mismatched.stage, isNot(PaymentStage.verifiedSuccess));
    });

    test('Scenario 9: Lost network response recovers idempotently with same requestId', () async {
      final first = await repository.initiate(
        quoteId: validQuoteId,
        requestId: validRequestId,
        method: PaymentMethod.upi,
      );

      // Simulate transient network failure on refresh followed by idempotent retry.
      transport.failNextNetworkCall = true;
      await expectLater(
        repository.refresh(first.id),
        throwsA(isA<PaymentFailure>()),
      );

      // Re-initiating with the exact same requestId and quoteId returns the same attempt.
      final replayed = await repository.initiate(
        quoteId: validQuoteId,
        requestId: validRequestId,
        method: PaymentMethod.upi,
      );
      expect(replayed.id, first.id);
      expect(replayed.amount.unitMinor, first.amount.unitMinor);

      // Mismatched method with same requestId is rejected.
      await expectLater(
        repository.initiate(
          quoteId: validQuoteId,
          requestId: validRequestId,
          method: PaymentMethod.card,
        ),
        throwsA(isA<PaymentFailure>()),
      );
    });

    test('Scenario 10: App restart status recovery reconstructs snapshot from backend', () async {
      final initiated = await repository.initiate(
        quoteId: validQuoteId,
        requestId: validRequestId,
        method: PaymentMethod.upi,
      );

      // Simulate fresh repository instance after app restart (empty in-memory cache).
      final restartedRepo = CashfreeSandboxPaymentRepository(
        transport: transport,
        accessTokenProvider: () async => activeToken,
      );
      transport.nextReconcileStatus = 'order_created';
      final recovered = await restartedRepo.refresh(initiated.id);
      expect(recovered.id, initiated.id);
      expect(recovered.quoteId, validQuoteId);
      expect(recovered.requestId, validRequestId);
      expect(recovered.method, PaymentMethod.upi);
      expect(recovered.stage, PaymentStage.verifiedSuccess);
    });

    test('Scenario 11 & 12: Reservation expiry and late-capture refund progression', () async {
      final initiated = await repository.initiate(
        quoteId: validQuoteId,
        requestId: validRequestId,
        method: PaymentMethod.upi,
      );

      // Reservation TTL expires -> timedOut.
      transport.nextReconcileStatus = 'expired';
      final expired = await repository.refresh(initiated.id);
      expect(expired.stage, PaymentStage.timedOut);

      // Late payment arrives after expiry -> refund_required -> refundPending.
      transport.nextReconcileStatus = 'refund_required';
      transport.nextRefundStatus = 'requested';
      final refundPending = await repository.refresh(initiated.id);
      expect(refundPending.stage, PaymentStage.refundPending);

      // Gateway refund in flight -> refundProcessing.
      transport.nextRefundStatus = 'processing';
      final refundProcessing = await repository.refresh(initiated.id);
      expect(refundProcessing.stage, PaymentStage.refundProcessing);

      // Gateway refund completes -> refunded.
      transport.nextReconcileStatus = 'refunded';
      transport.nextRefundStatus = 'succeeded';
      final refunded = await repository.refresh(initiated.id);
      expect(refunded.stage, PaymentStage.refunded);
    });

    test('Scenario 13: Account isolation and missing JWT rejection', () async {
      final initiated = await repository.initiate(
        quoteId: validQuoteId,
        requestId: validRequestId,
        method: PaymentMethod.upi,
      );

      // Switch to Customer B token -> backend rejects access to Customer A's attempt.
      activeToken = 'jwt-customer-b';
      await expectLater(
        repository.refresh(initiated.id),
        throwsA(isA<PaymentFailure>()),
      );
      await expectLater(
        repository.clientCallback(initiated.id),
        throwsA(isA<PaymentFailure>()),
      );
      await expectLater(
        repository.cancel(initiated.id),
        throwsA(isA<PaymentFailure>()),
      );

      // Missing/empty JWT token is rejected before calling transport.
      activeToken = null;
      await expectLater(
        repository.initiate(
          quoteId: validQuoteId,
          requestId: 'bbbbbbbb-cccc-4ddd-8eee-ffffffffffff',
          method: PaymentMethod.upi,
        ),
        throwsA(isA<PaymentFailure>()),
      );
    });

    test('Scenario 14: Duplicate concurrent SDK callbacks coalesce into one backend call', () async {
      final initiated = await repository.initiate(
        quoteId: validQuoteId,
        requestId: validRequestId,
        method: PaymentMethod.upi,
      );
      transport.nextReconcileStatus = 'pending_customer_action';

      final results = await Future.wait(<Future<PaymentSnapshot>>[
        repository.clientCallback(initiated.id),
        repository.clientCallback(initiated.id),
        repository.clientCallback(initiated.id),
      ]);

      expect(transport.reconcileCalls, 1);
      for (final snap in results) {
        expect(snap.stage, PaymentStage.pendingVerification);
      }
    });

    test('Phase P4B3: CashfreeSandboxSessionConfig strictly validates sandbox-only parameters', () {
      const validConfig = CashfreeSandboxSessionConfig(
        orderId: 'cf_ord_123',
        paymentSessionId: 'session_abc',
        environment: CashfreeEnvironment.sandbox,
      );
      expect(() => validConfig.assertSandboxOnly(), returnsNormally);

      const emptyOrder = CashfreeSandboxSessionConfig(
        orderId: '  ',
        paymentSessionId: 'session_abc',
      );
      expect(() => emptyOrder.assertSandboxOnly(), throwsArgumentError);

      const emptySession = CashfreeSandboxSessionConfig(
        orderId: 'cf_ord_123',
        paymentSessionId: '',
      );
      expect(() => emptySession.assertSandboxOnly(), throwsArgumentError);
    });

    test('Phase P4B3: launchCheckoutSheet with verifyRequested triggers server verification', () async {
      final initiated = await repository.initiate(
        quoteId: validQuoteId,
        requestId: validRequestId,
        method: PaymentMethod.upi,
      );
      transport.nextReconcileStatus = 'pending_customer_action';
      sdkBridge.nextOutcome = CashfreeSdkSheetOutcome.verifyRequested;

      final snapshot = await repository.launchCheckoutSheet(initiated.id);
      expect(sdkBridge.openCalls, 1);
      expect(sdkBridge.lastOrderId, 'cf_ord_1');
      expect(sdkBridge.lastSessionId, 'session_1');
      expect(sdkBridge.lastMethod, PaymentMethod.upi);
      expect(snapshot.stage, PaymentStage.pendingVerification);
    });

    test('Phase P4B3: launchCheckoutSheet with userDropped preserves awaitingAction without fabricating failure', () async {
      final initiated = await repository.initiate(
        quoteId: validQuoteId,
        requestId: validRequestId,
        method: PaymentMethod.card,
      );
      transport.nextReconcileStatus = 'pending_customer_action';
      sdkBridge.nextOutcome = CashfreeSdkSheetOutcome.userDropped;

      final snapshot = await repository.launchCheckoutSheet(initiated.id);
      expect(sdkBridge.openCalls, 1);
      expect(snapshot.stage, PaymentStage.awaitingAction);
      expect(snapshot.stage, isNot(PaymentStage.customerCancelled));
      expect(snapshot.stage, isNot(PaymentStage.failed));
    });

    test(
      'Phase P4B3: launchCheckoutSheet with sdkError polls backend truth',
      () async {
        final initiated = await repository.initiate(
          quoteId: validQuoteId,
          requestId: validRequestId,
          method: PaymentMethod.netBanking,
        );
        transport.nextReconcileStatus = 'pending_customer_action';
        sdkBridge.nextOutcome = CashfreeSdkSheetOutcome.sdkError;
        sdkBridge.nextErrorCode = 'NETWORK_ERROR';
        sdkBridge.nextErrorMessage = 'Transient connection lost';

        final snapshot = await repository.launchCheckoutSheet(initiated.id);
        expect(sdkBridge.openCalls, 1);
        expect(snapshot.stage, PaymentStage.awaitingAction);
      },
    );

    test('Phase P4B3: launchCheckoutSheet without bridge returns existing snapshot safely', () async {
      final repoWithoutBridge = CashfreeSandboxPaymentRepository(
        transport: transport,
        accessTokenProvider: () async => activeToken,
        sdkBridge: null,
      );
      final initiated = await repoWithoutBridge.initiate(
        quoteId: validQuoteId,
        requestId: validRequestId,
        method: PaymentMethod.upi,
      );
      final snapshot = await repoWithoutBridge.launchCheckoutSheet(
        initiated.id,
      );
      expect(snapshot.id, initiated.id);
      expect(snapshot.stage, PaymentStage.awaitingAction);
    });
  });
}
