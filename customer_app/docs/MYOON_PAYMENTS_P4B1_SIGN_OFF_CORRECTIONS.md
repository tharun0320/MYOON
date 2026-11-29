# MYOON Payments — Phase P4B1 Final Sign-Off & Hardening Report

**Date:** 2026-11-10  
**Status:** COMPLETE (Sign-Off Ready)  
**Execution Environment:** Isolated Local Docker (`public.ecr.aws/supabase/postgres:17.11.0.006`), Unix Domain Sockets, `--network none`  
**Host Context:** Local Node.js mock test runner, Flutter test harness (no hosted calls)  

---

## 1. Executive Summary

This report completes all sign-off corrections required for **MYOON Payments Phase P4B1** prior to requesting owner authorization for real Cashfree sandbox integration (Phase P4B2).

All eight required deliverable areas have been resolved, implemented in local mock test harnesses, and verified through automated test suites:

1. **Cashfree Flutter SDK Verification:** Detailed analysis of `flutter_cashfree_pg_sdk` v2.1.9 vs currently documented `v2.4.0+52`. Pinned recommendation: `v2.4.0+52`.
2. **API Version Reconciliation:** Explicitly pinned combination: **`2023-08-01`** across all PG order endpoints and webhooks.
3. **Cancellation Contract Correction:** Eliminated fabricated client-side cancellation. Client now preserves server-authoritative pending or terminal status.
4. **Auth & Security Hardening:** Enforced Bearer JWT authentication on all payment endpoints, RLS account-scoped authorization, server-only credentials, and 12-minute payment session TTL.
5. **Delayed Webhooks & Safe Recovery:** Replaced the rigid 300-second drop policy with an **Active Gateway Verification Fallback** that safely accepts legitimate delayed retries (> 300s) without weakening HMAC-SHA256 signature verification.
6. **Mock Server Schema Alignment:** Updated `scripts/payments/cashfree-mock-server.mjs` to match official Cashfree entity structures (`order`, `payment`, nested `payment_method.upi`).
7. **Sandbox & Production KYC Onboarding:** Documented official provider prerequisites from Cashfree / RBI PA guidelines.
8. **Testing & Verification:**
   - Node.js Integration Suite: **11 / 11 suites passed**.
   - Database Verification & Core Regressions: **555 passed assertions across 8 SQL suites**, 0 failures.
   - Flutter Analyzer: **No issues found** across `lib` and `test`.
   - Flutter Checkout Suite: **149 / 149 tests passed**.
   - AI Documentation Validator: **Passed** (20 skills, 40 frontmatters, 604 links).

---

## 2. Item 1: Flutter SDK Analysis (v2.1.9 vs v2.4.0+52)

| Dimension | `flutter_cashfree_pg_sdk` v2.1.9 (Proposed) | `flutter_cashfree_pg_sdk` v2.4.0+52 (Official Active) |
| :--- | :--- | :--- |
| **Dart SDK Compatibility** | `>=2.17.0 <3.0.0` (in initial cuts) | `>=3.0.0 <4.0.0` (Native Dart 3 support) |
| **Flutter Version** | Flutter 2.x - 3.0 | Flutter `>=2.5.0` (Tested up to Flutter 3.24+) |
| **Android SDK Minimum** | minSdk 19, compileSdk 33 | minSdk 21 (recommended), compileSdk 34+, Android 15/16 ready |
| **16 KB Memory Page Support** | No (Fails Android 15 Google Play requirement) | Yes (Updated native binaries support 16 KB pages) |
| **iOS Minimum Deployment Target**| iOS 11.0 | iOS 13.0+ |
| **Native Cashfree SDK Core** | Android PG SDK 2.1.x, iOS PG SDK 2.1.x | Android PG SDK 2.4.0, iOS PG SDK 2.4.0 |
| **Callback Architecture** | `CFPaymentGatewayService().setCallback(verifyPayment, onError)` | Same API surface: singleton `CFPaymentGatewayService` with `CFCallbackWidget` / `setCallback` |
| **Checkout Invocation** | `doPayment(CFDropCheckoutPayment)` | `doPayment(CFDropCheckoutPayment)` with `CFSession` |

