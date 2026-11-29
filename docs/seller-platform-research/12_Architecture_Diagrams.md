# 12 — Architecture Diagrams

All diagrams describe the **proposed MIOON design**, not any competitor. The system overview is in [file 09 §1](09_MIOON_Technical_Blueprint.md#1-system-overview); the order, return and settlement state machines are in [file 06 §5](06_Database_Architecture.md#5-state-machines); the outbox sequence is in [file 04 §7](04_API_and_Integration_Analysis.md#7-integration-architecture-proposal). This file adds the remaining flows.

## 1. Module dependencies

```mermaid
flowchart LR
  Identity --> Seller
  Seller --> Catalog
  Seller --> Orders
  Catalog --> Orders
  Orders --> Dispatch
  Orders --> Finance
  Seller --> Finance
  Admin -.reads/decides.-> Seller & Catalog & Orders & Finance
  Seller & Catalog & Orders & Finance & Dispatch --> Platform[Platform: outbox, idempotency, flags, rate limits]
```

Arrows mean "may call the public functions of". No module writes another module's tables.

## 2. Seller onboarding

```mermaid
sequenceDiagram
  actor S as Boutique owner
  participant P as Seller portal
  participant A as Supabase Auth
  participant DB as seller_private
  participant EF as Edge worker
  participant V as GST / bank verification
  actor AD as Admin
  S->>P: phone number
  P->>A: request OTP (CAPTCHA, rate limited)
  A-->>S: SMS OTP
  S->>P: OTP
  P->>A: verify → session
  loop seven screens
    S->>P: section data
    P->>DB: seller_application_save(section, request_id)
  end
  P->>DB: seller_document_register (after direct upload to private bucket)
  P->>DB: seller_application_submit
  DB->>DB: status = submitted, outbox: verify.gstin, verify.bank
  EF->>V: verify GSTIN, penny-drop bank
  V-->>EF: results
  EF->>DB: record verification results
  AD->>DB: admin_seller_application_decide(approve)
  DB->>DB: create store, owner row in store_staff, store_status_events
  DB->>EF: outbox: notify.approved
  EF-->>S: SMS + email: "Your boutique is approved"
```

## 3. Product publication

```mermaid
stateDiagram-v2
  [*] --> draft
  draft --> pending_review: submit (validation passes)
  pending_review --> approved: moderator approves
  pending_review --> rejected: moderator rejects with reason
  rejected --> draft: seller edits
  approved --> suspended: takedown
  suspended --> approved: reinstated
  approved --> approved: change request approved
  note right of approved
    Customer sees it only when approved
    AND the store's offer is active
    AND stock > 0
  end note
```

## 4. New order to handover, with deadline

```mermaid
sequenceDiagram
  actor C as Customer
  participant DB as orders_private
  participant RT as Realtime
  participant FCM as Push (via outbox)
  actor B as Boutique staff
  participant CR as pg_cron sweeper
  actor R as Rider
  C->>DB: order_create (locks stock, sets accept_by)
  DB->>RT: broadcast {store, "order", id}
  DB->>FCM: outbox notify.new_order
  FCM-->>B: "New order — confirm in 15 min"
  alt confirmed in time
    B->>DB: seller_order_confirm(expected_status = placed)
    DB-->>B: confirmed, pack_by set
    B->>DB: pack → ready (invoice number assigned)
    DB->>DB: dispatch wave (existing 015–017)
    R->>DB: handover verified (existing 018)
  else deadline passes
    CR->>DB: sweep_missed_acceptance (SKIP LOCKED)
    DB->>DB: cancel (actor system), release stock, refund outbox
    DB-->>C: "Boutique couldn't confirm. Refund started."
  end
```

Race rule: confirmation and the sweeper both `SELECT … FOR UPDATE` the order row, so exactly one wins. The loser gets `DEADLINE_PASSED` or sees `confirmed` and skips.

## 5. Return

```mermaid
sequenceDiagram
  actor C as Customer
  participant DB as orders_private
  actor B as Boutique
  actor R as Rider
  participant F as finance_private
  participant PG as Cashfree (via outbox)
  C->>DB: return_request_create(items, reason, photos)
  DB-->>B: notify (return requested)
  B->>DB: seller_return_decide(approve)
  DB->>DB: schedule reverse pickup
  R->>DB: picked_up → received at boutique
  B->>DB: seller_return_inspect(accept | refuse + photo)
  alt accepted
    DB->>DB: restock variant (inventory ledger)
    DB->>F: return_reversal ledger entry
    DB->>PG: refund
  else refused
    DB-->>C: reason + photo; dispute option → admin
  end
```

## 6. Settlement and payout

```mermaid
flowchart TD
  D[Order delivered] --> E[Ledger: order_earning + commission + GST on commission + TCS/TDS<br/>eligible_on = delivered + hold days]
  E --> W{Live return on this order?}
  W -- yes --> H[Wait]
  H --> X{Return accepted?}
  X -- yes --> RV[Ledger: return_reversal]
  X -- no --> W
  W -- no, and eligible_on reached --> EL[Eligible balance]
  EL --> B[Weekly batch: sum eligible per store > 0<br/>bank verified and past cooling-off]
  B --> PO[Payout via provider<br/>idempotency key = payout item id]
  PO -- success webhook --> PD[Ledger: payout, UTR stored]
  PO -- failure --> RQ[Ledger: payout_reversal, back to eligible, alert]
```

## 7. Media upload

```mermaid
sequenceDiagram
  participant P as Seller portal
  participant DB as catalog_private
  participant ST as Storage (private uploads)
  participant EF as media-verify function
  participant PUB as Storage (public media)
  P->>DB: seller_media_register_upload(product, type, size)
  DB-->>P: path + signed upload URL
  P->>ST: PUT file (resized client-side)
  P->>DB: seller_media_mark_uploaded
  DB->>EF: outbox media.verify
  EF->>ST: read bytes, sniff type, decode, strip EXIF, re-encode
  alt valid
    EF->>PUB: write derivative
    EF->>DB: status = verified, public path
  else invalid
    EF->>DB: status = rejected, reason
  end
```

## 8. Request path and authorisation

```mermaid
flowchart LR
  REQ[RPC call with JWT] --> PG[PostgREST: verify JWT, set role authenticated]
  PG --> WR[public wrapper<br/>SECURITY INVOKER]
  WR --> EN[private engine<br/>SECURITY DEFINER, search_path '']
  EN --> ID{idempotency record?}
  ID -- same params --> RET[return stored result]
  ID -- different params --> ERR1[IDEMPOTENCY_KEY_REUSED]
  ID -- none --> LK[lock target rows]
  LK --> AZ{store_capability<br/>auth.uid, store, capability}
  AZ -- no --> ERR2[NOT_STORE_MEMBER / ROLE_FORBIDDEN]
  AZ -- yes --> VAL{validate + state check}
  VAL -- fail --> ERR3[VALIDATION_FAILED / INVALID_TRANSITION / STALE_VALUE]
  VAL -- ok --> MUT[mutate + event row + outbox + idempotency record<br/>one transaction]
  MUT --> OK[result]
```

## 9. Environments

```mermaid
flowchart LR
  DEV[Developer laptop<br/>supabase start + vite] -->|push branch| CI[CI: verify, e2e, pgTAP, advisors]
  CI -->|merge main| STG[Staging project + staging portal]
  STG -->|manual approval| PRD[Production project + portal]
  PRD --> MON[Sentry, outbox health, advisors]
  PRD -.daily dump + PITR.-> BK[(Backups off-platform)]
```
