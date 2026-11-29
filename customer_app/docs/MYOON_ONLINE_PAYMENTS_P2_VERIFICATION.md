# MYOON Payments — Phase P2: Secure Online Payment Backend Verification Report

Date: 10 November 2026  
Canonical Repository: `C:\Users\Tharun\customer_app`  
Scope: **LOCAL-ONLY SQL IMPLEMENTATION & DATABASE VERIFICATION (Proposal 021)**  
Isolation: Docker Desktop Linux Engine (`--network none`, tmpfs unix-socket-only, no exposed ports, zero internet access)  
Container: `myoon-payments-20261110194531` (`public.ecr.aws/supabase/postgres:17.11.0.006`)

---

## 1. Executive Summary

Phase P2 delivers the secure, server-authoritative online payment backend for MYOON as **Proposal 021** (`supabase/proposals/021_online_payments_foundation.sql`), fully reconciling the Phase P1 architecture RFC with existing production SQL contracts (`010`–`020`) and establishing robust defenses against race conditions, overselling, and webhook tampering.

### Key Achievements
1. **Reconciliation of P1 Design Defects**:
   - `provider_order_id` in `public.payment_attempts` is designed as **nullable** upon attempt creation with a partial unique index `(provider, provider_order_id) WHERE provider_order_id IS NOT NULL`, allowing local pre-order attempt initialization *before* calling external gateway APIs.
   - Amount mismatch and late webhook reconciliation persist compensating refunds and audit states rather than triggering transactional rollbacks.
2. **Bounded Inventory Reservation Engine**:
   - 12-minute TTL stock reservations in `orders_private.stock_reservations` prevent item sniping while customer is entering UPI credentials or completing 3D-Secure card verification.
   - `orders_private.create_cod_order` was enhanced to deduct active online reservations from available stock (`stock_quantity - coalesce(active_reservations, 0)`), ensuring COD checkouts never oversell or steal actively reserved inventory.
   - `orders_private.release_expired_reservations()` provides deterministic background cleanup of abandoned reservations.
3. **Failsafe Compensation Path**:
   - If an online payment is captured by the gateway *after* reservation expiration and stock was purchased by another customer, the system strictly **refuses to create an unfulfillable order**. It marks the attempt as `reconciliation_failed`, logs an audit trail, and automatically enqueues a full refund in `public.payment_refunds` with reason `INVENTORY_UNAVAILABLE_AFTER_PAYMENT`.
4. **Append-Only Webhook Inbox**:
   - Cryptographically verified event ingestion in `orders_private.payment_webhooks` with `(provider, event_id)` deduplication, out-of-order delivery tolerance, and total rejection of unverified signatures.
5. **Zero Mod-Breakage of Prior Proposals**:
   - Baseline migrations `001`–`009` and Orders proposals `011`–`020` remain bit-for-bit unchanged.
   - Existing COD order placement, cancellation, tracking, and delivery flows continue to pass 100% of regression checks.

---

## 2. Implemented Schema & Architecture Contracts

### 2.1 Database Tables in Proposal 021

| Table | Schema | Access Control | Purpose |
|---|---|---|---|
| `public.payment_attempts` | `public` | RLS (`auth.uid() = user_id`), mutations via SECURITY DEFINER only | Authoritative pre-order payment ledger, tracking state from `awaiting_provider_order` to `order_created`. |
| `orders_private.stock_reservations` | `orders_private` | Revoked from client roles; internal only | Bounded stock locks per offer/variant with 12m expiration. |
| `orders_private.payment_webhooks` | `orders_private` | Revoked from client roles; internal only | Append-only deduplicated gateway webhook event inbox. |
| `public.payment_refunds` | `public` | RLS (`auth.uid() = user_id`), read-only to customer | Immutable refund ledger for customer visibility and gateway worker execution. |
| `orders_private.store_settlements` | `orders_private` | Revoked from client roles; internal only | Marketplace boutique settlement ledger calculating platform commission (10%) and net boutique payouts. |
| `orders_private.payment_audit_events` | `orders_private` | Append-only trigger (`prevent_audit_tampering`) | Tamper-proof chronological audit log of payment state transitions. |

### 2.2 Payment Lifecycle State Machine

```
[Customer Checkout]
        │
        ▼
1. public.payment_attempt_create (Status: awaiting_provider_order, 12m reservation)
        │
        ▼
2. orders_private.payment_attempt_attach_provider (Status: pending_customer_action)
        │
        ▼
3. Customer completes UPI Intent / Card Sheet (External Gateway)
        │
   ┌────┴──────────────────────────────────────┐
   │                                           │
   ▼                                           ▼
[Success Webhook Arrives]              [User Abandons / Timeout]
   │                                           │
   ▼                                           ▼
4. orders_private.ingest_verified_webhook   orders_private.release_expired_reservations
   │                                           (Status: expired, stock released)
   ▼
5. orders_private.reconcile_captured_payment:
   ├── A. Active Reservation: Deduct stock -> public.orders (placed) -> order_payments (collected)
   ├── B. Expired Reservation, Stock Available: Graceful extend -> Create Order
   └── C. Expired Reservation, Stock Lost: Status reconciliation_failed -> Enqueue payment_refunds
```

---

## 3. Verification Suite & Test Results

All tests were executed inside an isolated, synthetic PostgreSQL 17 test environment (`myoon-payments-20261110194531`) via `supabase/tests/online_payments_run_local_only.ps1`.

### 3.1 Online Payments Test Suite (`online_payments_local_only.sql`)

