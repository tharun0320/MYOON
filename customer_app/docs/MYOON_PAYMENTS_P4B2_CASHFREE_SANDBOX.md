# MYOON Payments — Phase P4B2: Cashfree Sandbox Integration & Acceptance Report

**Date**: 10 November 2026  
**Project**: `C:\Users\Tharun\customer_app`  
**Phase**: Phase P4B2 (Cashfree Sandbox Integration, Backend Hardening & Local Acceptance Verification)  
**Status**: **LOCAL SANDBOX ACCEPTANCE PASSED (555 SQL Assertions + 12 Node.js HTTP Suites + 162 Flutter Checkout Tests) — AWAITING OWNER AUTHORIZATION FOR LIVE CASHFREE TEST CREDENTIALS & SDK PACKAGE INSTALLATION**

---

## Executive Summary

Phase P4B2 prepares and verifies MYOON's end-to-end Cashfree Payments integration across the Node.js trusted backend (`scripts/payments/myoon-payment-server.mjs`), the Cashfree Sandbox API emulator (`scripts/payments/cashfree-mock-server.mjs`), and the Flutter payment repository layer (`lib/features/payments/cashfree_payment_repository.dart`) without touching hosted Supabase, modifying historical SQL Proposals `011`–`022`, installing unapproved packages, or enabling live Place Order.

All **7 Phase P4B2 Deliverables** and all **14 Sandbox Acceptance Scenarios** are documented and verified below.

---

## Deliverable 1: Cashfree Sandbox Compatibility Results (Stage 1 Preflight)

### 1.1 Supported Cashfree Payments API Versions & Actual Endpoint Responses

We compared official Cashfree Payments API versions **`2023-08-01`**, **`2025-01-01`**, and **`2026-01-01`** against MYOON's payment backend and PostgreSQL schema (`Proposals 021–022`):

| Capability / Endpoint | `2023-08-01` | `2025-01-01` (Pinned Default) | `2026-01-01` |
| :--- | :--- | :--- | :--- |
| **Sandbox Base URL** | `https://sandbox.cashfree.com/pg` | `https://sandbox.cashfree.com/pg` | `https://sandbox.cashfree.com/pg` |
| **Create Order (`POST /pg/orders`)** | Returns string `cf_order_id`, `order_id`, `payment_session_id`, `order_status: "ACTIVE"`, decimal `order_amount` | Identical string-ID schema + `x-api-version: 2025-01-01` & `x-deprecated-at` response headers | Removes legacy `payments`/`refunds`/`settlements` sub-URL nodes from order response |
| **Fetch Order (`GET /pg/orders/{order_id}`)** | Returns `order_status` (`ACTIVE`, `PAID`, `EXPIRED`, `TERMINATED`) | Identical schema | Identical core status fields |
| **Fetch Payments (`GET /pg/orders/{order_id}/payments[/{cf_payment_id}]`)** | Returns string `cf_payment_id`, `payment_status` (`SUCCESS`, `FAILED`, `PENDING`, `USER_DROPPED`, `NOT_ATTEMPTED`), decimal `payment_amount`, `payment_group` | Identical schema | Identical schema |
| **Refunds (`POST` / `GET /pg/orders/{order_id}/refunds`)** | Returns `cf_refund_id`, `refund_id`, `refund_status` (`SUCCESS`, `PENDING`, `CANCELLED`, `ONHOLD`) | Adds `requested_speed`, `processed_speed`, `service_charge`, `service_tax`, `refund_splits` | Identical to `2025-01-01` |
| **Webhook Envelope (`x-webhook-version`)** | `2023-08-01` (`data.order`, `data.payment`, `data.customer_details`) | `2025-01-01` (identical core `data.order` / `data.payment` payload + dashboard-configurable retry policies) | `2026-01-01` |

- **Compatibility Decision**: `scripts/payments/myoon-payment-server.mjs` and `scripts/payments/cashfree-mock-server.mjs` support **both `2025-01-01` (pinned default) and `2023-08-01`** via `CASHFREE_API_VERSION`. Neither `2023-08-01` nor `2025-01-01` requires any schema changes to Proposals `021` or `022`.

### 1.2 MYOON Sandbox Account & Credential Preflight Check

