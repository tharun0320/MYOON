# 09 — MIOON Technical Blueprint

The blueprint **keeps** MYOON's architecture: Flutter customer app, Supabase (PostgreSQL, Auth, Storage, Realtime, Edge Functions), RPC-only writes, and the React seller portal already built to fixture stage. Every change is incremental. The S0 report's proposals 024–030 are the foundation; this blueprint adds 031–038 ([file 06](06_Database_Architecture.md)) and the decisions below.

## 1. System overview

```mermaid
flowchart TB
  subgraph Clients
    CA[Customer app<br/>Flutter]
    SP[Seller portal<br/>React SPA]
    AP[Admin panel<br/>React SPA]
    RA[Rider app<br/>Flutter]
  end
  subgraph Supabase["Supabase project (per environment)"]
    AU[Auth<br/>OTP, MFA]
    PR[PostgREST<br/>RPC only]
    RT[Realtime<br/>broadcast nudges]
    ST[Storage<br/>public media / private docs, invoices, exports]
    subgraph DB[PostgreSQL]
      PUB[public: tables + RPC wrappers]
      SEL[seller_private]
      CAT[catalog_private]
      ORD[orders_private]
      FIN[finance_private]
      ADM[admin_private]
      PLT[platform_private: outbox, idempotency, flags]
      CRON[pg_cron]
    end
    EF[Edge Functions<br/>workers + webhooks]
  end
  subgraph Providers
    CF[Cashfree<br/>payments, refunds, payouts]
    SMS[SMS OTP provider]
    EM[Email provider]
    FCM[Firebase Cloud Messaging]
    VER[GSTIN / bank verification]
    SEN[Sentry]
  end
  CA & SP & AP & RA --> AU
  CA & SP & AP & RA --> PR
  SP --> RT
  SP --> ST
  PR --> PUB --> SEL & CAT & ORD & FIN & ADM
  SEL & CAT & ORD & FIN --> PLT
  CRON --> ORD & FIN & PLT
  PLT --> EF
  EF --> CF & SMS & EM & FCM & VER
  CF -- webhooks --> EF
  SP & EF --> SEN
```

## 2. Decisions

Each decision answers the brief's six questions: (1) problem, (2) inspiration, (3) why it fits MIOON, (4) alternatives, (5) difficulty, (6) cost and maintenance.

### D1 — Keep the React SPA seller portal

1. A seller tool needs rich forms, tables and offline-tolerant state on phones and laptops.
2. Flipkart's and Myntra's public seller sites are React (O1, O3); Shopify uses web components for app surfaces (S25).
3. Already built (D4) with repository interfaces, fixtures, tests, and an approved onboarding design. Replacing it would discard approved work.
4. Flutter Web (shares code with the customer app, but weaker for dense tables, text selection and accessibility); Next.js with SSR (no SEO need).
5. None — continue.
6. Low.

### D2 — PostgreSQL functions as the API; no separate API server

1. Business rules must be enforced in one place, atomically with the data.
2. All five platforms enforce rules server-side and expose a narrow API (file 04 §1).
3. Already the pattern for all 23 proposals; RLS + definer functions give per-store isolation.
4. Node/NestJS API on a container; Supabase Edge Functions for all writes.
5. Low (pattern exists). Writing PL/pgSQL needs care and tests.
6. No extra servers. PL/pgSQL skills are rarer than TypeScript; mitigated by pgTAP tests and the conventions in file 04 §5.

### D3 — Per-order deadlines with automatic cancellation

1. An unconfirmed order leaves a customer waiting with no outcome.
2. Myntra's `acceptByTime`/`packByTime` (O4); Amazon's Late Dispatch metric (A4); Flipkart's procurement SLA (F8).
3. Hyperlocal promise ("today, from a boutique near you") fails if a boutique ignores an order.
4. Manual admin follow-up; customer cancel button only.
5. Medium: replaces frozen order-creation functions in a new proposal; `pg_cron` sweeper; feature flag.
6. One cron job; tuning of the window per store hours.

### D4 — Returns as a first-class workflow

