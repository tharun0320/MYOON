# 05 — End-to-end workflows (PROPOSED, Stage 1)

Mermaid sequence diagrams, editable in place. These are the target design, not the current behaviour. Each diagram has a notes table.

Abbreviations:
- **TX** = one database transaction.
- **OB** = outbox row written in that transaction.
- **Idem** = idempotency key.

Customer self-pickup is out of scope and is not shown.

---

## 1. Customer registration and authentication

```mermaid
sequenceDiagram
  autonumber
  actor U as Customer
  participant APP as Customer App
  participant AUTH as Supabase Auth
  participant HOOK as SMS hook (Edge)
  participant SMS as SMS provider
  participant DB as Postgres
  U->>APP: Enter phone
  APP->>AUTH: signInWithOtp(phone)
  AUTH->>HOOK: send-SMS hook (signed)
  HOOK->>SMS: send OTP
  U->>APP: Enter code
  APP->>AUTH: verifyOtp
  AUTH->>DB: insert auth.users (first time)
  Note over DB: TX: trigger creates profiles row + OB user.signed_up
  AUTH-->>APP: access JWT + refresh token
  APP->>APP: store tokens in Keychain/Keystore (MY-002)
  APP->>DB: RPC profile_get (JWT)
```

| Aspect | Design |
|---|---|
| Auth checks | Auth rate limits + CAPTCHA on OTP send; OTP expiry and attempt limits in Auth config |
| Idempotency | Profile creation `on conflict do nothing` |
| Failure | SMS failure: hook returns an error and the app offers resend after cooldown. Email and Google stay available |
| Audit | Auth audit log; `identity_private.security_events` for new device and sign-in from a new region (Stage 3) |

## 2. Seller registration through approval

```mermaid
sequenceDiagram
  autonumber
  actor S as Seller
  participant SP as Seller Portal
  participant AUTH as Supabase Auth
  participant DB as Postgres (seller engine)
  participant EF as Edge: beneficiary
  participant PAY as Payout provider
  actor R as Reviewer (Admin Panel)
  S->>SP: Screen 1 phone OTP + email code
  SP->>AUTH: verify phone, verify email
  loop Screens 2-5
    S->>SP: fill section
    SP->>DB: seller_application_section_save(section, data, revision)
    Note over DB: TX: CAS on revision, validate, encrypt PAN, audit
  end
  S->>SP: Screen 5 bank details
  SP->>EF: save bank (JWT)
  EF->>PAY: create beneficiary (Idem)
  PAY-->>EF: beneficiary ref
  EF->>DB: seller_bank_reference_save(ref, last4, ifsc)
  S->>SP: Screen 6 accept agreement vN
  SP->>DB: agreement_accept(version)
  S->>SP: Screen 7 submit
  SP->>DB: seller_application_submit(request_id)
  Note over DB: TX: completeness check, freeze revision, status submitted, OB application.submitted
  R->>DB: admin_application_decide(approve, reason) [aal2]
  Note over DB: TX: has_permission(application.review), reviewer is not applicant,<br/>create store + store_owner assignment + hours + tax profile,<br/>link beneficiary, status events, audit, OB application.approved
  DB-->>S: notification via worker
```

| Aspect | Design |
|---|---|
| Idempotency | Section saves are CAS on revision; submit and decide take a `request_id`; beneficiary creation passes a provider idempotency key |
| Failure | Provider down: section saved with `bank_pending`; submit blocked until a reference exists. Decide fails: whole TX rolls back |
| Audit | Every section save (field names, not values), submit, decision, agreement acceptance |

## 3. Seller product creation and publication

```mermaid
sequenceDiagram
  autonumber
  actor S as Store manager
  participant SP as Seller Portal
  participant DB as Postgres (catalog)
  participant ST as Storage
  participant MV as Edge: media verify
  actor M as Catalog moderator
  S->>SP: new product
  SP->>DB: seller_product_create_draft(store, data, request_id)
  Note over DB: TX: has_permission(catalog.edit, store), product + default variant + inactive offer + level(0)
  SP->>ST: upload image to private path (signed)
  SP->>DB: seller_media_register_upload(path)
  DB-->>MV: OB media.uploaded
  MV->>ST: check type, size, strip metadata
  MV->>DB: media_mark_verified
  S->>SP: set price, stock, HSN, submit
  SP->>DB: seller_product_submit(product, revision)
  M->>DB: admin_product_decide(approve) [aal2]
  Note over DB: TX: products.is_active true, copy media to public bucket path, OB product.published
```

