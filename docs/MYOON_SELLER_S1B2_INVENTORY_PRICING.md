# MYOON Seller Portal — Stage S1B-2: Inventory & Pricing Management Report

**Stage:** S1B-2 (Inventory & Pricing Management)  
**Date:** 2026-11-12  
**Status:** Acceptance review remediation complete (see section 8) — waiting for owner review  
**Execution Mode:** Native  
**Workspace:** `C:\Users\Tharun\MYOON`  

---

## 1. Executive Summary

Stage S1B-2 delivers the complete **Inventory and Pricing Management** experience for the MYOON Seller Portal under `/s/:storeId/inventory`.

All tasks defined in the Stage S1B-2 specification have been implemented, tested, and verified using synthetic frontend fixtures adhering strictly to all project constraints:
- **Zero hosted Supabase or database connections** and no SQL migrations deployed.
- **Customer App (`customer_app`) is untouched and strictly read-only**; the recovery copy (`C:\Users\Tharun\customer_app`) remains untouched.
- **Admin Panel is untouched**.
- **No Git commits or pushes**.
- **All S1A and S1B-1 foundations are preserved**.

---

## 2. Delivered Features & Components

### 2.1 Route-Level Code Splitting & Performance
- Implemented lazy loading in `seller_portal/src/app/lazy-routes.tsx` for all major portal routes (`InventoryListPage`, `ProductListPage`, `ProductDetailPage`, `ProductEditorPage`, `DashboardPage`).
- **Performance Results:**
  - Main bundle chunk reduced from **611.19 kB** (which triggered Vite chunk size warnings) down to **336.97 kB** (gzip: **102.13 kB**) — a **~45% size reduction** with zero chunk size warnings!
  - `InventoryListPage` bundle chunk is isolated to **25.01 kB** (gzip: **6.74 kB**).
  - Security scan (`scan:bundle`) verified 36 production files in `dist/` with **0 leaks, secrets, or credential violations**.

### 2.2 Inventory Screen (`/s/:storeId/inventory`)
- Desktop responsive data table (`≥1024px`) displaying product thumbnail, name, variant attributes (size, color), SKU, selling price, strikethrough original price, stock badge with low-stock warnings, listing availability switch, last updated timestamp, and action buttons.
- Mobile and tablet card layout (`<1024px`) via responsive media query mounting (`useMediaQuery('(max-width: 1023px)')`), preventing duplicate DOM elements and accessibility collisions.
- Search filter by product name, variant title, or SKU.
- Stock status filters:
  - **All Stock** (full catalog)
  - **In Stock** (stock > 3)
  - **Low Stock** (stock between 1 and 3 units; initial threshold `3`)
  - **Sold Out** (stock exactly 0, never conflated with unentered)
  - **Stock Not Entered** (`null` stock quantity preserved as unknown, distinct from zero)
- Sorting options:
  - Product Name (A–Z)
  - Stock (Low to High)
  - Stock (High to Low)
  - Recently Updated

### 2.3 Stock Management Modal (`StockModal.tsx` & `StockHistoryView.tsx`)
- Tabbed dialog supporting two distinct operations:
  1. **Set Exact Count:** Overwrites stock with an audited physical inventory count (numeric, non-negative).
  2. **Adjust by Amount (+/-):** Adjusts current stock with a signed delta (positive adds stock, negative deducts stock), enforcing that resulting stock never drops below 0.
- Mandatory adjustment reason: selectable common categories (*Restock from workshop*, *Damaged or defective goods*, *Inventory audit count*, *Customer return*, *Other*) plus required custom explanation for *Other*.
- Optimistic Concurrency Control: Compares `expectedRevision` against the catalog record revision; cleanly displays a non-destructive conflict message if stock was modified concurrently elsewhere.
- Idempotency Protection: Reuses `requestId` and payload fingerprinting. Repeated identical requests return existing results without double adjustments; conflicting payloads with reused IDs are rejected with `IDEMPOTENCY_KEY_REUSED`.
- Simulated Ledger: Collapsible history view displaying chronological adjustment entries (previous count, new count, signed delta, reason, timestamp, and actor).

### 2.4 Price Management Modal (`PriceModal.tsx`)
- Two-stage price adjustment workflow for authorized Owners and Managers:
  - **Stage 1 (Edit):** Input in Indian Rupees with exact arithmetic conversion to integer paise (`1 INR = 100 paise`), optional original price input, and discount validation (original price must exceed selling price).
  - **Stage 2 (Review & Confirm):** Accessible confirmation view highlighting existing price, proposed price, price difference, percentage change, and calculated discount.