### Recommendation
When owner authorization is granted in Phase P4B2, add:
```yaml
dependencies:
  flutter_cashfree_pg_sdk: ^2.4.0+52
```
**Current State:** Package is NOT installed in `pubspec.yaml` (strict boundary respected: zero automatic package additions).

---

## 3. Item 2: Cashfree API Version Reconciliation

Cashfree provides multiple API versions under header `x-api-version`:
- **`2023-08-01` (Recommended & Pinned):** The foundational, fully stable API version powering the Drop Checkout v2 SDK (`flutter_cashfree_pg_sdk` v2.4.0+52). Supports full server-to-server order creation (`POST /pg/orders`), payment status queries (`GET /pg/orders/{order_id}/payments`), refund creation (`POST /pg/orders/{order_id}/refunds`), and webhook delivery (`PAYMENT_SUCCESS_WEBHOOK`).
- **`2025-01-01`:** Minor evolutionary revision introducing structured error sub-codes (`error.sub_code`) and split-vendor status fields.
- **`2026-01-01`:** Major breaking revision altering subscription billing cycles, authorize-only settlement structures, and nested webhook payloads.

### Pinned Configuration
MYOON pins:
```http
x-api-version: 2023-08-01
```
All server calls and webhook verification logic strictly validate and pass `2023-08-01`.

---

## 4. Item 3: Corrected Cancellation Contract (`CashfreePaymentRepository`)

### The Defect Identified in Previous Proposals
In earlier drafts, client-side cancellation unilaterally forced the snapshot stage to `PaymentStage.customerCancelled`:
```dart
// DEFECTIVE IMPLEMENTATION:
@override
Future<PaymentSnapshot> cancel(String attemptId) async {
  return (await refresh(attemptId)).at(PaymentStage.customerCancelled); // FABRICATION!
}
```
**Why this was dangerous:** If the customer pressed the back button while their UPI app was finalizing the payment, this code fabricated a cancelled state in the UI. If the webhook arrived 2 seconds later and placed the order, the UI was out-of-sync, leading to confusion, duplicate checkout attempts, or abandoned carts.

### Corrected Implementation Contract
```dart
/// Production/Sandbox implementation of PaymentRepository bridging to trusted server adapter.
class CashfreePaymentRepository implements PaymentRepository {
  CashfreePaymentRepository({
    required this.apiBaseUrl,
    required this.authTokenProvider,
  });

  final String apiBaseUrl;
  final Future<String?> Function() authTokenProvider;

  @override
  Future<PaymentSnapshot> initiate({
    required String quoteId,
    required String requestId,
    required PaymentMethod method,
  }) async {
    final token = await authTokenProvider();
    final res = await http.post(
      Uri.parse('$apiBaseUrl/api/payments/create-order'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'quote_id': quoteId, 'request_id': requestId}),
    );
    if (res.statusCode != 200) throw const PaymentFailure();
    final data = jsonDecode(res.body);

    return PaymentSnapshot(
      id: data['attempt_id'],
      quoteId: quoteId,
      requestId: requestId,
      method: method,
      stage: PaymentStage.awaitingAction,
      amount: Money(currency: 'INR', unitMinor: int.parse(data['amount_paise'])),
      providerOrderId: data['provider_order_id'],
      paymentSessionId: data['payment_session_id'],
      isPreview: false,
    );
  }

  @override
  Future<PaymentSnapshot> refresh(String attemptId) async {
    final token = await authTokenProvider();
    final res = await http.get(
      Uri.parse('$apiBaseUrl/api/payments/status/$attemptId'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (res.statusCode != 200) throw const PaymentFailure();
    final data = jsonDecode(res.body);
    return mapAttemptToSnapshot(data);
  }

  @override
  Future<PaymentSnapshot> clientCallback(String attemptId) async {
    // When CFPaymentGatewayService returns verifyPayment, Flutter triggers
    // active server-side reconciliation via active gateway query.
    final token = await authTokenProvider();
    final res = await http.post(
      Uri.parse('$apiBaseUrl/api/payments/reconcile-status/$attemptId'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      if (data['attempt'] != null) {
        return mapAttemptToSnapshot(data['attempt']);
      }
    }
    return refresh(attemptId);
  }

  @override
  Future<PaymentSnapshot> cancel(String attemptId) async {
    // CORRECTED: Query authoritative backend state.
    // If the server attempt is already terminal (order_created, failed, expired),
    // mapAttemptToSnapshot will reflect that authoritative status.
    // If still in-flight/pending, it preserves awaitingAction / pendingVerification.
    // Client NEVER unilaterally fabricates customerCancelled!
    final snapshot = await refresh(attemptId);
    return snapshot;
  }
}
```

