import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_cashfree_pg_sdk/api/cferrorresponse/cferrorresponse.dart';
import 'package:flutter_cashfree_pg_sdk/api/cfpayment/cfwebcheckoutpayment.dart';
import 'package:flutter_cashfree_pg_sdk/api/cfpaymentgateway/cfpaymentgatewayservice.dart';
import 'package:flutter_cashfree_pg_sdk/api/cfsession/cfsession.dart';
import 'package:flutter_cashfree_pg_sdk/utils/cfenums.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/commerce/commerce_models.dart';
import 'payment_repository.dart';

/// Explicit feature flag keeping live Cashfree sandbox transport disabled by
/// default until the owner approves `flutter_cashfree_pg_sdk` installation and
/// live Cashfree TEST credentials.
final cashfreeSandboxEnabledProvider = Provider<bool>((_) => false);

/// Canonical Cashfree Payments API version pinned for MYOON Phase P4B2.
const String kCashfreePinnedApiVersion = '2025-01-01';

/// Minimum recommended `flutter_cashfree_pg_sdk` version verified in P4B2.
const String kCashfreeRecommendedSdkVersion = '2.6.0+54';

/// Backend response model for a server-created or queried payment attempt.
class CashfreeBackendAttemptDto {
  const CashfreeBackendAttemptDto({
    required this.attemptId,
    required this.status,
    required this.expectedTotalPaise,
    this.quoteId,
    this.requestId,
    this.paymentMethod,
    this.providerOrderId,
    this.paymentSessionId,
    this.providerPaymentId,
    this.orderId,
    this.failureCode,
    this.failureReason,
    this.refundStatus,
  });

  factory CashfreeBackendAttemptDto.fromJson(Map<String, dynamic> json) {
    final attemptId =
        (json['attempt_id'] ?? json['id'])?.toString().trim() ?? '';
    final status = (json['status'] ?? '').toString().trim();
    final rawPaise = json['expected_total_paise'];
    final expectedTotalPaise = switch (rawPaise) {
      final int v => v,
      final num v => v.toInt(),
      final String s => int.tryParse(s) ?? 0,
      _ => 0,
    };
    if (attemptId.isEmpty || status.isEmpty || expectedTotalPaise <= 0) {
      throw const PaymentFailure();
    }
    return CashfreeBackendAttemptDto(
      attemptId: attemptId,
      status: status,
      expectedTotalPaise: expectedTotalPaise,
      quoteId: json['quote_id']?.toString(),
      requestId: (json['idempotency_key'] ?? json['request_id'])?.toString(),
      paymentMethod: json['payment_method']?.toString(),
      providerOrderId: json['provider_order_id']?.toString(),
      paymentSessionId: json['payment_session_id']?.toString(),
      providerPaymentId: json['provider_payment_id']?.toString(),
      orderId: json['order_id']?.toString(),
      failureCode: json['failure_code']?.toString(),
      failureReason: json['failure_reason']?.toString(),
      refundStatus: json['refund_status']?.toString(),
    );
  }

  final String attemptId;
  final String status;
  final int expectedTotalPaise;
  final String? quoteId;
  final String? requestId;
  final String? paymentMethod;
  final String? providerOrderId;
  final String? paymentSessionId;
  final String? providerPaymentId;
  final String? orderId;
  final String? failureCode;
  final String? failureReason;
  final String? refundStatus;
}

/// Transport contract between Flutter and MYOON's trusted payment backend.
///
/// Flutter never communicates directly with `sandbox.cashfree.com` or holds
/// `x-client-secret`; all calls go through the authenticated MYOON backend.
abstract interface class CashfreeBackendTransport {
  Future<CashfreeBackendAttemptDto> createOrder({
    required String bearerToken,
    required String quoteId,
    required String requestId,
    required String paymentMethod,
  });

  Future<CashfreeBackendAttemptDto> fetchAttemptStatus({
    required String bearerToken,
    required String attemptId,
  });

  Future<CashfreeBackendAttemptDto> reconcileAttempt({
    required String bearerToken,
    required String attemptId,
  });
}

