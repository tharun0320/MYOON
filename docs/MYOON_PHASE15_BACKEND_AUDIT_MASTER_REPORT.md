# MYOON Phase 15 — Backend Audit Master Report

28 November 2026 · Read-only audit · **Awaiting owner approval before Phase 16.**

Detailed documents: `C:\Users\Tharun\MYOON_RESEARCH\phase15\` (00–18 plus generated appendices A1 tables, A2 functions). Nothing in MYOON was changed except this report: no source, contract, SQL, migration, database, deployment, payment or Git change.

## 1. Bottom line

**The customer and delivery backend is largely built; the seller backend is mostly not.**

- Of the **27** capabilities the Customer App and delivery flow rely on, **18** are deployed or locally implemented and tested.
- Of the **24** capabilities behind the Seller Portal's 32 views, only **3** are.
- What exists is high-quality SQL with real concurrency tests. It needs **targeted amendments, not a rewrite**.

Readiness is counted from an itemised inventory of 51 capabilities (doc 02). No percentages were assigned by judgement.

| Class | Count |
|---|---|
| A — deployed (9 migrations) | 10 |
| B — local, tested, ready (3 of them after listed amendments) | 10 |
| C — local, needs correction | 4 |
| D — proposed only | 11 |
| E — missing | 14 |
| F — deferred / owner decision | 2 |

## 2. Hosted Supabase (doc 01)

- **Why Phase 14 timed out:** the dev project is **hibernated** (Free plan, idle; no logs in 24 h). Its status still reads `ACTIVE_HEALTHY` on Postgres 17.11.0.003.
- **What could be verified:** no Edge Functions are deployed. Nothing was resumed or changed.
- **What could not:** migrations, PostgREST version, schemas and extensions. Their last known values are from 10 and 19 November.
- **The PostgREST 16.x gate:**
  - Supabase has announced PostgREST v14 for hosted projects, and no hosted v16 announcement was found. The gate may never clear on its own.
  - It is a **risk-acceptance choice, not a correctness blocker**. A server-side retry re-runs a rolled-back transaction, and MYOON's RPCs are idempotent.
  - Recommendation: accept 14.x (OD-15-02).

## 3. What can be reused (docs 02, 04)

- **Deployed:** profiles, home/catalog, store hours and exceptions, search, product details (including the size-guide read shape), cart, addresses, checkout quotes.
- **Ready locally (11 proposals, 011–023):**
  - COD order creation;
  - customer order history and cancellation;
  - seller confirm → pack → ready;
  - dispatch and rider assignment;
  - verified handover;
  - delivery and COD collection;
  - notification outbox;
  - customer order details.
- **Already packaged:** proposals 011–020 sit in a deployment bundle (`orders_stage3_v1`) whose hashes still match the source.
- **Tests:** about 90 local test files.
- **Quality checks:**
  - every `SECURITY DEFINER` function sets `search_path`;
  - RLS is on all 63 tables;
  - money is in integer paise;
  - order and payment status values agree across SQL, TypeScript and Flutter.

## 4. Seller screens (doc 03)

- **Connect with minimal change:** the order **actions** only. The portal's parameters already match the SQL. This needs the 013 fix and role checks first, and the order list and detail reads still need proposal 029.
- **Next easiest:** Store Settings. All its tables are deployed; only thin RPCs are missing.
- **Need new SQL from written proposals (025–029):** products, inventory, team, onboarding, dashboard.
- **Not yet designed:** analytics, support, payments.

## 5. Known defects and amendments (doc 05)

- **013 cancellation.**
  - A seller can `reject` a request, and can re-decide an **escalated** one.
  - Any staff role can review requests or cancel orders.
  - Fix: refuse seller `reject` server-side with a typed code; let MYOON (admin with `aal2`) resolve escalations.
  - An admin rejection lifts the fulfilment hold automatically, because the hold is derived from the request status. **No new order transition is needed.**
- **021 *and* 022 commission and settlement.**
  - The 10% commission appears **twice** (021:922, 022:491).
  - Seller net is calculated as `total − delivery fee − commission`, floored at zero.
  - A settlement row is created when payment is captured and is **never reversed** on cancellation or refund. COD orders get no row at all.
  - Fix: remove all seller-finance writes and keep finance fail-closed until the 13 policies are decided. Customer payments and refunds stay.
- **MY-003 (High).** Raw `SELECT` on the order tables exposes customer contact details to any staff member. Fix: serve reads through per-audience projections.
- **MY-004 (High).** Helpers ignore role, store status and MFA, at **10 function call sites plus 2 RLS policies** across 013–020. One of the call sites is a direct `store_staff` read that a helper swap would miss.
- **MY-008 (Medium, latent).** The refund cap uses a `FOR SHARE` lock. Today's writers happen to be serialised, but the fix is still needed before any new refund path.
- **Also found:**
  - reversed stock-lock order in cancellation;
  - the deployed GST rates (0/3/5/12/18/28%) are fixed by a CHECK constraint;
  - 14 helper functions are still executable by `PUBLIC`;
  - a test-only parameter sits in a production function.

## 6. Concurrency (doc 10) — the most important technical finding

- **What holds:** the safeguards Phase 14 identified are present for **product-level** stock:
  - guarded atomic decrements;
  - fixed row-lock order;
  - a genuine two-session last-unit test.
- **What the independent review found:** order creation, payment attempts and capture first lock **12 catalog, stock and store tables** in `SHARE ROW EXCLUSIVE` mode. As a result:
  - all order creation across the marketplace is **serialised**;
  - each order blocks seller and catalog writes while it runs.
- **Consequence:** this is correct and simple, but it is a global throughput limit. Every other writer of those tables must take the same locks in the same order, or deadlocks become possible. Cancellation already reverses the order.
- **What is missing:** **variant-level** stock (sizes) has no race test at all.
- **ADR-006 (proposed final):**
  - variant-only stock with a default variant;
  - a compare-and-set stock "set";
  - one shared lock helper;
  - an append-only movements ledger;
  - a choice between keeping the table locks for launch (**recommended**, with a throughput test) or moving to row locks only (OD-15-14).
- **Two-buyers-one-unit test:** specified as T1–T8.

## 7. Authorization (docs 08, 09)

**ADR-005 (proposed final):**
- Keep `store_staff` (owner/manager/staff) as the membership table.
- Seed the permission tables in the database from `packages/contracts/src/domain/roles.ts`, with a test that keeps the two identical.
- Use one checker, `seller_private.store_capability()` — the name the contract already documents. It reads role and store status **live on every call**, because Supabase only enforces session changes at refresh.
- Admins need a permission plus `aal2`.
- No JWT role claims.

The matrix reproduces the approved frontend rules exactly. One "member read" row is a proposal; admin permission names are proposals pending OD-08.

## 8. Payments (doc 11) — parallel track

**Primary source.** The RBI Master Direction on Payment Aggregators (updated 11 November 2026) was read directly, and it changes the earlier picture:
- A marketplace **can be a PA's merchant**, so online payments are **not** prohibited.
- ₹40 lakh appears in RBI's rules as a **simplified-KYC threshold**, and as the condition for paying **third parties (sellers) from escrow**. Razorpay Route's turnover rule applies that condition.
- COD may not pass through PA escrow.
- Refunds go back to the original payment method.

**Models compared:** split settlement, seller-as-sub-merchant (Cashfree Platform APIs), manual payouts (needs counsel), and COD-first.

**Questions are drafted for:** payment providers, legal counsel and the accountant. GST TCS and TDS are left to the accountant.

## 9. Admin Panel and cross-app (docs 12, 13)

- **Admin Panel:** `admin_panel/` is empty. The minimal first cut is application review, store approval and suspension, and the audit log. Moderation and cancellation escalation follow. The work reuses proposal 030's names and invents no roles.
- **Delivery Partner App:** `rider_app/` is empty, although its backend (015–020) is the most complete part of the system.
- **Also missing:** customer and seller notifications, per-store COD enablement, writes to delivery and tax policy, and rider and admin provisioning.
- **Cross-app map:** 16 workflows, each with what can be tested alone.

## 10. Effort (doc 15) — recalculated, not carried over

- **Backend, excluding UI, payments and support: 65–98 developer-days.** This is higher than Phase 14's 58–88 because the audit found work Phase 14 could not see (table-lock alignment, 10 authorization call sites plus 2 RLS policies, 5 missing operational capabilities).

| Milestone | Developer-days | Calendar (2 developers) |
|---|---|---|
| A. Functional internal testing (dev project, COD) | 65–99 | ≈ 9–13 weeks |
| B. Secure seller backend | + 32–50 | + 4–7 weeks |
| C. Commercial launch | + 49–76 | + 6–10 weeks, plus external approvals |

Eight parallel tracks are identified. The serialisation points are: the authorization checker first, and a single owner for edits to 011/013/021/022.

## 11. Independent verification (doc 18)

**How it was reviewed:** a separate AI agent read the actual SQL and source under a read-only brief.
- It **confirmed** most findings.
- It **refuted** one count.
- It **added** the table-lock, lock-order, missing-call-site, missing-dependency and GST-rate findings. All were re-verified against the source and folded in.
- It also reduced MY-008 to Medium (latent).

**Limits:**
- It is not a human reviewer.
- It wrote one stray temp file outside MYOON, which I deleted.
- It ran no tests.

## 12. Decisions needed (doc 16)

15 new decisions; the 40 policy decisions and earlier open items are preserved. Most urgent:

| ID | Decision |
|---|---|
| OD-15-01 | Read-only wake of the dev project |
| OD-15-02 | PostgREST gate |
| OD-15-03 / 04 | Approve ADR-005 and ADR-006 |
| OD-15-07 | Fail-closed finance |
| OD-15-14 | Keep the table locks for launch, or move to row locks |
| OD-15-10 | COD-first launch or online payments at launch |

## 13. Recommended Phase 16 (needs approval)

1. Amend 011/013/021/022 per doc 05, add ADR-005's checker, and rebuild the bundle as `orders_stage3_v2`, with the new variant and authorization tests.
2. Then write 025 and 030 (onboarding, team, admin decisions), 026, 027/028 and 029 in that dependency order. Each is tested against the existing Zod contracts.

Hosting happens only after OD-15-01/02 and a fresh read-only preflight.

---

**STOP. Waiting for owner approval before Phase 16.**
