# 10 — MIOON Implementation Roadmap

## 0. Where the project stands (17 Nov 2026)

| Track | State | Evidence |
|---|---|---|
| Seller portal UI | Stages S1A and S1B1–S1B4B2 built with fixtures: auth, onboarding (seven screens, six approved), dashboard, products, inventory, orders, store, team | D4; project memory; `docs/MYOON_SELLER_S1*` |
| Database for sellers | Designed (S0 proposals 024–030), not written | D1 §7 |
| Orders bundle | Local only, on HOLD for hosted PostgREST 16.x | D1 §6.1 |
| Version control | **None** | Project memory |
| Onboarding screen 7 | Not started | Project memory |

The six phases below **map onto** the S0 stages (S1–S8), and do not replace them. Effort is in **developer-weeks** for one experienced full-stack developer, including tests. Treat it as ±50%.

## 1. Prerequisites (before Phase 1 backend work)

| # | Item | Why | Effort |
|---|---|---|---|
| P0.1 | Put the monorepo under git, private remote, branch protection | No rollback, review or CI without it | 0.5 |
| P0.2 | Back up `docs/`, `seller_portal/`, `customer_app/supabase/` before the first commit | Project rule: back up before editing | — |
| P0.3 | CI for `seller_portal verify` + e2e | Already scripted; just needs a runner | 0.5 |
| P0.4 | Local Supabase with `orders_stage3_v1` + 023 applied | S0 S3 dependency | 0.5 |
| P0.5 | Owner decisions: commission policy, accept-by window, return window, non-GST sellers, payout day | Drive schema defaults | — |
| P0.6 | Book CA and lawyer review for file 07 §2 items | Phase 4 blocks on it; long lead time | — |

## 2. Phases

### Phase 1 — Core seller experience (S0 stages S3, S6 partial)

| Aspect | Content |
|---|---|
| Deliverables | Finish onboarding screen 7 (status); real sign-up and OTP; seller applications; GST and bank verification; documents; agreements; store profile; team invitations; dashboard with live counts; notifications feed |
| Dependencies | P0.1–P0.5 |
| Database | 024, 025, 026 (S0); 035 documents and agreements; 037 platform plumbing; bank account table from 034 (only that table) |
| API contracts | `seller_context`, `seller_application_save/submit/withdraw`, `seller_document_register/list`, `seller_bank_account_set`, `seller_agreement_accept`, `seller_staff_*`, `seller_store_get/profile_update/hours_replace`, `seller_dashboard_summary`, `seller_notifications_list/mark_read` |
| Frontend | Supabase adapters for auth, onboarding, stores, team, dashboard repositories; `DocumentUploadField`, `BankVerificationStatus`, `NotificationBell`, application status screen |
| Edge cases | OTP never arrives; GSTIN valid but cancelled; bank name mismatch; applicant abandons and returns days later; invite sent to someone already in another store; owner leaves |
| Security | OTP rate limit + CAPTCHA; owner MFA; private documents bucket; bank masked + 72 h payout hold rule recorded (enforced in Phase 4); RLS tests per role |
| Testing / acceptance | A new boutique can register, submit, be approved by an admin (S2 admin UI), invite a staff member who signs in and sees only permitted menus. pgTAP: every RPC denies a non-member. e2e at 360 px passes. axe clean |
| Effort | 6–8 |
| Business value | Sellers can actually join. Nothing else matters until this works |

### Phase 2 — Catalog (S0 stages S4, S5)