/// Optional SDK bridge abstraction so `CFPaymentGatewayService` can be wired
/// once `flutter_cashfree_pg_sdk` is approved and installed without coupling
/// domain/repository tests to native platform channels.
enum CashfreeSdkSheetOutcome { verifyRequested, userDropped, sdkError }

/// Sandbox-only Cashfree environment selection.
/// Production environment is strictly prohibited in Phase P4B3.
enum CashfreeEnvironment { sandbox }

/// Immutable Cashfree SDK session configuration strictly pinned to Sandbox.
class CashfreeSandboxSessionConfig {
  const CashfreeSandboxSessionConfig({
    required this.orderId,
    required this.paymentSessionId,
    this.environment = CashfreeEnvironment.sandbox,
  });

  final String orderId;
  final String paymentSessionId;
  final CashfreeEnvironment environment;

  void assertSandboxOnly() {
    if (environment != CashfreeEnvironment.sandbox) {
      throw ArgumentError('Only Cashfree sandbox environment is allowed.');
    }
    if (orderId.trim().isEmpty || paymentSessionId.trim().isEmpty) {
      throw ArgumentError('Order ID and Payment Session ID must not be empty.');
    }
  }
}

class CashfreeSdkSheetResult {
  const CashfreeSdkSheetResult({
    required this.outcome,
    required this.providerOrderId,
    this.errorCode,
    this.errorMessage,
  });

  final CashfreeSdkSheetOutcome outcome;
  final String providerOrderId;
  final String? errorCode;
  final String? errorMessage;
}

abstract interface class CashfreeSdkBridge {
  Future<CashfreeSdkSheetResult> openSandboxCheckout({
    required String providerOrderId,
    required String paymentSessionId,
    required PaymentMethod method,
  });
}

/// Official native SDK bridge wrapping [CFPaymentGatewayService].
///
/// Safety guarantees:
/// 1. Mandatory [CFEnvironment.SANDBOX] environment selection.
/// 2. Binds SDK callbacks to [CashfreeSdkSheetResult] without ever marking
///    payments successful directly.
/// 3. In-flight debouncing prevents duplicate concurrent sheet triggers.
class OfficialCashfreeSdkBridge implements CashfreeSdkBridge {
  OfficialCashfreeSdkBridge({CFPaymentGatewayService? gatewayService})
    : _gatewayService = gatewayService ?? CFPaymentGatewayService();

  final CFPaymentGatewayService _gatewayService;
  Completer<CashfreeSdkSheetResult>? _activeCompleter;

  @override
  Future<CashfreeSdkSheetResult> openSandboxCheckout({
    required String providerOrderId,
    required String paymentSessionId,
    required PaymentMethod method,
  }) async {
    final active = _activeCompleter;
    if (active != null && !active.isCompleted) {
      return active.future;
    }

    final completer = Completer<CashfreeSdkSheetResult>();
    _activeCompleter = completer;

    try {
      final config = CashfreeSandboxSessionConfig(
        orderId: providerOrderId,
        paymentSessionId: paymentSessionId,
      );
      config.assertSandboxOnly();

      final session = CFSessionBuilder()
          .setEnvironment(CFEnvironment.SANDBOX)
          .setOrderId(config.orderId)
          .setPaymentSessionId(config.paymentSessionId)
          .build();

      final webPayment = CFWebCheckoutPaymentBuilder()
          .setSession(session)
          .build();

      _gatewayService.setCallback(
        (String verifiedOrderId) {
          if (!completer.isCompleted) {
            completer.complete(
              CashfreeSdkSheetResult(
                outcome: CashfreeSdkSheetOutcome.verifyRequested,
                providerOrderId: verifiedOrderId,
              ),
            );
          }
        },
        (CFErrorResponse error, String failedOrderId) {
          if (!completer.isCompleted) {
            final status = (error.getStatus() ?? '').toUpperCase();
            final message = (error.getMessage() ?? '').toUpperCase();
            final isUserDropped =
                status.contains('DROP') ||
                status.contains('CANCEL') ||
                message.contains('USER_DROPPED') ||
                message.contains('CANCELLED') ||
                message.contains('DISMISSED');

            completer.complete(
              CashfreeSdkSheetResult(
                outcome: isUserDropped
                    ? CashfreeSdkSheetOutcome.userDropped
                    : CashfreeSdkSheetOutcome.sdkError,
                providerOrderId: failedOrderId,
                errorCode: error.getCode(),
                errorMessage: error.getMessage(),
              ),
            );
          }
        },
      );

      _gatewayService.doPayment(webPayment);
    } catch (e) {
      if (!completer.isCompleted) {
        completer.complete(
          CashfreeSdkSheetResult(
            outcome: CashfreeSdkSheetOutcome.sdkError,
            providerOrderId: providerOrderId,
            errorCode: 'SDK_LAUNCH_ERROR',
            errorMessage: e.toString(),
          ),
        );
      }
    }

    return completer.future.whenComplete(() {
      if (identical(_activeCompleter, completer)) {
        _activeCompleter = null;
      }
    });
  }
}

