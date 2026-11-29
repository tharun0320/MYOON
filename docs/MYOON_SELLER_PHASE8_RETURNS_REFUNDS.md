# MYOON Seller Portal — Phase 8: Returns and Refunds

**Date:** 2026-11-25  
**Status: DEFERRED — awaiting future client policy approval.**  
**Scope Notice:** Inspection of `@myoon/contracts`, `seller_portal`, `customer_app/supabase/proposals/001–023`, and Stage S0 architecture documentation (`Proposals 024–030`) confirmed that **post-delivery Returns, Reverse Logistics, Returned-Product Quality Inspection, Refund Breakdowns, and Seller Return Disputes do not yet exist in contracts, SQL proposals, or `seller_portal`**. Following the client decision recorded below, **Phase 8 — Returns and Refunds is officially deferred (not cancelled)** and **zero** Returns & Refunds code, pages, sidebar links, routes, repositories, fixtures, or SQL tables were created.

---

## 0. Client Launch Scope & Deferral Record (2026-11-25)

1. **Launch Scope Decision**: The client does not currently intend to offer regular product returns or exchanges at launch. Phase 8 — Returns and Refunds is **deferred — awaiting future client policy approval**, not cancelled.
2. **Preserved Research & Proposed Models**: All existing work in this document — the codebase audit (§1), marketplace research (§2), UI/UX baseline (§3), proposed frontend-only fixture domain model, separated return lifecycle, reverse logistics proposal, quality inspection proposal, refund architecture proposal (§4), all **15 owner business-policy decisions** (§5), outstanding backend/contract requirements (§6), and the pre-Phase-8 recovery backup — is retained intact for future activation.
3. **No Blanket No-Refund Policy & Cancellation Refunds Preserved**: Deferring regular post-delivery returns and exchanges does **not** establish a blanket no-refund policy. Existing pre-delivery cancellation-related refund functionality (`refund_pending`, `refunded`, `refundEnqueued` in Orders & local SQL Proposal `021`) remains untouched and active.
4. **Consumer Protection & Exceptional Complaints**: Exceptional complaints involving **damaged, defective, incorrect, or misrepresented products** remain subject to applicable consumer-protection requirements and an approved MYOON grievance-resolution process. Those exceptional complaint workflows are planned under the future **Help & Support** module (not implemented at this time).
5. **Enforced Deferral Boundaries**: No Returns and Refunds pages, sidebar destinations, unused frontend routes, returns repositories/fixtures, or database tables/migrations were created. Work proceeds directly to Phase 9 ([MYOON_SELLER_PHASE9_PAYMENTS_SETTLEMENTS.md](file:///C:/Users/Tharun/MYOON/docs/MYOON_SELLER_PHASE9_PAYMENTS_SETTLEMENTS.md)).

---

## 1. Existing Functionality & Architecture Audit

### 1.1 Classification Across Workspace Layers

| Layer / Surface | Status | Verified Findings in Repository | Gap for Phase 8 (Returns & Refunds) |
|---|---|---|---|
| **Routes & Navigation** ([routes.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/app/routes.tsx), [nav-items.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/app/layout/nav-items.ts), [Icon.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/shared/ui/Icon.tsx)) | **Completely missing** | Store routes cover only `index` (`DashboardPage`), `products/*`, `inventory`, `orders`, `orders/:orderId`, `store/:section?`, and `team`. `NAV_ITEMS` has 6 items. `Icon.tsx` defines 32 stroke icons (`refresh`, `orders`, `products`, `inventory`, `store`, `team`, `alert`, `info`, `clock`, `check`, etc.). | No `/s/:storeId/returns` or `/s/:storeId/returns/:returnId` route, no nav item, and no return-parcel icon. |
| **Repositories** ([repositories.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/app/repositories.ts), [not-configured-repositories.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/app/not-configured-repositories.ts)) | **Completely missing** | `SellerRepositories` exposes 15 ports (`session`, `registration`, `taxIdentity`, `storeProfile`, `storeLocation`, `bankDetails`, `sellerContext`, `dashboard`, `salesReport`, `products`, `inventory`, `orders`, `applications`, `store`, `team`). `SalesReportRepository` establishes the pattern for a frontend-scoped port kept out of `@myoon/contracts` until SQL exists. | No `returns` repository port or fail-closed `not_configured` stub exists. |
| **Shared Contracts — Orders & Pre-Delivery Refunds** ([orders.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/domain/orders.ts), [seller-orders.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/domain/seller-orders.ts), [catalog.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/rpc/catalog.ts)) | **Pre-delivery cancellation only** | `PAYMENT_STATUSES` includes `'refund_pending'` and `'refunded'` (`Refund pending` / `Refunded`). `OrderCancelResultSchema` and `CancellationReviewResultSchema` expose boolean `refundEnqueued` and `stockRestored`. `CANCELLATION_REQUEST_STATUSES` covers `'pending' | 'approved' | 'rejected' | 'escalated'`. Seller cancellation applies **only** to `placed`, `confirmed`, `packing`; delivered orders reject cancellation (`ORDER_DELIVERED`). `SELLER_RPC_CATALOG` lists only Proposals `012–014`, `018`, `025–029`. | Zero post-delivery return schemas, reverse-pickup schemas, inspection schemas, post-delivery refund breakdowns, or dispute schemas. `SellerOrderSummary` has only `paymentStatus`, not refund amounts/methods/breakdowns. |
| **Local SQL Proposals** (`customer_app/supabase/proposals/001–023`, ON HOLD) | **Foundation tables partial; Returns missing** | `013_order_cancellation.sql` handles pre-delivery cancellation requests & auto-restock. `021_online_payments_foundation.sql` & `022_online_payments_cashfree_hardening.sql` define `public.payment_refunds` (`status ∈ 'pending' | 'processing' | 'processed' | 'failed'`, tied to `payment_attempts` & `orders`) and `orders_private.store_settlements` (`settlement_status ∈ 'unsettled' | 'queued_for_transfer' | 'transferred' | 'clawed_back' | 'disputed'`). | `payment_refunds` models online gateway refunds tied to `payment_attempts` — it does **not** cover COD return refunds (UPI/bank/store credit), line-item partial return refunds, `order_returns`, return reasons, reverse rider handovers, QC inspections, or seller protection disputes. |
| **Stage S0 Architecture Proposals (`024–030`)** ([MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md](file:///C:/Users/Tharun/MYOON/docs/MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md)) | **Missing** | Proposals `024–030` cover privilege hardening, onboarding/team, store config, product ownership/inventory, media, seller order reads (`seller_orders_list`, `seller_order_details`, `seller_dashboard_summary`), and admin audit/decision RPCs. §6.2 explicitly defers seller payout views. | No Return/Refund/Dispute SQL proposal exists yet in `024–030`. Requires a future SQL proposal (suggested: **Proposal 031**). |
| **Role Permissions** ([roles.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/domain/roles.ts)) | **Adjacent capabilities only** | `SELLER_CAPABILITIES` defines 11 capabilities (`orders.view_and_advance`, `orders.cancel_and_review`, `stock.adjust`, `offers.price_and_activation`, `catalog.manage`, `store.edit_profile_hours`, `store.propose_delivery_tax`, `team.view`, `team.manage`, `ownership.transfer`, `dashboard.view_revenue`). `suspended` stores retain read-only `orders.view_and_advance`, `dashboard.view_revenue`, `team.view`; `draft`/`pending` stores block order capabilities. | No `returns.*`, `refunds.*`, or `disputes.*` capabilities exist. Needs owner decision on reusing `orders.*` vs adding new capabilities later. |
| **Inventory Restoration & Inspection** ([inventory.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/domain/inventory.ts), [StockModal.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/inventory/presentation/StockModal.tsx)) | **Manual stock adjustment only** | `StockModal.tsx` already offers `'Returned by customer'` as a manual `stock_adjust` reason (`stock.adjust`). Pre-delivery cancellations auto-restore stock in Proposal `013`. | No returned-product inspection schema, condition tracking, tag-seal log, or quarantine state exists. Post-delivery returns must **not** auto-restore stock. |
| **Orders Fixture Data** ([orders-seed.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/fixtures/orders-seed.ts), [orders.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/fixtures/orders.ts)) | **Deliverable anchor orders exist** | Delivered fixture orders already exist in `ORDER_SEED`: `devfx-indigo-loom` has `seq 9` (COD), `seq 10` (`online_card`), `seq 11` (COD), `seq 12` (COD), `seq 21` (`online_netbanking`); `devfx-kora-threads` has `seq 15` (COD). Suspended `devfx-mira-handloom` has `seq 25, 26` (no delivered orders yet in seed). No customer PII (names, phones, street addresses) exists — only `{ city, postalCode }` (`Chennai` `600017`–`600040`, `Bengaluru` `560001`). | Zero return records exist in fixtures. |

### 1.2 Reusable Seller Portal Components Identified

- **Shell & Navigation**: `AppShell`, `PageHeader`, `Panel`, `EmptyState`, `ErrorState`, `LoadingState`, `PermissionDeniedState`, `OrdersFixtureNote` (pattern gated by `!(import.meta.env.PROD && import.meta.env.MODE !== 'fixtures') && mode === 'fixtures'`).
- **Tables, Controls & Dialogs**: `DataTable`, `Button`, `TextField`, `SelectField`, `TextAreaField`, `useDialogFocus`, `useMediaQuery`.
- **Domain Formatting & Thumbnails**: `formatPaise` / `Paise`, `formatDateTime`, `formatRelativeTime`, `pluralise`, `ProductThumb`, `useProductCovers`, and fixture-only `fixtureControls.getDemoThumbnail`.
- **Visual Patterns**: Store Overview/Orders/Inventory KPI card strip, Orders turquoise selected-tab bar (`order.css`), and 7.5px colored-dot + plain-text status pattern (Team & Orders — zero rounded colored status pills).

### 1.3 Recorded Pre-Edit Test Baseline (2026-11-25)

Measured immediately before creating this documentation, with **zero Phase 8 code edits** in the workspace:

| Check | Pre-Edit Baseline Result | Notes |
|---|---|---|
| `@myoon/contracts` `npm run verify` | **`111/111` passed** (`10` test files, `0` TS errors) | Executed directly on clean Phase 8 start. |
| `seller_portal` `npm run typecheck` | **Passed** (`0` errors) | `tsc -b --noEmit` |
| `seller_portal` `npm run lint` | **Passed** (`0` warnings) | `eslint . --max-warnings 0` |
| `seller_portal` Vitest — First attempt (`npx vitest run --maxWorkers 4`) | **`501/502` passed** (`42/43` files) | Single failure is the documented pre-existing timing race at `src/features/store/store.test.tsx:221` (`250ms` simulated latency between `updateProfile()` and `useStoreDetails`), preserved untouched per Store Settings freeze. |
| `seller_portal` Vitest — Retry run (`npx vitest run --maxWorkers 4 --retry 2`) | **`502/502` passed** (`43/43` files) | All tests green with retry allowance for the existing `store.test.tsx:221` race. |
| Playwright E2E regression (last verified in Phase 7 Final Polish) | **`402/402` passed**; Cross-store isolation **`30/30` passed** | Carried forward as pre-edit baseline (no code modified since Phase 7 Final Polish; re-run post-implementation). |

---

## 2. Marketplace Research Findings & Sources

Public seller documentation and documented workflows were studied across seven marketplace and returns platforms. **Verified platform mechanics** are kept strictly distinct from **MYOON design assumptions / options**.

| Platform | Verified Public Workflow Mechanics | Key Takeaways for MYOON |
|---|---|---|
| **Amazon Seller Central** (`Orders > Manage Returns`, `SAFE-T`) | Eligible prepaid Seller-Fulfilled returns are **auto-authorized** by platform policy; **Refund at First Scan (RFS)** debits the seller when the carrier scans the buyer drop-off (before seller receipt/inspection). Out-of-policy/exempt requests route to manual seller review (`24h`–`7d` windows). When an RFS return arrives damaged, swapped, or used, sellers cannot block the refund directly and instead file a **SAFE-T** reimbursement claim with parcel label photos, damage/swap photos, and item identifiers within strict deadlines. | **Separates automated refund timing from seller protection claims.** Highlights why sellers need structured evidence logs and clear distinction between platform-triggered refunds vs boutique claims. |
| **Flipkart Seller Hub** (`Returns` & `Seller Protection Fund / SPF`) | Explicitly separates **Customer Returns (CR)** (buyer-initiated post-delivery) from **RTO (Return to Origin)** (undelivered / COD refusal returning before delivery). Couriers deliver returns to the seller; the seller inspects packages and logs an **SPF claim** (generally within documented claim windows such as 14 days) with multi-angle photos, AWB shipping label photo, and unboxing video for wrong, damaged, used, missing-part, or lost-in-transit parcels — never for clean buyer-remorse returns. | **CR vs RTO separation**, parcel AWB/waybill reference tracking, and strict physical inspection prior to filing an SPF-style reimbursement claim. |
| **Meesho Supplier Panel** (`Returns & RTO Orders`, `Support > Return/RTO & Exchange`) | Tracks `In-Transit`, `Out for Delivery / Delivering Today`, and `Delivered` reverse shipments separately for **RTO** vs **Customer Returns (RVP)** (where RVP typically incurs weight-based reverse shipping charges). Sellers **must accept every courier return parcel at doorstep** (refusing marks it disposed and forfeits claim rights) with OTP/POD manifest capture, and must upload an uncut unboxing video + reverse waybill photo when disputing wrong/used/tampered/missing returns. | Reinforces OTP/acknowledged intake (`Confirm return received` at boutique doorstep) and mandatory separation of physical receipt from refund/claim resolution. |
| **Shopify Admin** (`Orders > Returns`) | Uses clean modular return lifecycle statuses (`Requested`, `Return in progress`, `Declined`, `Closed`/`Completed`). Strictly separates **Return tracking** (physical goods + return reason), **Restocking** (explicit location-targeted merchant toggle after inspection so damaged items never return to sellable stock automatically), and **Refunds** (independent financial action). | Validates separating `ReturnStatus`, `Inspection` / `Restock`, and `RefundStatus` rather than auto-restocking or auto-refunding on status change. |
| **Myntra Partner Portal** (Indian fashion/apparel QC) | Uses serialized tamper-evident **Tag Loops (Seal Tags)** mapped at packing so buyers can try garments for size/fit without cutting the seal. Warehouse QC scans/verifies intact tag loop + inspects for makeup/deodorant stains, odors, wash wear, or SKU swaps; failed QC feeds into Seller Protection claims with packing/unboxing evidence. | Essential domain pattern for **MYOON's Indian boutique fashion catalog** (sarees, dupattas, kurtas, jackets, potlis) regarding try-on seals, garment condition notes, and hygiene checks. |
| **Return Prime & Loop Returns** (D2C / apparel automation) | Structures self-serve fashion return reasons (size too small/large, fit, style, damaged/defective), optional customer photo proof pre-pickup, and exchanges/store-credit retention flows. | Informs clean apparel return-reason taxonomy (`size_or_fit`, `damaged_item`, `defective_quality`, `wrong_item_sent`, `not_as_described`, etc.) without committing MYOON to exchange automation before owner policy approval. |

### Reference Sources Consulted
- Amazon Seller Central Help: *Manage Seller-Fulfilled Returns*, *Refund at First Scan (RFS)*, *SAFE-T Reimbursement Policy* (`amazon.com` / `amazon.in` Seller Central documentation)
- Flipkart Seller Hub: *Returns Management* & *Seller Protection Fund (SPF) Claim Guidelines* (`flipkart.com` seller resources)
- Meesho Supplier Panel: *Returns & RTO Tracking* and *Return/RTO Claims Workflow*
- Shopify Help Center: *Creating and processing returns* (`help.shopify.com`)
- Myntra Seller QC & Tag Loop / Seal Tag operational guidelines; Return Prime & Loop Returns workflows
- Public UI Engineering Standards: [Vercel Web Interface Guidelines](https://github.com/vercel-labs/web-interface-guidelines) and GitHub Primer Accessibility & Data Table patterns

---

## 3. UI/UX Skills & MYOON Visual System Alignment

### 3.1 Skills & Accessibility Standards
- **Locally installed & applied**: **`a11y-debugging`** (`C:\Users\Tharun\.gemini\config\plugins\chrome-devtools-plugin\skills\a11y-debugging\SKILL.md`) — native semantic `<table>`/`<thead>`/`<tbody>`/`<th scope>`, explicit `<label>`/`aria-label` associations, `aria-live="polite"` filter/action announcements, focus trapping + restoration (`useDialogFocus`), WCAG 2.1 AA contrast, and `>= 44px` mobile tap targets.
- **Requested reference skills not installed locally** (transparently disclosed; zero unapproved installations performed): `UI/UX Pro Max`, `Anthropic Frontend Design`, `Impeccable`, `Taste Skills`, `Hallmark`, `Antigravity Awesome Skills`, and `Vercel Web Interface Guidelines`. Public documentation for Vercel Web Interface Guidelines (URL-driven filter/sort/pagination state, keyboard-safe sticky headers, `prefers-reduced-motion`, confirmation dialogs for consequential actions) and GitHub Primer was consulted directly.

### 3.2 Visual Baseline Rules (`Orders`, `Products`, `Inventory`)
- **Brand Palette**: Blueberry Purple `#433B88`, Turquoise Blue `#00A8A8`, Accessible Dark Teal `#006B6B`, Chocolate Brown `#462A20`, Icy Glaze `#E9EDF8`, Pearl White `#F8F8FC`, Slate Gray `#788397`, Silver `#DDE3EF`, Soft Lavender `#B7B9E6`.
- **Typography**: Self-hosted `Inter` across all screens, tabular numbers (`font-variant-numeric: tabular-nums`) on timestamps, return counts, quantities, and INR `Paise` amounts.
- **Status Design (§15)**: Approved **7.5px colored dots + plain-text labels** (zero rounded colored pill badges):
  - Amber — `Awaiting review`
  - Purple (`#433B88`) — `In progress`
  - Turquoise (`#00A8A8`) — `Received`
  - Dark teal (`#006B6B`) — `Completed`
  - Red — `Rejected`
  - Gray (`#788397`) — `Cancelled`
- **Privacy & Integrity Rules**: Zero customer names, phone numbers, or street addresses exposed anywhere (only delivery area `city` + `postalCode` matching `OrderDeliverySchema`). Fixture notice banner (`ReturnsFixtureNote`) rendered only in fixture mode (`!(import.meta.env.PROD && import.meta.env.MODE !== 'fixtures') && mode === 'fixtures'`).

---

## 4. Proposed Frontend-Only Fixture Domain Model & Workflow (For Owner Approval)

> **ARCHITECTURAL RECOMMENDATION:** Because `@myoon/contracts` shares a strict contract boundary with future SQL proposals (`SELLER_RPC_CATALOG`) and §23 prohibits unapproved shared contract changes, keep all proposed Phase 8 domain types and repository interfaces scoped inside **`seller_portal/src/features/returns/domain/`** (mirroring `SalesReportRepository` in `src/features/dashboard/domain/sales-report-repository.ts`) backed by `src/fixtures/returns.ts` in fixture builds and fail-closed `RepositoryError('not_configured')` in `not-configured-repositories.ts` for production/Supabase builds. Promote schemas to `@myoon/contracts` only once SQL Proposal 031 and business policies are approved.

### 4.1 Separated State Machines (Four Independent Concerns)

To avoid inventing premature policy coupling (e.g., assuming receipt equals refund or restock), the proposed fixture model tracks four distinct states:

1. **Return Lifecycle (`ReturnStatus`)**:
   - `'awaiting_review'` — New customer return request submitted; awaiting boutique response or MYOON triage.
   - `'in_progress'` — Return authorized/open for reverse pickup; delivery partner collection in motion.
   - `'received'` — Parcel physically handed back to the boutique (`delivered_to_store`); ready for factual QC recording.
   - `'completed'` — Return workflow finalized after MYOON/seller processing (distinct from refund settlement).
   - `'rejected'` — Return request closed/declined per recorded MYOON platform ruling (not unilaterally decided by boutique without policy).
   - `'cancelled'` — Customer withdrew the return request before pickup.
2. **Reverse Logistics (`ReturnCollectionStatus`)**:
   - `'not_scheduled' | 'pickup_scheduled' | 'picked_up' | 'delivered_to_store' | 'cancelled'`
   - Fields: `shipmentReference: string | null` (e.g., synthetic `RET-SHP-FX1001`), `area: { city: string; postalCode: string }` (zero street/phone PII), `scheduledAt`, `collectedAt`, `receivedAt` (timestamps only where recorded; no fake courier maps or invented ETAs).
3. **Returned-Product Quality Inspection (`ReturnInspection`)**:
   - `outcome`: `'pending' | 'passed' | 'issue_reported'`
   - Factual checklist recorded by boutique on `received` returns (optional/informational fields, explicitly marked non-punitive until MYOON inspection policy is approved):
     - `correctItemReceived: boolean | null`
     - `sizeAndColorMatch: boolean | null`
     - `quantityReceived: number | null`
     - `tagsAndPackagingIntact: boolean | null`
     - `conditionNote: string` (e.g., `"Unworn with tag intact"`, `"Missing drawstring"`, `"Stain near hem"`)
     - `inspectedAt: string | null`, `inspectedByRole: StoreStaffRole | null`
   - **Hard Safety Guardrails (§12)**: Recording QC observations **never** automatically adjusts `offer_variant_stock`, marks an item sellable, rejects a customer refund, calculates deductions, or penalizes either party. Instead, once `received`, the detail panel links to `/s/:storeId/inventory` (where `StockModal` already offers manual `'Returned by customer'` stock adjustment).
4. **Refund Summary (`ReturnRefundSummary`)**:
   - `refundStatus`: `'not_initiated' | 'pending' | 'completed' | 'on_hold'`
   - Fields: `originalPaymentMethod: PaymentMethod`, `originalItemAmountPaise: Paise`, `requestedRefundAmountPaise: Paise`, `approvedRefundAmountPaise: Paise | null`, `refundReference: string | null`, `refundedAt: string | null`, `statusNote: string`
   - Strictly preserves integer `Paise` and authoritative server/fixture values — **zero** client-side calculation of GST credit notes, shipping deductions, commission reversals, cancellation fees, or COD refund payouts.

### 4.2 Return Reasons & Dispute / Seller Protection Record

- **Synthetic Return Reason Codes (explicitly tagged as research placeholders for fixture UI, pending §16 Policy #2/#4 approval)**:
  - `'size_or_fit'` (*Incorrect size / poor fit*)
  - `'damaged_item'` (*Damaged on arrival*)
  - `'defective_quality'` (*Defective stitching / fabric issue*)
  - `'wrong_item_sent'` (*Incorrect item received*)
  - `'not_as_described'` (*Not as described*)
  - `'missing_item'` (*Missing accessory / quantity*)
  - `'changed_mind'` (*Customer changed mind*)
  - Paired with `customerNote: string` (synthetic explanation, no customer identity/PII) and `submittedEvidenceCount: number` (metadata placeholder if customer attached photos; no unsafe external URLs).
- **Dispute / Issue Report (`ReturnDispute`)**:
  - `caseId: string`, `reason: 'wrong_item_returned' | 'damaged_return' | 'missing_parts_or_quantity' | 'used_or_tampered' | 'other'`
  - `status`: `'open' | 'under_review' | 'resolved'`
  - `sellerNote: string`, `myoonResponse: string | null`, `openedAt: string`, `updatedAt: string`
  - Fixture-only simulated **"Report issue to MYOON"** workflow clearly labeled as simulated (zero claims of real reimbursement SLA, automatic compensation, or guaranteed protection).

### 4.3 Proposed Role & Store-Status Authorization Rules

| Action / Surface | Proposed Capability Gate (Reusing `roles.ts`) | Owner | Manager | Staff | Suspended Store | Pending / Draft Store |
|---|---| :---: | :---: | :---: | :---: | :---: |
| View `Returns & refunds` nav, list, and detail page | `orders.view_and_advance` | ✓ | ✓ | ✓ | ✓ (read-only) | ✗ (hidden + denied) |
| Confirm return physically received (`in_progress` → `received`) | `orders.view_and_advance` *(Owner approval option: restrict to `orders.cancel_and_review`)* | ✓ | ✓ | ✓ *(pending approval)* | ✗ (read-only) | ✗ |
| Record factual quality inspection observations on `received` return | `orders.view_and_advance` *(Owner approval option: restrict to `orders.cancel_and_review`)* | ✓ | ✓ | ✓ *(pending approval)* | ✗ (read-only) | ✗ |
| Add boutique review response / request info on `awaiting_review` | `orders.cancel_and_review` | ✓ | ✓ | ✗ | ✗ | ✗ |
| Submit simulated issue / dispute report to MYOON (`received` / `completed`) | `orders.cancel_and_review` | ✓ | ✓ | ✗ | ✗ | ✗ |
| Unilateral return rejection or manual refund trigger / block | **Omitted** (requires approved policy §16 #7 & #9) | — | — | — | — | — |

Conventions enforced on every call:
- Store-scoped and user-scoped React Query keys (`['returns', userId, storeId, ...]`).
- Dialogs close cleanly and cached return queries reset immediately on active store switch or persona switch.
- Monotonic `revision` compare-and-set check (`REVISION_MISMATCH` reloads latest return state safely).
- `id` lookup for another store's return yields `not_found` (`404`-equivalent isolation).

### 4.4 Proposed Screen Architecture (`/s/:storeId/returns` & `/s/:storeId/returns/:returnId`)

1. **Main Page — `Returns & refunds` (`/s/:storeId/returns`)**:
   - **Header**: Title `Returns & refunds`, supporting text `Manage return requests, returned products and refund updates for your store.`, plus fixture-gated `ReturnsFixtureNote`.
   - **Operational KPI Strip (5 compact cards matching Store Overview/Inventory height)**: `Total returns`, `Awaiting review`, `In progress`, `Received`, `Completed` — computed purely from the store's fixture return counts (`total` + status tabs; never fabricated growth deltas).
   - **Filter & Search Bar**:
     - Turquoise selected-tab bar (`All returns`, `Awaiting review`, `In progress`, `Received`, `Completed`, `Rejected`).
     - Search input (`Return reference` e.g. `RET-1001` or `Order reference` e.g. `MY-...`), Reason select, Refund status select, Date range select (`All dates`, `Last 7 days`, `Last 30 days`), Sort select (`Newest first`, `Oldest first`), Page size/Pagination controls, and `Reset filters`. All parameters synced to URL search params.
   - **Responsive Presentation (`1920×1080` down to `360×800`)**:
     - `> 1180px` Desktop: Clean 7-column table (`Return`, `Product`, `Requested`, `Reason`, `Amount` clearly distinguishing `Requested` vs `Approved` paise + payment/refund status, `Status` dot+text, `Action`).
     - `681px–1180px` Tablet / Narrow Laptop (covers `768`, `1024`, `1100`): Clean 2-column responsive return cards preventing cramped wrapping.
     - `≤ 680px` Mobile (`390×844`, `360×800`): 1-column readable return cards with `>= 44px` tap targets and bottom-nav clearance.
2. **Return Detail Page (`/s/:storeId/returns/:returnId`)** (modeled on [OrderDetailPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/orders/presentation/OrderDetailPage.tsx)):
   - **Header**: `← All returns`, Return reference (`RET-...`), Link to original order (`/s/:storeId/orders/:orderId`), current `ReturnStatus` (dot+text), request timestamp.
   - **Primary Column**:
     - *Returned items table*: `ProductThumb`, product name, SKU, size/color, purchased qty vs return-requested qty, item amount (`Paise`), distinguishing partial-order vs full-order return items.
     - *Return information & Review*: Recorded reason, customer explanation, customer evidence indicator, current MYOON/seller review note, and authorized review response action (`awaiting_review`).
     - *Quality inspection card*: Displays recorded QC observations (`pending` / `passed` / `issue_reported`), action modal to record factual inspection notes (`received` returns), explicit reminder that stock is not auto-restored + link to Inventory when applicable.
     - *Dispute / Seller protection card*: Displays existing case details (`open` / `under_review` / `resolved`) + MYOON response, or simulated `Report issue to MYOON` action for discrepant received returns.
   - **Secondary Column**:
     - *Authorized actions summary* & fixture boundary disclosure.
     - *Reverse logistics card*: Collection status (`pickup_scheduled`, `picked_up`, `delivered_to_store`), synthetic `RET-SHP-...` reference, area (`city`, `postalCode` only), recorded collection/receipt timestamps, and `Confirm return received` action where applicable.
     - *Refund summary card*: Explicitly separated from Return status (`Payment method`, `Original item amount`, `Requested refund`, `Approved refund` or `Pending ruling`, `Refund status`, `Refund reference`, `Refund date`).
     - *Return progress timeline*: Chronological recorded events only.

### 4.5 Proposed Fixture Dataset Coverage (All Required §18 States)

Anchoring synthetic returns to existing delivered `ORDER_SEED` rows in [orders-seed.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/fixtures/orders-seed.ts) ensures real SKU, HSN, variant, thumbnail, and paise consistency:
- `devfx-indigo-loom` (`seq 9, 10, 11, 12, 21`): covers `awaiting_review`, `in_progress` (`pickup_scheduled` & `picked_up`), `received` (awaiting QC), `completed` (`refundStatus: 'pending'` AND `refundStatus: 'completed'` to visually prove separation!), `rejected` (with recorded MYOON reason), `received` + active `dispute` (`under_review` / `resolved`), partial multi-item return (`seq 10` or `seq 12`), and COD vs Online payment orders.
- `devfx-kora-threads` (`seq 15`): separate store dataset verifying strict cross-store isolation (`devfx-indigo-loom` returns return `not_found` under `devfx-kora-threads`).
- `devfx-mira-handloom` (`suspended` store): historical read-only return verifying suspended-store read access + disabled mutations.
- Plus full support for `empty`, `error`, `slow` fixture scenarios, no-search-results reset state, staff read/restricted state, and `REVISION_MISMATCH` stale-update reload.

---

## 5. Owner Business Policy Decision Register (§16)

> **Rule (§16 & §23):** Zero business policies below are finalized or implemented in code. Every item awaits explicit owner sign-off.

| # | Policy Area | Marketplace Examples | Options for MYOON | Trade-offs | Recommended Approach | Approval Status |
|---|---|---|---|---|---|---|
| **1** | **Return window by product category** | Meesho (`7` days RVP); Myntra / Flipkart Fashion (`7–14` days by sub-category); Amazon India Fashion (`10` days). | **A:** Uniform `7` days from delivery.<br>**B:** Category-tiered (`7` days standard apparel, `3` days festive/delicate handloom, `0` non-returnable).<br>**C:** Fixed `14` days marketplace-wide. | Longer windows raise buyer trust but increase boutique working-capital tie-up and wardrobing risk on occasion wear (`sarees`, `lehengas`, `jackets`). | **Option A or B (`7` days default, shorter/stricter window on high-value handloom/festive wear)** enforced server-side against `delivered_at`. | **Pending owner decision** |
| **2** | **Return eligibility & exclusions** | Myntra / Amazon exclude innerwear, altered garments, missing seal tags, and washed/worn items; Shopify lets merchants mark final-sale items. | **A:** Exclude custom/altered items, innerwear, earrings/hygiene items, and broken tag seals.<br>**B:** Allow returns on all categories unless defective exclusions apply.<br>**C:** Defect/wrong-item-only returns on made-to-order goods. | Broad exclusions protect small artisans from wardrobing but require clear customer-app disclosure before checkout. | **Option A** — permit defect/wrong-item claims on all orders, while excluding buyer-remorse returns on altered/innerwear/unsealed items. | **Pending owner decision** |
| **3** | **Exchange policy** | Myntra / Loop Returns / Return Prime prioritize instant size exchanges before refunding; Shopify treats exchanges cleanly on the order; Meesho focuses on refunds/RVP + limited exchanges. | **A:** Refund-only in V1 (customer reorders new size).<br>**B:** Same-SKU size exchange within same boutique.<br>**C:** Store-credit / exchange bonus incentives. | Instant exchange adds complex dual-leg stock reservation and rider-swap choreography (high SQL/dispatch cost for hyperlocal V1). | **Option A (Refund-first for V1)** while keeping size/variant data structured for V2 same-store size exchanges. | **Pending owner decision** |
| **4** | **Size and fit return handling** | Myntra allows try-on with intact tag loop; Return Prime requires structured size reason (`Too small`, `Too large`, `Fit issue`). | **A:** Eligible for return within window if unworn with original tags/seal intact.<br>**B:** Free pickup once per order; subsequent size returns incur fee.<br>**C:** No size returns unless store chart was inaccurate. | Boutique clothing depends heavily on size-confidence; blocking fit returns hurts conversion, while unlimited free fit returns encourage bracketing. | **Option A** paired with structured size-feedback analytics and mandatory intact garment/tag requirement. | **Pending owner decision** |
| **5** | **Return shipping charges** | Meesho charges suppliers weight-based reverse shipping on RVP (not RTO); Flipkart deducts reverse fee on seller-fault & shared tiers; Amazon deducts label fees for buyer-remorse in some categories or funds RFS. | **A:** MYOON subsidizes reverse delivery during launch.<br>**B:** Fault-based split (seller pays on wrong/defective/poor quality; platform/customer covers fit/remorse).<br>**C:** Flat reverse-delivery charge deducted from seller settlement per RVP. | Charging sellers on all returns lowers margins for boutique garments; full platform subsidy increases burn rate on hyperlocal riders. | **Option B (Fault-attributed)** once settlement adjustments ship; during launch, decide temporary promotional cap. | **Pending owner decision** |
| **6** | **Seller vs MYOON responsibility** | Flipkart SPF / Amazon SAFE-T compensate sellers when courier loses/damages return in transit; sellers bear blame for wrong SKU, missing parts, or manufacturing defects. | **A:** Clear liability matrix: Boutique liable for wrong SKU/defect/packing; Rider/MYOON liable for transit loss/damage; Customer liable for used/swapped parcel.<br>**B:** Uniform `50/50` cost share.<br>**C:** Seller absorbs all non-RTO returns. | Clear liability requires handover OTP/photo evidence at both forward dispatch (`Proposal 018`) and reverse delivery so transit vs customer vs seller fault is provable. | **Option A** backed by outbound handover checks and doorstep reverse-handover confirmation. | **Pending owner decision** |
| **7** | **Seller acceptance & rejection authority** | Amazon RFS auto-authorizes in-policy returns and pushes disputes post-hoc to SAFE-T; Flipkart/Meesho auto-approve valid-window customer returns; Shopify gives direct merchant approve/decline control. | **A:** Auto-authorize in-policy requests (seller views & disputes discrepancies after physical receipt).<br>**B:** Seller manual review gate on all returns (`24h` SLA, auto-approve on timeout).<br>**C:** Hybrid: auto-authorize fit/damage with photo; seller reviews out-of-policy/exception requests. | Unilateral seller rejection causes high customer friction and marketplace escalation overhead; full auto-authorization without dispute protection alienates boutiques. | **Option C (Hybrid with MYOON-governed policy)** — auto-authorize standard in-policy requests or escalate exceptions; sellers contest failed physical returns via structured dispute rather than silently refusing customers. | **Pending owner decision** |
| **8** | **Quality inspection criteria** | Myntra verifies serialized plastic tag loop + stain/odor/wash check; Meesho requires continuous uncut unboxing video + reverse waybill photo for claims. | **A:** Standard apparel checklist (SKU/variant match, quantity, intact tags/packaging, unworn/no stains) + optional photos.<br>**B:** Compulsory continuous unboxing video for any discrepancy claim.<br>**C:** Rider doorstep QC before pickup (hyperlocal visual check). | Rider doorstep QC catches obvious swaps/missing tags early (saving reverse trips) but lengthens rider dwell time; warehouse QC with photo/video is lower friction for riders. | **Option A + C light doorstep check** (rider checks parcel/garment presence & tag where feasible; boutique records structured QC checklist + photo proof on receipt). | **Pending owner decision** |
| **9** | **Refund initiation & completion rules** | Amazon RFS refunds on first carrier scan; Shopify separates refund click until receipt/inspection; Flipkart/Myntra often refund on doorstep pickup QC pass or warehouse receipt for high-risk orders. | **A:** Refund initiated after boutique confirms physical receipt (`received`) / QC window (e.g., `24–48h` auto-release).<br>**B:** Instant refund on rider pickup scan.<br>**C:** Two-tier: pickup scan for trusted buyers/low-value, post-receipt for high-value handloom/sarees. | Pickup-scan refunds delight customers but expose MYOON/boutiques to swapped-rag or empty-parcel fraud on high-value ethnic wear. | **Option C (Risk-tiered, defaulting to post-receipt / short QC verification window for high-value boutique pieces)**. | **Pending owner decision** |
| **10** | **Cash-on-delivery (COD) refund methods** | Indian marketplaces refund COD via UPI VPA, IMPS bank transfer (collected in customer app), or instant platform wallet credit (`021` `payment_refunds` currently supports only `payment_attempts`). | **A:** Customer selects UPI VPA / verified bank account payout via Cashfree Payouts or optional MYOON store credit.<br>**B:** Store credit / wallet only for COD orders.<br>**C:** Bank NEFT/IMPS only. | Store-credit-only hurts COD conversion and can violate consumer expectations; UPI/bank payouts require a verified payout rail (separate from Cashfree Payment Gateway capture reversals). | **Option A (UPI/IMPS payout rail + optional store credit)** implemented via backend outbox & Cashfree Payouts before live launch. | **Pending owner decision** |
| **11** | **Partial refunds** | Shopify supports line-item & quantity-level partial refunds + custom amount overrides; Indian marketplaces predominantly refund whole line items (`order_item_id × qty`) rather than arbitrary restocking deductions. | **A:** Exact line-item & quantity refunds (`unit_price_paise × returned_qty`, proportional tax), zero arbitrary restocking deductions.<br>**B:** Allow percentage condition deductions (`10–30%`) if packaging/tags missing.<br>**C:** Full-order returns only. | Multi-item boutique orders (`seq 2, 3, 5, 10, 12` in `ORDER_SEED`) clearly require single-item/partial-qty returns; arbitrary partial deductions create tax/GST complexity and buyer disputes. | **Option A (Line-item & quantity-based)** — server-computed proportional item price & GST from `order_items`. | **Pending owner decision** |
| **12** | **Seller settlement adjustments** | `Proposal 021` already defines `orders_private.store_settlements` (`transferred`, `clawed_back`, `disputed`); commission reversal & GST credit notes are handled per payout cycle. | **A:** Deduct net seller credit from upcoming unsettled payouts (`clawed_back` / adjustment ledger entry), reversing platform commission proportionally.<br>**B:** Separate seller invoice / wallet debit if payout already transferred.<br>**C:** Hold seller settlement until return window closes (`T+7` days after delivery). | Holding payouts (`C`) delays seller cashflow for `7+` days; netting from next payout (`A`) works cleanly for active stores but needs negative-balance recovery for low-volume stores. | **Option A with negative-balance carry-forward** designed cleanly with Phase 9 (Payments & Settlements). | **Pending owner decision** |
| **13** | **Returned stock restoration** | Shopify provides an explicit manual **Restock** toggle separate from return receipt; Meesho/Flipkart do not blindly make damaged returns live until warehouse sorting. | **A:** Never auto-restock; seller reviews QC outcome and manually adjusts sellable stock in Inventory (using existing `'Returned by customer'` reason).<br>**B:** Opt-in confirmation checkbox on `Passed QC` (`"Add N sellable units back to inventory"` logged to `inventory_adjustments` under `stock.adjust`).<br>**C:** Auto-restock on every return completion. | Option C risks overselling stained/damaged items (`§12` explicitly forbids auto-restocking). Option A is safest now; Option B improves speed once QC rules are approved. | **Option A for current phase**, evolving to **Option B** with `stock.adjust` authorization and `inventory_adjustments` audit ledger link. | **Pending owner decision** |
| **14** | **Dispute escalation** | Flipkart SPF (`14`-day claim window, `~12`-day review, `7`-day appeal); Amazon SAFE-T (`30`-day window); Meesho (`7`-day claim window). | **A:** Fixed claim window (e.g., `7` days from `delivered_to_store`) + mandatory photo/order proof + admin review queue in `admin_panel`.<br>**B:** Platform support chat ticket only.<br>**C:** Automated instant reimbursement up to threshold. | Needs admin queue in `admin_panel` (`Proposal 030`/`031`) and clear evidence requirements so boutique owners trust MYOON without opening a reimbursement loophole. | **Option A** with transparent evidence checklist, explicit SLA target, and admin audit trail. | **Pending owner decision** |
| **15** | **Fraud & abuse prevention** | Myntra serialized plastic tag loops mapped at packing; Meesho OTP reverse handover + parcel acceptance rules; buyer return-ratio scoring. | **A:** OTP/pin confirmation on reverse handover (`Proposal 018` pattern), buyer return-frequency monitoring (admin-side), and optional serialized seal-tag ID field on high-value items.<br>**B:** Mandatory unboxing/packing video on every order.<br>**C:** Limit COD for repeat high-return customers. | Mandatory video on every ₹499 tee adds heavy friction for small boutiques; OTP handover + high-value seal tags + repeat-abuser COD gating balance protection and UX. | **Option A + C** (reverse handover OTP, optional seal tag ID for high-value ethnic garments, and admin-managed abuse thresholds). | **Pending owner decision** |

---

## 6. Outstanding Backend & Shared Contract Requirements

When owner approval is granted for Phase 8 and future backend work resumes (separate from the current frontend milestone):

1. **New SQL Proposal (Suggested: `Proposal 031 — Returns, Inspections, Refunds & Disputes`, after `024–030`)**:
   - `public.order_returns`: `id`, `return_reference`, `order_id`, `store_id`, `customer_user_id`, `status`, `reason_code`, `reason_note`, `revision`, timestamps, with RLS hiding `customer_user_id` and customer PII (`city`/`postal_code` only in seller reads).
   - `public.order_return_items`: links `return_id` → `order_item_id`, `quantity_returned` (bounded `1..order_items.quantity`, preventing duplicate cumulative returns > purchased qty), authoritative item & tax refund amounts in `Paise`.
   - `public.order_return_events`: append-only tamper-protected timeline (`before update or delete` trigger matching `Proposal 011`).
   - `orders_private.return_collections` & reverse `delivery_assignments` + handover OTP: tracks pickup scheduling, rider collection, and boutique doorstep delivery confirmation without exposing rider phone numbers.
   - `public.order_return_inspections`: factual boutique QC checklist (`correct_item`, `size_color_match`, `qty_received`, `tags_intact`, `notes`, `inspected_by`).
   - `public.payment_refunds` extension (extending `Proposal 021`): nullable `return_id`, support for `cash_on_delivery` UPI/IMPS payout references alongside Cashfree online refunds, plus partial/line-item refund amounts.
   - `public.order_return_disputes`: structured dispute submissions, evidence storage references (private bucket + verification), MYOON admin decisions, and linkage to `orders_private.store_settlements` adjustments.
2. **Authoritative Server RPCs (`SECURITY DEFINER`, `set search_path = ''`, `p_request_id` idempotency, row locking, capability checks)**:
   - Seller read RPCs: `seller_returns_list(p_store_id, p_query)` and `seller_return_get(p_store_id, p_return_id)` returning `not_found` for foreign stores.
   - Seller mutation RPCs (aligned to final approved policies): `seller_return_respond`, `seller_return_confirm_receipt`, `seller_return_record_inspection`, `seller_return_open_dispute`.
3. **Contract Promotion (`@myoon/contracts`)**:
   - Once SQL Proposal 031 is approved, promote the frontend-only types from `seller_portal/src/features/returns/domain/` into `packages/contracts/src/domain/seller-returns.ts` and `packages/contracts/src/rpc/seller-returns.ts`, register them in `SELLER_RPC_CATALOG`, and enforce `roleHasCapabilityHint` parity in `roles.ts`.

---

## 7. Recovery Backup & Deferral Gate

- **Pre-Phase-8 Recovery Snapshot Retained**: [recovery README](file:///C:/Users/Tharun/MYOON/docs/recovery/2026-11-25-returns-phase8-preapproval/README.md) (`9` files preserved verbatim).
- **Files Modified in Application / Contracts**: **None (`0` files)** — zero Returns & Refunds routes, sidebar entries, repositories, fixtures, or SQL migrations were added.
- **Current Status**: **DEFERRED — awaiting future client policy approval.** Proceeds to [MYOON_SELLER_PHASE9_PAYMENTS_SETTLEMENTS.md](file:///C:/Users/Tharun/MYOON/docs/MYOON_SELLER_PHASE9_PAYMENTS_SETTLEMENTS.md).
