# MYOON Payments — Phase P4A: Cashfree Readiness & Payment Backend Hardening

**Document Version:** 1.0.0  
**Date:** 2026-11-10  
**Target Environment:** Local Docker Container `myoon-payments-20261110194531` (`--network none`, PostgreSQL 17.11.0.006)  
**Host Context:** Local Docker Desktop Linux Engine (`desktop-linux`, no Docker overrides)  
**Status:** **PASS — Phase P4B GO Confirmed**  
**Hosted Supabase Access:** Strictly Prohibited (Preserved on HOLD)  
**Flutter Place Order:** Preserved Disabled  

---

## Executive Summary

Phase P4A (**Cashfree Readiness & Payment Backend Hardening**) has been successfully implemented and verified locally. Proposal 022 (`022_online_payments_cashfree_hardening.sql`) was developed as an additive hardening layer over Proposal 021 and Orders Proposals 011–020. 

A total of **536 SQL test assertions passed** across 7 test suites with zero failures, and **4 genuine multi-session concurrency contention scenarios** were verified using independent background `psql` sessions.

Historical migrations `001`–`009` and proposals `011`–`021` remain bit-for-bit identical with zero modifications. The approved Phase P3 Flutter offline payment UI remains completely preserved and untouched.

---

## 1. Task 1: Architecture Reconciliation & Gap Analysis

An audit was conducted reconciling the Proposal 021 online payments implementation with official gateway mechanics and the approved MYOON architecture (`docs/MYOON_ONLINE_PAYMENTS_ARCHITECTURE.md`).

### Key Identified Gaps & Architectural Corrections

1. **Missing Mobile SDK Session Identifier:**
   - *Proposal 021:* Only captured `provider_order_id` (e.g. Razorpay `order_id`).
   - *Cashfree Mobile SDK Contract:* Cashfree's official `flutter_cashfree_pg_sdk` strictly requires a `payment_session_id` returned from Cashfree's `POST /pg/orders` endpoint. Without storing and exposing `payment_session_id`, the mobile app cannot invoke the native SDK drop-in UI.
   - *Correction in Proposal 022:* Added dedicated column `payment_session_id text` to `public.payment_attempts` with a partial unique index, updated `orders_private.payment_attempt_attach_provider` to store it, and exposed it to customers via `public.payment_attempt_get`.

2. **Absence of Cumulative Refund Ceiling in Database:**
   - *Proposal 021:* Allowed client/staff to insert refund requests with any positive amount, relying on future Edge Functions for bounds checking.
   - *Security Risk:* Vulnerable to cumulative refund exploitation where multiple partial refunds exceed the original captured payment.
   - *Correction in Proposal 022:* Added trigger `orders_private.validate_refund_amount_limit()` on `public.payment_refunds` that locks the parent payment attempt and strictly enforces $\sum \text{non-failed refunds} \le \text{payment\_attempts.amount\_paise}$.

3. **Reconciliation of Terminal Payment States:**
   - *Proposal 021:* If a delayed webhook arrived for an attempt previously marked `failed` or `manual_review_required`, state transitions could lead to inconsistent order creation.
   - *Correction in Proposal 022:* Hardened `orders_private.reconcile_captured_payment` to explicitly reject terminal states (`failed`, `cancelled`, `manual_review_required`) with error `22023`.

4. **Multi-Gateway Provider Support:**
   - *Proposal 021:* Hardcoded default to `'razorpay'`.
   - *Correction in Proposal 022:* Configured `'cashfree'` as preferred gateway while preserving `'razorpay'` and `'mock_gateway'` compatibility.

---

## 2. Task 2: Official Cashfree Compatibility Report

An authoritative review of official Cashfree Payment Gateway APIs and Flutter SDK documentation was conducted.

### 2.1 Cashfree Payment Orders API (`POST /pg/orders`)
- **Endpoint:** `https://sandbox.cashfree.com/pg/orders` (Sandbox) / `https://api.cashfree.com/pg/orders` (Production).
- **Required Headers:**
  - `x-client-id`: Cashfree App ID.
  - `x-client-secret`: Cashfree Secret Key.
  - `x-api-version`: `2023-08-01` (or current stable API version).
  - `x-idempotency-key`: Unique UUID per attempt (prevents duplicate orders).
- **Request Payload Structure:**
  ```json
  {
    "order_id": "myoon_att_3fa85f64-5717-4562-b3fc-2c963f66afa6",
    "order_amount": 1500.00,
    "order_currency": "INR",
    "customer_details": {
      "customer_id": "00000000-0000-0000-0000-00000000ad77",
      "customer_email": "customer@myoon.in",
      "customer_phone": "9999999999"
    },
    "order_meta": {
      "return_url": "https://api.myoon.in/payments/cashfree/return?order_id={order_id}",
      "notify_url": "https://api.myoon.in/functions/v1/cashfree-webhook"
    },
    "order_expiry_time": "2026-11-10T15:45:00Z"
  }
  ```
