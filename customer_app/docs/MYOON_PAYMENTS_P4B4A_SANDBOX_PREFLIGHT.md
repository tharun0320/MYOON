# MYOON Payments — Phase P4B4A: Cashfree Live Sandbox Preflight Report

**Project:** `C:\Users\Tharun\customer_app`  
**Date:** 10 November 2026  
**Status:** Preflight & Security Audit Complete — Ready for Owner Review  
**Recommendation:** **LOCAL READINESS: GO** | **EXTERNAL CONNECTIVITY: NO-GO (PENDING OWNER AUTHORIZATION)**

---

## 1. Executive Summary

Phase P4B4A prepares MYOON for real Cashfree TEST-environment acceptance without initiating any external network transactions or contacting live Cashfree services.

All security requirements, Supabase Auth JWT contracts (supporting `HS256`, `RS256`, and `kid`-based key rotation), HTTP endpoint authorization guards, backend-only credential protections, restricted webhook tunneling plans, and test suites have been verified locally.

### Key Preflight Results

| Gate / Component | Requirement | Result | Evidence |
| :--- | :--- | :--- | :--- |
| **SDK Installation** | `flutter_cashfree_pg_sdk: 2.6.0+54` | **PASS** | Installed in `pubspec.yaml` / `pubspec.lock` |
| **Android Configuration** | `compileSdk 36`, `minSdk 24`, UPI `<queries>` | **PASS** | Verified in `AndroidManifest.xml` & `build.gradle.kts` |
| **JWT Verification** | `HS256`, `RS256`, `kid` rotation, fail-closed | **PASS** | Verified in `scripts/payments/myoon-payment-server.mjs` |
| **Endpoint Security** | Auth, quote ownership, replay defense, cron secret | **PASS** | 13/13 HTTP suites passed in `test-cashfree-integration.mjs` |
| **Amount Matching** | Zero float rounding (`paiseToRupeesDecimal`) | **PASS** | Integer paise authoritative matching verified |
| **Production Guard** | Reject `api.cashfree.com` & `cfsk_ma_prod_` | **PASS** | `assertSandboxOnly` enforced on startup |
| **Environment Config** | Sanitized template, zero committed secrets | **PASS** | `.env.sandbox.example` created; `.gitignore` updated |
| **SQL Proposals** | Proposals `011`–`022` preserved unchanged | **PASS** | 555 SQL assertions passed |
| **Flutter Analysis** | `flutter analyze lib test` | **PASS** | 0 issues found |
| **Checkout Tests** | `test/features/checkout` | **PASS** | 167/167 tests passed |
| **AI Doc Validator** | `scripts/ai/Test-AiSystem.ps1` | **PASS** | 20 skills, 40 docs, 610 links verified |

---

## 2. Task-by-Task Preflight Audit

### Task 1: Installed Cashfree SDK Bridge & Trusted Backend Inspection

1. **Flutter SDK Bridge (`lib/features/payments/cashfree_payment_repository.dart`)**:
   - Implements `OfficialCashfreeSdkBridge` using `CFPaymentGatewayService`, `CFSessionBuilder`, and `CFWebCheckoutPaymentBuilder`.
   - Enforces `CFEnvironment.SANDBOX` unconditionally.
   - Guarded by `cashfreeSandboxEnabledProvider = false` by default.
   - Client callbacks (`onVerify`, `onError`) **never** mutate database payment state directly; they only signal the UI to request authoritative backend status reconciliation.
2. **Trusted Payment Backend (`scripts/payments/myoon-payment-server.mjs`)**:
   - Communicates with Cashfree gateway server-to-server using private merchant credentials.
   - Exposes REST endpoints:
     - `POST /api/payments/create-order`
     - `GET /api/payments/status/:id`
     - `POST /api/payments/reconcile-status/:id`
     - `GET /api/payments/refunds`
     - `POST /api/payments/refunds/:id`
     - `POST /api/payments/expire-reservations`
     - `POST /api/webhooks/cashfree`

---

### Task 2: Supabase Auth JWT Signing Contract & Key Rotation