/// Default `dart:io` HTTP transport for MYOON's local/staging payment server.
class HttpCashfreeBackendTransport implements CashfreeBackendTransport {
  HttpCashfreeBackendTransport({required this.baseUri, HttpClient? httpClient})
    : _httpClient = httpClient ?? HttpClient() {
    assertSandboxCompatibleBackendUri(baseUri);
  }

  final Uri baseUri;
  final HttpClient _httpClient;

  static void assertSandboxCompatibleBackendUri(Uri uri) {
    final host = uri.host.toLowerCase();
    if (host == 'api.cashfree.com' || host == 'sandbox.cashfree.com') {
      throw ArgumentError(
        'Flutter client must target MYOON payment backend, never Cashfree directly.',
      );
    }
  }

  @override
  Future<CashfreeBackendAttemptDto> createOrder({
    required String bearerToken,
    required String quoteId,
    required String requestId,
    required String paymentMethod,
  }) async {
    final json = await _sendJson(
      method: 'POST',
      path: '/api/payments/create-order',
      bearerToken: bearerToken,
      body: <String, dynamic>{
        'quote_id': quoteId,
        'idempotency_key': requestId,
        'payment_method': paymentMethod,
      },
    );
    return CashfreeBackendAttemptDto.fromJson(json);
  }

  @override
  Future<CashfreeBackendAttemptDto> fetchAttemptStatus({
    required String bearerToken,
    required String attemptId,
  }) async {
    final json = await _sendJson(
      method: 'GET',
      path: '/api/payments/status/$attemptId',
      bearerToken: bearerToken,
    );
    return CashfreeBackendAttemptDto.fromJson(json);
  }

  @override
  Future<CashfreeBackendAttemptDto> reconcileAttempt({
    required String bearerToken,
    required String attemptId,
  }) async {
    final json = await _sendJson(
      method: 'POST',
      path: '/api/payments/reconcile-status/$attemptId',
      bearerToken: bearerToken,
      body: const <String, dynamic>{},
    );
    return CashfreeBackendAttemptDto.fromJson(json);
  }

  Future<Map<String, dynamic>> _sendJson({
    required String method,
    required String path,
    required String bearerToken,
    Map<String, dynamic>? body,
  }) async {
    if (bearerToken.trim().isEmpty) {
      throw const PaymentFailure();
    }
    try {
      final target = baseUri.resolve(path);
      final req = await _httpClient.openUrl(method, target);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $bearerToken');
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (body != null) {
        final encoded = utf8.encode(jsonEncode(body));
        req.headers.set(
          HttpHeaders.contentTypeHeader,
          'application/json; charset=utf-8',
        );
        req.contentLength = encoded.length;
        req.add(encoded);
      }
      final res = await req.close();
      final raw = await utf8.decoder.bind(res).join();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw const PaymentFailure();
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        throw const PaymentFailure();
      }
      return decoded;
    } catch (_) {
      throw const PaymentFailure();
    }
  }
}