1. Fashion has high return rates (size, fit); there is no return path in MYOON today (C21).
2. Flipkart RVP/RTO (F6), Myntra return APIs (Y3).
3. Customers will not buy clothes without a return option; sellers need inspection rights to limit abuse.
4. Exchange-only; refund without return for low-value items; handle by support tickets.
5. Medium-high: new tables, rider pickup reuse, refund integration, customer app screens.
6. Ongoing arbitration workload for admins.

### D5 — Ledger-based settlement with a hold period and weekly payouts

1. A single per-order settlement row (source D3 in file 11) cannot express returns after payout, TCS/TDS, adjustments or disputes.
2. Payout after delivery plus a hold (Amazon 7 d, Meesho 7 d, Myntra 15 d); Myntra's typed payment reports (Y3).
3. Every rupee explainable to a boutique owner and their accountant; reversals become new rows.
4. Mutable settlement rows; outsource to the gateway's split-settlement product entirely.
5. High: money, legal review, provider integration.
6. Reconciliation job daily; CA review yearly.

### D6 — Commission as versioned rules, not a constant

1. The 10% literal in two SQL files (D3) cannot change without a migration, and competitors charge 0% on fashion (C5–C7).
2. Amazon category rates (A3), Flipkart tiered fixed fee (F2).
3. The owner needs to run launch offers (0% for the first three months, for example) safely.
4. Keep the constant; per-store overrides only.
5. Low.
6. Low; admin UI for rules later.

### D7 — Gap-free invoice series per store per financial year

1. GST tax invoices need consecutive serial numbers per financial year.
2. Myntra rejects reused invoice numbers (Y3); Flipkart serves invoices per shipment (F6).
3. Each boutique is the supplier; sequences in PostgreSQL are not gap-free.
4. Platform-wide numbering; numbering by an external invoicing service.
5. Medium (row lock on a series row; PDF rendering job).
6. Low; needs CA confirmation of format (file 07 §2).

### D8 — Outbox + Edge Function workers for all external calls

1. External calls inside a database transaction either block it or get lost on rollback.
2. All platforms deliver events at least once with retries (F7, S15).
3. Supabase Edge Functions + `pg_cron` are available without new infrastructure; MYOON already retries notifications with back-off (020).
4. Calling providers from the browser; database webhooks (`pg_net`) directly from triggers; a hosted queue (SQS, Cloud Tasks).
5. Medium.
6. Monitor one table.

### D9 — Realtime as a nudge, RPC as the truth

1. Sellers must see new orders immediately; Realtime payloads must not leak PII.
2. Shopify: events unordered, reconcile (S17); Amazon: keep a backup retrieval path (A21).
3. Broadcast `{store_id, kind, id}` only; TanStack Query refetches through the RPC that enforces PII rules.
4. `postgres_changes` streaming rows; polling only.
5. Low.
6. Low.

### D10 — Compare-and-swap and idempotency on every seller write

1. Two staff editing stock at once, or a retried request on a bad network, must not corrupt data.
2. Shopify `changeFromQuantity` and `@idempotent` (S20, S21).
3. Boutique staff share devices and work on mobile data.
4. Last-write-wins; locks held across user think-time.
5. Low.
6. Low.

### D11 — Category attribute schemas

1. Free-text attributes make customer filters useless (e.g. "navy", "Navy Blue", "dark blue").
2. Amazon product-type JSON Schemas (A19); Myntra sizing and brand tag requirements (Y1).
3. MIOON is fashion-only; a small, curated attribute set covers it.
4. JSON Schema documents per category; free text with admin clean-up.
5. Medium (data entry for categories).
6. Ongoing curation as categories grow.

### D12 — No public seller API, ads, tiers or bulk upload at launch

1. Avoid building for scale that does not exist.
2. These exist on Amazon, Flipkart and Shopify for millions of sellers (file 08 §7).
3. Boutiques operate through the portal; catalog sizes are small.
4. Build early "to be ready".
5. Zero now.
6. Zero now; revisit at the thresholds in §4.

## 3. Integrations

