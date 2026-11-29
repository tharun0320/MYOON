# MYOON Seller Portal — Phase 9: Payments and Settlements

**Date:** 2026-11-25  
**Status:** **IMPLEMENTED & VERIFIED — FRONTEND-ONLY FIXTURE MILESTONE (AWAITING OWNER VISUAL APPROVAL)**  
**Scope Notice:** Codebase inspection of `@myoon/contracts`, `seller_portal`, `customer_app/supabase/migrations`, `customer_app/supabase/proposals/001–023`, and Stage S0 architecture documentation (`Proposals 024–030`) established that **no seller-facing finance contracts, transaction-ledger RPCs, batch settlement statements, store-scoped payout bank repositories, or finance-specific role capabilities exist today**. Following explicit owner approval, Phase 9 Payments & Settlements was implemented strictly inside `seller_portal/src/features/payments/` and `seller_portal/src/fixtures/payments.ts` using isolated synthetic fixture records, **Option A** (`Pending MYOON policy` for all unapproved deductions/net fields, never inventing rates or duplicating the unapproved `10%` SQL placeholder in `021`/`022`), and **Model B** strict Owner-only permissions. **`@myoon/contracts`, hosted Supabase, SQL proposals `001–023`, `customer_app`, `admin_panel`, and `MYOON_RESEARCH` remain untouched (`0` modifications).**

---

## 1. Existing Finance, Payment & Settlement Architecture Audit

### 1.1 Capability Classification Matrix

