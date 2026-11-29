# MYOON Payments — Phase P1: Online Payment Architecture & Gateway Evaluation

10 November 2026. Canonical repository: `C:/Users/Tharun/customer_app`.  
**PHASE P1: AUDIT & ARCHITECTURE DESIGN ONLY (READ-ONLY / LOCAL PLANNING)**

---

## 1. Executive Summary & Architecture Goals

MYOON currently supports store-scoped checkout with integer Money (`paise`), GST computation, delivery fee calculation, and Cash on Delivery (COD) order placement (locally verified in Proposals `011`–`020`). 

Phase P1 establishes the architectural blueprint for introducing **Online Digital Payments** (UPI, Credit/Debit Cards, Net Banking) alongside COD, adhering to the following core tenets:

1. **Provider Independence**: A vendor-neutral payment abstraction layer decouples core checkout, quote validation, and order management from specific gateway SDKs.
2. **Zero Client Trust & Zero Secrets in Client**: Flutter clients never receive gateway private keys, never compute cryptographic signatures, and cannot declare a payment successful. All payment verification is server-authoritative via cryptographically validated webhooks and backend reconciliation.
3. **No Distributed Transactions Across External APIs**: PostgreSQL transactions cannot and must not span external payment gateway HTTP round-trips. External gateway calls are treated as asynchronous, potentially failing, and non-atomic operations.
4. **Resolution of Out-of-Stock Post-Payment Races**: Strict bounded stock reservations (12-minute TTL) prevent inventory theft during user payment authorization, combined with a failsafe auto-refund compensation engine if unexpected race conditions occur.
5. **Preservation of Approved Assets**: Historical migrations (`001`–`009`), Orders proposals (`011`–`020`), and existing COD workflows remain untouched.

---

## 2. Task 1: Audit of Existing Contracts & Integration Touchpoints

### 2.1 Existing Payment Tables and States

In the locally verified foundation (`011_orders_foundation.sql` and `019_verified_delivery_cod.sql`):
- **`public.order_payments`**:
  ```sql
  create table public.order_payments (
    id uuid primary key default gen_random_uuid(),
    order_id uuid not null unique references public.orders(id) on delete cascade,
    payment_method text not null default 'cash_on_delivery' check (payment_method = 'cash_on_delivery'),
    payment_status text not null default 'pending_collection' check (
      payment_status in ('pending_collection', 'collected', 'voided', 'reconciled')
    ),
    amount_paise bigint not null check (amount_paise > 0),
    collected_at timestamptz,
    collected_by_partner_id uuid references auth.users(id),
    ...
  );
  ```
  - **Constraint Audit**: `payment_method` is restricted to `'cash_on_delivery'` via a CHECK constraint.
  - **Status Lifecycle Audit**: States (`pending_collection`, `collected`, `voided`, `reconciled`) are tailored for physical COD delivery collection by riders.
  - **Conclusion**: Online payments require extending `payment_method` to support `'online_upi'`, `'online_card'`, `'online_netbanking'`, and introducing an authoritative pre-order `payment_attempts` table.

### 2.2 Quote Expiration and Invalidation Engine

In `010_checkout_quotes.sql` / `20261109122703_checkout_quotes.sql`:
- **Quote Expiration**: Default TTL is `now() + interval '1 hour'`. Quotes also expire on cart mutation (`canonical_fingerprint` mismatch) or address change.
- **Quote Statuses**: `DRAFT`, `READY`, `INVALIDATED`, `SUPERSEDED`, `EXPIRED`.
- **Integrity Revalidation**: `011_atomic_order_creation.sql` re-evaluates delivery, tax, and inventory in a subtransaction via `checkout_private.quote_owned(...)` before consuming a quote.
- **Integration Touchpoint**: A quote must be `READY`, non-expired, and non-superseded when an online payment attempt is initiated. When the order is placed, the quote is marked `SUPERSEDED` with `reason_code = 'ORDER_CREATED'`.

### 2.3 Stock Allocation Behavior