- **Response Key Elements:**
  - `order_id`: Echoes MYOON payment attempt ID or generated provider order reference.
  - `payment_session_id`: Unique session token required for Flutter SDK initialization.
  - `order_status`: `ACTIVE`.

### 2.2 Cashfree Mobile SDK (`flutter_cashfree_pg_sdk`)
- **Package:** `flutter_cashfree_pg_sdk: ^2.1.9+` (Flutter wrapper around native Android & iOS SDKs).
- **Integration Contract:**
  ```dart
  var cfSession = CFSessionBuilder()
      .setOrderId(providerOrderId)
      .setPaymentSessionId(paymentSessionId)
      .setEnvironment(CFEnvironment.SANDBOX) // or CFEnvironment.PRODUCTION
      .build();

  var cfWebCheckout = CFWebCheckoutPaymentBuilder()
      .setSession(cfSession)
      .build();

  cfPaymentGatewayService.doPayment(cfWebCheckout);
  ```
- **Callbacks:** `verifyPayment(String orderId)` and `onError(CFErrorResponse error, String orderId)`.
- **Architectural Requirement:** The mobile client **never** receives or handles the merchant API secret. It strictly consumes `order_id` and `payment_session_id` returned by the backend.

### 2.3 Webhook Signatures & Verification Formula
- **Headers Sent by Cashfree:**
  - `x-webhook-signature`: Base64-encoded HMAC-SHA256 signature.
  - `x-webhook-timestamp`: Epoch timestamp in milliseconds.
- **Verification Formula:**
  $$\text{computed\_signature} = \text{Base64}\left(\text{HMAC-SHA256}\left(\text{secretKey}, \text{timestamp} + \text{rawPayload}\right)\right)$$
- **Security Guardrails:**
  1. The raw HTTP request body must be buffered verbatim as bytes; JSON parsing before verification modifies key order or whitespace and breaks the signature.
  2. Timestamp freshness check: Verify $| \text{current\_time} - \text{webhook\_timestamp} | \le 300\text{ seconds}$ to eliminate replay attacks.
  3. Signature comparison must use timing-safe constant-time string comparison (`crypto.timingSafeEqual`).

### 2.4 Status & Capture Semantics
- Cashfree automatically captures authorized payments upon successful OTP verification unless explicitly configured as manual capture (auth-and-capture).
- Standard e-commerce configuration operates on **Auto-Capture**.
- On successful payment, the order status transitions to `PAID`, and payment status is `SUCCESS`.
- Webhook Event: `PAYMENT_SUCCESS_WEBHOOK`.

### 2.5 Refunds API (`POST /pg/orders/{order_id}/refunds`)
- **Endpoint:** `https://sandbox.cashfree.com/pg/orders/{order_id}/refunds`.
- **Headers:** `x-client-id`, `x-client-secret`, `x-api-version`, `x-idempotency-key`.
- **Payload:**
  ```json
  {
    "refund_id": "ref_3fa85f64-5717-4562-b3fc-2c963f66afa6",
    "refund_amount": 750.00,
    "refund_note": "Customer order cancellation"
  }
  ```
- **Rules:**
  - Multiple partial refunds are permitted up to 100% of the captured amount.
  - Refunds cannot exceed captured total.
  - Idempotency key prevents double refunding on network retry.

### 2.6 Cashfree Easy Split (Marketplace Vendor Settlement)
- **Architecture:** Cashfree Easy Split allows an on-demand split of customer funds between MYOON (platform commission) and boutiques (vendor payouts).
- **Vendor Onboarding:** Boutiques must be registered as Cashfree Vendors (`POST /pg/easy-split/vendors`) with verified bank accounts / UPI VPA and KYC documents.
- **Split Execution:**
  - Can be attached at order creation via the `split` array in `POST /pg/orders`.
  - Or triggered post-delivery via `POST /pg/easy-split/splits`.
- **Compliance & Activation Prerequisite:**
  - **Important Notice:** Easy Split is **not** enabled by default on standard Cashfree sandbox accounts. It requires commercial agreement and separate risk clearance from Cashfree Operations.
  - If Easy Split is not yet approved in sandbox, MYOON backend architecture uses `orders_private.store_settlements` to ledger settlements internally, enabling manual or batch bank transfers until automated Easy Split activation is finalized.

---

## 3. Task 3: Security Hardening (Proposal 022)

Proposal 022 enforces defense-in-depth database security controls:

| Security Constraint | Implementation Mechanism | Enforcement Level |
| :--- | :--- | :--- |
| **No Client Payment Confirmation** | Mutations revoked on `public.payment_attempts` from `anon` & `authenticated`. `reconcile_captured_payment` is `security definer` in private schema `orders_private`. | PostgreSQL RLS & Schema Permissions |
| **Server-Only Secrets** | Gateway App ID and Secret Key never enter database tables or Dart code. Stored exclusively in server runtime environment. | Architectural Isolation |
| **Client Amount/Currency Immutability** | `total_payable_paise` and `currency` are derived server-side from immutable `checkout_quotes`. Reconciliation strictly validates received amount against quote. | Database Constraint & Quote Engine |
| **Unique Provider Reference Binding** | `UNIQUE (provider, provider_order_id)` and `UNIQUE (provider, payment_session_id) WHERE payment_session_id IS NOT NULL`. | PostgreSQL Partial Unique Index |
| **Strict Customer RLS** | `payment_attempts_select_own` enforces `auth.uid() = user_id`. Customers cannot read other users' payment attempts or session tokens. | Row Level Security (RLS) |
| **Webhook & Attempt Deduplication** | `payment_webhooks(provider, event_id)` unique constraint. Idempotent replay handling in `payment_webhook_record` and `reconcile_captured_payment`. | PostgreSQL Constraints & RPC State Machine |
| **Cumulative Refund Ceiling** | Trigger `validate_refund_amount_limit()` on `public.payment_refunds` executes `FOR UPDATE` lock and rejects refunds where $\sum > \text{amount\_paise}$. | Before Insert Trigger (SQLSTATE `22023`) |
| **Terminal State Protection** | Attempts in `failed`, `cancelled`, or `manual_review_required` reject reconciliation. | Database RPC Check (SQLSTATE `22023`) |

---

## 4. Task 4: Genuine Multi-Session Concurrency Testing Evidence

Genuine multi-session concurrency testing was executed against the local Docker container `myoon-payments-20261110194531` using PowerShell's `ThreadJob` module, spawning independent background `psql` operating system processes connected via Unix domain sockets.

### Scenario 1: Online Reservation vs. COD for Final Item (Contention & Locking)
- **Setup:** `gate-c-010-offer` stock updated to exactly 1. User A initiates an online reservation; User B simultaneously attempts a COD order placement for the same item.
- **Observed Execution Timeline:**
  - `Session 1 (User A Online):` Started at **20:55:14.248**, completed at **20:55:15.973** (Exit Code: 0).
  - `Session 2 (User B COD):` Started at **20:55:14.605**, blocked by table-level `share row exclusive` lock, waited until Session 1 finished, and terminated at **20:55:15.996** (Exit Code: 3).
- **Result:** Session 2 threw SQLSTATE `22023` (*"Insufficient available stock for this offer"*).
- **Verdict:** **PASS.** Perfect serialization and zero oversell.

### Scenario 2: Two Simultaneous Online Checkouts for 1 Item
- **Setup:** Stock set to 1. User A and User B concurrently execute `public.payment_attempt_create`.
- **Observed Execution Results:**
  - `User A Session:` Exit Code 0 (Online reservation created, stock reserved for 12 minutes).
  - `User B Session:` Exit Code 3 (Raised SQLSTATE `22023`: *"Insufficient available stock"*).
- **Verdict:** **PASS.** Exactly 1 online reservation succeeded; no double-allocation.

### Scenario 3: Duplicate Concurrent Webhook Reconciliation Race
- **Setup:** A single payment capture event receives two simultaneous webhook callbacks processed by separate server threads executing `reconcile_captured_payment`.
- **Observed Execution Results:**
  - `Thread 1:` Exit Code 0, Order created (`ORDER_CREATED`), stock decremented to 0.
  - `Thread 2:` Exit Code 0, Idempotent replay recognized (`ALREADY_ORDER_CREATED`), returned identical order ID.
  - `Inventory State:` Stock remained 0 (no double-decrement). Single order header created.
- **Verdict:** **PASS.** Flawless idempotency under concurrent race.

### Scenario 4: Failed Transaction Rollback & Immediate Lock Release
- **Setup:** A transaction acquired share row exclusive locks on catalogue tables, encountered an unhandled exception, and rolled back.
- **Verification:** An immediate subsequent query from an independent session completed in **27 milliseconds** with zero blocking or orphaned locks.
- **Verdict:** **PASS.**

---

## 5. Task 5: SQL Regression Test Results

All payment suites and existing Orders/Checkout core regression suites were executed sequentially within the hardened environment.

