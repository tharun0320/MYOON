# 01 — MYOON Current State (Stage 0 audit)

Audit date: **19 November 2026**. Method: read-only file inspection of `C:\Users\Tharun\MYOON`, plus three **read-only metadata** calls to the hosted development Supabase project (`list_migrations`, `list_tables`, `get_advisors security`). No SQL was run, no rows were read, nothing was changed. No secret values were opened or copied; config files containing keys were listed by name only.

Every claim below is **VERIFIED** (file or hosted metadata seen today) unless labelled otherwise.

---

## 1. Repository structure

```
MYOON/                      npm workspace root (NOT a git repository)
├─ customer_app/            Flutter app — its own git repo (HEAD a9e6e31, 457 uncommitted working-tree entries)
│  ├─ lib/                  features/* with domain / data / presentation layers
│  ├─ supabase/
│  │  ├─ migrations/        9 files = exactly what hosted dev has applied
│  │  ├─ proposals/         001–023 SQL (+ one hosted fixture-data script)
│  │  ├─ deployments/orders_stage3_v1/   packaged bundle of 011–020 (+ rollback, SHA256SUMS)
│  │  ├─ tests/             86 local-only SQL / PowerShell test files
│  │  ├─ seed/, fixtures/   dev-only and local-only data
│  ├─ scripts/payments/     local Node Cashfree harness + mock server
│  ├─ infra/local-postgres/ local Postgres test infrastructure
│  ├─ config/               supabase.dev.local.json, email_e2e.local.json (git-ignored, secrets — not opened)
│  └─ docs/, docs/ai/       ~140 feature/backend reports, handoff, decisions, feature status
├─ seller_portal/           React 19 + TS + Vite — 202 src files, 23 Playwright specs
├─ packages/contracts/      @myoon/contracts — zod domain schemas + seller RPC catalog
├─ admin_panel/             empty
├─ rider_app/               empty
├─ infrastructure/          empty
├─ docs/                    seller S-stage docs, S0 report, seller-platform-research/, design previews
├─ security-research/       01–15 security review (17 Nov)
└─ tnbc/                    unrelated PDF-rendering project — out of scope
```

Root `package.json` workspaces: `packages/contracts`, `seller_portal`. Flutter is outside the npm workspace.

---

## 2. Hosted environment

| Item | Value | Evidence |
|---|---|---|
| Project | `wearnow-customer-dev` (ref `lwjkngivfhgkliqiucwv`), region ap-south-1, Free plan | `customer_app/docs/ai/AI_HANDOFF.md` (29 Oct) |
| Role | **Development only.** No staging or production project exists | Same; no other project referenced anywhere |
| Data | 4 auth users, 6 stores, 12 products, 13 variants, 5 carts, 5 addresses, 6 quotes — dev/test data | `list_tables` row estimates |
| Storage | 1 bucket, 2 objects (fixture product images) | `list_tables` |
| Advisors (security) | 8 × INFO *RLS enabled, no policy* (`cart_private.requests`, `checkout_private.dependency_revisions`, `hsn_rate_rules`, `product_tax_classifications`, `store_delivery_policies`, `store_delivery_zones`, `store_serviceable_pincodes`, `store_tax_profiles`); 1 × WARN *leaked password protection disabled* | `get_advisors` today |

The 8 INFO items are **INFERRED intentional**: those tables are read only through SECURITY DEFINER functions, so "RLS on, no policy" = deny-all to clients. Stage 3 will confirm grants per table.

### 2.1 Applied migrations (hosted = `customer_app/supabase/migrations/`)

| Version | Name | Proposal | Adds |
|---|---|---|---|
| 20261029172036 | create_profiles | 001 | `profiles`, signup trigger |
| 20261104060738 | home_catalog | 002 | `categories`, `stores`, `store_hours`, `store_hour_exceptions`, `products`, `product_offers`, `reviews`, `banners`, `get_home` |
| 20261105085901 | store_hours_exception_fix | 003 | `store_open_state` fix |
| 20261105183422 | search_catalog | 004 | `search_catalog`, `search_suggestions` |
| 20261106053715 | search_stores | 005 | `search_stores` (PostGIS) |
| 20261106175528 | product_details | 006 | `product_images`, `product_variants`, `offer_variant_stock`, `product_size_guides`, `get_product_details`, `get_product_reviews` |
| 20261107071409 | cart | 008 | `customer_carts`, `cart_lines`, `cart_private.requests` (idempotency journal), `cart_get/mutate/validate/merge_guest` |
| 20261107135333 | customer_addresses | 009 | `customer_addresses`, `address_list/save/delete/set_default` |
| 20261109122703 | checkout_quotes | 010 | delivery policies/zones/pincodes, `store_tax_profiles`, `hsn_rate_rules`, `product_tax_classifications`, `checkout_quotes(+_lines)`, `checkout_private.dependency_revisions`, `checkout_quote`, `checkout_quote_status`, GSTIN validator |