1. **Algorithm Support**:
   - Supports symmetric `HS256` (HMAC-SHA256) with timing-safe comparison.
   - Supports asymmetric `RS256` (RSA-SHA256 with 2048-bit key) using `crypto.createVerify`.
2. **Key Rotation (`kid`)**:
   - Accepts either a single secret/key or a key map `{ [kid]: publicKey }`.
   - Resolves token header `kid` dynamically. If `kid` is unknown or header is missing when rotation is active, the verifier **fails closed** (returns `null`).
3. **Algorithm Confusion Defense**:
   - `RS256` tokens passed to an `HS256`-configured verifier fail closed.
   - `HS256` tokens passed to an `RS256`-configured verifier fail closed.
4. **Claims & Lifetime Enforcement**:
   - `sub`: Must be a valid UUID.
   - `aud`: Must be `authenticated`.
   - `role`: Must be `authenticated`.
   - `iss`: If configured (`opts.issuer`), must match token `iss` exactly.
   - `exp`: Numeric Unix timestamp > current time.
   - `nbf`: If present, numeric Unix timestamp <= current time.

---

### Task 3: HTTP Endpoint Security & Replay Protection Audit

1. **`POST /api/payments/create-order`**:
   - Requires valid customer Bearer JWT.
   - Executes inside a PostgreSQL transaction setting `request.jwt.claim.sub` and `role = 'authenticated'`.
   - Validates that quote belongs to the authenticated customer and is in `READY` state.
   - Rejects any client-supplied `amount_paise`.
   - Enforces idempotency via `request_id`: duplicate requests return the existing payment attempt and attached session without creating duplicate gateway orders.
2. **`GET /api/payments/status/:id`**:
   - Requires valid customer Bearer JWT.
   - Scoped strictly to the authenticated user's payment attempts via `public.payment_attempt_get`.
3. **`POST /api/payments/reconcile-status/:id`**:
   - Requires valid customer Bearer JWT.
   - Actively polls Cashfree gateway `GET /pg/orders/:id/payments`.
   - Debounces terminal states (`order_created`, `failed`, `expired`, `refunded`).
4. **`GET /api/payments/refunds` and `POST /api/payments/refunds/:id`**:
   - Requires customer Bearer JWT.
   - Ownership verified via `payment_attempt_get` before querying or executing refunds.
   - Cross-account isolation prevents customers from viewing or executing refunds belonging to other users.
5. **`POST /api/payments/expire-reservations`**:
   - Maintenance endpoint. Protected by `CRON_SECRET` (checked via `x-cron-secret` or `Authorization: Bearer <secret>`).
   - If `CRON_SECRET` is not set, external access is forbidden (403); only loopback (`127.0.0.1`, `::1`) is permitted.
6. **`POST /api/webhooks/cashfree`**:
   - Uses byte-level raw request buffer for HMAC-SHA256 signature verification.
   - Enforces timestamp freshness (rejects webhooks with timestamp skew > 300 seconds unless explicitly handled in replay recovery).
   - Ingests event into `orders_private.payment_webhooks` with unique constraint `(provider, event_id)` for duplicate skipping.
   - Actively queries gateway before order creation to protect against forged success webhooks.

---

### Task 4: Backend-Only Cashfree Credentials, Scope & Amount Matching

1. **Credential Boundary**:
   - Cashfree Client ID (`CASHFREE_APP_ID`) and Secret Key (`CASHFREE_SECRET_KEY`) reside exclusively in server environment variables.
   - Client Flutter app only receives `payment_session_id`.
2. **Production URL & Key Guard**:
   - `assertSandboxOnly` validates that URLs do not point to `api.cashfree.com` and secret keys do not contain the production prefix `cfsk_ma_prod_`.
3. **Exact Amount Matching**:
   - Database stores exact integer paise (`amount_paise`).
   - Conversion to rupees decimal (`paiseToRupeesDecimal`) uses integer math and fixed string formatting, eliminating floating-point rounding errors.
   - Inbound webhook or gateway amounts are converted via `rupeesDecimalToPaise` and asserted against `payment_attempts.amount_paise`. Mismatches abort order creation and enqueue manual review / automatic refund.

---

### Task 5: Secure Sandbox Environment Configuration