- **Current COD Behavior**: Stock is decremented directly inside `orders_private.create_cod_order()` at the exact moment of order placement.
- **Limitation for Online Payments**: If stock is only decremented *after* payment succeeds, another shopper could buy the last item while the first customer is entering their UPI PIN (a 2–5 minute window).
- **Required Touchpoint**: Bounded Stock Reservation during the payment attempt window.

### 2.4 Order Creation and Idempotency

- In `orders_private.create_cod_order()`:
  - Idempotency is enforced by `(user_id, request_id)` on `public.orders`.
  - Re-supplying the same `request_id` returns the existing order record without double-deducting stock or creating duplicate records.
- **Integration Touchpoint**: For online payments, the idempotency anchor must span `payment_attempts.request_id` $\to$ gateway `provider_order_id` $\to$ `orders.request_id`.

### 2.5 Cancellation and Financial Accounting

- In `013_order_cancellation.sql`:
  - Customer can cancel in `placed` or `confirmed` stages; requires review in `packing`.
  - If `payment_status = 'collected'`, cancellation is blocked with an error.
  - If `payment_status = 'pending_collection'`, payment is marked `voided` and stock is restored.
- **Integration Touchpoint for Online Payments**: Cancelling an online-paid order in `placed`/`confirmed` stages requires issuing an automated payment refund via the gateway API and recording the transaction in `payment_refunds`.

---

## 3. Task 2: Online Payment Lifecycle & State Machine

```
   [Customer Cart]
          │
          ▼
   1. Authoritative Quote (READY)
          │
          ▼
   2. Select Online Payment (UPI/Card/NetBanking)
          │
          ▼
   3. Backend: Validate Quote & Reserve Stock (12 min TTL)
          │
          ▼
   4. Create Payment Attempt (status: PENDING_USER_ACTION)
          │
          ▼
   5. Provider Order Created (e.g. Razorpay order_id)
          │
          ▼
   6. Flutter Opens Gateway Sheet (UPI Intent / Card / NetBanking)
          │
    ┌─────┴───────────────────────────────────┐
    │                                         │
    ▼                                         ▼
[User Abandons / Timeout]             [Payment Authorized]
    │                                         │
    ▼                                         ▼
7a. Reservation Expires               7b. Gateway Webhook (HMAC verified)
    (Stock auto-released)                     │
                                              ▼
                                       8. Atomic Reconciliation Transaction:
                                          - Verify amount & signature
                                          - Convert reservation -> stock deduction
                                          - Create Order (status: placed)
                                          - Mark Quote superseded
                                          - Clear Cart
                                              │
                                       ┌──────┴────────────────────────┐
                                       │                               │
                                       ▼                               ▼
                                [Order Confirmed]           [Edge Case: Stock Lost]
                                (Sent to Boutique)                     │
                                                                       ▼
                                                             Automated Instant Refund
                                                             (INVENTORY_UNAVAILABLE)
```

### 3.1 Step-by-Step Execution Sequence

1. **Quote Issuance**: Customer receives an authoritative `READY` quote with store-scoped pricing, GST, and delivery charges.
2. **Payment Selection**: Customer taps "Pay Online" in Flutter.
3. **Pre-Payment Validation & Stock Reservation**:
   - Backend checks: Customer authenticated, quote current, store active.
   - Atomically locks item inventory rows (`for update`) and checks `available_stock = stock_quantity - coalesce(active_reservations, 0)`.
   - If available: Inserts a bounded reservation into `orders_private.stock_reservations` with `expires_at = clock_timestamp() + interval '12 minutes'`.
4. **Idempotent Payment Attempt**:
   - Inserts into `public.payment_attempts` with `status = 'pending_user_action'`.
5. **Gateway Order Creation (Server-to-Server)**:
   - Backend calls Payment Gateway REST API (e.g. `POST /v1/orders`) passing `amount_paise`, `currency = 'INR'`, `receipt = attempt_id`.
   - Stores returned `provider_order_id` (e.g. `order_M7x9K3...`) in `payment_attempts`.
