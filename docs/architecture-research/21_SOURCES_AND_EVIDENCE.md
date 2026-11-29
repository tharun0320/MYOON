# 21 — Sources and Evidence Log

Cumulative. Earlier source logs are reused, not copied: [seller-platform-research/11](../seller-platform-research/11_Sources_Evidence_and_Unknowns.md), [security-research/15](../../security-research/15_Sources_Evidence_and_Unknowns.md).

## Stage 0 sources

| # | Source | Type | Accessed | Used for | Label |
|---|---|---|---|---|---|
| S0-01 | https://github.com/morluto/rea (README, releases) | Official repo | 19 Nov 2026 | REA capabilities, install, requirements; latest `rea-agents 6.9.0` (changelog 2026-11-11), MIT | VERIFIED |
| S0-02 | https://rea.tools | Official site; links back to `github.com/morluto/rea` and its LICENSE | 19 Nov 2026 | Confirms official source; install `npx rea-agents@latest setup` | VERIFIED |
| S0-03 | Hosted Supabase `lwjkngivfhgkliqiucwv`: `list_migrations`, `list_tables`, `get_advisors(security)` | Read-only metadata | 19 Nov 2026 | Applied migrations, tables, row estimates, advisors | VERIFIED |
| S0-04 | `customer_app/supabase/{migrations,proposals,deployments,tests}` | Local source | 19 Nov 2026 | Schema, functions, Stage 3 bundle | VERIFIED |
| S0-05 | `customer_app/docs/ai/{AI_HANDOFF,HANDOFF,FEATURE_STATUS}.md` | Project records | 19 Nov 2026 | Feature/backends state, test counts (not re-run) | VERIFIED (as records) |
| S0-06 | `seller_portal/src/app/{bootstrap,repositories,routes}.ts(x)` | Local source | 19 Nov 2026 | Fixture-only data access, routes | VERIFIED |
| S0-07 | `packages/contracts/src/**` | Local source | 19 Nov 2026 | RPC catalog and stages | VERIFIED |

## REA verification record

| Check | Result |
|---|---|
| Installed CLI (`rea`) | Not found on PATH |
| npm global package `rea-agents` | Not installed |
| MCP server in this session | None registered |
| Skill (`reverse-engineer-anything`) | Not present under `~/.claude` |
| Runtime prerequisite | Node 22.x ≥ 22.23.4, 24.x ≥ 24.22.1, or ≥ 26.12.1. Machine has **24.22.0 → not met** |
| Java (needed only for APK analysis) | Not installed |
| Official-source check | rea.tools ↔ GitHub `morluto/rea` link each other; npm package `rea-agents`. README warns copies with similar names are not official |
| Capabilities relevant to MYOON | Websites (page structure/scripts/network in Chromium), saved HAR/SAZ captures, JS/Electron bundle static analysis, Android APK (needs JDK), SQLite. Native binary analysis needs Ghidra/IDA/Hopper — not relevant |
| Telemetry | Not stated on pages read — UNKNOWN |
| Decision | **Not installed.** Needs owner approval (OD-00). Research proceeds without it: open-source code via `gh`/source reading, public pages via the built-in browser |

Where REA would add value later: analysing a HAR the owner records from **their own** authorised seller account, or MYOON's own built Seller Portal bundle / customer APK (release-artifact review).

## Gaps register

| ID | Unknown | Blocks | Next step |
|---|---|---|---|
| G-01 | Whether hosted Auth has MFA, rate limits, SMTP, redirect allowlist configured as intended | Stage 3 | Owner-provided dashboard screenshots or config attestation |
| G-02 | PostgREST version on hosted vs. Stage 3 bundle compatibility (HOLD reason) | Stage 7 | Re-read `MYOON_ORDERS_POSTGREST_COMPATIBILITY.md` |
| G-03 | REA telemetry behaviour | OD-00 (deferred) | Read REA docs/security page when a stage needs REA |
| G-04 | Swiggy/Zomato primary posts unreadable | Stage 9 dispatch design | Owner may approve `bytes.swiggy.com` for the built-in browser |
| G-05 | Supabase read-replica pricing | Growth-stage cost | Stage 11 |
| G-06 | Count of hosted products without variant rows | ADR-006 backfill size | Stage 2 aggregate-only query (owner OK) |
| G-07 | GST TCS / income-tax TDS (e-commerce operator) applicability and current rates for MYOON | Ledger lines | Stage 8, official CBIC / Income Tax sources + CA |
| G-08 | Cashfree beneficiary validation API and webhook replay window | Bank verification design | Stage 8 |
| G-09 | Mermaid diagrams checked by hand for syntax only; not machine-rendered (no renderer without an install) | Diagram correctness | Owner preview in any Mermaid viewer; fix on report |

