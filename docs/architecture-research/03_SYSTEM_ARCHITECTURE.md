# 03 — System Architecture (Stage 1)

Stage 1 completed 19 November 2026. Research and proposals only: nothing here is implemented.

Companion files:
- [03a_DOMAIN_BOUNDARIES.md](03a_DOMAIN_BOUNDARIES.md): the 23 business domains
- [03b_ARCHITECTURE_CONFLICTS.md](03b_ARCHITECTURE_CONFLICTS.md): conflicts A–D (permissions, inventory, commission, onboarding)
- [03c_VERSION_CONTROL_AND_ENVIRONMENTS.md](03c_VERSION_CONTROL_AND_ENVIRONMENTS.md): Git, GitHub and environment plan (not executed)
- [ARCHITECTURE_DECISIONS.md](ARCHITECTURE_DECISIONS.md): ADR-001…ADR-014
- [diagrams/](diagrams/): Mermaid sources (01–07)
- External evidence: [02_PLATFORM_COMPARISON.md](02_PLATFORM_COMPARISON.md)

Labels: **VERIFIED**, **OBSERVED**, **INFERRED**, **PROPOSED** (for MYOON), **UNKNOWN**. Unless marked otherwise, everything in this file is **PROPOSED**.

---

## 1. Executive summary

1. **Architecture:** a **modular monolith inside one PostgreSQL database per environment** (Supabase), with a thin **integration edge** of Edge Functions for everything that talks to the outside world. This is Option A plus the one slice of Option B that A cannot do safely. It is what Shopify, Medusa, Saleor and Vendure do at very different scales (02 §1, VERIFIED), and what MYOON already does for cart, addresses and checkout (01 §2.1, VERIFIED).
2. **Module boundaries are Postgres schemas.** Each domain gets a private schema (`<domain>_private`) for its tables and engine functions. Clients see only a curated set of RPCs and read views. A domain never writes another domain's tables; it calls that domain's functions. Grants and a CI test enforce this.
3. **Clients never hold power.** All four apps use the publishable key plus the user's JWT. Every state change that touches money, stock, authorization or verification is a server-side RPC or Edge Function. No client computes a total.
4. **Async work runs in Postgres:** a transactional **outbox** table, `pgmq` queues, and `pg_cron` schedules. Edge Functions act as the workers that call out (push, SMS, email, payment provider). No Redis, Kafka or Kubernetes at launch.
5. **Four conflicts resolved:**
   - one **scoped role-assignment** permission model replaces `store_staff`, `admin_users` and the 025 roles;
   - **variant-level stock only**, with a default variant for products that have no options;
   - **versioned commission policies** with per-line snapshots, replacing the hard-coded 10%;
   - a **section-based seller application** that the seven approved screens write to, retiring `/apply` behind a flag.
6. **Biggest non-code risks:**
   - no version control or environments (CS-01–03);
   - legacy Supabase keys deprecated at the end of 2026 (VERIFIED, S1-45), so new projects should start on `sb_publishable_` / `sb_secret_` keys;
   - payment-provider marketplace eligibility under the 2025 RBI PA rules is UNKNOWN (S1-18).

---

## 2. Architecture options evaluated