/// Phase P4B2 Cashfree Sandbox implementation of [PaymentRepository].
///
/// Key safety guarantees:
/// 1. Server-authoritative amounts only: never sends a client amount to the
///    backend and always uses the server's `expected_total_paise`.
/// 2. Customer JWT required on every request; account switches clear state via
///    Riverpod provider rebuild.
/// 3. SDK `onVerify` / `clientCallback` never marks a payment as
///    `verifiedSuccess` on its own; it triggers backend reconciliation and
///    remains `pendingVerification` until the backend confirms `order_created`.
/// 4. Customer sheet closure (`cancel`) never fabricates authoritative gateway
///    cancellation or failure; it queries the backend and preserves
///    `awaitingAction` / `pendingVerification` until the backend attempt
///    reaches a terminal state.
class CashfreeSandboxPaymentRepository implements PaymentRepository {
  CashfreeSandboxPaymentRepository({
    required this.transport,
    required this.accessTokenProvider,
    this.sdkBridge,
    this.isPreview = false,
  });

  final CashfreeBackendTransport transport;
  final Future<String?> Function() accessTokenProvider;
  final CashfreeSdkBridge? sdkBridge;
  final bool isPreview;

  static final RegExp _uuidPattern = RegExp(
    r'^[a-fA-F0-9]{8}-(?:[a-fA-F0-9]{4}-){3}[a-fA-F0-9]{12}$',
  );

  final Map<String, PaymentSnapshot> _snapshotsById =
      <String, PaymentSnapshot>{};
  final Map<String, String> _attemptIdByRequestId = <String, String>{};
  final Map<String, Future<PaymentSnapshot>> _inFlightCallbacks =
      <String, Future<PaymentSnapshot>>{};
  final Map<String, CashfreeBackendAttemptDto> _lastDtoByAttemptId =
      <String, CashfreeBackendAttemptDto>{};

  static String mapMethodToBackend(PaymentMethod method) => switch (method) {
    PaymentMethod.upi => 'upi',
    PaymentMethod.card => 'card',
    PaymentMethod.netBanking => 'netbanking',
    PaymentMethod.cod => 'cod',
  };

  static PaymentMethod mapMethodFromBackend(
    String? raw, {
    PaymentMethod fallback = PaymentMethod.upi,
  }) => switch (raw?.toLowerCase().trim()) {
    'upi' => PaymentMethod.upi,
    'card' => PaymentMethod.card,
    'netbanking' || 'net_banking' => PaymentMethod.netBanking,
    'cod' => PaymentMethod.cod,
    _ => fallback,
  };

  /// Maps authoritative backend attempt & refund statuses to [PaymentStage].
  ///
  /// When [afterClientCallback] is true, a non-terminal `pending_customer_action`
  /// or `initiated` status is elevated to [PaymentStage.pendingVerification] so
  /// the UI reflects that verification with the gateway is in progress rather
  /// than claiming success or remaining idle.
  static PaymentStage mapBackendStatusToStage(
    String backendStatus, {
    String? refundStatus,
    bool hasPaymentSession = false,
    bool afterClientCallback = false,
  }) {
    final normalizedRefund = refundStatus?.toLowerCase().trim();
    if (normalizedRefund == 'succeeded' || backendStatus == 'refunded') {
      return PaymentStage.refunded;
    }
    if (normalizedRefund == 'processing' ||
        backendStatus == 'refund_processing') {
      return PaymentStage.refundProcessing;
    }
    if (normalizedRefund == 'requested' ||
        normalizedRefund == 'failed' ||
        backendStatus == 'refund_required' ||
        backendStatus == 'reconciliation_failed' ||
        backendStatus == 'manual_review_required') {
      return PaymentStage.refundPending;
    }

    return switch (backendStatus) {
      'initiated' || 'awaiting_provider_order' =>
        afterClientCallback
            ? PaymentStage.pendingVerification
            : (hasPaymentSession
                  ? PaymentStage.awaitingAction
                  : PaymentStage.initiated),
      'pending_customer_action' =>
        afterClientCallback
            ? PaymentStage.pendingVerification
            : PaymentStage.awaitingAction,
      'authorized' ||
      'captured' ||
      'reconciliation_pending' => PaymentStage.pendingVerification,
      'order_created' => PaymentStage.verifiedSuccess,
      'failed' => PaymentStage.failed,
      'expired' => PaymentStage.timedOut,
      _ => throw const PaymentFailure(),
    };
  }