Patterns already in use (good, reusable): private schemas per domain (`cart_private`, `address_private`, `checkout_private`), SECURITY DEFINER RPCs with fixed `search_path` (22 definer functions across 4 files; `search_path` set in all 9 files), per-owner advisory/row locking (`*_private.lock_owner`), request-fingerprint idempotency, integer paise money, dependency revision counters to invalidate quotes.

### 2.2 Not applied

| Proposal(s) | State | Notes |
|---|---|---|
| 007 review helpful votes | SQL, local tested, not applied | Low priority |
| 011–020 Orders (COD orders, history, cancellation, seller fulfilment, dispatch, rider acceptance, fallback/notifications, verified handover, verified delivery/COD, hardening) | SQL, local tested; **packaged** as `orders_stage3_v1` (288 KB, 15 public + 15 private tables, 35 public + 58 private functions). Manifest status: *PROPOSED — NOT APPROVED FOR HOSTED DEPLOYMENT*; hosted on HOLD (PostgREST 14.18 compatibility) | `deployments/orders_stage3_v1/manifest.json`; `MYOON_STAGE3_RELEASE_ACCEPTANCE.md` |
| 021–022 Online payments (Cashfree) | SQL, local tested (555 assertions reported) | External sandbox NO-GO pending owner |
| 023 Customer order details | SQL, local only | |
| 024–030 (S0: orders privilege hardening, seller roles & onboarding, store config, product ownership/moderation, media, seller order read models, admin foundation) | **Prose only** — no SQL file exists | `docs/MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md` §7 |
| 031–038 (deadlines, returns, invoices/credit notes, finance/ledger/payouts/bank, documents & agreements, category attributes, platform plumbing, rollups) | **Prose only** | `docs/seller-platform-research/06_Database_Architecture.md` |

---

## 3. Applications

### 3.1 Customer App (Flutter) — **substantially live on dev for browse → cart → quote**

Feature-flagged repositories (`--dart-define`), each with a Supabase and a preview/unavailable implementation:

| Area | Backend state | Flag |
|---|---|---|
| Auth (email, Google, phone OTP) | Supabase Auth email **live on dev**; Google configured per owner, full matrix incomplete; phone OTP is a **debug simulation**, no SMS provider | — |
| Profile | Live (`profiles`) | — |
| Home, Categories, Search, Nearby, Store Details | Live RPCs | `MYOON_HOME_BACKEND`, `MYOON_SEARCH_BACKEND` |
| Product Details | Live (006) | `MYOON_PRODUCT_BACKEND` |
| Cart | Live (008), phone-accepted on dev | `MYOON_CART_BACKEND` (default false) |
| Addresses | Live (009), phone-accepted on dev | `MYOON_ADDRESS_BACKEND` |
| Checkout quote | Live (010), GST + delivery coverage | `MYOON_CHECKOUT_QUOTE_BACKEND` |
| Orders | Repository written (`stage3_orders_repository.dart`), backend not hosted; **Place Order disabled** | `MYOON_ORDERS_BACKEND` (off) |
| Payments | Cashfree SDK installed, local harness only | — |
| Wishlist, Notifications, Stylist | Memory / local only | — |

Tests (from latest handoff, 12 Nov — not re-run today): 1,345 Flutter tests passing, analyzer clean.

### 3.2 Seller Portal (React) — **frontend complete for S1 scope, zero live backend**

- Stack: React 19.3, react-router 8.5, TanStack Query 5, react-hook-form 7 + zod 4, Vite, Vitest, Playwright + axe.
- Routes: `/sign-in`, `/register`, `/apply`, `/apply/status`, `/onboarding/{business,store,location,bank,review}` (Screens 2–6 approved), `/select-store`, `/accept-invite`, `/s/:storeId/{dashboard, products, inventory, orders, store, store/hours, team}`.
- Data access: 15 repository ports (`src/app/repositories.ts`). `bootstrap.ts` returns **fixture** implementations only in `--mode fixtures`; every other build returns *not-configured* repositories that refuse. No Supabase client is wired. (Matches memory note *seller-fixture-isolation* and finding MY-005.)
- Screen 7 not started (per owner memory).

### 3.3 Shared contracts (`packages/contracts`)

- zod schemas for catalog, inventory, money, orders, product management, roles, seller application, seller orders, store, team, dashboard.
- `SELLER_RPC_CATALOG` labels every seller RPC by stage: `hosted_dev`, `local_proposal_on_hold` (011–018 order RPCs), `proposed_s0` (025–029 RPCs). Good practice: contract states its own deployment truth.
- GSTIN check-digit logic mirrors the deployed `checkout_private.validate_gstin`.

### 3.4 Delivery Partner App, Admin Panel, Infrastructure

Empty folders. Rider and admin **database** functions exist only inside the unapplied Stage 3 bundle (`rider_*`, `admin_list_dispatch_escalations`, etc.).

---

## 4. Classification summary