| Criterion | **A. One Postgres, schemas + secure functions** | **B. App backend (Node/TS) + Postgres + Supabase Auth** | **C. Microservices, separate data** |
|---|---|---|---|
| Security | Strong: authorization runs next to the data (definer RPCs + RLS), one enforcement point. Risk: SQL-heavy code is harder to review | Strong if done well; adds a server holding a privileged DB connection, which becomes a new high-value target | Hardest: N services × auth, secrets, network policy |
| Development complexity | Low–medium; SQL + pgTAP-style tests; existing team pattern | Medium; new codebase, framework, ORM, deployment | High |
| Maintenance | Low infrastructure; functions are migrations | Medium: servers, runtimes, dependency updates | High |
| Scalability | Vertical + read replicas + pooling cover MYOON for a long time; long CPU-heavy logic is a poor fit | Horizontal app tier; DB is still the bottleneck | Best per-component scaling |
| Transaction consistency | **Best**: order + stock + payment record + audit + outbox in one transaction | Good: one DB, transactions in app code | Weak: sagas and eventual consistency everywhere |
| Operating cost | Lowest (one Supabase project per env) | + app hosting | Highest |
| Team required | 1–3 developers | 2–5 | 8+ with platform/SRE |
| Deployment | Migrations only | Migrations + app deploys, kept in step | Many pipelines, versioned contracts |
| Failure recovery | PITR restores everything consistently | Same DB story + app rollbacks | Partial failures across services |
| Testing | SQL tests in one DB; already 86 test files | Unit + integration; easier mocking | Contract tests, environments per service |
| Future migration | RPC contracts can later be served by B without client changes | Can extract services later | — |

**PROPOSED:** **A now, with a B-shaped seam.** Use Edge Functions (a small TypeScript layer) only for:
- external I/O: payment provider, SMS, email, push, maps, KYC;
- receiving webhooks;
- signed media upload checks;
- PDF and CSV generation.

If heavier orchestration is ever needed (long workflows, complex promotions), a TypeScript service can be added that calls the **same** Postgres functions, so clients keep the same contracts. Option C is rejected for MYOON's foreseeable future. See [ADR-001](ARCHITECTURE_DECISIONS.md#adr-001).

---

## 3. Recommended system architecture

Diagram: [diagrams/01_system_architecture.mmd](diagrams/01_system_architecture.mmd).

| Layer | Component | Why it is needed | When |
|---|---|---|---|
| Clients | Customer App (Flutter) | Exists | Now |
| | Seller Portal (React SPA) | Exists; fixture-only | Wire in stage-by-stage |
| | Delivery Partner App | Riders must confirm pickup and delivery | Before live orders with own riders |
| | Admin Panel (separate React SPA, separate domain) | Approve sellers, moderate, handle exceptions | Minimal version before first real seller |
| Entry points | **Supabase Auth** (GoTrue) | Sign-in, OTP, MFA, JWT | Now |
| | **Data API (PostgREST)**: exposes only `public` RPCs and selected views | The "API gateway" for app ↔ DB calls; RLS + grants enforce access | Now |
| | **Edge Functions**: HTTPS endpoints for webhooks and server-only actions | Hold provider secrets; verify webhook signatures | With payments / OTP |
| | **Storage** (buckets + policies) | Product media, store images, seller documents | With seller onboarding |
| | **Realtime** (Broadcast, from the DB) | Order and rider status pushes to open apps | With orders |
| Business logic | Domain engines = SECURITY DEFINER functions in `<domain>_private`, wrapped by `public.<verb>` RPCs | One transactional place for every rule | Exists (cart/checkout) |
| Data | One Postgres per environment, schemas per domain (03a) | Consistency, low cost | Now |
| Async | `platform_private.outbox` → `pgmq` queues → workers (Edge Functions triggered by `pg_cron` / `pg_net`) | Reliable side effects after commit | With orders |
| | `pg_cron` sweeps: quote/reservation expiry, order deadlines, dispatch ticks, settlement eligibility, retention | Time-based rules | With orders |
| External | Payment gateway (provider UNDECIDED, OD-05), SMS OTP provider, email (SMTP), FCM push, maps/geocoding, bank/KYC verification | Capabilities MYOON should not build | Per stage, each needs owner approval |
| Ops | Logs (Supabase), error tracking for apps, uptime checks, backups/PITR | Detect and recover | Before launch |

Not needed now (deferred with triggers in §8): Redis/cache tier, Kafka, dedicated search engine, data warehouse, Kubernetes, multi-region.

---

## 4. Communication patterns