1. **Template Created (`.env.sandbox.example`)**:
   - Contains safe placeholders for all required environment variables (`CASHFREE_APP_ID`, `CASHFREE_SECRET_KEY`, `CASHFREE_BASE_URL`, `CASHFREE_API_VERSION`, `SUPABASE_JWT_SECRET`, `CRON_SECRET`, `WEBHOOK_PUBLIC_URL`).
2. **Gitignore Protection**:
   - `.gitignore` updated so that `!.env.sandbox.example` is trackable while all actual `.env.sandbox` files remain strictly ignored.
   - Real credentials must never be committed or printed in logs.

---

### Task 6: Restricted HTTPS Webhook Endpoint Exposure Plan

To connect Cashfree's TEST environment webhooks to the local testing environment in Phase P4B4B:

1. **Restricted Tunnel Ingress**:
   - Use Cloudflare Tunnel (`cloudflared`) or `ngrok` configured to route **only** the path `/api/webhooks/cashfree` to `http://127.0.0.1:58402/api/webhooks/cashfree`.
   - Never expose port 58402 root or internal API paths (`/create-order`, `/status`, `/reconcile-status`, `/expire-reservations`) to the public internet.
2. **Signature & Timestamp Verification**:
   - Cashfree provides header `x-webhook-signature` (HMAC-SHA256 of `x-webhook-timestamp + raw_body`).
   - The server verifies this using `crypto.createHmac('sha256', clientSecret)` on the unparsed raw buffer.
3. **Duplicate Delivery & Idempotency**:
   - The event is logged in `orders_private.payment_webhooks` with `event_id` primary key.
   - Duplicate webhook deliveries are acknowledged with HTTP 200 and ignored.
4. **Crash Recovery**:
   - If the server crashes after webhook ingestion but before order creation, subsequent reconciliation calls inspect unprocessed webhooks and complete reconciliation.

---

### Task 7: Sandbox Isolation Against Local Database

1. **Database Container**:
   - Runs in Docker container `myoon-payments-20261110220330` with `--network none`.
   - Communicates exclusively via Unix domain socket `/var/run/postgresql`.
   - Completely isolated from hosted Supabase and production infrastructure.
2. **Data Safety**:
   - All test fixtures and seeds are synthetic (`gate-c-010-store`, `User A`, `User B`).
   - Zero real customer data, cards, UPI IDs, or financial accounts are used.

---

### Task 8: Acceptance Scenarios for Sandbox Testing (Phase P4B4B Execution Plan)

When the owner authorizes Phase P4B4B, the following 8 acceptance scenarios will be tested sequentially against Cashfree TEST environment:

1. **Scenario 1 — UPI Success (Happy Path)**:
   - Create order, obtain session, simulate successful UPI payment in Cashfree Sandbox, verify webhook arrival, confirm order created, verify reservation committed.
2. **Scenario 2 — Card / Net Banking Success (Active Reconciliation)**:
   - Simulate card payment, delay or suppress webhook, trigger client reconciliation, confirm server queries gateway, verifies payment, and completes order.
3. **Scenario 3 — Payment Failed at Gateway**:
   - Simulate payment failure (declined card / UPI failure), verify `payment_attempts.status = 'failed'`, confirm stock reservation is immediately released.
4. **Scenario 4 — Customer Closes Payment Sheet (`USER_DROPPED`)**:
   - Customer dismisses payment sheet without completing payment; verify status remains `pending_customer_action` and stock reservation is retained until TTL.
5. **Scenario 5 — Out-of-Order / Delayed Webhooks**:
   - Simulate webhook arriving after client reconciliation already completed; confirm duplicate is safely ignored.
6. **Scenario 6 — Incorrect Payment Amount**:
   - Gateway returns amount mismatch; verify order creation is blocked, attempt flagged for review, and refund enqueued.
7. **Scenario 7 — Reservation Timeout & Late Capture Compensation**:
   - Reservation expires (12-min TTL elapsed); stock allocated to another customer; late payment capture arrives; verify system enqueues automatic compensation refund.
8. **Scenario 8 — App Restart & Interrupted Flow**:
   - Client restarts during payment; launches app; fetches status; resumes and displays final order status without double payment.