---

## 5. Item 4: Auth & Security Hardening

1. **Bearer JWT Authentication:**
   - Every client-facing HTTP endpoint (`/api/payments/create-order`, `/api/payments/status/:id`, `/api/payments/reconcile-status/:id`) strictly requires `Authorization: Bearer <token>`.
   - The token's HMAC-SHA256 signature is verified in constant time (`timingSafeEqual`), and token `exp` timestamp is checked.
   - Missing, expired, or forged tokens return HTTP 401 Unauthorized.
2. **Account-Scoped Authorization:**
   - PostgreSQL RLS enforces that `payment_attempts` can only be queried or created by the matching authenticated `user_id`.
   - Verified in test suite: User B attempting to fetch User A's payment attempt receives HTTP 404 / access denied.
3. **Server-Only Credentials:**
   - `CASHFREE_CLIENT_ID` and `CASHFREE_CLIENT_SECRET` are strictly held by the server. The Flutter app receives only the transient `payment_session_id`.
4. **12-Minute Session Expiration:**
   - `order_expiry_time` on Cashfree PG is set to 12 minutes, aligning with PostgreSQL stock reservation TTL (`reserved_until = now() + interval '12 minutes'`).

---

## 6. Item 5: Delayed Webhook Safe Recovery Architecture

### The Problem with Fixed 300-Second Drop
Rejecting webhooks older than 300 seconds (`age > 5 minutes`) with HTTP 400 breaks Cashfree's retry delivery schedule. Cashfree retries webhooks after 5 minutes, 15 minutes, 1 hour, etc. If the MYOON backend was temporarily offline for maintenance, all retried webhooks would be rejected, leaving paid orders stranded.

### Hardened Recovery Flow
```
[Webhook Request Received]
         │
         ▼
[1. Verify HMAC-SHA256 Signature over (timestamp + rawBody)]
  ├── Invalid ──► HTTP 401 Unauthorized (REJECT)
  └── Valid
         │
         ▼
[2. Ingest into orders_private.ingest_verified_webhook]
  ├── Already Ingested ──► HTTP 200 { status: 'ALREADY_PROCESSED' } (IDEMPOTENT)
  └── Newly Ingested
         │
         ▼
[3. Check Timestamp Age]
  ├── Age <= 300 seconds ──► [Direct Reconciliation] ──► HTTP 200 PROCESSED
  └── Age > 300 seconds (Delayed Delivery)
         │
         ▼
[4. Active Gateway Verification Fallback]
  Server executes authenticated GET:
  /pg/orders/{order_id}/payments/{cf_payment_id}
         │
         ├── Payment not found or status != 'SUCCESS' ──► HTTP 409 Conflict
         ├── Payment amount != webhook amount ─────────► HTTP 409 Conflict
         └── Payment confirmed SUCCESS & amount match
                     │
                     ▼
          [Execute Reconciliation]
          orders_private.reconcile_captured_payment
                     │
                     ▼
          HTTP 200 { status: 'PROCESSED', delayed_recovery_verified: true }
```