Diagram: [diagrams/03_application_communication.mmd](diagrams/03_application_communication.mmd). Decision: [ADR-003](ARCHITECTURE_DECISIONS.md#adr-003).

| Pattern | Use for | Never use for |
|---|---|---|
| **Direct table reads with RLS** (PostgREST `select`) | Public catalog views, the caller's own simple rows (profile) | Writes; anything with contact data of another party; stock counts (MY-010) |
| **Postgres RPC (SECURITY DEFINER, fixed `search_path`)** | Every write; every multi-row read model; anything with authorization logic. Must use one transaction | Calling external HTTP services |
| **Edge Function (HTTPS)** | Webhook receivers; calls needing provider secrets (create payment order, refund, payout, beneficiary, SMS); signed upload checks; file generation | Business rules that can live in SQL; anything a client could call to skip an RPC check (functions re-check auth via the JWT and call RPCs) |
| **REST (third-party)** | Only toward providers, from Edge Functions | Client → MYOON (PostgREST already is the REST surface) |
| **DB transaction** | State change + audit row + outbox row together | Spanning an external call (call out after commit) |
| **Outbox** (`platform_private.outbox`, written in the same transaction) | Every side effect that must happen if and only if the transaction committed: notifications, refunds to execute, provider calls, ledger postings on delivery | — |
| **Queue (`pgmq`)** | Work distribution with visibility timeout and retries (outbox relay, notification sends, webhook processing) | Source of truth (the tables are) |
| **Background worker** | Edge Function invoked by `pg_cron` every N seconds to drain a queue; idempotent per message | Long CPU work > 2 s CPU (S1-42): split or move to a container later |
| **Inbound webhook** | Provider → Edge Function: verify signature on the raw body, store the event once (unique provider event id), enqueue, return 2xx fast | Doing the business change before storing the event |
| **Realtime (Broadcast from DB triggers)** | "Order X changed": clients then refetch through RPC; rider location to the assigned customer | Carrying authoritative data or PII in the payload |

### Operations that must stay server-controlled

| Operation | Controlled by | Key protections |
|---|---|---|
| Checkout pricing & tax | `checkout_quote` RPC (exists) | Server reads prices, HSN rates and delivery fees; the client sends only cart + address ids; quote has expiry + dependency revisions |
| Stock reservation | `inventory` engine, called inside quote-confirm / order creation | Conditional update `available >= qty`, deterministic lock order, TTL |
| Order creation | `orders` engine, called by the payment-confirmation process (online) or the COD RPC | Idempotent on quote id + request id; one order per quote (unique) |
| Payment confirmation | Webhook Edge Function → `payments` engine | Signature, amount and currency match against the stored attempt, provider event unique, state machine |
| Refunds | `payments` engine (decision) + Edge worker (execution) | Cumulative cap under an exclusive lock (MY-008), provider idempotency key, approval for manual refunds |
| Seller approval | `seller` engine via admin RPC | Platform permission + aal2 + reviewer ≠ applicant + audit |
| Bank-detail change | `seller` engine + Edge Function to provider | Step-up auth, re-verification, payout hold, notifications, audit |
| Payout authorization | `settlement` engine | Maker–checker (two different finance users), aal2, verified beneficiary, ledger balance check |

---

## 5. End-to-end workflows

All 11 sequences, each with transaction boundaries, authorization, idempotency, failure handling and audit, are in [diagrams/05_workflows.md](diagrams/05_workflows.md):

1. customer registration and authentication
2. seller registration through approval
3. product creation and publication
4. browse through checkout
5. payment confirmation and order creation
6. seller order processing
7. rider assignment and collection
8. delivery
9. returns and refunds
10. settlement and payout
11. admin review and suspension

Customer self-pickup is not modelled.

---

## 6. Security architecture baseline

Diagram: [diagrams/04_trust_boundaries.mmd](diagrams/04_trust_boundaries.mmd). Full detail belongs to Stage 3.

| Zone | Contains | Trust | Baseline controls |
|---|---|---|---|
| Z0 Public internet | Anyone, bots | None | Publishable key only; anon may read public catalog RPCs; Auth rate limits + CAPTCHA on OTP/signup (Stage 3) |
| Z1 Authenticated clients | Customer, Seller, Rider, Admin apps with user JWT | Identity proven, intent not trusted | No table write grants; every RPC derives user from `auth.uid()`; ids from clients are selectors re-checked against scope; foreign ids return not-found |
| Z2 Data API surface | `public` RPCs + views | Contract | Only intended functions exposed; `revoke execute ... from public, anon` by default and grant per function; RLS on every exposed table |
| Z3 Private domain schemas | `<domain>_private` tables + engines | Trusted code | Not in exposed schemas; definer functions with `search_path = ''` or pinned; owned by non-login roles |
| Z4 Server-only | Edge Functions, cron workers, CI migration runner | Holds secrets | `sb_secret_` key and provider secrets only here (function secrets / Vault); never in a `VITE_` var or Flutter build |
| Z5 External providers | Payment gateway, SMS, maps, FCM, KYC/bank verification | Partially trusted | Inbound: HMAC over raw body + timestamp window + unique event id. Outbound: idempotency keys, pinned API versions, allow-listed hosts |
| Z6 Privileged operators | Admin Panel users, Supabase dashboard owners | Highest risk | Scoped platform roles, aal2 (TOTP MFA) on every admin RPC, maker–checker for money, audit log in the same transaction, dashboard access limited to 2 named owners, break-glass procedure |

**Sensitive-data boundary:**
- PAN, bank account number, phone, address and identity documents live only in private schemas or private buckets;
- they are returned masked;
- full values are reachable only by named permissions, and every read of a full value is audited;
- bank accounts: prefer provider tokenization (03b §D).

**Financial boundary:**
- amounts are integer paise;
- ledger is append-only;
- no client-supplied amount is ever trusted;
- refunds and payouts need a permission check plus a second approver above owner-defined thresholds (OD-12).

**Admin boundary:**
- separate SPA on a separate origin;
- same Auth, but admin RPCs require a platform role and `aal2`;
- the Admin Panel **never** uses a secret key.

Authoritative guidance to apply in Stage 3: OWASP ASVS 5.0, OWASP API Security Top 10 (2023: API1 BOLA, API3 property-level, API5 function-level authorization, API6 sensitive business flows), MASVS for the Flutter and rider apps, Supabase Data API hardening (S1-44), PCI DSS scope reduction by using hosted payment pages/SDKs only.

---

## 7. Business domains

Summary only; the per-domain detail is in [03a](03a_DOMAIN_BOUNDARIES.md). Diagram: [diagrams/02_domain_boundaries.mmd](diagrams/02_domain_boundaries.mmd).

**Dependency direction** (acyclic; lower layers never call higher):

`platform` / `audit` ← `access` ← `identity`, `customer` ← `seller onboarding` → `store` ← `catalog` ← `inventory`, `pricing` ← `cart` ← `checkout` ← `orders` ← `delivery`, `returns` ← `payments` ← `ledger` ← `settlements` ← `payouts`; `notifications`, `reporting` and `support` only consume events and read models.

**Cycles found today and how to break them:**

| Cycle | Where | Fix |
|---|---|---|
| payments ↔ orders | 021 creates the order inside payment confirmation; cancellations call refunds | A **checkout-completion process** function orchestrates `payments.confirm` → `orders.create_from_quote` in one transaction. Order cancellation writes an outbox `refund.requested` event that `payments` consumes. Neither engine calls the other directly |
| orders ↔ delivery | Rider RPCs change order status; order creation triggers dispatch | `orders` owns status and exposes `orders.transition(order, to, actor)`. `delivery` calls it. `orders` emits `order.ready_for_delivery`, which `delivery` consumes from the outbox |
| payments → settlements | 021 writes `store_settlements` inside payment confirmation with a literal 10% | Settlement lines are produced by `ledger` posting rules on delivery / return-window close (03b §C) |

---

## 8. Infrastructure by growth stage

Diagrams: [06_infrastructure_stages.mmd](diagrams/06_infrastructure_stages.mmd), [07_future_scalability.mmd](diagrams/07_future_scalability.mmd).

Supabase prices are **VERIFIED from supabase.com/pricing and docs on 19 Nov 2026 (USD, before tax)** (S1-47–S1-49). Other prices are not verified today and are marked UNKNOWN or INFERRED; Stage 11 will price them properly.

### 8.1 Initial launch

*Assumption:* 1 city, under 50 stores, under 300 orders/day, under 10k MAU.

| Area | Proposal | Cost basis |
|---|---|---|
| Database | Supabase **Pro** org. Prod project on Micro (1 GB) or Small (2 GB); **staging** project on Micro; **dev** keeps the current Free project (pauses when idle, which is acceptable) | Pro $25 incl. $10 credit (covers one Micro). Second Micro ≈ $10. Small +$5 |
| Backend | Postgres functions + ~6–10 Edge Functions | Pro includes 2 M invocations |
| Frontend hosting | Seller Portal and Admin Panel as static SPAs on a static host with custom headers (CSP, HSTS, frame-ancestors) | UNKNOWN; free tiers commonly exist (INFERRED) |
| Storage | Supabase Storage, public bucket for approved media, private for documents | Pro includes 100 GB |
| Monitoring | Supabase logs + advisors; app error tracking (provider UNDECIDED); uptime ping on 2–3 endpoints | UNKNOWN |
| Jobs | `pg_cron` + `pgmq` + outbox | Included |
| Caching | None beyond Storage CDN and HTTP cache on public catalog reads | Included |
| Backups | Pro daily × 7 days **plus** a nightly logical dump to separate storage (Storage objects are not in backups, S1-49, so also copy buckets). **Enable PITR (7 days) before real money flows** | PITR $100/month |
| Recovery | Documented restore to a new project; quarterly drill | — |
| **Estimate** | ≈ **$35–$45/month** before PITR; **≈ $135–$145/month** with PITR. Excludes SMS, payment fees, maps, domains, Apple/Google developer fees | — |

### 8.2 Growing marketplace

*Assumption:* 2–5 cities, hundreds of stores, thousands of orders/day, own rider fleet.

| Area | Proposal |
|---|---|
| Database | Medium (4 GB, ~$60) → Large (8 GB, dedicated 2 vCPU, ~$110); Supavisor transaction pooling for workers; read replica for reporting and admin queries (price UNKNOWN); partition high-growth append-only tables (outbox archive, audit, ledger entries, rider pings) by month |
| Backend | Same functions; move the heaviest workers (notification fan-out, report generation) to a small container worker if Edge CPU limits bite |
| Frontend | Same static hosting; image transformation/CDN for product media |
| Monitoring | Error tracking with alerts; SLOs for checkout and payment webhook latency; DB slow-query review weekly |
| Jobs | Separate queues per domain; dead-letter queues with an admin replay screen |
| Caching | Edge/CDN cache for public catalog responses with short TTL; never cache stock or prices at checkout |
| Backups | PITR 14 days (~$200); Team plan ($599) if SOC 2 / SSO / longer retention is needed |
| Scaling triggers | CPU > 70% sustained, pool saturation, p95 checkout RPC > 300 ms, Realtime connections near the plan cap (500 Pro), Edge CPU-limit errors |
| **Estimate** | ≈ $300–$900/month on Supabase (INFERRED from the verified unit prices above) |

### 8.3 Large-scale marketplace

| Area | Proposal |
|---|---|
| Database | Larger dedicated compute + multiple read replicas; Team/Enterprise; logical replication / CDC to a warehouse for analytics |
| Selective separation (only with evidence) | 1) **rider location & dispatch**: high-write geodata and assignment optimisation (Swiggy describes batch assignment jobs, S1-30, Low) → its own service + store, reading orders via events; 2) **search** → dedicated engine fed by outbox; 3) **notifications** → standalone worker service; 4) **analytics** → warehouse |
| Stays in the monolith | Identity/access, catalog, inventory, checkout, orders, payments, ledger. They need one transaction |
| **Estimate** | $1.5k–5k+/month (INFERRED, wide range; Stage 11) |