| Class | Items |
|---|---|
| **Live backend (dev only)** | Auth email, profiles, catalog/home/search/stores, product details, cart, addresses, checkout quotes |
| **Backend written + tested locally, not hosted** | Orders 011–020, payments 021–022, order details 023, review votes 007 |
| **Designed in prose only** | 024–038 (seller identity, onboarding, store config, catalog writes, media, seller reads, admin, returns, invoices, finance, documents, attributes, plumbing, rollups) |
| **Frontend with fixtures only** | Entire Seller Portal, incl. approved onboarding Screens 1–6 |
| **Frontend with memory/simulation only** | Customer wishlist, notifications, stylist, phone OTP |
| **Nothing yet** | Rider app, admin panel, CI/CD, staging/prod environments, monitoring |

---

## 5. Findings (new in this audit)

Existing security findings **MY-001…MY-014** in [`security-research/11_Vulnerability_Findings.md`](../../security-research/11_Vulnerability_Findings.md) remain open and are not repeated. The items below are additional.

| ID | Finding | Evidence | Class | Proposed priority |
|---|---|---|---|---|
| CS-01 | **No version control for the root workspace** (`seller_portal`, `packages/contracts`, all `docs/`). Approved onboarding screens exist only as files on one disk plus manual backups | `git` absent at root; owner memory "no version control" | VERIFIED | P0 operational |
| CS-02 | **No CI/CD** anywhere (no `.github/`, no pipeline). Customer app has 457 uncommitted entries | Directory listing, `git status` count | VERIFIED | P0 before any production |
| CS-03 | **One environment only** — a Free-tier dev project. No staging/prod, so no PITR, no isolation of real data | Hosted metadata, handoff | VERIFIED | P0 before real sellers/customers |
| CS-04 | **Unapproved commercial rule in SQL**: `round(q.subtotal_paise * 0.10)` "standard 10% platform commission" | `customer_app/supabase/proposals/021_online_payments_foundation.sql:922` | VERIFIED | P1 — owner decision OD-01 |
| CS-05 | **Two stock representations**: product-level `product_offers.stock_quantity` (added by Stage 3) and variant-level `offer_variant_stock.stock_quantity` (hosted). Order creation branches between them | `proposals/011_atomic_order_creation.sql:84–114`; manifest `altersBaseline` | VERIFIED | P1 — resolve in Stage 5 |
| CS-06 | **Two membership models**: `public.store_staff` / `public.admin_users` (Stage 3, 011) vs seller roles & memberships proposed in 025 / contracts `roles.ts`. Must converge before either is hosted | `proposals/011_orders_foundation.sql:45,73`; contracts | VERIFIED conflict; resolution INFERRED to be 024/025 | P0 — Stage 2/3 |
| CS-07 | **Approved onboarding Screens 1–5 have no shared backend contract**. Their ports (`registration`, `taxIdentity`, `storeProfile`, `storeLocation`, `bankDetails`) exist only in `seller_portal/src/features/*/domain`; the contract RPC catalog has no bank/PAN/registration RPCs | `repositories.ts`; `packages/contracts/src/rpc/*` | VERIFIED | P1 — Stage 4 |
| CS-08 | **Duplicate proposal number**: `011_atomic_order_creation.sql` and `011_orders_foundation.sql`; numbering continues 024–038 in prose only. Ordering drift risk | `proposals/` listing | VERIFIED | P2 — one migration ledger |
| CS-09 | **Leaked-password protection disabled** on hosted Auth | Advisor WARN | VERIFIED | P1 before real users |
| CS-10 | `cart_private.requests` idempotency journal has no retention job (39 rows already) | Row estimate; Cart report "retention pending" | VERIFIED | P2 |
| CS-11 | Project name `wearnow-customer-dev` and Flutter identifiers predate the MYOON rebrand | Handoff, rebrand report ("identifiers unchanged") | VERIFIED | P3 — rename only with new prod project |
| CS-12 | REA prerequisite not met (Node 24.22.0 < 24.22.1) | `node --version` | VERIFIED | Tooling only |

---

## 6. Production-readiness blockers (Stage 0 view)

1. Version control + CI for every app (CS-01, CS-02).
2. Separate staging/production Supabase projects with backups/PITR (CS-03, MY-013).
3. One identity/membership model for seller staff, riders and admins (CS-06), then 024 privilege hardening (MY-003, MY-004).
4. Seller Portal live session + onboarding backend (CS-07, MY-005).
5. Orders hosted (Stage 3 bundle) after 024; payments after an approved provider sandbox run (MY-006–MY-008, MY-011).
6. Mobile release hardening: release signing, secure token storage, verified app links (MY-001, MY-002, MY-009).
7. Owner commercial/legal decisions (commission, fees, payout schedule, agreements) — see [20_OWNER_DECISIONS.md](20_OWNER_DECISIONS.md).

Diagram: [diagrams/00_current_state.mmd](diagrams/00_current_state.mmd).