---

### Task 9: Client Platform & SDK Verification

1. **Flutter SDK**:
   - `flutter_cashfree_pg_sdk: 2.6.0+54` and `js: 0.6.7` pinned in `pubspec.lock`.
2. **Android**:
   - Verified with Gradle 8.11, Android Gradle Plugin, `compileSdk 36`, `minSdk 24`, Java 17.
   - `android/app/src/main/AndroidManifest.xml` includes UPI `<queries>` declaration for package visibility on Android 11+ (API 30+).
3. **iOS Compatibility**:
   - Target requirement: iOS 13.0+.
   - When iOS builds are configured in future phases, `Info.plist` must declare `LSApplicationQueriesSchemes` for UPI schemes (`phonepe`, `gpay`, `paytmmp`, `bhim`, `credpay`).

---

### Task 10: Regression Evidence

1. **End-to-End Cashfree Integration Test Suite (`scripts/payments/test-cashfree-integration.mjs`)**:
   - 13/13 suites passed (100%):
     1. Exact Integer-Paise <-> Decimal Conversion & Sandbox Guard
     2. Supabase Auth JWT Contract Verification (HS256, RS256, Key Rotation, Fail-Closed)
     3. JWT Enforcement, Header Spoofing Defense & Client Amount Rejection
     4. Order Creation, Lost Network Response & Partial-Crash Recovery
     5. Account Isolation Across All Customer Endpoints
     6. Customer Sheet Dismissal (`USER_DROPPED`) & `PENDING` Preservation
     7. Ingested-but-Unprocessed Webhook Recovery & Late Payment Success
     8. App Restart Recovery & Duplicate SDK Callbacks
     9. Delayed Webhook (> 300s) & Raw-Body Signature Verification
     10. Failed Payment & Immediate Stock Reservation Release
     11. Incorrect Payment Amount Detection & Automatic Refund Enqueue
     12. Reservation Expiry, Late Capture Compensation & Refund Execution
     13. Maintenance Cron Secret Guard & RS256 Server Integration
2. **Flutter Static Analysis**:
   - `flutter analyze lib test` ran in 5.2s: **0 issues found**.
3. **Flutter Checkout Test Suite**:
   - `flutter test test/features/checkout`: **167/167 tests passed**.
4. **PostgreSQL / SQL Proposals Regression**:
   - `supabase/tests/online_payments_run_local_only.ps1 -Regression`:
     - Proposal 021 applied & verified.
     - Proposal 022 applied & verified.
     - Core regressions passed: `orders_atomic`, `order_cancellation`, `order_history`, `orders_foundation`, `checkout_quotes`.
     - Total: **555 SQL assertions passed**.
5. **AI Documentation System Validator**:
   - `scripts/ai/Test-AiSystem.ps1`:
     - 20 skills verified.
     - 40 frontmatters and 610 links verified.

---

## 3. GO / NO-GO Recommendation

### Decision: LOCAL READINESS = GO | EXTERNAL CONNECTIVITY = NO-GO (PENDING OWNER APPROVAL)

1. **LOCAL ARCHITECTURE & CODE READINESS: GO**
   - All code, contracts, SDK bindings, and security mechanisms are verified and passing.
2. **EXTERNAL CASHFREE TEST CONNECTIVITY: NO-GO**
   - In accordance with project instructions and safety boundaries:
     - **No external Cashfree services contacted.**
     - **No merchant credentials stored or requested.**
     - **Place Order remains disabled in the Flutter customer app.**
     - **Hosted Supabase deployment remains on HOLD.**
     - **Awaiting owner authorization before initiating Phase P4B4B.**

---

## 4. Next Steps for Phase P4B4B (Upon Owner Authorization)

1. Owner provides Cashfree TEST sandbox merchant credentials via local `.env.sandbox` (gitignored).
2. Start local payment server with sandbox credentials and restricted webhook tunnel.
3. Execute the 8 acceptance scenarios against Cashfree TEST sandbox using synthetic test accounts and Cashfree payment simulation.
4. Capture end-to-end verification evidence and deliver the Phase P4B4B Acceptance Report.
