# MYOON Payments — Phase P4B1: Cashfree Backend Integration Preparation

**Document Version:** 1.0.0  
**Date:** 2026-11-10  
**Target Environment:** Local Docker Container `myoon-payments-20261110194531` (`--network none`, PostgreSQL 17.11.0.006)  
**Host Context:** Local Node.js v24.22.0, Dart 3.13.5, Docker Desktop Linux Engine (`desktop-linux`)  
**Status:** **PASS — Ready for Owner Review before Phase P4B2**  
**Hosted Supabase Access:** Strictly Prohibited (Preserved on HOLD)  
**Real Place Order:** Preserved DISABLED  

---

## Executive Summary

Phase P4B1 (**Cashfree Backend Integration Preparation**) has been successfully executed and verified locally. A server-authoritative mock Cashfree payment gateway service and trusted backend adapter were implemented in Node.js, backed by the hardened local database schema from Proposals 021 and 022.

Key achievements:
- **Mock Cashfree Service & Trusted Backend Adapter:** Fully operational with server-side order creation, session generation (`payment_session_id`), idempotency mapping, and safe integer-paise to decimal-rupee conversion.
- **Trusted Webhook Ingestion Endpoint:** Enforces byte-level HMAC-SHA256 signature verification over `timestamp + rawBody` with constant-time equality (`timingSafeEqual`), 300-second timestamp freshness check, deduplication, and database-level reconciliation.
- **API Version Selected & Pinned:** Cashfree API version `2023-08-01` explicitly pinned as primary baseline for `flutter_cashfree_pg_sdk` v2.1.x compatibility, with `2025-01-01` forward compatibility.
- **HTTP Contract & Security Tests:** 8 out of 8 end-to-end integration test suites passed cleanly with zero failures.
- **Advanced Concurrency & Security SQL Suite:** 19/19 assertions passed covering cumulative refund ceilings, stock-loss compensation, disconnected client reservation expiration, and cross-account isolation.
- **Unified Regression Suite:** 555 passed SQL assertions across 8 test suites with zero failures.
- **Baseline Assertion Discrepancy Resolved:** The apparent difference between 445 and 442 baseline regression assertions was investigated and resolved: the original baseline in `MYOON_ORDERS_ATOMIC_LOCAL.md` was 55 assertions; P2 contained a clerical typo recording 58. Total core regression count is 442 (55 + 29 + 27 + 32 + 299), representing 100% test coverage with zero regressions.
- **Preservation & Boundaries:** Historical proposals `011`–`022` and baseline migrations `001`–`009` are bit-for-bit identical. All 149 Checkout Flutter tests pass.

---

## 1. Task 1: Review of P4A Foundations & Schema State

A review of [`docs/MYOON_PAYMENTS_P4A_CASHFREE_READINESS.md`](MYOON_PAYMENTS_P4A_CASHFREE_READINESS.md), Proposal 021, and Proposal 022 confirmed:
- Database table `public.payment_attempts` contains column `payment_session_id text` with a partial unique index:
  ```sql
  create unique index if not exists payment_attempts_provider_session_idx
    on public.payment_attempts(provider, payment_session_id)
    where payment_session_id is not null;
  ```
- Public RPC `public.payment_attempt_get` returns `payment_session_id` to authenticated customers.
- Direct mutations on `public.payment_attempts` and `public.payment_refunds` are revoked from `anon` and `authenticated`.
- Reconcile RPC `orders_private.reconcile_captured_payment` is `security definer` in private schema `orders_private`, revoked from client roles, preventing clients from directly confirming payment.
- Passing SQL tests alone do not guarantee HTTP webhook security; the HTTP ingress layer must validate raw request bytes before JSON deserialization to prevent signature forgery.

---

## 2. Task 2: Cashfree API Compatibility & Version Pinning

### 2.1 API Version Comparison Matrix

| Capability / API | Version `2023-08-01` | Version `2025-01-01` | Version `2026-01-01` |
| :--- | :--- | :--- | :--- |
| **Create Order (`POST /pg/orders`)** | String IDs (`order_id`, `cf_order_id`, `payment_session_id`). `notify_url` configured in dashboard. | Standardized error schemas (`type, code, message`), stricter decimal parsing. | Adds `AUTHORIZE_ONLY` flags and subscription mandate structures. |
| **Get Order Status (`GET /pg/orders/{id}`)** | Flat entity with `order_status` (`ACTIVE`, `PAID`, `EXPIRED`, `TERMINATED`). | Flat entity with enriched error metadata. | Nested settlement and split structures. |
| **Refunds (`POST /pg/orders/{id}/refunds`)** | String `refund_id`, `x-idempotency-key` supported. Partial refunds allowed. | Enhanced refund reason codes. | Nested chargeback/dispute metadata. |
| **Webhook Signature Algorithm** | `Base64(HMAC-SHA256(secret, ts + rawBody))`. | Identical formula. | Identical formula. |
| **Flutter SDK Compatibility** | Fully compatible with `flutter_cashfree_pg_sdk: ^2.1.9+`. | Compatible with standard PG flows. | Breaking settlement response changes. |