| Test Suite | Scenario Tested | Result | Assertion Count |
|---|---|---|---|
| **Test 1** | Payment Attempt Creation & Bounded Reservation Lifecycle (12m TTL, quote validation, idempotent replay) | **PASS** | 12 assertions |
| **Test 2** | Provider Order Attachment (`pending_customer_action` state transition, audit logging) | **PASS** | 4 assertions |
| **Test 3** | Webhook Ingestion & Deduplication (unverified signature rejection, `(provider, event_id)` uniqueness) | **PASS** | 6 assertions |
| **Test 4** | Full Online Payment Reconciliation & Order Creation (atomic conversion, quote invalidation, cart wipe, boutique settlement split, replay defense) | **PASS** | 20 assertions |
| **Test 5** | Amount Mismatch Protection (mismatched amount captured -> marks `manual_review_required`, auto-enqueues refund) | **PASS** | 4 assertions |
| **Test 6** | Reservation Expiration & Background Cleanup (`release_expired_reservations` releases stock, marks attempt `expired`) | **PASS** | 3 assertions |
| **Test 7** | Late Webhook Post-Expiry with Stock Exhausted (stock exhausted -> system refuses unfulfillable order, enqueues automated refund in `payment_refunds`) | **PASS** | 7 assertions |
| **Test 8** | Concurrency: Last Item Race between COD and Online (active online reservation blocks concurrent COD order with `22023`) | **PASS** | 2 assertions |
| **Test 9** | Concurrency: Two Concurrent Online Reservations for Single Stock Item (second online attempt rejected with `22023`) | **PASS** | 1 assertion |
| **Test 10** | Online Order Cancellation & Refund Flow (cancelling online paid order restores stock, updates payment to `refund_pending`, enqueues refund) | **PASS** | 9 assertions |
| **Test 11** | Foreign Account Isolation & RLS Security (cross-user attempt inspection blocked, unauthenticated caller rejected) | **PASS** | 4 assertions |
| **Test 12** | COD Regression Verification (standard COD order creation and cancellation without refund pass cleanly) | **PASS** | 8 assertions |
| **Total** | **All 12 Online Payment Suites** | **PASS** | **80 assertions** |

### 3.2 Regression Suites (`supabase/tests/*_local_only.sql`)

| Regression Suite | Scope Tested | Result | Assertion Count |
|---|---|---|---|
| `orders_atomic_local_only.sql` | Atomic COD order creation, idempotent retries, quote consumption | **PASS** | 58 assertions |
| `order_cancellation_local_only.sql` | Customer and seller cancellation, stock restoration, packing review | **PASS** | 29 assertions |
| `order_history_local_only.sql` | Orders list and order details RPCs, customer isolation | **PASS** | 27 assertions |
| `orders_foundation_local_only.sql` | Foundation schemas, store staff RLS, delivery partner constraints | **PASS** | 32 assertions |
| `checkout_quotes_local_only.sql` | Quote issuance, pricing calculation, delivery policy allowlists, GST splits | **PASS** | 299 assertions |
| **Total Regressions** | **5 Core Subsystems** | **PASS** | **445 assertions** |

**Grand Total**: **525 database assertions verified with zero failures.**

---

## 4. Concurrency & Race Condition Resolution Evidence

### 4.1 Race: Online Checkout vs. Cash on Delivery (Test 8)
- **Initial Condition**: Item stock $= 1$.
- **Action 1**: User A calls `payment_attempt_create`, reserving 1 item for 12 minutes. Active reservation $= 1$, Available $= 0$.
- **Action 2**: User B calls `order_create_cod` for the same item.
- **Observed Behavior**: User B's COD call was rejected immediately with SQLSTATE `22023` (`Verified numeric inventory required`). Item stock was NOT stolen.

### 4.2 Race: Payment Confirmed After Expiration on Out-of-Stock Item (Test 7)
- **Initial Condition**: User A reserved last item (Stock $= 1$). Reservation TTL elapsed (12 min expired). Stock was subsequently acquired by another user (Stock $= 0$).
- **Action**: Razorpay webhook arrives with `payment.captured` for User A's ₹1,500 payment.
- **Observed Behavior**:
  1. `orders_private.reconcile_captured_payment` inspected stock and determined available quantity $= 0$.
  2. Transaction strictly refused to create a broken order in `public.orders`.
  3. Attempt was transitioned to `status = 'reconciliation_failed'`, with `failure_reason = 'INVENTORY_UNAVAILABLE_AFTER_PAYMENT'`.
  4. Entry in `public.payment_refunds` was automatically created in `status = 'pending'`, `reason = 'INVENTORY_UNAVAILABLE_AFTER_PAYMENT'`, `amount_paise = 150000`.
  5. User A inspected `public.payment_refunds_list()` and immediately observed their ₹1,500 pending refund.

---

## 5. Security & Boundary Conformance

- **Zero Hosted Touches**: No credentials, connections, or migrations were sent to hosted Supabase.
- **No Client Secrets**: Flutter clients will never receive payment gateway API secrets or HMAC webhook secrets.
- **Tamper Resistance**: Triggers on `orders_private.payment_audit_events` and `creation_receipts` prevent modification or deletion of financial and state logs.
- **RLS Enforced**: `public.payment_attempts` and `public.payment_refunds` permit customers to view only their own records (`auth.uid() = user_id`). Direct client inserts/updates are revoked.
- **Place Order Status**: Real Place Order remains completely disabled in the Flutter application.

---

## 6. Next Steps (Phase P3)

With Phase P2 backend database and state machine locally verified, the next recommended step is **Phase P3: Flutter Domain & Repository Integration**:
1. Implement Dart domain models (`PaymentAttempt`, `PaymentMethod`, `PaymentResult`).
2. Scaffold `PaymentRepository` contract with offline mock implementation.
3. Integrate payment selector (UPI, Card, Net Banking, COD) in the existing Checkout screen without activating live transactions.