- Held for review (revised in section 8): the server decides whether a price change needs MYOON review. A held change does not alter the live price; the dialog and the list show "Price change pending review".

### 2.5 Product Availability Switch (`AvailabilitySwitch.tsx`)
- Direct toggle switch for offer listing status (`Listed` / `Not Listed`).
- Decoupled from administrative moderation: Sellers cannot override moderation status. If a product is `rejected` or `suspended` by MYOON moderation, listing activation is blocked with a descriptive banner.

---

## 3. Role Restrictions & Store Scoping

| Role / Store Status | View Inventory | Adjust Stock (with Reason) | Edit Prices | Toggle Listing Availability |
|---|:---:|:---:|:---:|:---:|
| **Owner** | Yes | Yes | Yes | Yes |
| **Manager** | Yes | Yes | Yes | Yes |
| **Staff** | Yes | Yes | No (Disabled + Tooltip) | No (Disabled + Tooltip) |
| **Suspended Store** | Yes (Read-Only) | No (Disabled) | No (Disabled) | No (Disabled) |
| **Foreign Store** | No (404/Denied) | No | No | No |

- Invalidation and Store Switching: Explicit cache invalidation across Inventory, Products, and Dashboard queries ensures that switching accounts or stores immediately purges stale cache data.

---

## 4. Contracts & RPC Schemas (`@myoon/contracts`)

Added proposed contract definitions in `packages/contracts/src/rpc/seller-inventory.ts` and `domain/inventory.ts`:
- `SellerStockSetInputSchema` & `SellerStockSetOutputSchema` (`seller_stock_set` RPC)
- `SellerStockAdjustInputSchema` & `SellerStockAdjustOutputSchema` (`seller_stock_adjust` RPC)
- `SellerOfferSetPriceInputSchema` & `SellerOfferSetPriceOutputSchema` (`seller_offer_set_price` RPC)
- `SellerOfferSetActiveInputSchema` & `SellerOfferSetActiveOutputSchema` (`seller_offer_set_active` RPC)
- `InventoryAdjustmentHistoryEntrySchema` & `InventoryListQuerySchema`
- `PendingPriceChangeSchema` and `variantlessVariantId` (added in section 8). No review threshold is part of the contract.

---

## 5. Test & Verification Results

### 5.1 Verification Pipeline Summary (`npm run verify:seller`)
```
> verify:seller
> npm run verify --workspace @myoon/contracts && npm run verify --workspace @myoon/seller-portal

@myoon/contracts:
- tsc --noEmit: Passed (0 errors)
- vitest: 6 test files, 57 passed (57)

@myoon/seller-portal:
- tsc -b --noEmit: Passed (0 errors)
- eslint . --max-warnings 0: Passed (0 errors, 0 warnings)
- vitest: 12 test files, 103 passed (103)
- vite build: Passed (Main chunk: 336.97 kB, Inventory: 25.01 kB)
- scan:bundle: 36 files scanned, 0 secret/leak violations
```

### 5.2 Browser & Accessibility Tests (Playwright)
```
> playwright test e2e/inventory.spec.ts e2e/a11y.spec.ts
Running 36 tests across 3 workers (mobile-360, tablet-768, desktop-1280)
- inventory.spec.ts: 21 passed (7 tests × 3 viewports)
- a11y.spec.ts: 15 passed (5 suites × 3 viewports, 0 WCAG 2.1 AA violations)
Total: 36 passed (45.4s)
```

### 5.3 Responsive Screenshot Captures
Screenshots are in `docs/screenshots/s1b2/`, named `<viewport>-<step>.png` for mobile-360, tablet-768 and desktop-1280. They were regenerated after the remediation in section 8 (33 files).

---

## 6. Modified & Created Files Summary

### `@myoon/contracts`
- `packages/contracts/src/domain/inventory.ts` *(new)*
- `packages/contracts/src/rpc/seller-inventory.ts` *(new)*
- `packages/contracts/src/index.ts` *(updated)*
- `packages/contracts/test/inventory.test.ts` *(new)*