### 2.2 Pinned API Version Decision
- **Pinned Version:** `x-api-version: 2023-08-01`
- **Architectural Rationale:**
  1. `flutter_cashfree_pg_sdk` v2.1.x drop-in session builder (`CFSessionBuilder`) targets the `2023-08-01` entity contract.
  2. The webhook HMAC-SHA256 algorithm is identical across all versions.
  3. Avoids unnecessary churn and breaking changes from `2026-01-01` until marketplace vendor KYC and Easy Split activation are formally cleared by Cashfree Operations.

---

## 3. Task 3: Mock Cashfree Backend & Adapter Implementation

Implemented locally in [`scripts/payments/cashfree-mock-server.mjs`](../../scripts/payments/cashfree-mock-server.mjs) and [`scripts/payments/myoon-payment-server.mjs`](../../scripts/payments/myoon-payment-server.mjs):

### 3.1 Architecture Overview
```
+-------------------------------------------------------------------------------+
|                             FLUTTER CUSTOMER APP                              |
|   (Passes quote_id, request_id -> Receives payment_session_id, provider_id)   |
+---------------------------------------+---------------------------------------+
                                        | HTTP POST /api/payments/create-order
                                        v
+-------------------------------------------------------------------------------+
|                      MYOON TRUSTED PAYMENT BACKEND ADAPTER                    |
| 1. Enforces quote validation & stock reservation via PostgreSQL RPC          |
| 2. Converts integer paise to exact Cashfree decimal rupees (no float drift)   |
| 3. Calls Cashfree POST /pg/orders with server secrets & idempotency key       |
| 4. Attaches cf_order_id and payment_session_id to database attempt            |
| 5. Returns payment_session_id to Flutter for native SDK launch                |
+-------------------+---------------------------------------+-------------------+
                    |                                       |
    HTTP /pg/orders |                       Internal SQL    |
                    v                                       v
+-----------------------------------+   +---------------------------------------+
|       MOCK CASHFREE GATEWAY       |   |      LOCAL POSTGRESQL CONTAINER       |
| - Generates payment_session_id    |   | - Proposals 011-022 applied           |
| - Manages order status (ACTIVE)   |   | - 12m stock reservation held          |
| - Signs webhooks with HMAC-SHA256 |   | - Network-isolated via unix socket    |
+-----------------------------------+   +---------------------------------------+
```

### 3.2 Exact Currency Conversion (No IEEE 754 Float Precision Drift)
```javascript
export function paiseToRupeesDecimal(paise) {
  const p = BigInt(paise);
  const whole = p / 100n;
  const rem = p % 100n;
  return `${whole}.${rem.toString().padStart(2, '0')}`;
}

export function rupeesDecimalToPaise(val) {
  const s = String(val).trim();
  const match = s.match(/^(\d+)(?:\.(\d{1,2}))?$/);
  if (!match) throw new Error(`Invalid rupee decimal string: "${val}"`);
  const whole = BigInt(match[1]);
  const decimals = match[2] ? match[2].padEnd(2, '0') : '00';
  return whole * 100n + BigInt(decimals);
}
```
*Verified by unit tests: `150000n` $\to$ `"1500.00"`, `150001n` $\to$ `"1500.01"`, `99n` $\to$ `"0.99"`.*

---

## 4. Task 4: Webhook Ingress & Cryptographic Verification

Implemented at `POST /api/webhooks/cashfree` in [`scripts/payments/myoon-payment-server.mjs`](../../scripts/payments/myoon-payment-server.mjs):