| Test Suite File | Domain / Functionality | Assertions | Result |
| :--- | :--- | :---: | :---: |
| `online_payments_local_only.sql` | Online Payments Foundation (12 Suites) | 80 | **PASS** |
| `online_payments_hardening_local_only.sql` | Proposal 022 Cashfree Hardening & Session Storage | 14 | **PASS** |
| `orders_atomic_local_only.sql` | Atomic Order Creation & COD Placement | 55 | **PASS** |
| `order_cancellation_local_only.sql` | Order Cancellation & Stock Restoration | 29 | **PASS** |
| `order_history_local_only.sql` | Order History & Details API | 27 | **PASS** |
| `orders_foundation_local_only.sql` | Orders Schema & Status State Machine | 32 | **PASS** |
| `checkout_quotes_local_only.sql` | Checkout Quote Engine & GST Calculation | 299 | **PASS** |
| **Total Passed Assertions** | **Complete Local Database Regression** | **536** | **PASS** |

---

## 6. Task 6: Phase P4B Preparation & Implementation Contracts

To ensure a seamless transition into Phase P4B (Sandbox Integration), the implementation specifications are documented below.

### 6.1 Server Edge Functions Specification
1. **`create-cashfree-order` (HTTP POST):**
   - *Auth:* Requires valid JWT (`authenticated` role).
   - *Logic:*
     1. Client passes `quote_id` and `request_id`.
     2. Calls database RPC `public.payment_attempt_create(quote_id, request_id, 'cashfree')`.
     3. Calls Cashfree API `POST /pg/orders` using server-side `CASHFREE_APP_ID` and `CASHFREE_SECRET_KEY`.
     4. Calls database RPC `orders_private.payment_attempt_attach_provider(attempt_id, cf_order_id, cf_payment_session_id)`.
     5. Returns `{ "attempt_id": "...", "provider_order_id": "...", "payment_session_id": "..." }` to Flutter.

2. **`cashfree-webhook` (HTTP POST):**
   - *Auth:* Public endpoint, signature verified.
   - *Logic:*
     1. Extracts raw request body and headers `x-webhook-signature`, `x-webhook-timestamp`.
     2. Verifies HMAC-SHA256 signature using `CASHFREE_SECRET_KEY`.
     3. Records event via `orders_private.payment_webhook_record`.
     4. If event is `PAYMENT_SUCCESS_WEBHOOK`, calls `orders_private.reconcile_captured_payment`.
     5. Returns HTTP 200 `{"status": "OK"}`.

3. **`process-refund` (Scheduled Cron / Background Worker):**
   - *Logic:*
     1. Queries `public.payment_refunds` where `status = 'pending'`.
     2. Calls Cashfree `POST /pg/orders/{order_id}/refunds`.
     3. On HTTP 200, updates refund status to `processed`.

### 6.2 Flutter SDK Wiring Architecture
- Dependencies to add in Phase P4B: `flutter_cashfree_pg_sdk: ^2.1.9`.
- State Management: `CheckoutDraftProvider` triggers `create-cashfree-order`, receives `payment_session_id`, launches `CFPaymentGatewayService.doPayment`, and listens for completion callback.
- UI Experience: Utilizes the visually approved Phase P3 payment selection sheet and processing modal.

### 6.3 Application Restart & Network Drop Recovery
- If the customer app terminates or drops connection during checkout:
  - The payment attempt remains active until the 12-minute reservation TTL expires.
  - Upon app reopening, `public.payment_attempt_get` fetches current status.
  - If Cashfree captured payment while the app was closed, the webhook automatically transitioned the order to `placed`, and `orders_provider` immediately renders the confirmed order.

### 6.4 Sandbox Prerequisites & Credentials Required from Owner
For Phase P4B execution, the following environment variables will be required:
1. `CASHFREE_APP_ID` (Sandbox Merchant App ID).
2. `CASHFREE_SECRET_KEY` (Sandbox Merchant Secret Key).
3. Public HTTPS endpoint (or local ngrok/tunnel) to receive test webhooks during live testing.

---

## 7. Source Preservation & Boundary Audit

- **Historical Proposals:** Proposals `011` through `021` are unmodified.
- **Historical Migrations:** Migrations `001` through `009` are unmodified.
- **Flutter Codebase:** Uncommitted files from previous steps remain preserved.
- **Git State:** No commits, resets, stashes, or pushes performed.

---

## 8. Final Decision & Verdict

### **Verdict: GO for Phase P4B (Cashfree Sandbox Integration)**

**Conditions Met:**
- [x] Proposal 022 successfully implements all Cashfree requirements and security hardening.
- [x] Dedicated `payment_session_id` storage and customer retrieval verified.
- [x] Cumulative refund limits and terminal state protections enforced at database level.
- [x] 4 genuine multi-session concurrency contention tests passed with timing/PID evidence.
- [x] 536 SQL test assertions passed across 7 suites with zero failures.
- [x] Complete isolation preserved with `--network none` and unix domain socket.

**Next Immediate Step:**
Stop and present this report to the owner for formal review and authorization before proceeding with Phase P4B.