No Kubernetes is proposed at any stage above. Containers on a managed platform are enough for the few extracted workers.

---

## 9. Version control and environments

Full plan (not executed): [03c_VERSION_CONTROL_AND_ENVIRONMENTS.md](03c_VERSION_CONTROL_AND_ENVIRONMENTS.md).

In short: back up first, scan for secrets, then one private company-owned monorepo that **preserves** `customer_app`'s existing history (subtree import). Branch protection, CI, migration gates, and three Supabase projects (dev, staging, prod).

---

## 10. Stage 2 — database architecture research plan

**Objective:** a complete proposed schema (ERDs, data dictionary, dependency graph, migration sequence) built on the hosted 9 migrations and the unhosted 011–023 SQL, folding in the Stage 1 decisions.

| Step | Work | Sources |
|---|---|---|
| 2.1 | Extract the exact current schema: columns, constraints, indexes, grants and policies from `customer_app/supabase/migrations/*` and `proposals/011–023` (not from hosted rows). Produce the "as-is" dictionary | Local SQL (VERIFIED); hosted metadata read-only for drift check |
| 2.2 | Map every table to a domain schema (03a) and mark: keep / move / amend-before-hosting / replace | 03a |
| 2.3 | Identity & access: tables for ADR-005 (roles, permissions, role_permissions, role_assignments, SoD rules, platform staff profiles, delivery partner profiles), plus compatibility views for `store_staff` / `admin_users` | Medusa `rbac` models, Saleor permission groups, Vendure Role |
| 2.4 | Seller onboarding & store: application + sections + revisions, verification records, agreement versions/acceptances, bank-account reference (tokenized), documents, status events | 03b §D; Amazon/Flipkart onboarding sources (A1–A3, F1) |
| 2.5 | Catalog & inventory: default variant, `inventory_levels` (rename/extend `offer_variant_stock`), movements ledger, reservations, category attributes, moderation, media | Medusa inventory, Saleor warehouse, Vendure stock-movement |
| 2.6 | Checkout & orders: reconcile 010 quotes with 011 orders; order snapshot columns; status-event table; cancellations, returns, replacements; per-line tax and commission snapshots | Medusa order module (returns/claims/exchanges), Saleor order |
| 2.7 | Finance: payment attempts/transactions/provider events, refunds, double-entry ledger (accounts, journal entries, postings), commission policies, settlements, payout batches, reconciliation runs, disputes | Saleor TransactionItem/Event, Stripe/Razorpay/Cashfree docs; double-entry references |
| 2.8 | Delivery: reuse 015–019 tables; zone/serviceability alignment with 010 delivery zones; proof of delivery | Bundle SQL |
| 2.9 | Supporting: reviews, wishlist, notifications + preferences + device tokens, support tickets, audit log, fraud signals, config/feature flags, idempotency, outbox, jobs | Existing `cart_private.requests` pattern |
| 2.10 | For every table: the per-table checklist from the brief (types, PK/FK, unique, checks, indexes, ownership, RLS need, sensitivity, retention, lifecycle) | — |
| 2.11 | Deliverables: `04_DATABASE_BLUEPRINT.md` (design decisions, ERDs per domain + full ERD, dependency graph, migration sequence with expand → migrate → contract steps), `05_DATABASE_DATA_DICTIONARY.md`, `diagrams/10_erd_*.mmd` | — |
| 2.12 | Review gate: run the backend-design schema reviewer checklist on the proposal (read-only) and record findings | — |

**Questions Stage 2 must close:**
- uuid vs text ids (stores use `text` today);
- money columns (`bigint` paise everywhere; currency column or not);
- soft delete vs status;
- `timestamptz` and IST display;
- partitioning candidates;
- which tables stay in `public` vs move to private schemas without breaking the Customer App.

**Out of scope for Stage 2:** RLS policy text (Stage 3) and API contracts (Stages 4–8).