6. **Client Handoff**:
   - Backend returns `provider_order_id`, `amount_paise`, `currency`, and `key_id` to Flutter.
   - Flutter invokes the native gateway SDK (UPI Intent or Drop Sheet).
7. **Payment Processing**:
   - Customer completes UPI authorization or 3D-Secure card OTP.
8. **Asynchronous Webhook Ingestion & Signature Verification**:
   - Gateway POSTs webhook (`payment.captured` / `order.paid`) to MYOON webhook endpoint.
   - Backend verifies raw payload against `webhook_secret` via HMAC-SHA256.
   - Appends verified payload into `orders_private.payment_webhooks`.
9. **Atomic Reconciliation & Order Creation**:
   - A single PostgreSQL transaction locks the `payment_attempt` and `checkout_quote`.
   - Validates that `payment_attempt.amount_paise == checkout_quote.total_payable_paise`.
   - If reservation is valid: Converts reserved stock into permanent deduction, creates `public.orders` (status `placed`), creates `public.order_payments` (`collected`), clears user cart, marks quote `SUPERSEDED`.
10. **Seller Fulfillment**:
    - Boutique receives an authenticated, paid order ready for packing.

---

### 3.2 Critical Race Resolution: Payment Succeeded but Stock Lost

The fundamental hazard of e-commerce online payments is **asynchronous payment confirmation occurring after reservation expiration**:

```
Timeline:
T0:  Customer Alice creates Payment Attempt. Stock = 1. Reserved = 1.
T12: Reservation expires (12 min TTL elapsed). Alice is still typing OTP.
T13: Customer Bob places COD order for the same item. Stock drops to 0.
T14: Alice's bank confirms payment. Webhook arrives at MYOON backend.
```

**MYOON Solution**:
1. When webhook arrives at `T14`, reconciliation attempts to commit the reservation.
2. The transaction inspects actual available stock:
   - **Path A (Stock Still Available)**: If stock is still $\ge 1$, backend gracefully extends the reservation, decrements stock, and creates the order normally.
   - **Path B (Stock Truly Exhausted)**: If stock $= 0$, backend **refuses to create an unfulfillable order**.
3. **Automated Compensating Refund**:
   - Database marks `payment_attempts.status = 'reconciliation_failed'`.
   - Enqueues an immediate refund entry in `orders_private.payment_refunds` with reason `INVENTORY_UNAVAILABLE_AFTER_PAYMENT`.
   - Asynchronous worker calls Gateway Refund API (`POST /v1/payments/{pay_id}/refund`).
   - Customer receives immediate notification: *"Payment received, but item went out of stock during bank verification. Full refund of ₹X has been initiated to your original payment method."*
   - Audit trail recorded in `orders_private.payment_audit_events`.

---

## 4. Task 3: Secure Backend Database & API Contracts

### 4.1 Schema Specification