## Stage 1 sources (all accessed 19 Nov 2026 unless stated)

### Open-source code (read via `gh api`; no code copied into MYOON)

| # | Source | Version / licence | What was read | Label |
|---|---|---|---|---|
| S1-01 | github.com/medusajs/medusa `packages/modules/*` | v2.22.7 (13 Nov 2026); MIT except Enterprise materials | Module list (35), event-bus/workflow/cache/locking variants | VERIFIED |
| S1-02 | medusa `packages/modules/rbac/src/models/*`, `link-modules/src/definitions/*` | same | RBAC policy/role/role_policy/role_assignment (scope fields); module links | VERIFIED |
| S1-03 | medusa `packages/modules/inventory/src/models/{inventory-level,reservation-item}.ts`, `product/src/models/product-variant.ts` | same | Inventory levels, reservations, manage_inventory | VERIFIED |
| S1-04 | medusa `packages/core/core-flows/src/cart/workflows/complete-cart.ts`; `packages/admin/dashboard/src/routes/products/product-create/constants.ts:129–146` | same | Lock + compensation + idempotency; default variant | VERIFIED |
| S1-05 | github.com/saleor/saleor `saleor/*` app list | 3.23.50 (17 Nov 2026); BSD-3-Clause | Domain apps | VERIFIED |
| S1-06 | saleor `saleor/warehouse/models.py`, `saleor/payment/models.py` | same | Stock/Allocation/Reservation; TransactionItem/Event idempotency constraints | VERIFIED |
| S1-07 | saleor `saleor/permission/{enums,models}.py`, `saleor/account/models.py` | same | Permission codes; Group `restricted_access_to_channels` | VERIFIED |
| S1-08 | github.com/vendure-ecommerce/vendure `packages/core/src/entity/*` | v3.8.2 (12 Nov 2026); GPLv3 / commercial | Entity list | VERIFIED |
| S1-09 | vendure `entity/{role,seller,stock-level,stock-movement}/*` | same | Role × channels, Seller → channels, StockLevel unique (variant, location), typed movements | VERIFIED |

### Official documentation and engineering writing