| Aspect | Design |
|---|---|
| Authorization | Store scope on every call; foreign product ids return not-found |
| Failure | Media verify rejects: product can't be submitted until replaced |
| Audit | Moderation decisions; price changes beyond a bound |

## 4. Customer browse through checkout

```mermaid
sequenceDiagram
  autonumber
  actor C as Customer
  participant APP as Customer App
  participant DB as Postgres
  C->>APP: browse
  APP->>DB: get_home / search_catalog / get_product_details (anon or JWT)
  C->>APP: add to cart
  APP->>DB: cart_mutate(request_id)
  Note over DB: TX: owner lock, availability check (no reservation), request journal
  C->>APP: checkout
  APP->>DB: checkout_quote(cart, store, address)
  Note over DB: server prices, HSN tax, delivery fee, serviceability, expiry, dependency revisions
  C->>APP: confirm (payment method)
  APP->>DB: checkout_confirm(quote_id, method, request_id)
  Note over DB: TX: quote still valid + revisions unchanged, reserve stock (sorted locks, TTL),<br/>COD: create order now, online: create payment attempt (pending)
```

| Aspect | Design |
|---|---|
| Never trusted from the client | Prices, totals, tax, fees, stock |
| Idempotency | `checkout_confirm` unique on quote id |
| Failure | Revision changed: quote stale, re-quote. Stock short: specific lines returned, no partial reservation |

## 5. Payment confirmation and order creation (online)

```mermaid
sequenceDiagram
  autonumber
  participant APP as Customer App
  participant EF as Edge: payments
  participant PGW as Payment gateway
  participant WH as Edge: webhook
  participant DB as Postgres
  APP->>EF: start payment(attempt_id) JWT
  EF->>DB: payment_attempt_get_for_owner
  EF->>PGW: create order/session (amount from DB, Idem=attempt_id)
  PGW-->>APP: SDK checkout (hosted, no card data at MYOON)
  PGW->>WH: payment.success webhook
  WH->>WH: verify HMAC over raw body + timestamp window
  WH->>DB: payments_event_ingest(provider_event_id, payload)
  Note over DB: TX1: unique provider_event_id, store raw event, enqueue
  DB-->>WH: 200 fast
  Note over DB: Worker TX2: checkout_complete(attempt):<br/>amount + currency match, attempt pending to captured,<br/>orders.create_from_quote (commit reservation, snapshots, commission lines),<br/>ledger posting (PG clearing / customer), status event, OB order.placed
  APP->>DB: poll attempt status / realtime ping
  Note over DB: Cron: reconcile pending attempts by polling provider, expire reservations
```

| Aspect | Design |
|---|---|
| Idempotency | Provider event id unique; attempt state machine; one order per quote |
| Failure | Captured but quote expired or stock gone: order not created, OB `refund.requested` (auto-refund), customer notified. Webhook lost: reconciliation poll |
| Audit | Payment audit events (exists in 021 design) |

## 6. Seller order processing

```mermaid
sequenceDiagram
  autonumber
  participant DB as Postgres (orders)
  participant W as Worker
  actor S as Store staff
  participant SP as Seller Portal
  DB-->>W: OB order.placed
  W-->>S: push + sound in portal (realtime ping)
  S->>SP: open queue
  SP->>DB: seller_orders_list(store, cursor)
  S->>SP: Accept
  SP->>DB: order_confirm(order, request_id)
  Note over DB: TX: has_permission(orders.advance), placed to confirmed, deadline set, event
  S->>SP: Packing, then Ready
  SP->>DB: order_pack / order_ready_for_delivery
  Note over DB: TX: transition + OB order.ready_for_delivery (dispatch consumes)
  Note over DB: Cron: accept_by deadline missed, auto-cancel + OB refund.requested
```