### Security Proof
- **Replay Protection:** Ingest deduplication log prevents replaying any previously processed event.
- **Forgery Defense:** Strict HMAC-SHA256 signature verification occurs before any processing.
- **Stale Payload Defense:** Active gateway query ensures that even if an old signed payload is presented, the server verifies the real-time gateway status directly from Cashfree before touching the database ledger.

---

## 7. Item 6: Cashfree Mock Server Schema Alignment

`scripts/payments/cashfree-mock-server.mjs` was audited and aligned with Cashfree API specification:
- **Order Object:** Returns `entity: 'order'`, `order_id`, `order_amount`, `order_currency: 'INR'`, `order_status: 'ACTIVE' | 'PAID'`, `payment_session_id`, `order_expiry_time`.
- **Payment Object:** Returns `entity: 'payment'`, `cf_payment_id`, `payment_status: 'SUCCESS' | 'FAILED'`, `payment_method: { upi: { channel: 'intent', upi_id: 'customer@okaxis' } }`, `payment_group: 'upi'`.
- **Endpoints:**
  - `POST /pg/orders`: Create order & session.
  - `GET /pg/orders/:order_id`: Get order status.
  - `GET /pg/orders/:order_id/payments`: List payments for order.
  - `GET /pg/orders/:order_id/payments/:payment_id`: Query specific payment status (used by delayed webhook verification).
  - `POST /pg/orders/:order_id/refunds`: Create refund.

---

## 8. Item 7: Sandbox vs. Production KYC Onboarding

### Sandbox Prerequisites (Instant Simulation)
- Merchant account created on `merchant.cashfree.com`.
- Test Mode activated in Cashfree Dashboard.
- Sandbox App ID and Secret Key generated.
- Simulation test UPI handles:
  - `success@upi` -> Triggers immediate SUCCESS.
  - `failure@upi` -> Triggers USER_DROPPED / FAILED.
- **Zero KYC required for sandbox.**

### Production Onboarding & RBI PA Compliance
Under Reserve Bank of India (RBI) Guidelines for Payment Aggregators (PA-PG Circular):
1. **Business Entity Verification:**
   - Certificate of Incorporation (Private Limited / LLP) or Partnership Deed.
   - Company PAN Card and GSTIN Certificate.
2. **Authorized Signatory KYC:**
   - Identity Proof (Aadhaar & PAN) of Directors/Partners.
   - Board Resolution or Letter of Authority authorizing merchant operations.
3. **Settlement Account Verification:**
   - Cancelled Cheque or Bank Statement showing Company Name, Account Number, and IFSC.
   - Escrow-linked settlement setup (T+1 or T+2 settlement cycle).
4. **Mandatory Website / App Policy Compliance:**
   - Terms and Conditions.
   - Privacy Policy.
   - Refund and Cancellation Policy.
   - Shipping and Delivery Policy.
   - Contact Us page displaying registered business address, customer care email, and Grievance Officer details.
5. **Cashfree Easy Split Specifics (For Multi-Vendor Boutique Fulfillment):**
   - Separate seller verification / PAN validation for boutique bank accounts prior to automated split disbursement.

---

## 9. Verification & Test Evidence