### `@myoon/seller-portal`
- `seller_portal/src/features/inventory/domain/inventory-repository.ts` *(new)*
- `seller_portal/src/features/inventory/presentation/inventory-labels.ts` *(new)*
- `seller_portal/src/features/inventory/presentation/inventory-queries.ts` *(new)*
- `seller_portal/src/features/inventory/presentation/inventory-queries.test.ts` *(new)*
- `seller_portal/src/features/inventory/presentation/StockHistoryView.tsx` *(new)*
- `seller_portal/src/features/inventory/presentation/StockModal.tsx` *(new)*
- `seller_portal/src/features/inventory/presentation/StockModal.test.tsx` *(new)*
- `seller_portal/src/features/inventory/presentation/PriceModal.tsx` *(new)*
- `seller_portal/src/features/inventory/presentation/PriceModal.test.tsx` *(new)*
- `seller_portal/src/features/inventory/presentation/AvailabilitySwitch.tsx` *(new)*
- `seller_portal/src/features/inventory/presentation/InventoryListPage.tsx` *(new)*
- `seller_portal/src/features/inventory/presentation/InventoryListPage.test.tsx` *(new)*
- `seller_portal/src/shared/styles/inventory.css` *(new)*
- `seller_portal/src/fixtures/inventory.ts` *(new)*
- `seller_portal/src/fixtures/inventory.test.ts` *(new)*
- `seller_portal/src/fixtures/index.ts` *(updated)*
- `seller_portal/src/app/repositories.ts` *(updated)*
- `seller_portal/src/app/not-configured-repositories.ts` *(updated)*
- `seller_portal/src/app/lazy-routes.tsx` *(new)*
- `seller_portal/src/app/routes.tsx` *(updated)*
- `seller_portal/src/shared/lib/query-keys.ts` *(updated)*
- `seller_portal/src/main.tsx` *(updated)*
- `seller_portal/e2e/inventory.spec.ts` *(new)*
- `seller_portal/e2e/screenshots-inventory.spec.ts` *(new)*
- `seller_portal/e2e/a11y.spec.ts` *(updated with S1B-2 checks)*

---

## 7. Remaining Work & Blockers for Stage S1B-3

### 7.1 Stage S1B-3 Scope (Bulk Operations & Analytics)
- Bulk stock update via CSV export/import with validation previews.
- Low-stock email/dashboard alerts configuration.
- Store inventory turnover and stockout risk analytics.
- Real-time stock reservation sync considerations.

### 7.2 Open Policy Items Pending Business Approval
- **Price Review Threshold:** Which price changes MYOON holds for review is an open business decision. The fixture uses simulation values (50% increase, 30% decrease) in `seller_portal/src/fixtures/price-review.ts` only; they are not a proposed rule.
- **Low Stock Default Threshold:** Currently defaulted to 3 units; future stages will allow per-category or per-seller threshold customization.

---

## 8. Acceptance Review Remediation (D1–D13)

The independent S1B-2 acceptance review returned HOLD. Every finding was fixed with synthetic fixtures only: no SQL, no Supabase, no changes to `customer_app` or `admin_panel`, nothing committed.

### 8.1 Fixes

| # | Defect | Fix |
|---|---|---|
| D1 | A price flagged for review went live at once | The contract separates the effective `pricePaise` from `pendingPrice` (`PendingPriceChangeSchema`). A held change leaves the live price untouched and shows "Price change pending review". Only the fixture-only `FixturePriceReviewer` (`createFixtureBackend().reviewer`, not reachable from the seller UI) can approve or reject it. The 50%/30% numbers moved out of `@myoon/contracts` into `fixtures/price-review.ts` as simulation values, and the browser no longer predicts the outcome. |
| D2 | Draft and in-review products could be listed | `setActive(true)` requires an approved product (`PRODUCT_NOT_APPROVED`) in an approved store (`STORE_NOT_APPROVED`). The switch is disabled with an accessible reason. Unlisting stays allowed. The switch label now matches the product pages ("Hidden from customers" when moderation hides a product). |
| D3 | The ledger had a hard-coded actor | Entries record the session user id and display name (`CatalogAccess.actor()`), the store, the action, old and new counts, the reason, the request id and the timestamp. |
| D4 | Unknown stock was treated as zero | Signed adjustments are refused while stock is null (`STOCK_NOT_ENTERED`), and the dialog disables the tab until an exact count exists. A first count records `adjustmentDelta: null`. |
| D5 | Missing CSS | Added `.alert` with critical, warning, success and neutral tones (they differ by border pattern as well as colour), `.btn-link` and `.pagination`. Four undefined CSS variables were mapped to existing tokens. Low-contrast hard-coded colours were replaced. |
| D6 | Any variant id was accepted | The variant must belong to the product. A one-option product accepts only `variantlessVariantId(productId)` (`VARIANT_NOT_FOUND` otherwise). |
| D7 | Conflict recovery | A revision conflict reloads the list, and the open dialog reads the live row, so the retry uses the new revision. Messages are accurate, and a new request id is issued after a final server answer. |
| D8 | A missing price showed ₹0.00 | `pricePaise` is nullable and shown as "Price not set". |
| D9 | Cache gaps | Product mutations invalidate inventory, the data-state switch covers inventory, the inventory list honours the empty scenario, and the history key is scoped to the user and store. |
| D10 | Wrong capability | Price and listing check `offers.price_and_activation`. |
| D11 | Idempotency scope | Keys are `userId:requestId`. Fingerprints are unchanged. |
| D12 | Loose limits | Stock must be a whole number from 0 to 9999, and adjustments are non-zero whole numbers, in the contract, the fixture and the dialog. List queries are bounded (page size 10–100). URL values are clamped, and a page past the end offers "Go to page 1". |
| D13 | Dialog accessibility | A new `useDialogFocus` hook traps Tab, closes on Escape and returns focus to the opener. Tabs have `aria-controls`, a `tabpanel` and arrow keys. Switches are named "Listed for sale: product, option". |