| Aspect | Design |
|---|---|
| Authorization | Cancel and review need `orders.cancel` (manager/owner); staff can advance only |
| Idempotency | Transition to the current state returns `ALREADY_IN_TARGET_STATUS` (exists in contracts) |

## 7. Delivery-partner assignment and collection

```mermaid
sequenceDiagram
  autonumber
  participant DB as Postgres (delivery)
  participant CR as Cron dispatch tick
  participant W as Push worker
  actor R as Rider
  participant RA as Rider App
  actor S as Store staff
  DB-->>CR: order.ready_for_delivery queued
  CR->>DB: dispatch_create_wave(order) zone + nearest available riders
  DB-->>W: offers created
  W-->>R: push offer
  R->>RA: Accept
  RA->>DB: order_claim_delivery(offer)
  Note over DB: TX: unique active assignment per order, SoD (rider not staff of store)
  R->>S: arrives, shows handover code
  S->>DB: order_acknowledge_handover(code)
  R->>DB: rider_confirm_handover
  Note over DB: TX: both confirmations, orders.transition(out_for_delivery)
  Note over CR: no claim within window: next wave, then admin escalation
```

## 8. Order delivery

```mermaid
sequenceDiagram
  autonumber
  actor R as Rider
  participant RA as Rider App
  participant DB as Postgres
  actor C as Customer
  RA-->>C: live location (broadcast, ids only)
  R->>C: ask delivery code
  C-->>R: code from app
  R->>DB: order_complete_delivery(code, cod_amount?)
  Note over DB: TX: code check (attempt limit), COD amount = order total,<br/>orders.transition(delivered), ledger postings (COD cash with rider or capture),<br/>return window opens, OB order.delivered
  Note over DB: failure: order_report_delivery_exception, then admin queue
```

## 9. Returns and refunds

```mermaid
sequenceDiagram
  autonumber
  actor C as Customer
  participant DB as Postgres
  actor S as Seller
  participant W as Refund worker
  participant PGW as Payment gateway
  C->>DB: return_request_create(order_item, reason, photos)
  Note over DB: TX: within window (owner policy), qty not over delivered minus returned
  S->>DB: seller_return_decide(approve)
  DB-->>DB: reverse pickup via delivery domain
  S->>DB: return_inspect(ok)
  Note over DB: TX: restock movement, refund decision row, ledger reversal of commission + payable,<br/>OB refund.requested
  W->>DB: claim refund (exclusive lock, cumulative cap)
  W->>PGW: refund(Idem=refund_id)
  PGW-->>W: accepted
  Note over DB: webhook refund.processed, refund settled, notify customer
```

## 10. Seller settlement and payout

```mermaid
sequenceDiagram
  autonumber
  participant CR as Cron
  participant DB as Postgres (ledger/settlement)
  actor F1 as Finance operator
  actor F2 as Finance approver
  participant EF as Edge: payouts
  participant PX as Payout provider
  CR->>DB: settlement_eligibility_sweep()
  Note over DB: lines eligible after delivery + return window (owner policy)
  F1->>DB: payout_batch_create(period) [aal2]
  F2->>DB: payout_batch_approve(batch) [aal2, not the same as F1]
  Note over DB: TX: verified beneficiaries only, no bank change in cooling-off, ledger balance check, OB payout.execute
  EF->>PX: transfer(Idem=payout_id)
  PX-->>EF: webhook processed/failed
  EF->>DB: payout_mark(result)
  Note over DB: failed: funds back to payable, retry next batch. Daily reconciliation vs provider report
```

## 11. Administrative review and suspension

```mermaid
sequenceDiagram
  autonumber
  actor A as Ops admin
  participant AP as Admin Panel
  participant DB as Postgres
  participant W as Worker
  A->>AP: open store
  AP->>DB: admin_store_get(store) [aal2], contact masked
  A->>AP: suspend with reason
  AP->>DB: admin_store_set_status(suspended, reason, request_id)
  Note over DB: TX: has_permission(store.suspend), status event, store hidden from catalog (dependency bump),<br/>write permissions off via checker, in-flight orders continue, audit, OB store.suspended
  DB-->>W: notify owner (SMS + email)
  Note over DB: reinstate is the same path, reason required
```
