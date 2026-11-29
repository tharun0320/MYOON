# 05 — Backend Architecture

Two kinds of statement appear here and are kept apart:

- **Competitor (inferred)** — what a platform's *documented features* imply its backend must do. Never a claim about how it is built. Their languages, databases and service layouts are UNKNOWN (G10).
- **MIOON (PROPOSAL)** — what MIOON should build, on the stack it already has.

## 1. Responsibilities implied by competitor features

| Domain | Implied responsibility | Evidence | Label |
|---|---|---|---|
| Authentication | Separate app-level and seller-level authorisation; token refresh; periodic reauthorisation | A10–A15, F3 | STRONGLY INFERRED |
| Seller management | Application review with SLAs; tiering that changes fees and payout speed | Y1, F2, A3 | STRONGLY INFERRED |
| Multi-tenancy | Every request scoped to one seller; seller–app pair rate limits | A14 | STRONGLY INFERRED |
| Catalog | Shared product catalog with per-seller offers; asynchronous validation producing issues after acceptance | F1, A19 | STRONGLY INFERRED |
| Inventory | Stock per (listing, location); named quantity states; compare-and-swap updates | F8, S20, S22 | VERIFIED for Shopify, inferred for others |
| Orders | Order split into shipments; explicit state machine; per-order deadlines | F6, O4 | STRONGLY INFERRED |
| Documents | Asynchronous generation of labels, invoices, reports | F6, A20, Y3 | STRONGLY INFERRED |
| Payments and settlements | Settlement after delivery plus a hold; component-level payment reports; tier-based schedules | C1–C4, Y3 | STRONGLY INFERRED |
| Events | Durable, at-least-once event delivery with retries; some ordered (Flipkart), some not (Shopify) | F7, S15–S17 | VERIFIED (behaviour) |
| Data retention | Order API window of two years (Amazon), 60 days by default (Shopify) | A17, S13 | VERIFIED (API behaviour) |
| Privacy | PII gated by role and order state; redaction webhooks | A18, S18 | VERIFIED (API behaviour) |
| Abuse prevention | Bot management on public seller pages | O2 | STRONGLY INFERRED (Meesho) |

## 2. MIOON: modular monolith on Supabase (PROPOSAL)

### 2.1 Why a modular monolith

MYOON already runs one Supabase project per environment with business logic in PostgreSQL functions (D1 §6, D2). For a marketplace of local boutiques, that is the right shape for a long time:

- **One database transaction** covers "change state + write audit + enqueue side effect". Splitting services would replace that with distributed consistency work (sagas, compensations) for no current benefit.
- **RLS + definer functions** already give per-store isolation that a service split would have to re-create.
- **One deploy unit** suits a team of one to three developers.

Modules are PostgreSQL **schemas** with a strict public surface:

| Module | Schema(s) | Public surface | Owns tables |
|---|---|---|---|
| Identity | `auth` (Supabase), `public.profiles` | Supabase Auth | profiles |
| Seller | `seller_private` | `public.seller_*` RPCs | applications, staff invitations, documents, bank accounts, agreements, store status events |
| Catalog | `catalog_private` (new) | `public.seller_product_*`, `public.admin_product_*` | products (ownership + moderation columns), change requests, inventory adjustments, media uploads, category schemas |
| Orders | `orders_private` (exists) | existing order RPCs + `seller_orders_*` read models | orders, items, events, cancellations, **returns (new)**, deadlines |
| Dispatch | `orders_private` (exists) | rider RPCs | assignments, offers, handovers |
| Finance | `finance_private` (new) | `public.seller_settlement_*`, `public.admin_finance_*` | commission rules, settlement lines, ledger, payout batches, tax invoices, credit notes |
| Admin | `admin_private` | `public.admin_*` | admin audit log, support notes |
| Platform | `platform_private` (new) | none (internal) | outbox events, idempotency records, rate limits, export jobs, feature flags |

**Module rule:** a module may call another module's *public* functions or read its views, never write another module's tables directly. Enforced by grants: each private schema's tables are owned by a module-specific role, and definer functions run as that role. This is cheap to set up now and is the seam a future service split would cut along.

### 2.2 Runtime pieces

| Piece | Used for | Notes |
|---|---|---|
| PostgreSQL functions | All business writes and read models | Existing pattern |
| RLS | Second line of defence | Existing pattern |
| Supabase Auth | Sessions, OTP, MFA (TOTP) | `aal2` required for owner-level finance and team actions |
| Supabase Storage | Product media (public bucket after verification), seller documents and exports (private buckets) | Policies in S0 §8.4 |
| Supabase Realtime | "Something changed" broadcasts to the seller portal | No row data in the event |
| Edge Functions | Anything that talks to the outside world: Cashfree, SMS, email, FCM, GST/bank verification, media verification, PDF generation | Service-role key lives only here |
| `pg_cron` | Deadline sweeps (auto-cancel unconfirmed orders), outbox dispatch trigger, nightly rollups, settlement eligibility, payout batch creation | Available on Supabase; jobs call private functions |
| Outbox table | Reliable side effects | Claimed with `FOR UPDATE SKIP LOCKED` |