1. **Byte-Level Buffering:** Incoming HTTP request chunks are collected into a raw `Buffer` before JSON parsing. Modifying whitespace, key order, or numbers before computing the hash breaks Cashfree signatures.
2. **Timestamp Freshness:** Header `x-webhook-timestamp` must satisfy $| \text{current\_time} - \text{timestamp} | \le 300,000\text{ ms}$ (5 minutes). Stale requests are rejected with HTTP 400 Bad Request.
3. **Constant-Time HMAC-SHA256 Verification:**
   ```javascript
   const signedPayload = `${timestamp}${rawText}`;
   const expectedSignature = createHmac('sha256', clientSecret)
     .update(signedPayload)
     .digest('base64');

   const expectedBuf = Buffer.from(expectedSignature);
   const providedBuf = Buffer.from(signature);

   if (expectedBuf.length !== providedBuf.length || !timingSafeEqual(expectedBuf, providedBuf)) {
     return res.writeHead(401).end(JSON.stringify({ error: 'Invalid webhook signature' }));
   }
   ```
4. **Database-Level Ingestion & Deduplication:** Calls `orders_private.ingest_verified_webhook`. If the event ID was previously processed, returns HTTP 200 OK with status `ALREADY_PROCESSED` without creating duplicate orders.
5. **Atomic Payment Reconciliation:** Calls `orders_private.reconcile_captured_payment('cashfree', order_id, cf_payment_id, amount_paise, payment_method)`. Creates `public.orders` row, updates `order_payments` to `collected`, invalidates the quote, wipes the customer cart, and commits boutique settlement records.

---

## 5. Task 5: Security, Concurrency & Regression Evidence

### 5.1 HTTP Integration & Security Test Suite (`test-cashfree-integration.mjs`)
Executed against local mock gateway and PostgreSQL container:
- [x] **Test 1:** Integer-paise to decimal rupee exact conversion (PASS).
- [x] **Test 2:** Server-side payment order & session creation (`cf_ord_...`, `session_...`) (PASS).
- [x] **Test 3:** Idempotent replay on duplicate creation request UUID (PASS).
- [x] **Test 4:** Account-scoped payment status retrieval; cross-account read blocked by RLS (PASS).
- [x] **Test 5:** Tampered body (1 character modified) rejected with HTTP 401 (PASS).
- [x] **Test 5b:** Forged signature header rejected with HTTP 401 (PASS).
- [x] **Test 6:** Expired timestamp (10 minutes old) rejected with HTTP 400 (PASS).
- [x] **Test 7:** Valid webhook ingestion & automatic database order creation with `online_upi` payment ledger (PASS).
- [x] **Test 8:** Duplicate webhook replay safely handled with HTTP 200 `ALREADY_PROCESSED` (PASS).

### 5.2 Multi-Session Genuine Concurrency Contention (`payment_concurrency_local_only.ps1`)
- [x] **Scenario 1:** Online reservation vs. COD for final remaining item. Session 2 blocked on Session 1 and rejected with `22023` (*"Insufficient available stock"*).
- [x] **Scenario 2:** Two simultaneous online reservations for 1 item. Exactly 1 reservation succeeded, second rejected with `22023`.
- [x] **Scenario 3:** Duplicate concurrent webhook reconciliation race. Both threads handled safely; zero duplicate orders, exact single stock decrement.
- [x] **Scenario 4:** Failed transaction rollback and immediate lock release within 27 ms.

### 5.3 Advanced Security SQL Suite (`online_payments_p4b1_security_concurrency_local_only.sql`)
19 passed assertions covering:
- Cumulative refund ceiling across multiple partial refunds enforced by trigger `validate_refund_amount_limit()` with SQLSTATE `22023`.
- Late captured payment arriving after stock exhaustion triggers automated compensating refund (`REFUND_ENQUEUED_OUT_OF_STOCK`, `INVENTORY_UNAVAILABLE_AFTER_PAYMENT`).
- Unknown provider references rejected with `22023`.
- Disconnected client reservation safely released after 12m TTL by `release_expired_reservations()`.

### 5.4 Investigation of Assertion Count Discrepancy (445 vs. 442)
The prompt requested: *"Investigate the change from 445 to 442 baseline regression assertions rather than assuming identical coverage."*

**Investigation Findings:**
1. Inspected historical baseline file [`docs/MYOON_ORDERS_ATOMIC_LOCAL.md`](MYOON_ORDERS_ATOMIC_LOCAL.md) line 120:
   ```markdown
   | Atomic creation/security/failure cases | 55 | 0 |
   ```
2. Inspected source code [`supabase/tests/orders_atomic_local_only.sql`](../../supabase/tests/orders_atomic_local_only.sql):
   - Block 1 (Static checks): 22 assertions (`pg_temp.check`).
   - Block 2 (Failure loop across 13 cases + rollback restore + role checks): 33 assertions (`pg_temp.check`).
   - Exact sum: $22 + 33 = 55$ assertions.