- Inspected local environment variables and `config/` files (`config/supabase.dev.example.json`, `config/supabase.dev.local.json`, `config/email_e2e.local.json`).
- **Finding**: No Cashfree sandbox credentials (`CASHFREE_APP_ID` / `CASHFREE_SECRET_KEY`) or public webhook tunnel URL are currently configured in the workspace environment, and owner authorization for live external Cashfree TEST account access has not yet been granted.
- Per the Phase P4B2 prompt (*"Connect MYOON's payment architecture to the real Cashfree TEST environment only after the owner authorizes the required test account access"* and *"Stop for owner review before... using real sandbox credentials if not yet approved"*), all 14 acceptance scenarios were executed against the high-fidelity local Cashfree Sandbox emulator (`scripts/payments/cashfree-mock-server.mjs`) and real isolated PostgreSQL (`myoon-payments-20261110220330`).

### 1.3 Minimum Credentials, Webhook URL & Platform Permissions Required for Live Sandbox

1. **Server-Only Environment Variables (Never in Flutter or Git)**:
   - `CASHFREE_APP_ID`: Sandbox App ID (`TEST...`).
   - `CASHFREE_SECRET_KEY`: Sandbox Secret Key (`cfsk_ma_test_...`). Note: `myoon-payment-server.mjs` enforces `assertSandboxOnly()` and immediately throws if `api.cashfree.com` or a `cfsk_ma_prod_` key is supplied.
   - `CASHFREE_API_VERSION`: `2025-01-01` (or `2023-08-01`).
   - `SUPABASE_JWT_SECRET`: Secret used to verify customer `Bearer` JWTs (`HS256`, `aud: authenticated`, `role: authenticated`, `exp`).
2. **Webhook Endpoint**:
   - HTTPS endpoint routing to `POST /api/webhooks/cashfree` with raw-body buffering preserved (`Buffer.concat` prior to `JSON.parse`) for `x-webhook-signature` and `x-webhook-timestamp` verification.

---

## Deliverable 2: Backend Integration Changes (Stage 2)

