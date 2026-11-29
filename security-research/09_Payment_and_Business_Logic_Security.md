# Payment and marketplace business logic

## Observed state

The [checkout migration](../customer_app/supabase/migrations/20261109122703_checkout_quotes.sql) calculates owned quotes, tracks dependencies, stores integer money and persists quote snapshots. The separately packaged [Stage 3 bundle](../customer_app/supabase/deployments/orders_stage3_v1/orders_stage3_v1.sql) adds COD ordering and order lifecycle logic. Online payments, stock reservation, webhook events, refunds and settlement models are [proposal 021](../customer_app/supabase/proposals/021_online_payments_foundation.sql) and [proposal 022](../customer_app/supabase/proposals/022_online_payments_cashfree_hardening.sql); current external activation is unverified and the local handoff marks it held. The Flutter Cashfree adapter is sandbox-oriented. The Node harness runs on loopback and contains development credentials/defaults, raw-body HMAC, provider lookup and replay bookkeeping. It executes SQL through a local PostgreSQL superuser path. This architecture is appropriate only for the isolated harness. [Harness](../customer_app/scripts/payments/myoon-payment-server.mjs#L201)

## Workflow B — secure purchase

```mermaid
sequenceDiagram
  actor Customer
  participant API as Commerce API
  participant DB as Quote and order DB
  participant Gateway as Cashfree
  participant Worker as Payment reconciler
  Customer->>API: Submit cart, address and request identity
  API->>DB: Recompute price, tax, discounts and delivery
  DB-->>Customer: Read owned immutable expiring quote
  Customer->>API: Accept quote
  API->>DB: Atomically validate and reserve available stock
  API->>Gateway: Create payment order with trusted amount
  Gateway-->>Customer: Provider checkout session
  Gateway->>API: Signed payment event
  API->>Worker: Persist verified event and schedule processing
  Worker->>Gateway: Verify order, payment status, amount and currency
  Worker->>DB: Reconcile event, order, inventory and ledger atomically
  DB-->>Customer: Read authoritative order status
```

The device submits intended SKU/variant and quantities. The commerce command resolves the authenticated owner and store, validates links, recomputes price, tax, discounts and delivery, rejects expired/changed quotes, and binds requests to actor, operation and canonical input fingerprint. Reserve stock in stable lock order, verify refundable amounts against captured funds, and atomically write state plus outbox. Never hold a database transaction open while waiting for Cashfree. HMAC must use the original bytes and current verified provider contract. Reverify authoritative provider order/payment identity, account, amount, currency and final status. Authenticate late events and use explicit reconciliation rules for stale, duplicate or out-of-order outcomes. [Cashfree signature verification](https://www.cashfree.com/docs/payments/online/webhooks/signature-verification)

| Abuse or failure | Server invariant |
| --- | --- |
| Price manipulation, stale quote or out-of-stock variant | Immutable calculated quote and item snapshots, exact product/store/variant relation, freshness and conditional reservation. |
| Coupon reuse or discount stacking | Derive eligible promotions server-side, allow explicit stacking rules and lock redemption counters or slots in the order transaction. Refunds/returns follow policy without restoring slots repeatedly. |
| Burst purchase or concurrent last unit | One stock decrement/reservation, no negative stock, deterministic lock order, finite TTL and an idempotent janitor. |
| Payment status forgery, duplicate or late capture | Unique provider and order/payment identifiers, deduped verified event intake, monotonic state. If paid after reservation expiry and stock is unavailable, route to a reconciled refund/manual-review state. |
| Customer–seller or seller–seller leakage | Order IDs alone confer no authority. Restrict raw order table/Realtime access and emit only actor-specific projections. |
| Seller fake order, price or stock tampering | Server-created order provenance; immutable monetary snapshots; authorized product changes with an audit trail and moderation for configured thresholds. |
| Cancellation, returns and double refunds | State machine, atomic eligibility check, actor-level approval bounds, inventory reversal once, serialized refundable balance and provider refund idempotency. Record refund result independently from submission. |
| Settlement drift or payout redirection | Append-only balanced ledger in integer paise. Reconcile capture, refund, COD, fees and payout events with independent provider statements. Flag differences and stop unmatched disbursements. Time-bound hold after beneficiary change, with verification and dual approval. |
| Forged delivery/COD completion | Verify current assignment, proof, cash amount and transitions; use one collection receipt and independent reconciliation. |
| Lost response / worker crash | Retry same fingerprint with stable provider idempotency, persistent event/outbox and durable result. Alert on unresolved attempts and expired retry time. |

Launch sequence should prove COD and one approved payment method under isolated synthetic test conditions before adding new payment methods and payout automation. Use [PAY and BUY acceptance criteria](13_Security_Test_Cases.md) for controlled verification.