| Need | Recommendation | Why | Alternatives | Notes |
|---|---|---|---|---|
| Payments, refunds | **Cashfree** (already chosen, proposals 021–022) | Existing integration and hardening | Razorpay, PayU | Sandbox only today |
| Seller payouts | Cashfree Payouts | Same provider, one reconciliation | RazorpayX | Requires business KYC; confirm split-settlement legality (G12) |
| Bank account verification | Payout provider's penny-drop / name-match API | Same vendor and contract | Dedicated KYC vendors | Verify product availability with the provider |
| GSTIN verification | A GST verification API from a licensed GST Suvidha Provider or the payout provider's verification suite | Automates the 72-hour manual step Amazon describes (A1) | Manual admin check with certificate | Choose after pricing |
| SMS OTP | Supabase Auth with a supported SMS provider or the Send-SMS hook to an Indian provider with DLT registration | Indian telecom rules require DLT templates | WhatsApp OTP later | — |
| Email | A transactional provider (Resend, Amazon SES, Postmark) with SPF/DKIM/DMARC | Invitations, statements | — | — |
| Push | Firebase Cloud Messaging (already used, 017) | Existing | — | — |
| Storage | Supabase Storage | Existing | Cloudflare R2 for heavy media later | — |
| Image processing | Edge Function with an image library for resize/re-encode; Supabase image transformations for delivery sizes | No extra service | Cloudinary, Imgix | Check Supabase plan for transformations |
| Error monitoring | Sentry | Mature; source maps | Highlight, Bugsnag | No session replay on seller screens |
| Product analytics | None at launch; PostHog later, explicit events | Privacy | GA4 | — |
| Portal hosting | Any static host with preview deploys (Cloudflare Pages, Vercel, Netlify) | SPA, no server | Supabase-hosted static | CSP and HSTS headers set at the host |

## 4. Scaling by seller count

| Sellers | Orders/day (rough) | Introduce | Do **not** introduce yet |
|---|---|---|---|
| **100** | < 1,000 | Paid Supabase plan with daily backups; Sentry; git + CI; staging project; `pg_cron` jobs; outbox | Read replicas, search engine, queues, microservices |
| **1,000** | ~10,000 | PITR; nightly rollups; connection pooling checks (Supavisor transaction mode for Edge Functions); index review from `pg_stat_statements`; bulk CSV upload; support tooling; on-call rota | Separate services, Kafka, Redis |
| **10,000** | ~100,000 | Read replica for dashboards and exports; external search index fed from outbox; image CDN; partition `order_status_events` and `seller_ledger_entries` by month; dedicated payout reconciliation job; seller tiers if the business wants them | Splitting the database |
| **100,000** | ~1,000,000 | Consider extracting media and search as services; warehouse for analytics; public seller API with OAuth if integrators exist; regional failover planning; dedicated finance service only if audit boundaries demand it | Rewriting the core |

## 5. Testing strategy

| Level | What | Tool | Exists? |
|---|---|---|---|
| Unit (portal) | Formatters, zod schemas, repository mapping of error codes | Vitest | Yes |
| Component | Forms, dialogs, tables with fixture data | Testing Library | Yes |
| Database | Every RPC: happy path, each error code, RLS denial per role, transitions | pgTAP on local Supabase | Pattern recommended in S0; to build |
| Concurrency | CAS stock edits, invoice numbering, deadline sweeper vs seller confirm race | pgTAP with `dblink` sessions, or a Node script with two clients | NEW |
| Integration | Portal adapters against local Supabase with seeded data | Vitest + local stack | NEW (S6) |
| End-to-end | Seller journeys at 360/768/1280 px | Playwright on Edge | Yes (fixtures) |
| Accessibility | axe on every page; keyboard paths for order confirmation | `@axe-core/playwright` | Yes |
| Security | Supabase advisors; bundle secret scan; dependency audit; manual review of each new definer function | Advisors, `scan:bundle`, `npm audit` | Partly |
| Webhooks | Signature verification, replay, out-of-order delivery | Deno tests for Edge Functions | NEW |

## 6. Deployment

| Stage | Portal | Database | Gate |
|---|---|---|---|
| Local | `npm run dev` | `supabase start`, migrations, seeds | Developer |
| Development | Preview deploy per branch | `wearnow-customer-dev` | CI green |
| Staging | `staging.` domain | Staging project | CI green + smoke e2e |
| Production | Main domain | Production project | Manual approval; migration reviewed with `review-migration` checklist; backup taken |

Monitoring after each deploy: Sentry release health for 30 minutes, outbox health view, Supabase advisors.