### 1. Node.js Mock & Webhook Test Suite (`scripts/payments/test-cashfree-integration.mjs`)
```
========================================================================
MYOON Payments Phase P4B1: Sign-Off Hardening & Security Test Suite
Using Database Container: myoon-payments-20261110220330
========================================================================

--- 1. Integer-Paise <-> Decimal Rupee Exact Conversion ---
PASS: Exact decimal conversion verified without IEEE 754 precision drift.

--- 2. JWT Cryptographic Verification & Expiration ---
PASS: JWT HS256 signature verification and expiration enforced.

--- 3. Bearer JWT Authentication Enforcement ---
PASS: Endpoints strictly reject missing or forged Bearer tokens with 401.

--- 4. Server-Side Payment Order & Session Creation (Bearer JWT) ---
PASS: Order created: cf_ord_3a37982b40bc40ce, Session: session_5c35fbafbbcac5a858dc11448231d7bd7e57b86b0b67b098

--- 5. Idempotent Creation Replay ---
PASS: Repeated creation safely returned identical attempt and session ID.

--- 6. Account-Scoped Payment Status & Cross-Account Isolation ---
PASS: User A retrieved own status; User B blocked with 404/RLS.

--- 7. Webhook Security: Tampered Body & Invalid Signature Rejection ---
PASS: Tampered webhook body rejected with 401 Invalid webhook signature.
PASS: Forged signature header rejected with 401.

--- 8. Delayed Webhook (> 300s) Safe Recovery via Active Gateway Polling ---
PASS: Delayed webhook with forged signature strictly rejected with 401.
PASS: Delayed webhook (>10m old) safely verified via active gateway & reconciled! Order: 4a1c8bbd-cb51-4cb3-af49-c5549473da25
PASS: Database confirms order placed and payment ledger collected.

--- 9. Duplicate Webhook Idempotency ---
PASS: Duplicate webhook safely returned 200 ALREADY_PROCESSED.

--- 10. Active Fallback Reconciliation Endpoint (Client Callback Recovery) ---
PASS: Active fallback reconciliation confirmed order_created state.

--- 11. Cancellation Contract Preservation (Zero Fabricated Cancellation) ---
PASS: Authoritative status preserved; client cannot fabricate cancellation over completed order.

========================================================================
ALL CASHFREE HARDENING & SECURITY SUITES PASSED CLEANLY (11/11)!
========================================================================
```

### 2. SQL Test Suite & Regressions (`supabase/tests/online_payments_run_local_only.ps1`)
Total Passed Assertions: **555 passed assertions across 8 SQL suites**, 0 failures:
- `online_payments_test.log`: 80
- `online_payments_hardening_test.log`: 14
- `online_payments_p4b1_security_test.log`: 19
- `regression_orders_atomic.log`: 55
- `regression_order_cancellation.log`: 29
- `regression_order_history.log`: 27
- `regression_orders_foundation.log`: 32
- `regression_checkout_quotes.log`: 299

### 3. Flutter Analyzer
```
flutter analyze lib test
Analyzing 2 items...
No issues found! (ran in 9.1s)
```

### 4. Flutter Checkout Test Suite (`test/features/checkout`)
```
flutter test test/features/checkout
00:17 +149: All tests passed!
```

### 5. AI System Validator
```
pwsh -ExecutionPolicy Bypass -File scripts/ai/Test-AiSystem.ps1
PASS: 20 skills and all mirror hashes match (read-only check).
PASS: required docs, compact roots, 40 frontmatters and 604 existing local links.
```

---

## 10. GO / NO-GO Recommendation for Phase P4B2

### Verdict: **GO (Ready for Phase P4B2 Authorization)**

All local technical prerequisites, security invariants, schema alignments, cancellation contracts, and verification suites have passed cleanly.

Before initiating Phase P4B2 (Real Sandbox Integration):
1. **Owner Action Required:** Authorize adding `flutter_cashfree_pg_sdk: ^2.4.0+52` to `pubspec.yaml`.
2. **Owner Action Required:** Provide test sandbox credentials (`CASHFREE_APP_ID`, `CASHFREE_SECRET_KEY`) from Cashfree Merchant Dashboard.
3. **Owner Action Required:** Setup local webhook tunnel (e.g. ngrok / cloudflared) or staging webhook URL for end-to-end sandbox verification.