| Area / Object | Classification | Verified State in Codebase & SQL | Gaps for Phase 9 (`Payments & settlements`) |
|---|---|---|---|
| **Hosted Supabase Migrations** (`customer_app/supabase/migrations/20261029*`–`20261109*`) | **Deployed** (`001`–`010`) | Covers `profiles`, catalog, search, product details, `cart`, `customer_addresses`, and `checkout_quotes`. | Zero `orders`, `order_payments`, `payment_attempts`, `payment_refunds`, or `store_settlements` tables exist on hosted Supabase. |
| **Order Payments** (`public.order_payments` in `011_orders_foundation.sql`, `019_verified_delivery_cod.sql`, `021_online_payments_foundation.sql`) | **Local SQL on hold** | `payment_method` ∈ `'cash_on_delivery' | 'online_upi' | 'online_card' | 'online_netbanking' | 'online_wallet' | 'online_generic'`; `payment_status` ∈ `'pending_collection' | 'collected' | 'voided' | 'reconciled' | 'refund_pending' | 'refunded'`; `amount_paise`, `collected_at`, `collected_by_partner_id`, `reconciled_at`, `reconciled_by`, `reconciliation_reference`. `complete_cod_delivery` writes `'collected'` COD receipts. | No RPC moves COD payments from `'collected'` to `'reconciled'`. No seller settlement attribution exists for COD orders (`create_cod_order` in `021:978-1124` creates zero `store_settlements` rows). |
| **Online Payment Attempts** (`public.payment_attempts` in `021:60-111`, `022:16-33`) | **Local SQL on hold (Customer-only)** | Tracks `razorpay`, `cashfree`, and `mock_gateway` checkout reservations (`12m` TTL), `payment_session_id`, and `payment_instrument`. RLS: `auth.uid() = user_id` (`payment_attempts_select_own`). | Appropriate customer checkout isolation; zero seller visibility (and failed pre-order checkout attempts should not leak to sellers). |
| **Cancellation & Failsafe Refunds** (`public.payment_refunds` in `021:185-205`, `022:37-75`) | **Local SQL on hold (Customer-only)** | `status` ∈ `'pending' | 'processing' | 'processed' | 'failed'`; cumulative refund trigger checks `<= amount_paise`. Enqueued by `apply_order_cancellation` (`021:1177-1186`) or stock-exhaustion compensation (`021:799-803`). RLS: `auth.uid() = user_id` + `payment_refunds_list()`. | Zero seller read RPCs exist for refund amount, provider refund reference, or gateway status on cancelled/refunded orders. |
| **Private Store Settlements** (`orders_private.store_settlements` in `021:210-224`, `256`, `275`) | **Local SQL on hold (Locked private table)** | Columns: `id`, `order_id` (`unique`), `store_id`, `gross_order_paise`, `delivery_fee_paise`, `platform_commission_paise`, `net_boutique_payout_paise`, `settlement_status` ∈ `'unsettled' | 'queued_for_transfer' | 'transferred' | 'clawed_back' | 'disputed'`, `gateway_transfer_id`, `transferred_at`. `REVOKE ALL` from `public, anon, authenticated`. | Zero RLS policies, zero seller/admin RPCs, 1:1 order-only granularity (no batch payout statements), no statutory tax/processing fee columns, and hard-coded `0.10` commission (see §1.2). |
| **Stage S0 Seller RPC Plan** (`Proposals 024–030`, [MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md](file:///C:/Users/Tharun/MYOON/docs/MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md)) | **Proposed architecture** | Proposals `025–029` cover onboarding, team, store settings, catalog, inventory, and `seller_orders_list` / `seller_order_details` / `seller_dashboard_summary`. Line `259` explicitly notes *"Seller payout view is a later phase"*. | Zero finance, transaction ledger, or settlement RPCs planned in `024–030`. Requires a dedicated future SQL proposal (e.g. **Proposal 032**). |
| **Shared Contracts (`@myoon/contracts`)** ([orders.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/domain/orders.ts), [seller-orders.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/domain/seller-orders.ts), [dashboard.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/domain/dashboard.ts), [money.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/domain/money.ts)) | **Order & Overview contracts only** | Integer `Paise` brand + `formatPaise` ([money.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/domain/money.ts)); `SellerOrderDetail` payment snapshot & GST `totals`; `SellerDashboardSummary.orders.deliveredRevenuePaise` (gross delivered total, gated by `dashboard.view_revenue`). | Zero transaction ledger, deduction breakdown, settlement batch, or store-scoped bank payout contracts exist in `packages/contracts`. |
| **Seller Portal Bank Details** ([bank-details-repository.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/domain/bank-details-repository.ts), [BankPayoutsPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/BankPayoutsPage.tsx), [bank-details.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/fixtures/bank-details.ts)) | **Proposed onboarding port (Fixture-simulated)** | `BankDetailsRepository` (`get`, `save`) returns only `accountHolderName`, `maskedAccountNumber` (`•••• 3456`), and `ifsc`. Fixture accepts only `ZZZZ0...` IFSC and `000000...` account prefix in per-user in-memory `Map` (never `localStorage`, `sessionStorage`, or URLs). | Strictly **applicant/user-scoped** for Onboarding Screen 5 (`/onboarding/bank`), empty on tab reload for approved stores, not store-scoped (`storeId`), and lacks verification state/history. |
| **Financial Permissions** ([roles.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/domain/roles.ts)) | **Revenue view only; finance missing** | `SELLER_CAPABILITIES` defines `dashboard.view_revenue` (`owner` and `manager`; `staff` excluded; retained on `suspended` stores; **not** blocked on `draft`/`pending` stores in `PRE_APPROVAL_BLOCKED`). | No `finance.view`, `settlements.view`, or `finance.view_bank` capability exists. Needs explicit owner approval before granting access to `Manager` vs restricting to `Owner` (and blocking `draft`/`pending` stores). |

### 1.2 Hard-Coded `10%` Commission & Settlement Bugs Documented for Future Correction (§8)

Inspection of local SQL proposals and Stage S0 documentation revealed five backend financial defects that **must NOT be propagated into `seller_portal`**:

1. **Unapproved Hard-Coded `10%` Commission in `021_online_payments_foundation.sql` (line `922`)**:
   - `v_commission := round(q.subtotal_paise * 0.10)::bigint; -- standard 10% platform commission`
   - Must be replaced by an owner-approved, versioned commission schedule before hosted deployment.
2. **Duplicated Unapproved `10%` Commission in `022_online_payments_cashfree_hardening.sql` (line `491`)**:
   - `v_commission := round(q.subtotal_paise * 0.10)::bigint; -- standard 10% platform commission`
   - Must likewise be removed/parameterized when commission policies are approved.
3. **S0 Architecture Note ([MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md](file:///C:/Users/Tharun/MYOON/docs/MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md), line `259`)**:
   - References `settlements (10% commission)` — flagged as an unapproved assumption from Proposal `021`.
4. **Online Order Cancellation vs Settlement Desync (`021_online_payments_foundation.sql`, lines `926–932` vs `1132–1243`)**:
   - `reconcile_captured_payment` inserts an `'unsettled'` `orders_private.store_settlements` row immediately when an online order is created in `'placed'` status, **before delivery**, and `apply_order_cancellation` neither voids nor creates a reversal/clawback entry on `orders_private.store_settlements` when that order is cancelled and `payment_refunds` is queued!
5. **COD Settlement Omission (`021:978–1124` & `019_verified_delivery_cod.sql`)**:
   - `create_cod_order` and `complete_cod_delivery` do not create or reconcile `store_settlements` obligations for COD-collected rider funds or platform-collected COD remittance.

### 1.3 Onboarding Bank Information & Storage Safety Audit

- In [BankPayoutsPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/BankPayoutsPage.tsx) and [bank-details.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/fixtures/bank-details.ts), the seller portal enforces crucial security invariants: full account numbers are never returned by `get()`, never stored in React Query cache or `sessionStorage`/`localStorage`/URLs, and error messages never echo the typed account number.
- Because `BankDetailsRepository` is currently keyed by `currentUserId()` inside onboarding memory (lost on reload), Phase 9 must **not** fabricate live store payout accounts or imply bank verification exists; instead, a proposed read-only store-scoped fixture bank summary (`•••• 3456`, synthetic `ZZZZ0000001`, flagged `"Synthetic onboarding sample"` / `"Unverified placeholder"`) keeps the exact masking rules intact without allowing live edits or verification claims.

### 1.4 Recorded Pre-Edit Test Baseline (2026-11-25)

Recorded directly prior to Phase 9 design planning with **zero Phase 8 or Phase 9 application/contract code modifications**:

| Check | Pre-Edit Baseline Result | Notes |
|---|---|---|
| `@myoon/contracts` `npm run verify` | **`111/111` passed** (`10` files, `0` TS errors) | Verified cleanly on 2026-11-25. |
| `seller_portal` `npm run typecheck` | **Passed** (`0` errors) | `tsc -b --noEmit` |
| `seller_portal` `npm run lint` | **Passed** (`0` warnings) | `eslint . --max-warnings 0` |
| `seller_portal` Vitest — First attempt (`npx vitest run --maxWorkers 4`) | **`501/502` passed** (`42/43` files) | Single failure is the documented pre-existing timing race at `src/features/store/store.test.tsx:221` (`250ms` simulated latency between `updateProfile()` and `useStoreDetails`), preserved untouched per Store Settings freeze. |
| `seller_portal` Vitest — Retry run (`npx vitest run --maxWorkers 4 --retry 2`) | **`502/502` passed** (`43/43` files) | All tests pass when the `store.test.tsx:221` race retries. |
| Playwright regression (from Phase 7 Final Polish with zero code changes since) | **`402/402` passed**; Cross-store isolation **`30/30` passed** | Carried forward cleanly until approved Phase 9 implementation begins. |

---

## 2. Marketplace Research & UI/UX Skills

### 2.1 Public Seller Finance & Payment Gateway References

| Platform | Public Finance Interface & Ledger Mechanics | Takeaways for MYOON Design (Not Policy Adoption) |
|---|---|---|
| **Amazon Seller Central** (`Payments Dashboard`: `Statement View` vs `Transaction View`) | Separates **Statement View** (macro accounting sheet for a settlement cycle: Beginning Balance, Sales Charges/Tax, Refunds, Expenses/Referral/Shipping Fees, Account-Level Reserve, Closing Balance) from **Transaction View** (searchable, order-ID-linked event ledger separating `Order Payment`, `Refund`, `Service Fees`, `Adjustments`). Emphasizes why funds sit in reserve/pending post-delivery before becoming available. | Clear two-tier navigation (`Summary + Statement Detail` vs `Transaction Ledger`) and clean distinction between delivered orders, reserved/pending funds, and disbursed settlements. |
| **Flipkart Seller Hub** (`Payments` -> `Upcoming Payments`, `Previous Settlements`, `Settlement Report`) | Separates **Upcoming Payments** (next scheduled cycles) from **Previous Settlements** (historical NEFT/IMPS disbursements with payout ID, date, amount) and exposes an **Order-Item-level Settlement Report** reconciling gross sale, marketplace commissions/fixed/collection fees, shipping fees, TCS/TDS/GST, and SPF/ad adjustments down to bank credit. | Batch settlement reference + clickable statement breakdown down to order-item rows so sellers can reconcile exact deposits against bank credits. |
| **Meesho Supplier Panel** (`Payments`: `Next Payment`, `Last Payment`, `Total Outstanding`) | Uses plain-language summary tiles (`Next Payment`, `Last Payment`, `Total Outstanding / Payments to Date`), separates delivery-cleared payable orders from unsettled/pending orders, and breaks down CSV statements into `Order Payments` (Sale, Commission, Shipping, TCS/TDS, Net Settlement) plus `Compensation & Recovery`. | Accessible, low-jargon financial card definitions suitable for independent boutique owners who do not read institutional accounting statements daily. |
| **Shopify Payments** (`Finances > Payouts`) & **Stripe Dashboard** (`Payouts` & `Balance Transactions`) | **Shopify** groups lump-sum deposits (`Paid`, `Scheduled`, `Failed`, `In transit`) linked to individual order charges, refunds, and adjustments while warning merchants that payout net excludes COGS and ad spend. **Stripe** presents an immutable chronological **Balance Transactions** table (`Gross`, `Fee`, `Net`, `Type`, `Status`) where every payout links deterministically to underlying ledger lines. | Immutable transaction rows with explicit `Gross`, `Fees / Deductions`, and `Net` columns plus clear payout-batch drill-downs, tabular alignment, and `Pending` vs `Paid` status discipline. |
| **Razorpay Route** & **Cashfree Easy Split** (Indian multi-vendor split rails) | Automatically partition incoming gateway collections into vendor split buckets, deduct configured commissions per split rule, hold funds (`On Hold`) while delivery/settlement eligibility windows remain open, execute pro-rata vendor **refund adjustments** on customer refunds, and stamp completed bank transfers with **UTR (Unique Transaction Reference)**. | Important Indian marketplace schema concepts (`Hold` / `Unsettled` / `Queued` / `Settled` / `Clawed back`, UTR placeholder slots, pro-rata cancellation adjustments) once MYOON policies and backend webhooks are finalized. |

### 2.2 UI/UX Skills & Standards

- **Locally installed & applied**: **`a11y-debugging`** (`C:\Users\Tharun\.gemini\config\plugins\chrome-devtools-plugin\skills\a11y-debugging\SKILL.md`) — native `<table>`/`<th scope>`, associated filter labels, `aria-live="polite"` ledger filter feedback, keyboard-accessible detail drawers/modals (`useDialogFocus`), WCAG 2.1 AA contrast, and `>= 44px` mobile touch targets.
- **Requested external skills not installed locally** (transparently disclosed; zero unapproved installs): `UI/UX Pro Max`, `Anthropic Frontend Design`, `Impeccable`, `Taste Skills`, `Hallmark`, `Antigravity Awesome Skills`, `Vercel Web Interface Guidelines`. Consulted public Vercel Web Interface Guidelines (`vercel-labs/web-interface-guidelines`: tabular alignment, URL search-param filter persistence, explicit labels) and GitHub Primer ledger accessibility conventions.

---

## 3. Actual Supported Financial Capabilities & Metric Definitions (§5)

To prevent misleading sellers, Phase 9 explicitly separates three metrics that must **never** be conflated:

1. **Delivered Order Value (`deliveredRevenuePaise`)** — Gross `total_payable_paise` across orders reaching `delivered` status (already shown on Store Overview). Includes taxes and delivery fees and **does not** equal collected cash or net boutique payout.
2. **Collected Customer Payments** — Payments verified as `'collected'` or `'reconciled'` (prepaid online checkout captures via Cashfree/Razorpay, plus verified rider COD collections in Proposal `019`). Excludes pending COD orders not yet delivered and voided/refunded cancellations.
3. **Seller Earnings & Net Settlement** — Authoritative net amount payable to the boutique **after** approved platform commission, payment-processing fees, delivery-fee allocation, statutory deductions (GST TCS / Income Tax TDS), and cancellation/adjustment reversals. Because **none** of MYOON's deduction rates or settlement rules are approved yet, any frontend fixture screen must display exact `ORDER_SEED` monetary values in integer `Paise` and clearly flag unapproved fee components as **`Pending MYOON policy` (`null`)** (or explicitly labeled illustrative fixture placeholders if requested by the owner).

---

## 4. Proposed Frontend-Only Payments & Settlements Design (For Owner Approval)

> **ARCHITECTURAL BOUNDARY:** Because no seller finance RPCs exist in `SELLER_RPC_CATALOG` and §16 prohibits unapproved `@myoon/contracts` changes, the proposed model uses a **seller-portal-scoped port** inside `seller_portal/src/features/payments/domain/payments-repository.ts` backed by `src/fixtures/payments.ts` (mirroring [sales-report-repository.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/dashboard/domain/sales-report-repository.ts)) and fails closed with `RepositoryError('not_configured')` inside [not-configured-repositories.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/app/not-configured-repositories.ts).

### 4.1 Handling the Unapproved Commission & Fee Rules (§8)

Two candidate ways to represent deductions in fixture mode — **owner choice required before coding**:

- **Option A — Policy-Pending Fee Slots (`null` rates, Recommended for §8 Strictness)**:
  - Derives fixture ledger entries directly from deterministic `ORDER_SEED` orders ([orders-seed.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/fixtures/orders-seed.ts)), preserving exact integer `Paise` for `productSalesPaise` (`subtotalPaise`), `deliveryFeePaise`, included `taxPaise` (`cgst`/`sgst`/`igst`), `grossOrderPaise` (`totalPayablePaise`), and recorded cancellation refunds (`seq 20` `online_upi` `refund_pending`).
  - `platformCommissionPaise`, `paymentProcessingFeePaise`, and `statutoryDeductionPaise` are explicitly **`null` (`"Pending MYOON policy"`)**, ensuring the `10%` placeholder is never surfaced as MYOON policy, and seller net is labeled transparently as **`Pre-commission order total (pending fee policy)`** or **`Net recorded amount`**.
- **Option B — Explicitly Labeled Synthetic Flat-Paise Placeholders**:
  - Uses synthetic, obviously illustrative flat paise test amounts (never derived from `10%`) strictly accompanied by `"Synthetic fixture breakdown — MYOON commission and fee rates are not finalized"` notices so the owner can visually preview subtracted deductions in every column before policies are approved.

### 4.2 Main Workspace — `Payments & settlements` (`/s/:storeId/payments`)

- **Navigation Placement**:
  - Desktop sidebar: Add `Payments` (`payments` icon in [Icon.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/shared/ui/Icon.tsx)) right below `Orders` / `Inventory` in `NAV_ITEMS` (`primaryOnPhone: false` so the approved **5-tab mobile bottom navigation** stays intact and `Payments & settlements` opens via the existing `More` drawer on mobile, per §13!).
- **Header**:
  - Page title: **`Payments & settlements`**
  - Supporting text: **`Track your earnings, transactions and settlement history.`**
  - Fixture disclosure banner (`PaymentsFixtureNote`, gated identically to `OrdersFixtureNote` so production non-fixture builds strip it completely).
- **4 Compact Operational Summary Cards (Top Strip, Zero Fabricated `%` Growth or Payout Countdown Dates)**:
  1. **Delivered order value** (or **Total earnings (pre-fee fixture)**): Sum of delivered order totals in the store, with a 1-line subtitle defining gross delivered sales vs net payout.
  2. **Pending settlement**: Authoritative sum of unsettled/queued delivered transactions awaiting payout cycle.
  3. **Settled amount**: Authoritative sum of fixture settlement statements marked `Settled` (`transferred`), zero invented bank promises.
  4. **Adjustments & refunds**: Total value of recorded cancellation refunds / holds (e.g., `seq 20` online cancellation `refund_pending`).
- **Two Clean Sub-Views Under Approved Turquoise Tabs + Bank Card**:
  1. **Tab 1 — `Transactions` Ledger**:
     - URL-synced filters: Search (`TXN-...` or `MY-...` order reference), Date range (`All dates`, `Last 7 days`, `Last 30 days`), Transaction type (`All`, `Order sale`, `Cancellation refund`, `Adjustment`), Settlement status (`All`, `Unsettled`, `Queued`, `Settled`, `Refund pending`, `Voided`), Payment method (`All`, `COD`, `Online`), Sort (`Newest first`, `Oldest first`), Page size / Pagination, and `Reset filters`.
     - Columns on Desktop (`> 1180px`): `Transaction` (`TXN-...`), `Order` (`MY-...` clickable link to Order Detail), `Date`, `Type`, `Payment` (`COD` / `Online`), `Gross amount`, `Fees & deductions`, `Net seller amount`, `Settlement status` (7.5px dot + plain text), `View details` (accessible detail modal showing the §8 line-by-line financial breakdown for that single transaction).
     - Tablet / Narrow Laptop (`681px–1180px`, covering `768`, `1024`, `1100`): 2-column readable financial cards; Mobile (`≤ 680px`, `390×844`, `360×800`): 1-column cards with `>= 44px` tap targets.
  2. **Tab 2 — `Settlements` Statements + Statement Detail Page (`/s/:storeId/payments/settlements/:settlementId`)**:
     - Columns: `Settlement` (`STL-...`), `Settlement period`, `Orders`, `Gross amount`, `Deductions`, `Net settlement`, `Bank account` (`•••• 3456` for authorized Owner view), `Status` (dot + plain text: `Unsettled`, `Queued`, `Settled`), `Settled date` (shown only when status is `Settled`), `View details`.
     - **Statement Detail View (`/s/:storeId/payments/settlements/:settlementId`)**:
       - Header: `← All settlements`, `Settlement reference`, `Status` (dot + text), `Settlement period`, `Recorded date` (if settled).
       - **Financial Breakdown Panel (§8)** rendering every line from authoritative fixture paise: `Product sales`, `Applicable taxes (GST included snapshot)`, `Platform commission`, `Payment-processing fees`, `Delivery-related adjustments`, `Cancellation-related refunds`, `Other recorded adjustments`, `Net settlement amount`.
       - **Associated Orders Table** linking each order (`MY-...`) and transaction (`TXN-...`).
       - **Destination Bank Summary** showing masked account (`•••• 3456`, synthetic `ZZZZ0000001`), with **NO** `Withdraw money` button, **NO** manual payout trigger, and **NO** invented real UTR / settlement timeline.
  3. **Read-Only Masked Payout Bank Card (§9)**:
     - Shown alongside or at the bottom of `Payments & settlements` **only** to authorized roles (`Owner` recommended — see §5), displaying synthetic masked onboarding sample (`•••• 3456` / `IFSC ZZZZ0000001` or `"Not entered in this session"` when empty in fixture mode), zero edit controls, zero real verification badges, and never storing full account numbers anywhere in DOM/URL/storage.

### 4.3 Status Design (Approved 7.5px Dot + Plain Text — Zero Rounded Pills)

| Settlement Status | Dot Color | Plain-Text Label | Usage Scope |
|---|---|---|---|
| `unsettled` | Amber | `Unsettled` | Eligible delivered order transactions awaiting settlement batching |
| `queued_for_transfer` | Purple (`#433B88`) | `Queued for transfer` | Batched statement / transaction awaiting disbursement |
| `transferred` | Dark teal (`#006B6B`) | `Settled` | Historical fixture statement with recorded settlement date & masked bank target |
| `clawed_back` / `refund_pending` | Turquoise (`#00A8A8`) / Red | `Refund pending` / `Reversed` | Pre-delivery cancellation refund (`seq 20`) or settlement hold |
| `voided` | Gray (`#788397`) | `Voided` | Pre-delivery cancelled COD order (`seq 13`) with zero collection/payout |

---

## 5. Proposed Financial Permission Model (§12 — For Owner Approval)

`SELLER_CAPABILITIES` ([roles.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/domain/roles.ts)) has no dedicated finance permission (`dashboard.view_revenue` applies to Store Overview revenue only, and does not block `draft`/`pending` stores). Below are the two explicit options for owner approval:

| Role / Store Lifecycle | **Model A (Recommended): Tiered Owner + Manager** | **Model B (Strictest): Owner-Only Finance** |
|---|---|---|
| **`Owner` (`approved` store)** | Full access to `Payments & settlements`, Transaction Ledger, Settlement Statements, AND read-only Masked Payout Bank Card | Full access to `Payments & settlements`, Transaction Ledger, Settlement Statements, AND Masked Payout Bank Card |
| **`Manager` (`approved` store)** | Read access to `Payments & settlements` (Ledger + Settlement Statements), **excluding** Payout Bank Account Card (`maskedAccount` hidden) | **Denied** (hidden in nav; direct URL renders `<PermissionDeniedState>`; repo rejects with `unauthorised`) |
| **`Staff` (`approved` store)** | **Denied** (`0` financial visibility — hidden from sidebar/More nav; direct URL denied; repo rejects with `unauthorised`) | **Denied** (`0` financial visibility) |
| **`Suspended` store (`devfx-mira-handloom`)** | **Read-only historical access** for authorized finance role(s) (`Owner`/`Manager` in Model A, `Owner` in Model B) — sellers can still inspect historical balances/holds | **Read-only historical access** for `Owner` only |
| **`Pending` / `Draft` store (`devfx-sutra-lane`)** | **Hidden & denied (`Pre-approval guard`)** — unapproved stores have zero live orders/payouts (`not_found` / permission denied on direct URL) | **Hidden & denied (`Pre-approval guard`)** |

Mandatory security isolation invariants in both models:
- Store-scoped & user-scoped React Query keys (`['payments', userId, storeId, ...]`).
- Any delayed async finance response arriving after an account switch or store switch is ignored/discarded (`useRef`/abort + key scoping); modals close cleanly on switch.
- Requesting another store's `settlementId` or `transactionId` returns `not_found` (preventing cross-store probing).
- Zero bank numbers, gateway secrets, tokens, or customer PII in URLs, query keys, logs, `sessionStorage`, or `localStorage`.

---

## 6. Owner Financial Policy Decision Register (§11)

> **Rule (§11 & §16):** All 13 financial policies below remain **`Pending owner decision`** until explicitly signed off. Zero financial rules are invented or activated in code.

| # | Financial Policy Area | Marketplace Examples | Options for MYOON | Trade-offs | Recommended Approach | Approval Status |
|---|---|---|---|---|---|---|
| **1** | **Platform commission model and rate** | Amazon referral fee by category (`~5–17%+`); Flipkart category tier + fixed closing fee; Meesho `0%` commission model on select categories (monetizing shipping/ads). *(Note: local `021:922` / `022:491` contain an unapproved `0.10` constant).* | **A:** Uniform category-flat commission `%` on item subtotal.<br>**B:** Category/price-slab tiered commission + optional fixed fee.<br>**C:** Promotional introductory `0%` / reduced rate for founding boutiques with scheduled sunset. | Flat `%` is easy to explain to boutiques; tiered/slab models match textile margin economics better across ₹499 tees vs ₹12,000 silk sarees, at higher billing complexity. | **Option A or B** resolved explicitly per boutique category **prior to hosted launch**, replacing the hard-coded `0.10` SQL constant in `021`/`022`. | **Pending owner decision** |
| **2** | **Seller settlement frequency** | Flipkart (Mon/Wed/Fri cycles by seller tier); Amazon (14-day default / eligible daily); Meesho (`~7` days post-delivery); Razorpay Route / Cashfree (`T+1`/`T+2` or deferred). | **A:** Fixed weekly batch cycle (e.g., every Tuesday for delivered orders).<br>**B:** Bi-weekly / twice-weekly batch cycles (e.g., Mon & Thu).<br>**C:** Rolling `T+N` business days after delivery. | Faster cycles help small boutiques' cashflow; slightly longer/weekly cycles allow batching bank transfers and absorbing pre-settlement adjustments cleanly. | **Option A (Weekly fixed batch) or B (Twice-weekly batch)** with clear settlement cutoff dates shown in the portal. | **Pending owner decision** |
| **3** | **Settlement eligibility** | Amazon reserves recent deliveries (Delivery-Date Reserve); Meesho settles orders `~7` days post-delivery; Cashfree Easy Split supports hold-until-confirmed-delivery (`hold`). | **A:** Eligible once `order_status = 'delivered'` AND payment status is `'collected'` / `'reconciled'`.<br>**B:** Eligible `N` days post-delivery (cooling-off hold).<br>**C:** Delivered + zero open customer escalation / dispute. | Waiting for `delivered` prevents paying out orders later cancelled (`021:926` bug!). Adding a short post-delivery hold cushions exceptional defect complaints if needed. | **Option A + zero open dispute hold** (`delivered` + payment `collected`/`reconciled`, never `'placed'`), closing the `021:926` premature settlement bug. | **Pending owner decision** |
| **4** | **Payment-processing charges** | Flipkart splits collection fees (~`2%` prepaid/COD); Shopify/Stripe deduct payment MDR per captured order (`Gross - Fee = Net`); Meesho folds payment handling into pricing/shipping structure. | **A:** Pass actual Cashfree/Razorpay MDR (`~1.8%–2.5% + GST`) transparently as a settlement line item.<br>**B:** Platform absorbs gateway MDR inside commission rate (simpler headline fee).<br>**C:** Separate collection fee for COD cash handling vs online MDR. | Absorbing MDR (`B`) keeps boutique statements simple (1 deduction line: Commission); pass-through (`A`) lowers headline commission `%` but introduces variable instrument math (`UPI 0%` vs `Card ~2%`). | **Option B (Bundled inside commission schedule) or Option A with fixed transparent schedule** — decided alongside Policy #1. | **Pending owner decision** |
| **5** | **Delivery-fee allocation** | Amazon charges buyer shipping unless Free Delivery promo, passing shipping credits/charges transparently; Meesho deducts shipping from seller/catalog price; `021:923` subtracts `delivery_fee_paise` from seller payout (`store_delivery_policies`). | **A:** Customer-paid delivery fee flows 100% to MYOON logistics pool (excluded from boutique net payout, as `021:923` models when boutique didn't self-ship).<br>**B:** Boutique-subsidized free shipping (delivery cost deducted from seller payout).<br>**C:** Configurable delivery split per `store_delivery_policies`. | Crucial for hyperlocal MYOON riders: boutiques must clearly see why buyer-paid ₹49 delivery fee is collected for rider dispatch rather than seller margin. | **Option A (Platform-dispatched rider fee credited to MYOON logistics)** with transparent display on Statement Detail (`Delivery-related adjustments`). | **Pending owner decision** |
| **6** | **COD reconciliation** | `Proposal 019` tracks rider COD collection (`collected`); Indian marketplaces reconcile rider cash deposits daily (`reconciled`) before releasing seller settlements. | **A:** Two-step: Rider `collected` (`019`) -> Operations/Cash partner verifies bank deposit (`reconciled`) -> Batch settles to boutique via bank payout.<br>**B:** Instant credit to seller on `complete_cod_delivery` (MYOON carries rider float risk).<br>**C:** Seller retains cash only for self-delivery (not hyperlocal rider). | Immediate payout before rider cash deposit (`B`) creates working-capital and theft exposure; requiring `reconciled` adds `1–2` days to COD payout timing vs UPI/Cards. | **Option A (Reconcile rider deposit before settlement batching)**, extending `021`/`019` so COD orders enter `store_settlements` upon delivery/reconciliation. | **Pending owner decision** |
| **7** | **Cancellation-related refund adjustments** | Razorpay/Cashfree reverse vendor split share automatically on pre-settlement cancellation refund; Amazon/Flipkart debit Seller Wallet if payout already occurred. | **A:** Pre-settlement cancellation voids `store_settlements` row (`0` payout, `0` seller penalty if customer-cancelled).<br>**B:** Post-settlement refund/exceptional grievance refund creates negative adjustment ledger entry netted from next payout.<br>**C:** Seller penalty fee for merchant-fault stockout cancellations (`confirmed`/`packing`). | Must fix `021:1132` immediately so cancelled online orders never remain `'unsettled'` payable to a store! | **Option A + B** (void before payout, claw back/adjust post-payout); seller stockout penalties deferred until store SLA policy is approved. | **Pending owner decision** |
| **8** | **Seller liability** | Amazon/Flipkart hold sellers liable for merchant-cancelled stockouts, damaged packing, or wrong item sent; platform bears gateway chargebacks when delivery/OTP proof succeeds. | **A:** Defined liability matrix: Boutique bears fault for defect/wrong-item/merchant-cancellation; MYOON/carrier bears confirmed transit damage (`Proposal 018` handover proof).<br>**B:** Chargeback/dispute reserve hold during active claims.<br>**C:** Uniform hold percentage (`Reserve`). | Needs clear contractual Seller Terms before deducting negative balances automatically. | **Option A + targeted dispute hold (`disputed` status)** rather than blanket rolling reserves on honest boutiques. | **Pending owner decision** |
| **9** | **Tax & statutory deduction treatment (GST, TCS, TDS)** | Indian e-commerce operators (ECOs) under **GST Sec 52 (TCS)** and **Income Tax Sec 194-O (TDS)** withhold statutory percentages on taxable supplies / gross sales (above exemptions) and file GSTR-8 / Form 26AS; GST @ `18%` applies to marketplace commission invoices. | **A:** Automated server-side calculation & itemization of Commission GST (`18%`), GST TCS, and Sec 194-O TDS per seller GSTIN/PAN status (including `Composition` / exemption thresholds).<br>**B:** Manual monthly finance computation outside V1 checkout/UI until CA review completes.<br>**C:** Full statutory ledger + downloadable monthly GST/TCS/TDS certificates. | Statutory rates and exemptions (turnover threshold, Composition vs Regular taxpayer in `store_tax_profiles`, `GSTIN` vs `Enrolment ID` from Onboarding Screen 2!) are governed by Indian tax law and **cannot be guessed in frontend code**. | **CA/tax-counsel verification first (`Option A/C` architecture)**; display **zero** invented TCS/TDS figures in Phase 9 UI until server tax engine rules are certified. | **Pending owner decision** |
| **10** | **Minimum settlement amount** | Payment gateways & banks impose payout transfer overhead (IMPS/NEFT fees); platforms set thresholds (e.g., ₹100 / ₹500) or sweep balances below threshold on month-end. | **A:** Minimum transfer threshold (e.g., ₹500 or ₹100) rolling forward to next cycle.<br>**B:** Threshold during normal cycles + automatic month-end sweep regardless of amount.<br>**C:** No minimum threshold (every positive rupee pays out per schedule). | Protects micro-payouts from bank transfer cost without trapping small boutiques' earnings indefinitely (`B` avoids stalled tiny balances). | **Option B (Low cycle threshold + guaranteed month-end sweep)**. | **Pending owner decision** |
| **11** | **Payment-provider selection** | Local `021` & `022` already support `'cashfree'`, `'razorpay'`, and `'mock_gateway'` (with Cashfree PG SDK focus in `022`); Cashfree Easy Split and Razorpay Route handle marketplace vendor payouts. | **A:** **Cashfree** (PG + Cashfree Payouts / Easy Split) aligned with `022_online_payments_cashfree_hardening.sql`.<br>**B:** **Razorpay** (PG + Razorpay Route).<br>**C:** Multi-provider gateway abstraction behind `store_settlements` / payout outbox. | Consolidating PG + Payouts on one primary provider (Cashfree in `022`) accelerates reconciliation and reduces trapped float across providers. | **Option A (Primary Cashfree per `022`) behind a provider-agnostic payout outbox interface (`Option C`)**. | **Pending owner decision** |
| **12** | **Failed settlement handling** | Shopify/Stripe mark failed bank payouts (`Failed`) and pause further disbursements until account details are updated; Cashfree returns bank/IFSC rejection webhooks (`REVERSED`/`FAILED`). | **A:** Transition batch to `'failed'` (with plain-English bank failure code, e.g., invalid/closed IFSC), freeze payout auto-retry, keep funds safely queued, alert Owner to update/re-verify bank details, then re-queue next cycle.<br>**B:** Auto-retry 3 times via NEFT.<br>**C:** Manual finance ops ticket only. | Blind auto-retries against a frozen/closed account trigger repeated gateway failure charges. Pausing and notifying Owner is industry standard. | **Option A (Hold safely + alert Owner + re-queue on bank re-verification)**. | **Pending owner decision** |
| **13** | **Financial dispute resolution** | Amazon Seller Central *Disbursement / Fee Help*; Flipkart *Payments Ticket*; Stripe *Balance Dispute*. | **A:** Structured ledger dispute workflow (under future Help & Support / Admin ops): seller flags specific `settlement_id` or `transaction_id`, admin (`finance_viewer` / `ops_admin`) audits ledger + logs `admin_audit_log` + issues compensating adjustment entry.<br>**B:** Support email only. | Ledger adjustments must be **append-only credit/debit entries** (never mutating closed settlement batch totals!). | **Option A (Append-only adjustment entry + Admin audit log)**. | **Pending owner decision** |

---

## 7. Outstanding Backend & Shared Contract Requirements

Before Phase 9 moves from fixture preview to live Supabase execution (after policy sign-off and Proposals `024–030` readiness):

1. **Future Finance SQL Proposal (Suggested: `Proposal 032 — Seller Finance, Payouts & Reconciliation`, post-`024–030`)**:
   - **Remove hard-coded `0.10` commission** from `021:922` and `022:491`, replacing it with versioned `platform_commission_schedules` + per-order immutable calculation upon **delivery** (not order placement).
   - **Fix cancellation/COD gaps**: Void unsettled rows in `apply_order_cancellation`; create COD settlement & rider deposit reconciliation entries when COD orders are delivered and reconciled (`complete_cod_delivery` + rider reconciliation RPC).
   - **Add `orders_private.settlement_batches`** (batch ID, `settlement_reference`, store, period start/end, gross, commission, payment-processing fee, delivery fee, statutory GST/TCS/TDS, adjustments, net payout, `status`, masked destination bank snapshot, gateway payout/UTR reference, `settled_at`) and immutable **append-only `orders_private.settlement_ledger_entries`** (`order_sale`, `cancellation_refund`, `adjustment`, `clawback`, `tax_deduction`, `commission_reversal`) instead of mutating closed history.
   - **Store-scoped encrypted payout bank table (`seller_private.store_payout_accounts`)** with penny-drop / provider verification states (`unverified`, `pending_verification`, `verified`, `failed`) and audit events; never expose full account numbers through any client RPC.
   - **Seller RPCs (`SECURITY DEFINER`, `set search_path = ''`)**: `seller_finance_summary(p_store_id)`, `seller_transactions_list(p_store_id, p_query)`, `seller_transaction_get(p_store_id, p_txn_id)`, `seller_settlements_list(p_store_id, p_query)`, `seller_settlement_get(p_store_id, p_settlement_id)`, `seller_payout_account_get(p_store_id)`.
2. **Permissions (`roles.ts` & `seller_private.store_capability`)**:
   - Add approved capabilities (e.g., `finance.view`, `finance.view_bank`) to `SELLER_CAPABILITIES`, block `draft`/`pending` stores in `PRE_APPROVAL_BLOCKED`, and retain historical read-only `finance.view` on `suspended` stores.
3. **Contract Promotion (`@myoon/contracts`)**:
   - Once Proposal 032 SQL and financial policies are approved, promote `seller_portal/src/features/payments/domain/` schemas into `packages/contracts/src/domain/seller-payments.ts` and `packages/contracts/src/rpc/seller-payments.ts` and register them in `SELLER_RPC_CATALOG`.

---

## 8. Implemented Files & Preserved Boundaries

### 8.1 Created Files (`seller_portal` & `docs`)

| Area | Files | Notes |
|---|---|---|
| **Domain & Queries (`seller_portal/src/features/payments/`)** | `domain/payments-access.ts`, `domain/payments-types.ts`, `domain/payments-repository.ts`, `payments-queries.ts` | Isolated frontend-only types, integer-paise fields, nullable unapproved policy deductions, Model B Owner-only permission helpers (`approved` full view, `suspended` historical read-only, `draft`/`pending` blocked pre-approval, `manager`/`staff` denied), and user+store scoped TanStack Query keys (`paymentsKeys`). |
| **Presentation & Styles** | `presentation/FinanceStatusDot.tsx`, `presentation/payments-labels.ts`, `presentation/PaymentsFixtureNote.tsx`, `presentation/TransactionBreakdownDialog.tsx`, `presentation/PaymentsPage.tsx`, `presentation/SettlementDetailPage.tsx`, `seller_portal/src/shared/styles/payments.css` | `/s/:storeId/payments` (`Transactions` + `Settlements` tabs), transaction breakdown modal (`Pending MYOON policy` for unapproved deductions/net, `tabIndex={0}` scrollable region), `/s/:storeId/payments/settlements/:settlementId` read-only detail + masked store bank summary (`•••• 3456` / `•••• 7821`), zero withdrawal/bank-edit controls, responsive table/cards (`0px` overflow across desktop, tablet, mobile). |
| **Isolated Fixture Adapter** | `seller_portal/src/fixtures/payments.ts`, `seller_portal/src/fixtures/payments.test.ts` | `createFixturePaymentsRepository` deriving integer-paise order amounts from `ORDER_SEED`, separate store-scoped `STORE_MASKED_BANKS`, fail-closed non-fixture stub (`not_configured`). |
| **Unit & E2E Tests** | `seller_portal/src/features/payments/payments.test.tsx`, `seller_portal/e2e/payments.spec.ts` | Covers Owner-only RBAC, pre-approval block, suspended read-only, cross-store `not_found`, delayed mid-flight store-switch race, `1280×800` 0px clipping, multi-viewport layout + mobile clearance, and account/store isolation. |
| **Visual Gallery & Recovery** | [docs/screenshots/payments-settlements/README.md](file:///C:/Users/Tharun/MYOON/docs/screenshots/payments-settlements/README.md) (`15` PNG links incl. `14` newly captured screenshots), [docs/recovery/2026-11-25-payments-phase9-preapproval/README.md](file:///C:/Users/Tharun/MYOON/docs/recovery/2026-11-25-payments-phase9-preapproval/README.md) | Full screenshot set + pre-edit recovery snapshots (`11` source files + `e2e/orders.spec.ts:40` note). |

### 8.2 Modified Wiring & Test Files

- **Shell, Navigation, Routing & DI (`seller_portal`)**: [nav-items.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/app/layout/nav-items.ts), [AppShell.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/app/layout/AppShell.tsx), [routes.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/app/routes.tsx), [lazy-routes.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/app/lazy-routes.tsx), [repositories.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/app/repositories.ts), [not-configured-repositories.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/app/not-configured-repositories.ts), [Icon.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/shared/ui/Icon.tsx), [fixtures/index.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/fixtures/index.ts).
- **Updated Tests & Docs**: [app.test.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/app/app.test.tsx), [dashboard.test.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/dashboard/presentation/dashboard.test.tsx), [a11y.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/a11y.spec.ts), [orders.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/orders.spec.ts#L40) (scoped `Payment` `<select>` locator to `main` so it does not collide with sidebar `aria-label="Payments & settlements"`), and [MYOON_SELLER_PHASE8_RETURNS_REFUNDS.md](file:///C:/Users/Tharun/MYOON/docs/MYOON_SELLER_PHASE8_RETURNS_REFUNDS.md) (`Status: DEFERRED — awaiting future client policy approval.`).

### 8.3 Preserved Boundaries (`0` Changes Confirmed)

- **`@myoon/contracts`**: `0` source changes (`npm run verify` unchanged & passing).
- **Database / Supabase / Other Apps**: `0` changes in `customer_app/`, `admin_panel/`, `MYOON_RESEARCH/`, or hosted Supabase / SQL proposals `001–023`.
- **Phase 8 Deferral**: `0` Returns routes, sidebar items, or code created (`returns` matches in `nav-items.ts` & `routes.tsx`: `0`).
- **Approved Phases 1–7**: Onboarding (7 screens), Store Overview (Manager `dashboard.view_revenue` preserved), Orders, Products, Inventory & Pricing, Store Settings, and Team Management remain intact.

---

## 9. Automated Verification & Security Audit Summary

| Check | Scope & Command | Result | Notes |
|---|---|---|---|
| **Shared Contracts** | `packages/contracts`: `npm run verify` | **Passed (`111/111`, `10` files, `0` TS errors)** | Verified `@myoon/contracts` untouched & intact. |
| **TypeScript & ESLint** | `seller_portal`: `npm run typecheck && npm run lint` | **Passed (`0` errors, `0` warnings)** | Re-verified cleanly after the final `e2e/orders.spec.ts:40` edit. |
| **Production Build & Secret/Bundle Scan** | `seller_portal`: `npm run build && npm run scan:bundle` | **Passed (`69` files in `dist/` scanned against `21` rules)** | `0` fixture strings, secrets, or hardcoded finance assumptions leaked into prod bundle. |
| **Fixture Build** | `seller_portal`: `npm run build:fixtures` | **Passed** | Clean bundle in fixture mode. |
| **Vitest Unit & Integration Suite** | `seller_portal`: `npx vitest run --maxWorkers 4` / `--retry 2` | **First attempt: `511/512` (`44/45` files)**; **`--retry 2`: `512/512` (`45/45` files)** | Sole first-attempt failure was pre-existing `src/features/store/store.test.tsx:221` 250ms fixture latency timing flake; all `10` new Phase 9 unit tests (`5` fixture + `5` UI/RBAC/race) passed first try. |
| **Playwright Payments & Axe WCAG 2.1 AA** | `npx playwright test e2e/payments.spec.ts e2e/a11y.spec.ts --workers=2` | **`43` passed, `2` project-skipped, `0` failed** | `0` Axe WCAG 2.1 AA violations; `0px` table horizontal clipping at `1280px`; `0px` horizontal overflow & bottom-nav clearance verified across all `10` viewports (`1920×1080` down to `360×800`). |
| **Cross-Store & Account Isolation (`10x`)** | `npx playwright test e2e/payments.spec.ts -g "isolation" --repeat-each=10 --workers=2` | **`30/30` passed** | Zero stale financial data across account switches, store switches, or delayed mid-flight responses. |
| **Full Playwright E2E Regression** | `npx playwright test --workers=2` (`414` tests) + targeted re-run `npx playwright test e2e/orders.spec.ts --workers=2` | **Full run: `409` passed, `2` skipped, `3` failed** -> **`orders.spec.ts`: `33/33` passed after fix** | All `3` initial failures were strictly `e2e/orders.spec.ts:40` (`getByLabel('Payment')` substring colliding with sidebar `aria-label="Payments & settlements"`). Scoping the selector to `main` resolved all `3` cases (`mobile-360`, `tablet-768`, `desktop-1280`) cleanly (`33/33` passed). |

---

## 10. Visual Verification Gallery & Approval Gate

- **Screenshot Gallery**: [docs/screenshots/payments-settlements/README.md](file:///C:/Users/Tharun/MYOON/docs/screenshots/payments-settlements/README.md) (inspected across desktop `1920×1080`, `1440×900`, `1280×800`, tablet `1024×768`, `768×1024`, mobile `390×844`, `360×800`, modal/detail views, `Pending MYOON policy` placeholders, masked bank cards, suspended read-only state, pre-approval block, and Manager/Staff denials).
- **STOP GATE**: **Phase 9 implementation & verification complete. Waiting for owner visual approval before starting Analytics.**