  Future<String> _requireBearerToken() async {
    final token = (await accessTokenProvider())?.trim() ?? '';
    if (token.isEmpty) {
      throw const PaymentFailure();
    }
    return token;
  }

  @override
  Future<PaymentSnapshot> initiate({
    required String quoteId,
    required String requestId,
    required PaymentMethod method,
  }) async {
    final normalizedQuoteId = quoteId.trim();
    final normalizedRequestId = requestId.trim();
    if (normalizedQuoteId.isEmpty ||
        !_uuidPattern.hasMatch(normalizedRequestId)) {
      throw const PaymentFailure();
    }

    final existingAttemptId = _attemptIdByRequestId[normalizedRequestId];
    if (existingAttemptId != null) {
      final existing = _snapshotsById[existingAttemptId];
      if (existing != null) {
        if (existing.quoteId != normalizedQuoteId ||
            existing.method != method) {
          throw const PaymentFailure();
        }
      }
    }

    // Cash on Delivery does not create an online Cashfree order.
    if (method == PaymentMethod.cod) {
      throw const PaymentFailure();
    }

    final token = await _requireBearerToken();
    final dto = await transport.createOrder(
      bearerToken: token,
      quoteId: normalizedQuoteId,
      requestId: normalizedRequestId,
      paymentMethod: mapMethodToBackend(method),
    );

    final hasSession =
        (dto.paymentSessionId?.trim().isNotEmpty ?? false) &&
        (dto.providerOrderId?.trim().isNotEmpty ?? false);
    final stage = mapBackendStatusToStage(
      dto.status,
      refundStatus: dto.refundStatus,
      hasPaymentSession: hasSession,
    );

    final snapshot = PaymentSnapshot(
      id: dto.attemptId,
      quoteId: dto.quoteId ?? normalizedQuoteId,
      requestId: dto.requestId ?? normalizedRequestId,
      method: method,
      stage: stage,
      amount: Money(currency: 'INR', unitMinor: dto.expectedTotalPaise),
      isPreview: isPreview,
    );

    _attemptIdByRequestId[normalizedRequestId] = snapshot.id;
    _snapshotsById[snapshot.id] = snapshot;
    _lastDtoByAttemptId[snapshot.id] = dto;
    return snapshot;
  }

  @override
  Future<PaymentSnapshot> clientCallback(String attemptId) {
    final normalizedId = attemptId.trim();
    if (normalizedId.isEmpty) {
      return Future<PaymentSnapshot>.error(const PaymentFailure());
    }
    final inFlight = _inFlightCallbacks[normalizedId];
    if (inFlight != null) {
      return inFlight;
    }
    final future = _runClientCallback(normalizedId).whenComplete(() {
      _inFlightCallbacks.remove(normalizedId);
    });
    _inFlightCallbacks[normalizedId] = future;
    return future;
  }

  Future<PaymentSnapshot> _runClientCallback(String attemptId) async {
    final token = await _requireBearerToken();
    final existing = _snapshotsById[attemptId];
    final dto = await transport.reconcileAttempt(
      bearerToken: token,
      attemptId: attemptId,
    );
    return _mergeDto(dto, existing: existing, afterClientCallback: true);
  }

  @override
  Future<PaymentSnapshot> cancel(String attemptId) async {
    final normalizedId = attemptId.trim();
    if (normalizedId.isEmpty) {
      throw const PaymentFailure();
    }
    final token = await _requireBearerToken();
    final existing = _snapshotsById[normalizedId];

    // CRITICAL P4B1/P4B2 RULE:
    // Customer closing the payment sheet must NEVER fabricate authoritative
    // gateway cancellation or failure. Always reconcile/poll the backend and
    // preserve pending/awaiting state while the attempt remains non-terminal.
    final dto = await transport.reconcileAttempt(
      bearerToken: token,
      attemptId: normalizedId,
    );
    return _mergeDto(
      dto,
      existing: existing,
      afterClientCallback: existing?.stage == PaymentStage.pendingVerification,
    );
  }