Updated [`scripts/payments/myoon-payment-server.mjs`](file:///c:/Users/Tharun/customer_app/scripts/payments/myoon-payment-server.mjs) and [`scripts/payments/cashfree-mock-server.mjs`](file:///c:/Users/Tharun/customer_app/scripts/payments/cashfree-mock-server.mjs) with the following security and reliability hardening:

1. **Strict Sandbox-Only Guard (`assertSandboxOnly`)**:
   - Blocks `api.cashfree.com` and any `cfsk_ma_prod_` credential at server startup.
2. **Supabase Auth JWT Verification Contract (`verifyCustomerJwt`)**:
   - Removed the unauthenticated `x-user-id` header fallback.
   - Enforces `Bearer <jwt>` with constant-time `HS256` HMAC verification, `typ === 'JWT'`, UUID `sub`, `aud === 'authenticated'`, `role === 'authenticated'`, numeric `exp > now`, `nbf <= now`, and optional GoTrue `/auth/v1/user` verification.
3. **Immutable Server-Authoritative Amounts**:
   - `POST /api/payments/create-order` rejects any payload containing `amount`, `order_amount`, or `expected_total_paise` (`400 CLIENT_AMOUNT_REJECTED`).
   - Calls `public.prepare_online_payment_attempt` as the authenticated customer and converts integer paise to decimal rupees exclusively via string-based `paiseToRupeeNumber` / `rupeeToPaiseInt`.
4. **Partial-Crash Recovery on Order Attachment**:
   - If a previous request created a `payment_attempts` row in `awaiting_provider_order` (`provider_order_id IS NULL`) and crashed before attaching the Cashfree order, retrying with the same `idempotency_key` creates/attaches the Cashfree order via `orders_private.attach_provider_order` instead of returning an incomplete attempt.
5. **Fixed Ingested-but-Unprocessed Webhook Bug (Stage 2 Item 8 & 9)**:
   - `orders_private.ingest_verified_webhook` inserts new rows with `processed = false` and returns `{ status: 'ALREADY_PROCESSED', processed: v_existing.processed }` on duplicate `(provider, event_id)`.
   - Previously, `myoon-payment-server.mjs` returned early on `recordRes.status === 'ALREADY_PROCESSED'` without checking `recordRes.processed === true` and never updated `processed = true`.
   - **Fix**: `myoon-payment-server.mjs` now only short-circuits when `recordRes.status === 'ALREADY_PROCESSED' && recordRes.processed === true`. If `processed === false` (e.g., after a transient gateway outage or worker crash), a retry re-runs gateway verification and reconciliation, and atomically updates `orders_private.payment_webhooks SET processed = true, processed_at = clock_timestamp(), processing_error = null` inside the reconciliation transaction.
6. **Mandatory Active Gateway Verification Before Order Creation (Stage 2 Item 10)**:
   - Before calling `orders_private.reconcile_captured_payment`, both `POST /api/webhooks/cashfree` and `POST /api/payments/reconcile-status/:attempt_id` actively query `GET /pg/orders/{provider_order_id}/payments/{cf_payment_id}` on the Cashfree gateway to verify `payment_status === 'SUCCESS'` and pass the gateway-verified `payment_amount` (in integer paise) to PostgreSQL.
   - If the gateway reports an amount mismatch against `expected_total_paise`, `orders_private.reconcile_captured_payment` blocks order creation, transitions the attempt to `manual_review_required`, and enqueues a full `AMOUNT_MISMATCH` refund in `orders_private.payment_refunds`.
7. **Failed Payment Stock Release & Full Refund Lifecycle**:
   - Verified `FAILED` payments release active `stock_reservations` (`status = 'released'`) and mark the attempt `failed`.
   - Added `POST /api/payments/expire-reservations` (`orders_private.expire_stale_reservations`) and `POST /api/payments/refunds/:attempt_id` (`orders_private.mark_refund_processing` -> Cashfree `POST /pg/orders/{id}/refunds` -> `orders_private.complete_payment_refund`).

---

## Deliverable 3: Flutter SDK Compatibility Report & Repository Preparation (Stage 3)

### 3.1 Cashfree Flutter SDK Version Evaluation (`2.4.0+52`, `2.5.0+53`, `2.6.0+54`)

| SDK Version | Published | Native Android SDK | Native iOS SDK | Minimum Platform Requirements & Key Changes |
| :--- | :--- | :--- | :--- | :--- |
| **`2.4.0+52`** | Jan 2026 | `2.4.0` | `2.4.0` | Android 16 compatibility, migrated plugin to `FlutterImplicitEngineDelegate`, `compileSdk 35+` (MYOON already uses `compileSdk = 36`). |
| **`2.5.0+53`** | Mar 2026 | `2.6.1` | `2.5.3` | Upgrades native Android (`2.6.1`) and iOS (`2.5.3`) Cashfree PG SDKs; retains identical Dart API (`CFPaymentGatewayService`, `CFSessionBuilder`, `CFWebCheckoutPaymentBuilder`, `CFDropCheckoutPaymentBuilder`). |
| **`2.6.0+54`** (Recommended) | Apr 2026 | `2.6.1` | `2.5.3` | Raises minimum iOS target to **iOS 13.0** and adds native **Swift Package Manager (SPM)** support alongside CocoaPods. Identical Dart API surface. |

### 3.2 Required Manifest & Plist Changes When Owner Authorizes SDK Installation

Per P4B2 constraints, **`flutter_cashfree_pg_sdk` has NOT been installed** (`pubspec.yaml` and `AndroidManifest.xml` remain untouched). When the owner approves SDK installation:

1. **`pubspec.yaml`**: Pin `flutter_cashfree_pg_sdk: 2.6.0+54` (exact version pin, no caret).
2. **`android/app/src/main/AndroidManifest.xml`**: Add UPI intent `<queries>` block for Android 11+ (`API 30+`) package visibility so `CFUPIIntentCheckoutPayment` / `CFWebCheckoutPayment` can discover installed UPI apps:
   ```xml
   <queries>
       <intent>
           <action android:name="android.intent.action.VIEW" />
           <data android:scheme="upi" android:host="pay" />
       </intent>
   </queries>
   ```
3. **`ios/Runner/Info.plist`**: Ensure minimum iOS deployment target is `13.0` and add `LSApplicationQueriesSchemes` (`phonepe`, `tez`, `paytmmp`, `bhim`, `credpay`, `upi`).

### 3.3 Flutter `PaymentRepository` Integration (`lib/features/payments/cashfree_payment_repository.dart`)

Created [`lib/features/payments/cashfree_payment_repository.dart`](file:///c:/Users/Tharun/customer_app/lib/features/payments/cashfree_payment_repository.dart) implementing [`PaymentRepository`](file:///c:/Users/Tharun/customer_app/lib/features/payments/payment_repository.dart#L55-L65):

- **`cashfreeSandboxEnabledProvider`**: Defaults to `false` so existing P3 preview behavior (`OfflinePaymentRepository`) and Checkout UI remain completely untouched.
- **No Direct Gateway Access**: `HttpCashfreeBackendTransport.assertSandboxCompatibleBackendUri` rejects `sandbox.cashfree.com` and `api.cashfree.com` — Flutter only talks to the MYOON backend with a customer Bearer JWT.
- **Callback & Cancellation Safety**:
  - `clientCallback(attemptId)` coalesces concurrent duplicate SDK callbacks into a single backend reconciliation call and transitions to `PaymentStage.pendingVerification` unless the backend authoritatively returns `order_created` (`PaymentStage.verifiedSuccess`).
  - `cancel(attemptId)` (invoked when the customer closes the Cashfree sheet) **never** fabricates `PaymentStage.customerCancelled` or `PaymentStage.failed`; it polls the backend and preserves `PaymentStage.awaitingAction` / `PaymentStage.pendingVerification` while the backend attempt is non-terminal.

---

## Deliverable 4 & 5: Sandbox Payment, Webhook & Recovery Test Evidence (Stage 4 — 14 Scenarios)

All **14 required Stage 4 scenarios** were verified across both the Node.js HTTP + PostgreSQL integration suite ([`scripts/payments/test-cashfree-integration.mjs`](file:///c:/Users/Tharun/customer_app/scripts/payments/test-cashfree-integration.mjs)) and the Flutter repository unit suite ([`test/features/checkout/cashfree_payment_repository_test.dart`](file:///c:/Users/Tharun/customer_app/test/features/checkout/cashfree_payment_repository_test.dart)):

| # | Required Stage 4 Scenario | Node.js + PostgreSQL Verification (`test-cashfree-integration.mjs`) | Flutter Repository Verification (`cashfree_payment_repository_test.dart`) | Result |
| :- | :--- | :--- | :--- | :--- |
| **1** | **Successful UPI simulation** | Suite 7: `upi` order created -> gateway verifies `SUCCESS` -> `reconcile_captured_payment` creates `public.orders` row (`payment_status = 'paid'`) | Scenario 1: `initiate(upi)` -> `awaitingAction` -> `clientCallback` -> `pendingVerification` -> server `order_created` -> `verifiedSuccess` | **PASS** |
| **2** | **Failed payment** | Suite 10: Gateway reports `FAILED` (`BANK_DECLINED`) -> attempt marked `failed`, `stock_reservations` immediately transitions to `released`, no order created | Scenario 2: Server returns `failed` -> `PaymentStage.failed` | **PASS** |
| **3** | **Customer closes payment sheet** | Suite 6: Gateway reports `USER_DROPPED` -> `POST /api/payments/reconcile-status/:id` preserves `pending_customer_action` | Scenario 3: `cancel(id)` preserves `PaymentStage.awaitingAction` (never fabricates `customerCancelled` or `failed`) | **PASS** |
| **4** | **Payment pending** | Suite 6: Gateway reports `PENDING` -> backend preserves `pending_customer_action` without premature failure | Scenario 4: `clientCallback` / `cancel` while pending preserves `PaymentStage.pendingVerification` | **PASS** |
| **5** | **Late payment success** | Suite 7: After `USER_DROPPED` + `PENDING`, late `PAYMENT_SUCCESS_WEBHOOK` arrives -> verifies gateway -> creates order `23eac3ca-165d-4da1-8a02-2125675a6b8a` | Scenario 5: Subsequent `refresh(id)` transitions from `pendingVerification` to `verifiedSuccess` | **PASS** |
| **6** | **Duplicate webhook** | Suite 7: Second delivery of `evt_late_upi_001` returns `duplicate: true` (`ALREADY_PROCESSED` with `processed = true`) and creates no duplicate order | Scenario 6: Repeated `refresh(id)` calls return identical `verifiedSuccess` snapshot | **PASS** |
| **7** | **Delayed webhook & crash recovery** | Suite 7 & 9: Webhook with `x-webhook-timestamp` delayed by 600s (> 300s) is accepted with `stale_timestamp_warning: true`; ingested-but-unprocessed webhook (`processed = false` during gateway outage) is re-processed to completion on retry | Scenario 7: Delayed webhook completion recovered on `refresh(id)` | **PASS** |
| **8** | **Incorrect payment amount** | Suite 11: Gateway reports `₹1999.00` (`199900` paise) vs expected `232900` paise -> order creation blocked (`order_id IS NULL`), attempt marked `manual_review_required`, `AMOUNT_MISMATCH` refund enqueued | Scenario 8: Maps `manual_review_required` + `requested` refund to `PaymentStage.refundPending` (never `verifiedSuccess`) | **PASS** |
| **9** | **Lost network response** | Suite 4: Partial crash in `awaiting_provider_order` attaches provider order on retry; repeating `POST /api/payments/create-order` with same `idempotency_key` returns exact same `attempt_id` & `payment_session_id` | Scenario 9: Transient transport error followed by `initiate` with same `requestId` replays original attempt; mismatched `method` throws `PaymentFailure` | **PASS** |
| **10** | **App restart and status recovery** | Suite 8: `GET /api/payments/status/:id` and `POST /api/payments/reconcile-status/:id` return full attempt state (`quote_id`, `idempotency_key`, `payment_method`, `expected_total_paise`, `order_id`) | Scenario 10: Fresh `CashfreeSandboxPaymentRepository` instance (empty memory) reconstructs `PaymentSnapshot` via `refresh(id)` | **PASS** |
| **11** | **Reservation expiry** | Suite 12: Backdated reservation TTL + `POST /api/payments/expire-reservations` marks reservation & attempt `expired`; late capture after expiry triggers `LATE_CAPTURE_AFTER_EXPIRY` refund (`refund_required`) | Scenario 11: `expired` maps to `PaymentStage.timedOut`; late capture after expiry maps to `PaymentStage.refundPending` | **PASS** |
| **12** | **Refund request & refund status** | Suite 12: `POST /api/payments/refunds/:id` calls `mark_refund_processing` -> Cashfree `POST /pg/orders/:id/refunds` -> `complete_payment_refund` -> attempt `refunded`, refund `succeeded` | Scenario 12: Transitions `refundPending` (`requested`) -> `refundProcessing` (`processing`) -> `refunded` (`succeeded`) | **PASS** |
| **13** | **Account isolation** | Suite 3 & 5: Customer B JWT receives `404` on Customer A's `status`, `reconcile-status`, and `refunds` endpoints and `400` on Customer A's `quote_id`; unauthenticated `x-user-id` spoofing and `anon` role tokens receive `401` | Scenario 13: Switching token to Customer B or `null` throws `PaymentFailure` on `refresh`, `clientCallback`, `cancel`, and `initiate` | **PASS** |
| **14** | **SDK callback duplication** | Suite 8: Three parallel `POST /api/payments/reconcile-status/:id` requests all return `200` with the same `order_id` and create exactly 1 order | Scenario 14: Three concurrent `clientCallback(id)` calls coalesce into 1 transport request | **PASS** |

---

## Deliverable 6: Flutter, HTTP & SQL Regression Results

| Verification Suite | Command | Result |
| :--- | :--- | :--- |
| **Local PostgreSQL Payment Regression (Proposals 021 + 022)** | `pwsh -ExecutionPolicy Bypass -File supabase/tests/online_payments_run_local_only.ps1 -Regression` | **PASS (555 / 555 assertions, 0 failures; 4/4 concurrency tests passed)** |
| **Node.js P4B2 Cashfree Sandbox Acceptance Suite** | `node scripts/payments/test-cashfree-integration.mjs` | **PASS (12 / 12 suites, all 14 scenarios passed)** |
| **Flutter Checkout & Payment Test Suite** | `flutter test test/features/checkout` | **PASS (162 / 162 tests passed, including 13 new P4B2 repository tests)** |
| **Static Analysis (`flutter analyze`)** | `flutter analyze lib test` | **PASS (No issues found)** |
| **Dart Formatting** | `dart format --output=none --set-exit-if-changed lib/features/payments/cashfree_payment_repository.dart test/features/checkout/cashfree_payment_repository_test.dart` | **PASS (0 changes required)** |
| **AI Documentation & Governance Validator** | `pwsh -ExecutionPolicy Bypass -File scripts/ai/Test-AiSystem.ps1` | **PASS** |

---

## Deliverable 7: Remaining Requirements Before Live Sandbox & Production Launch

1. **For Live Cashfree TEST Sandbox Execution (Requires Owner Approval)**:
   - Owner authorization to provision/supply Cashfree TEST credentials (`CASHFREE_APP_ID`, `CASHFREE_SECRET_KEY`) in a gitignored local environment file.
   - Owner authorization to run `flutter pub add flutter_cashfree_pg_sdk:2.6.0+54` and add the `<queries>` UPI intent block to `android/app/src/main/AndroidManifest.xml` (and `LSApplicationQueriesSchemes` to `ios/Runner/Info.plist`).
   - Optional HTTPS webhook tunnel (e.g., Cloudflare Tunnel / ngrok) if testing live asynchronous Cashfree sandbox webhook push in addition to active polling reconciliation.
2. **For Hosted Staging / Production Launch (Remains on HOLD)**:
   - Hosted Supabase deployment of Orders Proposals `011`–`020` and Payments Proposals `021`–`022` (currently gated on PostgREST `16.5+` conflict-retry compatibility from Step 7H).
   - Deployment of the trusted payment backend (`myoon-payment-server.mjs` or equivalent Deno/Node service) with production secrets managed in secret storage.
   - Background cron worker scheduling `orders_private.expire_stale_reservations()` and automated refund queue execution.
   - Explicit owner sign-off to enable the live Place Order button in `CheckoutScreen`.