### 8.2 Verification after remediation

| Check | Result |
|---|---|
| Contracts typecheck + tests | 63/63 (was 57) |
| Portal typecheck, lint (0 warnings), tests | 143/143 (was 103) |
| Build | Main chunk 336.99 kB (102.15 kB gzip); inventory chunk 30.36 kB |
| Bundle scan | 36 files, 0 findings |
| Playwright (S1A navigation, S1B-1 products, accessibility, inventory, review fixes) × 360/768/1280 | 105/105 |
| Screenshot spec (S1B-2) | 6/6, 33 screenshots regenerated |
| `npm audit` | Unchanged: 10 moderate, ESLint toolchain only; no dependency changes |

New permanent coverage includes:
- duplicate and concurrent requests writing one ledger entry
- replay of set, adjust, price and listing requests
- caller-scoped request ids
- every moderation state and an unapproved store refused for listing
- foreign-store refusals for every inventory method
- the manager role
- unknown stock
- ledger actor attribution
- mismatched variant ids
- held prices staying off the storefront, with reviewer approve and reject
- conflict reload and retry
- focus trap and focus return
- product edits invalidating inventory
- store and account switching in the browser
- axe audits of the new states

**STOP after S1B-2 remediation for owner review. Do not begin Stage S1B-3 automatically.**

## 9. Phase 5: Inventory & Pricing Commercial UI Upgrade (24 November 2026)

Phase 5 upgraded `/s/:storeId/inventory` in `seller_portal` to match the approved Store Overview, Orders, and Products design system (`#433B88` purple primary, `#00A8A8` / `#006B6B` turquoise accents, `#F8F8FC` pearl ground, `#E9EDF8` borders/tracks, `#788397` slate copy, self-hosted `Inter` typography) while keeping `@myoon/contracts`, `src/fixtures/**`, `AppShell.tsx`, `shell.css`, and all approved modules untouched.

### 9.1 Root-Cause Fix: Store-Switching & Cache Isolation
- **Previous intermittent failure**: `useInventoryList` used global `placeholderData: keepPreviousData`, which could briefly retain the previously visited store's rows while switching stores under network latency, and React Router transitions to lazy-loaded store routes needed DOM transition readiness checks.
- **Resolution**: Replaced `keepPreviousData` in `seller_portal/src/features/inventory/presentation/inventory-queries.ts` with a store-and-user-scoped `placeholderData` guard checking `prevKey?.[0] === 'inventory' && prevKey[1] === session.userId && prevKey[2] === membership.storeId`, keyed `<InventoryStoreView key={membership.storeId} />` in `InventoryListPage.tsx`, and isolated client-side category filtering onto `['inventory-category', ...]` (explicitly invalidated alongside `queryKeys.inventory(...)` so `D9` cache invalidation checks remain clean).
- **Verified**: `15/15` passes on `npx playwright test e2e/inventory-review-fixes.spec.ts -g "store switching" --repeat-each=5 --workers=2` across `mobile-360`, `tablet-768`, and `desktop-1280`, plus a dedicated Vitest isolation regression test (`45/45` inventory unit tests passing).