  @override
  Future<PaymentSnapshot> refresh(String attemptId) async {
    final normalizedId = attemptId.trim();
    if (normalizedId.isEmpty) {
      throw const PaymentFailure();
    }
    final token = await _requireBearerToken();
    final existing = _snapshotsById[normalizedId];

    // Reconcile against the backend (which also queries the gateway for active
    // attempts) so delayed webhooks, lost responses, and app restarts recover.
    final dto = await transport.reconcileAttempt(
      bearerToken: token,
      attemptId: normalizedId,
    );
    return _mergeDto(
      dto,
      existing: existing,
      afterClientCallback:
          existing?.stage == PaymentStage.pendingVerification &&
          dto.status == 'pending_customer_action',
    );
  }

  PaymentSnapshot _mergeDto(
    CashfreeBackendAttemptDto dto, {
    required PaymentSnapshot? existing,
    required bool afterClientCallback,
  }) {
    final method = existing?.method ?? mapMethodFromBackend(dto.paymentMethod);
    final quoteId = dto.quoteId ?? existing?.quoteId ?? '';
    final requestId = dto.requestId ?? existing?.requestId ?? '';
    if (quoteId.isEmpty || requestId.isEmpty) {
      throw const PaymentFailure();
    }
    final hasSession =
        (dto.paymentSessionId?.trim().isNotEmpty ?? false) ||
        existing?.stage == PaymentStage.awaitingAction;
    final stage = mapBackendStatusToStage(
      dto.status,
      refundStatus: dto.refundStatus,
      hasPaymentSession: hasSession,
      afterClientCallback: afterClientCallback,
    );
    final snapshot = PaymentSnapshot(
      id: dto.attemptId,
      quoteId: quoteId,
      requestId: requestId,
      method: method,
      stage: stage,
      amount: Money(currency: 'INR', unitMinor: dto.expectedTotalPaise),
      isPreview: isPreview,
    );
    _snapshotsById[snapshot.id] = snapshot;
    _attemptIdByRequestId[requestId] = snapshot.id;
    _lastDtoByAttemptId[snapshot.id] = dto;
    return snapshot;
  }

  /// Launches the Cashfree checkout sheet via the configured [sdkBridge].
  ///
  /// Enforces sandbox-only environment configuration and binds SDK callbacks
  /// directly to authoritative backend status verification:
  /// - [CashfreeSdkSheetOutcome.verifyRequested] -> triggers [clientCallback]
  /// - [CashfreeSdkSheetOutcome.userDropped] -> triggers [cancel]
  /// - [CashfreeSdkSheetOutcome.sdkError] -> triggers [refresh]
  Future<PaymentSnapshot> launchCheckoutSheet(String attemptId) async {
    final normalizedId = attemptId.trim();
    if (normalizedId.isEmpty) {
      throw const PaymentFailure();
    }
    final existing = _snapshotsById[normalizedId];
    if (existing == null) {
      throw const PaymentFailure();
    }
    final bridge = sdkBridge;
    if (bridge == null) {
      return existing;
    }
    final dto = _lastDtoByAttemptId[normalizedId];
    final providerOrderId = dto?.providerOrderId?.trim() ?? '';
    final paymentSessionId = dto?.paymentSessionId?.trim() ?? '';
    if (providerOrderId.isEmpty || paymentSessionId.isEmpty) {
      throw const PaymentFailure();
    }

    final sessionConfig = CashfreeSandboxSessionConfig(
      orderId: providerOrderId,
      paymentSessionId: paymentSessionId,
    );
    sessionConfig.assertSandboxOnly();

    final result = await bridge.openSandboxCheckout(
      providerOrderId: sessionConfig.orderId,
      paymentSessionId: sessionConfig.paymentSessionId,
      method: existing.method,
    );

    return switch (result.outcome) {
      CashfreeSdkSheetOutcome.verifyRequested => clientCallback(normalizedId),
      CashfreeSdkSheetOutcome.userDropped => cancel(normalizedId),
      CashfreeSdkSheetOutcome.sdkError => refresh(normalizedId),
    };
  }
}