| Aspect | Content |
|---|---|
| Deliverables | Categories with attribute schemas; product drafts; "already on MYOON?" search; variants; images with verification; price and MRP rules; submit for review; moderation queue in admin; change requests for approved products; stock set/adjust with ledger |
| Dependencies | Phase 1; S2 admin UI shell |
| Database | 027, 028 (S0); 036 categories |
| API contracts | `seller_catalog_match_search`, `seller_product_create_draft/update_draft/submit`, `seller_variant_upsert/remove`, `seller_media_register_upload/list/reorder/remove`, `seller_offer_set_price/set_active`, `seller_stock_set/adjust`, `seller_products_list/get`; admin `admin_products_review_queue/decide` |
| Frontend | `CategoryPicker`, `AttributeForm`, `VariantGrid`, `CatalogMatchSearch`; wire existing Product editor, Images editor, Stock and Price modals to adapters |
| Edge cases | Seller edits a product while it is in review; image upload interrupted; two staff edit stock (CAS → `STALE_VALUE`); price above MRP; product rejected → fix → resubmit; category changed after variants exist |
| Security | Upload verification function; only moderation RPCs set `products.is_active`; seller cannot edit platform-owned products |
| Testing / acceptance | A seller lists a saree with 4 sizes and 5 photos, it is approved, appears in the customer app, and stock edits from two browsers produce exactly one success |
| Effort | 6–8 |
| Business value | Sellers have something to sell; customers see local inventory |

### Phase 3 — Orders (S0 stages S6, S7)

| Aspect | Content |
|---|---|
| Deliverables | Seller order queues with deadlines; confirm / reject / pack / ready; auto-cancel sweeper; invoices; handover labels; cancellations; **returns** (request, approve, pickup, inspect, refund); RTO back to boutique; push and Realtime nudges |
| Dependencies | Phase 2; orders bundle applied in the target environment (hosted needs PostgREST 16.x) |
| Database | 029 (S0); 031 deadlines; 032 returns; 033 invoices |
| API contracts | `seller_orders_list` (queues), `seller_order_details`, `seller_order_confirm/reject/pack/ready`, `seller_invoice_get`, `seller_returns_list/decide/inspect`; customer `return_request_create`; system `sweep_missed_acceptance` |
| Frontend | `DeadlineChip`, `PendingActionsList`, `ReturnRequestCard`, `ReturnInspectionDialog`, `InvoicePrintView`; wire Order list/detail, Handover panel |
| Edge cases | Seller confirms one second after `accept_by` (sweeper wins or seller wins, never both: both lock the order row); store closes with orders pending; partial cancellation; return for one of two items; customer unreachable at delivery; invoice PDF job fails (order still proceeds, retried) |
| Security | Revoke staff `SELECT` on `orders` (S0 §7.6); PII only in active states; return photos private |
| Testing / acceptance | 50 concurrent orders across 5 stores flow end to end; sweeper cancels only overdue ones; invoice numbers contiguous per store; a returned item restocks and refunds |
| Effort | 8–10 |
| Business value | Customers get reliable fulfilment; MYOON can take real orders |

### Phase 4 — Financials

| Aspect | Content |
|---|---|
| Deliverables | Commission rules; ledger; earnings with hold; return reversals; TCS/TDS entries (as confirmed by CA); weekly payout batches via payouts provider; statements; CSV exports; disputes; platform fee invoices |
| Dependencies | Phase 3; **CA and lawyer sign-off**; Cashfree live mode; PITR enabled |
| Database | 034 finance; contract step removing the 10% literal |
| API contracts | `seller_settlement_statement`, `seller_payouts_list`, `seller_export_create/get`, `seller_dispute_create`; admin `admin_commission_rule_create`, `admin_payout_batch_build/submit`, `admin_dispute_decide` |
| Frontend | `SettlementStatement`, `PayoutBatchRow`, `ExportJobRow` |
| Edge cases | Return accepted after payout (negative balance carried forward); bank changed during a batch; payout fails at bank; rule change mid-month; rounding (always integer paise, rounding rule documented) |
| Security | Owner + MFA for statements; ledger append-only tests; payout only to verified account after hold |
| Testing / acceptance | Reconciliation: sum of ledger = sum of payouts + open balances, for a month of synthetic orders with returns; CA reviews sample statements |
| Effort | 8–12 |
| Business value | Sellers get paid correctly; MIOON is compliant |

### Phase 5 — Operations