```sql
-- 1. Pre-Order Payment Attempts
CREATE TABLE public.payment_attempts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id),
  quote_id uuid NOT NULL REFERENCES public.checkout_quotes(id),
  store_id text NOT NULL REFERENCES public.stores(id),
  request_id uuid NOT NULL UNIQUE,
  
  -- Provider Attributes
  provider text NOT NULL CHECK (provider IN ('razorpay', 'cashfree')),
  provider_order_id text NOT NULL UNIQUE,
  provider_payment_id text,
  provider_signature text,
  
  -- Financial Ledger
  amount_paise bigint NOT NULL CHECK (amount_paise > 0),
  currency text NOT NULL DEFAULT 'INR' CHECK (currency = 'INR'),
  
  -- Lifecycle States
  status text NOT NULL DEFAULT 'initiated' CHECK (
    status IN (
      'initiated',
      'pending_user_action',
      'authorized',
      'captured',
      'failed',
      'cancelled',
      'expired',
      'reconciliation_failed',
      'refunded'
    )
  ),
  
  -- Method Breakdown (populated after capture)
  payment_instrument text CHECK (payment_instrument IN ('upi', 'card', 'netbanking', 'wallet')),
  instrument_details jsonb NOT NULL DEFAULT '{}'::jsonb, -- masked (e.g. {"vpa": "user@okaxis"} or {"card_last4": "1234"})
  
  -- Timing & Expiration
  reserved_until timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- 2. Bounded Inventory Reservations
CREATE TABLE orders_private.stock_reservations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  attempt_id uuid NOT NULL REFERENCES public.payment_attempts(id) ON DELETE CASCADE,
  offer_id text NOT NULL REFERENCES public.product_offers(id),
  variant_id text REFERENCES public.product_variants(id),
  quantity integer NOT NULL CHECK (quantity > 0),
  expires_at timestamptz NOT NULL,
  released boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX stock_reservations_active_idx 
  ON orders_private.stock_reservations(offer_id, variant_id) 
  WHERE NOT released;

-- 3. Webhook Inbox (Idempotent Append-Only Log)
CREATE TABLE orders_private.payment_webhooks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  provider text NOT NULL,
  event_id text NOT NULL,
  event_type text NOT NULL,
  payload jsonb NOT NULL,
  signature_verified boolean NOT NULL DEFAULT false,
  processed boolean NOT NULL DEFAULT false,
  processing_error text,
  received_at timestamptz NOT NULL DEFAULT now(),
  processed_at timestamptz,
  CONSTRAINT payment_webhooks_unique_event UNIQUE (provider, event_id)
);

-- 4. Payment Refunds Ledger
CREATE TABLE public.payment_refunds (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  payment_attempt_id uuid NOT NULL REFERENCES public.payment_attempts(id),
  order_id uuid REFERENCES public.orders(id),
  provider_refund_id text UNIQUE,
  amount_paise bigint NOT NULL CHECK (amount_paise > 0),
  reason text NOT NULL,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'processed', 'failed')),
  gateway_response jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- 5. Boutique Marketplace Settlements
CREATE TABLE orders_private.store_settlements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id uuid NOT NULL UNIQUE REFERENCES public.orders(id),
  store_id text NOT NULL REFERENCES public.stores(id),
  gross_order_paise bigint NOT NULL,
  delivery_fee_paise bigint NOT NULL,
  platform_commission_paise bigint NOT NULL,
  net_boutique_payout_paise bigint NOT NULL,
  settlement_status text NOT NULL DEFAULT 'unsettled' CHECK (
    settlement_status IN ('unsettled', 'queued_for_transfer', 'transferred', 'clawed_back', 'disputed')
  ),
  gateway_transfer_id text,
  transferred_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);
```

### 4.2 Security Boundaries: Secret Segregation

| Secret / Asset | Storage Location | Accessibility |
|---|---|---|
| Gateway API Secret (`key_secret`) | Server Vault / Supabase Vault (Encrypted) | Backend Edge Functions Only |
| Webhook Secret (`webhook_secret`) | Server Vault / Supabase Vault (Encrypted) | Backend Webhook Verifier Only |
| Gateway Public Key (`key_id`) | Client Configuration / Environment | Shared with Flutter Client |
| Client SDK Token / Order ID | Ephemeral RPC Response (`payment_attempt_create`) | Passed to Flutter Native SDK |
| Customer Financial Data (Card PAN, CVV) | Never touches MYOON DB or Flutter State | Handled directly by Gateway PCI-DSS SDK |

---

## 5. Task 4: Provider Comparison — Razorpay vs. Cashfree

Evaluation based on current official documentation for Indian marketplace platforms:

| Evaluation Dimension | Razorpay (Razorpay Route) | Cashfree (Cashfree Easy Split) | Analysis & Impact for MYOON |
|---|---|---|---|
| **1. Sandbox Availability** | **Excellent**: Instant dashboard toggle; test Key ID/Secret; rich mock UI for UPI/Card/Netbanking; webhook simulator. | **Good**: Dedicated sandbox environment (`sandbox.cashfree.com`); separate sandbox credentials. | Razorpay test mode requires zero URL reconfigurations, simplifying local Flutter testing. |
| **2. Official Flutter SDK** | `razorpay_flutter` (v1.3.7+), widely adopted, robust Android/iOS bridge for standard checkout sheet. | `flutter_cashfree_pg_sdk` (v2.x+), clean Drop Checkout UI and webview/intent handlers. | Both provide official, actively maintained Flutter packages. |
| **3. UPI Payment Experience** | Native UPI Intent (direct deep-link to GPay, PhonePe, Paytm, Cred) + UPI QR + Collect. | Native UPI Intent (Drop SDK automatically discovers installed UPI apps). | Parity. Both deliver standard seamless Indian UPI intent flows. |
| **4. Marketplace Settlement** | **Razorpay Route**: Split payments, linked boutique accounts, configurable platform fee deduction, nodal account compliance. | **Cashfree Easy Split**: Vendor management, automated vendor commission split, instant vendor payouts. | Both satisfy MYOON's boutique settlement architecture. Razorpay Route has higher adoption among Indian D2C platforms. |
| **5. Account KYC & Activation** | Business PAN, GSTIN, bank details, website policies (Terms, Privacy, Refund, Shipping). Moderate review cycle. | Business PAN, GSTIN, bank verification. Competitive pricing; fast developer onboarding. | Equivalent regulatory compliance overhead under RBI Payment Aggregator guidelines. |
| **6. Automated Refunds** | Full and partial instant refunds via `POST /v1/payments/{id}/refund` with idempotency. | Instant refunds via `POST /pg/orders/{order_id}/refunds` with idempotency. | Parity. Both support automated compensation refunds. |
| **7. Test Mode Limitations** | UPI Intent deep-linking on emulators simulates success/failure via interactive modal rather than launching live UPI apps. | Sandbox requires mock payment link completion in webview or simulated status API. | Standard industry behavior across all Indian payment gateways. |

### Provider Recommendation

**Primary Recommendation: Razorpay**
- **Justification**:
  1. `razorpay_flutter` has established compatibility with modern Flutter versions and stable Android/iOS build configurations.
  2. The unified test mode allows seamless transitions from synthetic test fixtures to sandbox payment flows without changing endpoint architectures.
  3. **Razorpay Route** aligns directly with MYOON's store-scoped boutique business model.
- **Provider-Agnostic Design**: All internal database tables (`payment_attempts`, `payment_refunds`, `orders_private.payment_webhooks`) feature a `provider` column, allowing Cashfree to serve as a hot-standby secondary gateway if required.

---

## 6. Task 5: Local Implementation Plan (Phases P2 – P5)

```
┌────────────────────────────────────────────────────────┐
│ Phase P1 (Current): Audit, Architecture & RFC Signoff │
└──────────────────────────┬─────────────────────────────┘
                           │
                           ▼
┌────────────────────────────────────────────────────────┐
│ Phase P2: Backend SQL & Payment State Machine          │
│ - Proposal 021: payment_attempts, stock reservations   │
│ - RPC: payment_attempt_create, webhook ingest, refund  │
│ - Concurrency, deadlock & stock restoration tests      │
└──────────────────────────┬─────────────────────────────┘
                           │
                           ▼
┌────────────────────────────────────────────────────────┐
│ Phase P3: Flutter Domain & Repository Integration      │
│ - PaymentRepository interface & mock implementation    │
│ - Checkout screen payment method selector (UPI/Card)   │
│ - Async state management & safe error envelopes        │
└──────────────────────────┬─────────────────────────────┘
                           │
                           ▼
┌────────────────────────────────────────────────────────┐
│ Phase P4: Provider Sandbox Testing                     │
│ - Wire razorpay_flutter with sandbox credentials       │
│ - Webhook verification & signature test harness        │
│ - Out-of-stock compensation refund verification        │
└──────────────────────────┬─────────────────────────────┘
                           │
                           ▼
┌────────────────────────────────────────────────────────┐
│ Phase P5: Seller Settlement & Split Reconciliation     │
│ - Store commission calculation & boutique payout ledger│
│ - Admin dispute and clawback audit controls            │
└────────────────────────────────────────────────────────┘
```

