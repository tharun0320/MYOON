# Architecture Decision Records

Status values:
- **Proposed**: awaiting owner approval.
- **Accepted**: owner approved.
- **Superseded**.

All ADRs below are **Proposed (Stage 1, 19 Nov 2026)** unless stated. Each lists the alternatives rejected.

---

<a id="adr-001"></a>
## ADR-001 — Modular monolith in PostgreSQL plus an Edge integration layer

- **Context:** MYOON has 1–3 developers, one city, and existing business logic in Postgres functions (cart, address, checkout live; orders/payments local). The owner prefers a modular architecture over microservices.
- **Decision:** one Postgres database per environment, with domain modules as schemas, business writes as definer RPCs, and Edge Functions only for external I/O and webhooks.
- **Evidence:** Shopify kept a modular monolith at 2.8 M LOC (S1-10, S1-11); Medusa, Saleor and Vendure are single applications with modules (S1-01, S1-05, S1-08).
- **Alternatives:**
  - B, a Node backend (more tooling, more moving parts, no current need);
  - C, microservices (distributed transactions, team size).
- **Consequences:** strong consistency and low cost. SQL review discipline is required. The B seam is preserved because clients talk to RPC contracts.

<a id="adr-002"></a>
## ADR-002 — Domain schemas with an owner role per module

- **Decision:** `<domain>_private` schemas are owned by non-login `<domain>_owner` roles. A module writes only its own tables. Cross-module calls go through exported functions. A CI catalogue test fails on any write grant across modules, or any `PUBLIC`/`anon` execute on private functions (extends 024).
- **Alternatives:** a single `public` schema with naming conventions (unenforced); separate databases (lose transactions).

<a id="adr-003"></a>
## ADR-003 — Client access: RPC-first, RLS as a second line

- **Decision:**
  - no table write grants to `authenticated`;
  - reads through RPCs or views except simple own-row/public-catalog reads;
  - every exposed table has RLS;
  - the Data API exposes only intended objects (S1-44).
- **Alternatives:** client-side table writes guarded only by RLS (business rules leak into policies, mass-assignment risk, API3/API6); GraphQL via `pg_graphql` (second surface to secure, no current need).

<a id="adr-004"></a>
## ADR-004 — Async processing with outbox + pgmq + pg_cron + Edge workers

- **Decision:**
  - the side-effect record is written in the business transaction (outbox);
  - a cron-triggered relay moves it to `pgmq` queues;
  - Edge Function workers process idempotently (dedupe on event id), with retries and a dead-letter queue.
- **Evidence:** pgmq exactly-once within the visibility window; cron supports sub-minute schedules (S1-40, S1-41); providers deliver at least once and unordered (02 §5).
- **Alternatives:** Database Webhooks firing directly on insert (no retry control); Redis/BullMQ or Kafka (new infrastructure); calling providers inside the transaction (holds locks during network I/O, duplicates on retry).

<a id="adr-005"></a>
## ADR-005 — Unified scoped role-assignment permission model

- **Decision:** `access_private` permissions → roles → assignments `(user, role, scope_type, scope_id)` with one checker `has_permission`. It replaces `store_staff`/`admin_users` role columns before the Stage 3 bundle is hosted, with compatibility views. Details: [03b §A](03b_ARCHITECTURE_CONFLICTS.md).
- **Evidence:** Medusa `rbac_role_assignment` scope fields; Saleor groups + channel restriction; Vendure Role × channels (02 §4).
- **Alternatives:** keep two tables + two checkers (MY-004 persists); JWT custom claims (stale after revocation).

<a id="adr-006"></a>
## ADR-006 — Variant-level inventory only, default variant for no-option products

- **Decision:**
  - authoritative stock per (store offer, variant);
  - reservations table;
  - append-only movements;
  - no product-level stock column.