| Aspect | Content |
|---|---|
| Deliverables | Performance scorecard (rollups); low-stock alerts; support tickets; notification preferences; compliance banners (expiring documents); admin tooling for sellers; role and permission refinements |
| Dependencies | Phases 1–3 (4 for finance views in admin) |
| Database | 030 (S0) completion; 038 rollups; support tables |
| API contracts | `seller_performance_get`, `seller_support_ticket_create/list`, `seller_notification_prefs_set`; admin queues |
| Frontend | `PerformanceScorecard`, `SupportTicketForm`, `NotificationPreferences` |
| Edge cases | New store with too few orders for a score; alert storms; ticket about another store |
| Security | Admin `aal2`; support notes never seller-visible |
| Testing / acceptance | Nightly rollup matches raw event counts; warnings shown before any penalty |
| Effort | 4–6 |
| Business value | Quality control and lower support cost |

### Phase 6 — Advanced

| Aspect | Content |
|---|---|
| Deliverables | Product insights; seller-funded promotions; CSV bulk upload; scheduled price changes; Hindi and Tamil UI; PWA install; optional public API for integrators |
| Dependencies | Phases 1–5; real demand from sellers |
| Database | Promotions, bulk job tables, insights rollups |
| API contracts | `seller_bulk_upload_create/get`, `seller_promotion_*`, `seller_insights_get` |
| Frontend | `BulkUploadWizard`, `PromotionEditor`, `ProductInsightsChart` |
| Edge cases | Bulk file with partial errors; promotion overlapping another; price below cost |
| Security | Bulk files scanned and row-validated; if public API: OAuth scopes, signed webhooks |
| Testing / acceptance | Per feature |
| Effort | 8+ (feature by feature) |
| Business value | Growth for established sellers |

## 3. Sequence that minimises rework

```mermaid
gantt
  dateFormat YYYY-MM-DD
  title Suggested order (durations in weeks, indicative)
  section Prerequisites
  Git, CI, local stack, owner decisions :p0, 2026-11-24, 2w
  section Phase 1
  Proposals 024-026, 035, 037 + adapters :p1, after p0, 7w
  Admin UI shell (S2) in parallel :p1b, after p0, 4w
  section Phase 2
  Proposals 027-028, 036 + catalog wiring :p2, after p1, 7w
  section Phase 3
  Proposals 029, 031-033 + order wiring :p3, after p2, 9w
  section Phase 4
  CA and legal review (start early) :crit, legal, after p0, 10w
  Proposal 034 + payouts :p4, after p3, 10w
  section Phase 5
  Rollups, support, scorecard :p5, after p4, 5w
```

Ordering principles:

1. **Platform plumbing (037) before any feature that has a side effect.** Outbox, idempotency and flags are used by every later proposal; adding them later means rewriting engines.
2. **Categories (036) before product drafts go live.** Retro-fitting attribute validation onto existing products means data clean-up.
3. **Deadlines (031) in the same proposal that adds the store-open check**: both rewrite order creation.
4. **Invoices (033) before money (034)**: settlement lines refer to invoiced amounts.
5. **Legal review starts at the beginning**, not in Phase 4; it has the longest lead time.
6. **Hosted deployment waits for the orders bundle** (PostgREST 16.x). Phases 1–2 can be fully built and tested locally meanwhile; S0 already notes this (D1 §6.3).

## 4. Phase totals

| Phase | Effort (dev-weeks) | Cumulative |
|---|---|---|
| Prerequisites | 1.5 | 1.5 |
| 1 Core | 6–8 | 8–10 |
| 2 Catalog | 6–8 | 14–18 |
| 3 Orders | 8–10 | 22–28 |
| 4 Financials | 8–12 | 30–40 |
| 5 Operations | 4–6 | 34–46 |
| 6 Advanced | 8+ | 42+ |

A soft launch with a handful of boutiques is possible after Phase 3, if payouts are handled manually by the owner for the first weeks against the ledger's reports. That shortcut is safe only if the ledger (034) exists, so in practice the soft launch uses a minimal 034 with manual payout submission.