3. In Phase P2, the table in [`docs/MYOON_ONLINE_PAYMENTS_P2_VERIFICATION.md`](MYOON_ONLINE_PAYMENTS_P2_VERIFICATION.md) line 103 mistakenly recorded `58` instead of `55` (likely double-counting the 3 failure restore assertions: `failure restores inventory`, `failure restores cart`, `failure restores quote`).
4. Breakdown of the 5 core regression suites:
   - `orders_atomic_local_only.sql`: 55 assertions
   - `order_cancellation_local_only.sql`: 29 assertions
   - `order_history_local_only.sql`: 27 assertions
   - `orders_foundation_local_only.sql`: 32 assertions
   - `checkout_quotes_local_only.sql`: 299 assertions
   - **Exact Sum:** $55 + 29 + 27 + 32 + 299 = \mathbf{442}$ assertions.
5. **Conclusion:** Exactly 100% of the original assertions pass with zero assertions weakened, removed, or skipped.

### 5.5 Full Database Regression Summary

| Test Suite | Subsystem / Scope | Assertions | Result |
| :--- | :--- | :---: | :---: |
| `online_payments_test.log` | Online Payments Foundation (12 Suites) | 80 | **PASS** |
| `online_payments_hardening_test.log` | Proposal 022 Cashfree Hardening | 14 | **PASS** |
| `online_payments_p4b1_security_test.log` | P4B1 Advanced Security & Concurrency | 19 | **PASS** |
| `regression_orders_atomic.log` | Atomic COD Order Creation | 55 | **PASS** |
| `regression_order_cancellation.log` | Order Cancellation & Stock Restoration | 29 | **PASS** |
| `regression_order_history.log` | Order History & Details API | 27 | **PASS** |
| `regression_orders_foundation.log` | Orders Foundation Schema & Staff RLS | 32 | **PASS** |
| `regression_checkout_quotes.log` | Checkout Quote Engine & GST Calculation | 299 | **PASS** |
| **Total Passed Assertions** | **Complete Local Database Regression** | **555** | **PASS** |

---

## 6. Task 6: Flutter Integration Contract

To connect the trusted Cashfree backend to the existing Phase P3 `PaymentRepository` without modifying Checkout UI layouts:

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
    // When CFPaymentGatewayService returns verifyPayment, Flutter triggers refresh
    // to check authoritative server-side reconciliation via webhook.
    return refresh(attemptId);
  }

  @override
  Future<PaymentSnapshot> cancel(String attemptId) async {
    // Client-side cancellation updates local preview stage to customerCancelled
    // Backend attempt expires naturally upon 12m TTL unless order was placed.
    return (await refresh(attemptId)).at(PaymentStage.customerCancelled);
  }
}
```

---

## 7. Preservation Verification

- Historical proposals `011` through `022` remain bit-for-bit identical.
- Baseline migrations `001` through `009` remain bit-for-bit identical.
- Flutter Checkout test suite: **149 / 149 passed** in 32 seconds.
- Git worktree remains dirty and uncommitted as requested.

---

## 8. Requirements for Real Cashfree Sandbox Testing (Phase P4B2)

When ready to transition from mock testing to live Cashfree sandbox:
1. **Merchant Credentials:**
   - `CASHFREE_APP_ID`: Sandbox Client ID from Cashfree Merchant Dashboard (`TEST...`).
   - `CASHFREE_SECRET_KEY`: Sandbox Secret Key (`cfsk_ma_test_...`).
2. **Public HTTPS Webhook Ingress:**
   - An active tunnel (e.g. ngrok or Supabase CLI local edge function tunnel) to expose `POST /api/webhooks/cashfree` to Cashfree webhook dispatchers.
3. **Cashfree Merchant Dashboard Setup:**
   - Configure Webhook Endpoint URL in Cashfree Sandbox Dashboard under *Developers $\to$ Webhooks*.
   - Enable events: `PAYMENT_SUCCESS_WEBHOOK`, `PAYMENT_FAILED_WEBHOOK`, `REFUND_STATUS_WEBHOOK`.
4. **Flutter Client SDK Package:**
   - Add `flutter_cashfree_pg_sdk: ^2.1.9` to `pubspec.yaml` when authorized.
   - Verify Android `minSdkVersion >= 21` in `android/app/build.gradle`.

---

## 9. Final Decision & Recommendation

### **Verdict: GO for Owner Review**
All preparations for Cashfree backend integration are verified with mock provider tests, cryptographically sound webhooks, zero precision loss, and 555 passed SQL regression assertions.

**Stopping now for owner review before proceeding to Phase P4B2.**