- **Evidence:** all three open-source engines key stock on variant; Medusa creates a default variant (02 §3).
- **Alternatives:** product + variant dual model (today's 011); seller-pooled stock.
- **Owner:** evaluation requested by owner; approval pending (OD-04).

<a id="adr-007"></a>
## ADR-007 — One order per store per checkout

- **Decision:** a customer checkout produces one order per store (MYOON's cart already groups by store; `orders.store_id` is single). Customer-facing grouping uses a `checkout_group_id` if multi-store checkout is enabled later. Order lines snapshot product, price, tax and commission.
- **Evidence:** Flipkart separates order, order item and shipment (F6); MYOON quotes are per store (VERIFIED, 010).
- **Alternatives:** one order with seller sub-orders (more complex refunds and status aggregation for no current need).

<a id="adr-008"></a>
## ADR-008 — Versioned commission policies with per-line snapshots

- **Decision:** policies, rules, and per-order-item snapshots, posted to the ledger on delivery. No rate is assumed; the engine fails closed without an approved policy. Details: [03b §C](03b_ARCHITECTURE_CONFLICTS.md).
- **Alternatives:** a rate column on `stores` (no history, no category rules); recomputing at settlement time (history changes when policy changes).

<a id="adr-009"></a>
## ADR-009 — Section-based seller application; retire `/apply` behind a flag

- **Decision:** application sections map 1:1 to Screens 2–6; submit freezes a revision; approval provisions the store in one transaction. Details: [03b §D](03b_ARCHITECTURE_CONFLICTS.md).
- **Alternatives:** keep the single-form 025 application (does not fit approved screens); create the store at registration (stores without review).

<a id="adr-010"></a>
## ADR-010 — Sensitive identifiers: tokenize or encrypt outside the DB key domain

- **Decision:**
  - Bank account numbers go to the payout provider's beneficiary store; MYOON keeps a reference + mask.
  - PAN is encrypted at the application level with the key held in Edge secrets (or tokenized via a KYC provider if one is chosen).
  - Duplicate checks use keyed hashes.
  - Never return full values to clients.
- **Evidence:** Vault decrypts for anyone with view access (S1-46), so it suits secrets for functions, not bulk PII columns; Shopify separates card vaulting for sensitive data (S1-11).
- **Alternatives:** plain columns + RLS (one leaked query exposes all); Vault for every row (operational coupling, broad decrypt access).
- **Final detail:** Stage 3.

<a id="adr-011"></a>
## ADR-011 — One private company-owned monorepo; three Supabase projects

- **Decision:** see [03c](03c_VERSION_CONTROL_AND_ENVIRONMENTS.md).
- **Evidence:** Supabase recommends a new project for staging and CI via GitHub Actions (S1-51).
- **Alternatives:** polyrepo per app (contract drift across repos); Supabase branching only (preview branches are data-less and per-PR; staging still needs persistence, S1-51).

<a id="adr-012"></a>
## ADR-012 — Realtime as change notification only

- **Decision:** Broadcast "entity X changed" (ids only) to authorised channels; clients refetch through RPC. Rider live location is a dedicated broadcast channel per active order.
- **Alternatives:** Postgres Changes streaming full rows (PII in payloads, RLS coupling, connection quotas 500 on Pro, S1-43).

<a id="adr-013"></a>
## ADR-013 — Search stays in Postgres until a trigger is hit

- **Decision:** keep `search_catalog` (FTS/trigram). Move to a dedicated engine only when p95 search > 300 ms on the read replica, catalog > ~200k offers, or relevance needs (typo tolerance, synonyms at scale) exceed Postgres.
- **Alternatives:** an external engine now (cost, sync complexity).

<a id="adr-014"></a>
## ADR-014 — Admin Panel as a separate SPA with no elevated keys

- **Decision:**
  - separate origin;
  - same Supabase Auth;
  - all actions via `admin_*` RPCs requiring platform roles + aal2;
  - strict CSP;
  - no secret key in the bundle.
- **Alternatives:** admin routes inside the Seller Portal (shared session, larger attack surface); admin backend using the service key (bypasses RLS and all module checks).