### 9.2 Visual & Functional Enhancements
- **Full-width shell & KPI summary**: Full-width `.shell__main:has(> .inv)` container, lazy-page `<h1>Inventory & pricing</h1>`, `Manage products` link, and 5 store-wide metric cards (`Total Variants`, `In Stock`, `Low Stock (<=3)`, `Sold Out`, `Stock Not Entered`).
- **Filter bar & synced status tabs**: Quick tabs (`All inventory`, `In stock`, `Low stock`, `Sold out`, `Stock not entered`) synced with server counts and the `Stock` dropdown, search input (`Product`, `Variant`, or `SKU`), `Category` filter, `Sort by`, `Refresh`, removable filter chips, and `Reset filters`.
- **8-column desktop table & collapsible product groups (`> 1200px`)**: `Product` (with `ProductThumb` fixture/local previews), `Variant`, `SKU` (monospace), `Stock` (`tabular-nums`), `Selling price`, `MRP` (dedicated column showing strikethrough MRP + `-X%` discount), `Availability` (dot + plain-text `stockStatusDisplay` + `AvailabilitySwitch`), and inline `Actions` (`Adjust stock`, `Edit price`, standalone `History` icon button). Multi-variant product runs can be collapsed into an option summary row and expanded again.
- **Responsive breakpoint & mobile cards (`<= 1200px`)**: Switched from a crowding table below `1201px` to a 2-column card grid (`640px–1200px`) and 1-column mobile stack (`<= 639px` with 2x2 KPI grid, wrapped tabs, valid flat `<dl>` structure, and bottom-nav clearance padding).
- **Stock, History, and Price modals**: Updated `StockModal` (`Inter` typography, `ProductThumb` subject strip, quick delta chips `-5/-1/+1/+5/+10`, and 3-column `.inv-calc-grid` calculation preview), added standalone `StockHistoryModal` accessible from any variant row/card (even read-only for staff/suspended stores), and updated `PriceModal` with live `Current vs Proposed` price and discount % preview plus fixture-gated simulation wording (`IS_FIXTURE_BUILD`).

### 9.3 Remaining Backend & Contract Boundaries (Intentional Honesty)
- **Category filtering scope**: `InventoryListQuerySchema` does not expose a `categoryId` RPC parameter yet; `Category` filtering uses existing read-only `products` metadata (`pageSize: 100`) combined with paginated variant fetches. Adding server-side `categoryId` filtering requires updating `@myoon/contracts` and `seller_inventory_list` in SQL.
- **Offer-level pricing**: `PriceModal` clearly discloses that MYOON pricing applies at offer/product level rather than per-variant.
- **Not invented**: No bulk stock/price editor, no CSV import/export, and no fabricated reserved/on-hand split exist in contracts or backend RPCs and none are faked in the UI.
- **Recovery backup**: Pre-Phase-5 files preserved in `docs/recovery/2026-11-24-inventory-phase5/`.
- **Verification**: `@myoon/contracts` `111/111`, `seller_portal` `npm run verify` (`476/476` unit tests across `41` files, `tsc`, `eslint --max-warnings 0`, production `vite build` with `0` `.jpg` assets in `dist/assets`, `scan:bundle` `66` files passed), `npm run build:fixtures`, and Playwright + Axe `381/381` across `mobile-360`, `tablet-768`, and `desktop-1280`.

### 9.4 Phase 5 Final Polish (24 November 2026)
- **Pricing scope clarity (`PriceModal.tsx`)**: Replaced the bordered `"Pricing authority"` explanation box with plain supporting text (`"This price applies to all sizes and colors under this product offer."`), retaining Current vs Proposed previews, MRP/discount calculations, and 2-step confirmation.
- **Stock modal simplification (`StockModal.tsx`)**: Removed the duplicate `"Resulting count will be: ..."` input hint in `Adjust by amount (+/-)` mode and unified the 3-column live calculation preview (`Current stock` in `#462A20` Chocolate Brown, `Adjustment` in `#433B88` Blueberry Purple, and `Resulting stock` in `#006B6B` Dark Teal with `.inv-status--danger` for out-of-range values) with `aria-live="polite"`.
- **Product review status alignment (`InventoryListPage.tsx` & `inventory.css`)**: Reused `MODERATION_DOT`, `MODERATION_LABELS`, and `MODERATION_TEXT_TONE` from `src/features/products/presentation/product-labels.ts` to replace `.prd-tag` pills inside Inventory with `8px` dot + plain-text indicators (`Draft` grey, `Approved` turquoise/dark teal, `In review` amber, `Changes needed` red, `Suspended` red).
- **Recovery backup & screenshots**: Pre-polish files backed up under `docs/recovery/2026-11-24-inventory-final-polish/`; before/after captures saved under `docs/screenshots/inventory-final-polish/`.
- **Verification**: `@myoon/contracts` `111/111`, `seller_portal` `477/477` unit tests (`41` files), `eslint --max-warnings 0`, `scan:bundle` (`66` files, `0` `.jpg` in `dist/assets`), store-switching stability `15/15`, and full Playwright + Axe suite `381/381` (`mobile-360`, `tablet-768`, `desktop-1280`).