### Phase P2: Backend SQL and Payment State Machine
- **Artifacts to Create**:
  - `supabase/proposals/021_online_payments_foundation.sql`:
    - Tables: `payment_attempts`, `stock_reservations`, `payment_webhooks`, `payment_refunds`.
    - Extensions to `order_payments` check constraints.
    - Private RPCs: `orders_private.create_payment_attempt`, `orders_private.reconcile_online_payment`, `orders_private.release_expired_reservations`.
    - Public Security Invoker RPC: `public.payment_attempt_create(p_quote_id, p_request_id, p_provider)`.
  - Regression Test Suites:
    - `supabase/tests/payment_attempts_local_only.sql`
    - `supabase/tests/payment_concurrency_local_only.ps1` (simulating concurrent reservations and out-of-stock recovery).

### Phase P3: Flutter Payment Integration
- **Files to Create / Update**:
  - `lib/features/checkout/domain/payment_models.dart` (`PaymentAttempt`, `PaymentMethod`, `PaymentResult`).
  - `lib/features/checkout/domain/repositories/payment_repository.dart`.
  - `lib/features/checkout/data/mock_payment_repository.dart` (for deterministic offline testing).
  - `lib/features/checkout/presentation/providers/payment_provider.dart`.
  - Update `lib/features/checkout/presentation/screens/checkout_screen.dart` (render interactive UPI / Card selector when Online Payment is selected).
  - Widget & Unit Tests: `test/features/checkout/payment_integration_test.dart`.

### Phase P4: Provider Sandbox Testing
- **Scope**:
  - Integrate `razorpay_flutter` package.
  - Test sandbox scenarios: Success, User Dismissed / Back Pressed, Network Failure, Bank OTP Failure.
  - Verify HMAC-SHA256 signature validation with synthetic test webhook payloads.
  - Verify automated instant refund when stock is artificially exhausted during payment.

### Phase P5: Seller Settlement & Reconciliation
- **Scope**:
  - Boutique payout ledger: platform commission calculation, delivery fee allocation, net boutique payout.
  - Admin reconciliation dashboard APIs.

---

## 7. Security Risks, RBI Compliance & Launch Blockers

| Domain | Risk / Regulatory Requirement | MYOON Mitigation Architecture |
|---|---|---|
| **1. RBI Card Tokenization** | Storing raw credit/debit card numbers violates RBI guidelines (COFT mandates). | MYOON never handles, transmits, or stores card numbers. Gateway SDK handles card entry directly and returns tokenized references. |
| **2. Signature Tampering** | Malicious client attempts to Forge payment success RPC. | Client success callbacks are never trusted. Payment is only confirmed upon cryptographic verification of gateway webhook or server-to-server polling. |
| **3. Double Debiting on Retries** | Customer retries payment after network glitch; gateway creates two charges. | Bounded `request_id` idempotency prevents creating duplicate provider orders for the same checkout attempt. |
| **4. Webhook Replay Attacks** | Attacker replays genuine webhook payload to trigger duplicate order creation. | `payment_webhooks` enforces unique constraint on `(provider, event_id)` and rejects replayed events. |
| **5. Unreconciled Payments** | Customer pays, but app is closed before returning and webhook is delayed. | Background reconciliation cron polls gateway API for pending attempts older than 5 minutes. |
| **6. Hosted Deployment Gate** | Place Order and hosted database deployment remain on strict **HOLD**. | No online payment code will be deployed to hosted Supabase until PostgREST 16.x is verified and owner provides explicit written authorization. |

---

## 8. Status & Next Action

- **Deliverables**: All 7 deliverables completed in full.
- **Restrictions Honored**: Zero database modifications, zero hosted Supabase calls, zero Flutter UI changes, zero Git commits or pushes.
- **Current Action**: **STOPPED FOR OWNER APPROVAL** before Phase P2 (SQL proposals and state machine) begins.