### 2.3 Domain responsibilities and how MIOON implements them

| Domain | Responsibility | MIOON implementation | Status |
|---|---|---|---|
| Authentication | Seller sign-in, OTP, MFA, session expiry | Supabase Auth; SMS OTP via provider hook; TOTP MFA for owners; JWT expiry 1 h with refresh | Exists (Auth); MFA policy **NEW** |
| Seller and store management | Application → approval → active → suspended; team | `seller_applications`, `store_status_events`, `store_staff` + invitations (S0 §7.2) | S0 |
| Multi-tenancy | Isolation per store | `store_capability(store_id, capability)` checked in every engine; RLS on reads | S0 |
| Catalog | Ownership, drafts, moderation, change requests, attributes | S0 §7.4 + category attribute schemas (NEW, file 06) | S0 + NEW |
| Inventory | Stock, ledger, CAS edits, reservations | Existing locks + S0 ledger + CAS | DB + S0 |
| Orders | State machine, **deadlines**, cancellations, **returns** | Existing machine + `accept_by`/`pack_by` + returns tables (NEW) | DB + NEW |
| Payments | Collection, refunds | Cashfree, proposals 021–022 | DB (local only) |
| Settlement | Earnings per order, holds, reversals | Ledger + settlement lines (NEW, replaces single-row `store_settlements` usage) | NEW |
| Payouts | Weekly batches to verified accounts | `payout_batches` + Cashfree Payouts via Edge Function | NEW |
| Shipping | Own rider network | Dispatch proposals 015–019 | DB |
| Notifications | Push, email, SMS, in-app feed | Outbox → Edge worker → FCM / email / SMS; `seller_notifications` feed | Partial |
| Reporting | Dashboards, statements, exports | Read-model RPCs; nightly rollups; export jobs | NEW |
| Search | Seller product search | `ILIKE` + trigram index on name and SKU within a store; no external search engine | NEW (small) |
| Background jobs | Sweeps, retries, rollups | `pg_cron` + outbox | NEW |
| File storage | Media, documents, exports | Three buckets with distinct policies | S0 + NEW |
| Event processing | Order and payment events | Append-only event tables (exist) + outbox | DB + NEW |
| Data consistency | No lost or duplicate side effects | Single transaction + outbox + idempotency keys | Pattern exists |
| Caching | Fast reads | TanStack Query in the browser; materialised rollups for dashboards. No Redis | — |
| Logging and monitoring | See failures | Supabase logs; Sentry for the portal and Edge Functions; outbox failure alerts | NEW |
| Admin moderation | Review queues | Admin RPCs (S0 §7.7) | S0 |

### 2.4 Order deadlines (NEW, detail)

The one backend behaviour that competitor evidence most clearly says MIOON is missing (C10, C21):

| Column on `orders` | Set when | Value (initial; owner decides) |
|---|---|---|
| `accept_by` | Order placed | `placed_at + 15 minutes`, extended to the store's next opening time + 15 minutes if the store is closed |
| `pack_by` | Order confirmed | `confirmed_at + 45 minutes` |
| `handover_by` | Order marked ready | Set by dispatch from rider ETA |

A `pg_cron` job every minute calls `orders_private.sweep_missed_acceptance()`. It locks orders where `status = 'placed' and accept_by < now()` (with `SKIP LOCKED`), cancels them with actor type `system`, reason `NOT_CONFIRMED_IN_TIME`, releases reservations, enqueues a refund for prepaid orders, and records a seller performance event. The S0 report also flagged that `store_open_state()` is not consulted at order creation (D1 §6.2); fixing that and adding `accept_by` belong in the same proposal.

### 2.5 When to split a service out

| Signal | Split candidate | Why then, not now |
|---|---|---|
| Image processing CPU time exceeds Edge Function limits or slows the database | Media service (resize, background removal) on a container platform | Only at volume; today one Edge Function suffices |
| Search needs typo tolerance, facets and ranking across all stores | Search index (Typesense or Meilisearch) fed from the outbox | Customer-side need first; seller search stays in Postgres |
| Analytics queries compete with transactional load | Read replica, then a warehouse (e.g. BigQuery) fed by logical replication | When dashboard queries show in slow-query logs |
| A public seller API with third-party OAuth clients | API gateway + OAuth service | Only when sellers ask to integrate their OMS (Phase 6+) |
| Payout volume or compliance needs a separate audit boundary | Finance service | Probably never below 10,000 sellers |

Scale-by-stage guidance is in [file 09 §4](09_MIOON_Technical_Blueprint.md#4-scaling-by-seller-count).