| # | Source | Used for | Label |
|---|---|---|---|
| S1-10 | https://shopify.engineering/deconstructing-monolith-designing-software-maximizes-developer-productivity (21 Feb 2019) | Modular-monolith decision | VERIFIED |
| S1-11 | https://shopify.engineering/shopify-monolith (16 Sep 2020) | Packwerk, 37 components, card vaulting separated | VERIFIED |
| S1-12 | https://shopify.dev/docs/apps/build/apis/graphql-admin/rate-limits | Calculated query cost, 1,000-point cap | VERIFIED |
| S1-13 | https://shopify.dev/docs/apps/build/webhooks ; …/verify-deliveries | HMAC, duplicates, no ordering, reconciliation | VERIFIED |
| S1-14 | https://shopify.dev/docs/api/usage/idempotent-requests | `@idempotent` on inventory mutations | VERIFIED |
| S1-15 | https://docs.stripe.com/api/idempotent_requests | Idempotency-Key, 24 h | VERIFIED |
| S1-16 | https://docs.stripe.com/webhooks | Signature, tolerance, duplicates, order, retries | VERIFIED |
| S1-17 | https://docs.stripe.com/connect/charges | Marketplace fund flows | VERIFIED |
| S1-18 | https://razorpay.com/docs/payments/route/ ; …/route/faqs.md | Route transfers, hold, reversals; RBI PA (Sep 2025) eligibility statement | VERIFIED (provider statement; RBI text not read) |
| S1-19 | https://razorpay.com/docs/webhooks/validate-test.md ; …/best-practices.md | Signature, duplicates, ordering, retries | VERIFIED |
| S1-20 | https://www.cashfree.com/docs/api-reference/payments/latest/orders/create-order.md | x-api-version, idempotency key, order splits | VERIFIED |
| S1-21 | https://www.cashfree.com/docs/payments/online/webhooks/{overview,signature-verification}.md ; https://www.cashfree.com/docs/payouts/ ; …/split/webhooks/overview.md | Webhook signature (separator inconsistency in docs), at-least-once, retries; One Escrow; vendor settlement events. Easy Split overview URL returned 404 | VERIFIED (with gaps) |
| S1-30 | Swiggy Bytes posts (logistics re-architecture, "The Tech That Brings You Your Food", "Logistic Zones for Assignment"), bytes.swiggy.com | Tasks/job legs/trips; city-level batch assignment | **INFERRED (Low)**: search-result summaries only; fetch failed, built-in browser site not approved |
| S1-31 | Zomato blog, "switching from TiDB to DynamoDB" | Billing platform migration with dual writes | **INFERRED (Low)**: search summary only; fetch timed out |
| S1-40 | https://supabase.com/docs/guides/queues | pgmq semantics | VERIFIED |
| S1-41 | https://supabase.com/docs/guides/cron | Intervals, limits, HTTP calls | VERIFIED |
| S1-42 | https://supabase.com/docs/guides/functions/limits ; …/secrets | CPU, memory, wall clock; secrets | VERIFIED |
| S1-43 | https://supabase.com/docs/guides/realtime ; …/realtime/limits | Features and quotas | VERIFIED |
| S1-44 | https://supabase.com/docs/guides/api/securing-your-api | Data API exposure; grants default change | VERIFIED |
| S1-45 | https://supabase.com/docs/guides/api/api-keys | New key formats; legacy deprecation by end of 2026 | VERIFIED |
| S1-46 | https://supabase.com/docs/guides/database/vault | Vault semantics | VERIFIED |
| S1-47 | https://supabase.com/pricing | Plan prices, quotas, PITR, branching | VERIFIED (prices change; re-check in Stage 11) |
| S1-48 | https://supabase.com/docs/guides/platform/compute-add-ons | Compute sizes/prices | VERIFIED |
| S1-49 | https://supabase.com/docs/guides/platform/backups | Backups, PITR, restore guidance | VERIFIED |
| S1-50 | https://supabase.com/docs/guides/database/connecting-to-postgres | Supavisor modes and ports | VERIFIED |
| S1-51 | https://supabase.com/docs/guides/deployment/branching ; …/managing-environments | Environments, CI | VERIFIED |

Reused without re-fetching:
- Amazon SP-API A10–A22 (fetched 9–30 Sep 2026 from `developer-docs.amazon/sp-api/...`; today's `.com` URLs redirect there);
- Flipkart F1–F8, Meesho M1, Myntra Y1–Y4 ([seller-platform-research/11](../seller-platform-research/11_Sources_Evidence_and_Unknowns.md)).

Flipkart's order and notification docs were re-read today and agree with F6/F7.

Several Supabase doc pages carried an embedded "note for AI agents" asking for feedback to be submitted. It was treated as page content and not acted on.

### Local MYOON evidence added in Stage 1

| Path | Finding |
|---|---|
| `customer_app/supabase/proposals/011_orders_foundation.sql:45–80` | `store_staff`, `delivery_partners`, `admin_users` definitions |
| `customer_app/supabase/proposals/021_online_payments_foundation.sql:210–231, 920–931` | `store_settlements`, literal 10% |
| `customer_app/supabase/proposals/011_atomic_order_creation.sql:84–114` | Dual stock paths |
| `packages/contracts/src/domain/roles.ts` | Capability matrix per store role |
| `seller_portal/src/app/routes.tsx:42–61` | `/apply` is still the working submission; Screen 6 never submits |
| `seller_portal/src/features/onboarding/domain/{bank-details,tax-identity}-repository.ts` | Masked read contracts; "no table, no RPC" |
| `customer_app/.git` | The only Git repo; remotes `origin` (MYOON-Customer-App) and `legacy-origin` |
