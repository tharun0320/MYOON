# MYOON Seller Portal — Stage S1B-2 Implementation Plan: Inventory & Pricing Management

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the complete frontend for MYOON Seller Portal Stage S1B-2 (Inventory & Pricing Management) at `/s/:storeId/inventory`, featuring variant-level stock management, price updates, listing availability controls, role-based capabilities, simulated ledger history, proposed contracts in `@myoon/contracts`, route-level code splitting, and comprehensive verification.

**Architecture:** Domain-driven feature design within `seller_portal/src/features/inventory` backed by `SellerInventoryRepository`. Real in-memory state shared with `fixtures/products.ts` ensures product details, dashboard metrics, and inventory stay in perfect sync. Concurrency is guarded via compare-and-set revision checks, requests are deduplicated by UUID, and prices are strictly handled in integer paise. Route-level lazy loading eliminates Vite bundle warnings.

**Tech Stack:** React 19, React Router 7/8, TanStack Query 5, Zod 4, TypeScript 5/6, Vitest, Playwright, Axe-core.

**Spec:** Stage S1B-2 prompt and requirements; builds on S1A (`docs/MYOON_SELLER_S1A_FOUNDATION.md`) and S1B-1 (`docs/MYOON_SELLER_S1B1_PRODUCTS.md`).

## Global Constraints

- Frontend only: synthetic fixtures only, no real DB updates, no SQL deployment, no Supabase calls.
- Customer App (`customer_app`) is strictly READ-ONLY; old recovery copy is untouched; Admin Panel is untouched.
- No real inventory, pricing mutations, Cashfree, or Orders activation.
- No Git commit or push (per prompt restrictions).
- Preserve approved S1A foundation and S1B-1 Product Management screens without regression.
- Low-stock threshold is 3 units; null stock MUST NOT be interpreted as 0 (it represents unentered stock).
- Currency inputs are in rupees with string-arithmetic conversion to integer paise (`parseRupeesToPaise`).
- Offer listing status (`is_active`) is distinct from moderation status; a seller cannot override a rejected/suspended product.
- Browser is not the pricing authority; pricing policy remains configurable in proposed contracts marked pending business approval.

## Review Focus

1. **Null vs Zero Stock:** A variant with `stockQuantity: null` must display "Stock not entered" or similar unentered state, never "0" or "Sold out", and must not be grouped into "Sold out" filters.
2. **Revision Conflict on Concurrent Edits:** If expected revision does not match the fixture record's current revision, a clear conflict error is returned and presented to the seller ("This stock was changed somewhere else") with an action to reload latest data.
3. **Idempotency with Request IDs:** Resubmitting an adjustment with the same `p_request_id` must return the previous result without applying the quantity change twice to the stock count or appending a duplicate ledger entry.
4. **Staff Permissions Safeguard:** Staff members can view inventory and submit adjustments with a required reason, but cannot view or access pricing change controls or listing toggles.
5. **Suspended Store Safeguards:** Suspended store inventory is strictly read-only; all adjustment and pricing mutations are blocked with appropriate feedback.

---

### Task 1: Proposed Contracts in `@myoon/contracts`

**Files:**
- Create: `packages/contracts/src/domain/inventory.ts`
- Create: `packages/contracts/src/rpc/seller-inventory.ts`
- Modify: `packages/contracts/src/rpc/catalog.ts`
- Modify: `packages/contracts/src/index.ts`
- Test: `packages/contracts/test/inventory.test.ts`

**Interfaces:**
- Produces:
  - `SellerInventoryItemSchema`, `type SellerInventoryItem`
  - `InventoryAdjustmentHistoryEntrySchema`, `type InventoryAdjustmentHistoryEntry`
  - `InventoryListQuerySchema`, `type InventoryListQuery`
  - `PricingPolicyConfigSchema`, `type PricingPolicyConfig`
  - `classifyStock(stock: number | null, threshold?: number): StockStatus`
  - `SellerInventoryRpc` (`seller_stock_set`, `seller_stock_adjust`, `seller_offer_set_price`, `seller_offer_set_active`, `seller_inventory_history_list`)

- [ ] **Step 1: Write failing tests in `packages/contracts/test/inventory.test.ts`**
  - Test `classifyStock`: `null` -> `'unentered'`, `0` -> `'sold_out'`, `1`..`3` -> `'low_stock'`, `4`+ -> `'in_stock'`.
  - Test `SellerInventoryItemSchema` parsing valid variant inventory items.
  - Test `SellerInventoryRpc` input and output schema validation, ensuring `p_request_id` is required on mutations.
  - Test adjustment reasons required and non-empty.
  - Test price validation: non-negative integer paise, discount validation (`original_price_paise > price_paise`).

- [ ] **Step 2: Run test to verify it fails**
  Run: `npm run test --workspace @myoon/contracts`
  Expected: FAIL (modules not found).

- [ ] **Step 3: Implement domain contracts and RPC schemas**
  - Create `packages/contracts/src/domain/inventory.ts` with schemas, types, and `classifyStock`.
  - Create `packages/contracts/src/rpc/seller-inventory.ts` defining `seller_stock_set`, `seller_stock_adjust`, `seller_offer_set_price`, `seller_offer_set_active`, and `seller_inventory_history_list`.
  - Update `packages/contracts/src/rpc/catalog.ts` to register new RPC names as proposed S0/S1B-2.
  - Export new definitions in `packages/contracts/src/index.ts`.

- [ ] **Step 4: Run test to verify it passes**
  Run: `npm run verify --workspace @myoon/contracts`
  Expected: PASS (all tests green).

---

### Task 2: Inventory Fixtures & Mutable Store State

**Files:**
- Create: `seller_portal/src/features/inventory/domain/inventory-repository.ts`
- Create: `seller_portal/src/fixtures/inventory.ts`
- Modify: `seller_portal/src/fixtures/products.ts`
- Modify: `seller_portal/src/fixtures/index.ts`
- Modify: `seller_portal/src/app/repositories.ts`
- Modify: `seller_portal/src/app/not-configured-repositories.ts`
- Test: `seller_portal/src/fixtures/inventory.test.ts`

**Interfaces:**
- Consumes: `@myoon/contracts` domain & RPC schemas
- Produces:
  - `SellerInventoryRepository` interface
  - `FixtureInventoryRepository` implementation backed by mutable `catalogRecords` and `adjustmentLedger`

- [ ] **Step 1: Write failing tests in `seller_portal/src/fixtures/inventory.test.ts`**
  - Test `listInventory`: filters by status (`all`, `low_stock`, `sold_out`, `in_stock`, `unentered`), search query, sorting.
  - Test `setStock`: updates variant stock quantity, increments revision, creates ledger entry, rejects negative stock.
  - Test `setStock` concurrency: fails with revision conflict when `expectedRevision` mismatches.
  - Test `adjustStock`: applies positive or negative delta, requires reason, fails if resulting stock < 0.
  - Test idempotency: re-running with same `requestId` returns cached result and does not double-apply or duplicate ledger entries.
  - Test role enforcement: staff can adjust stock with reason, but cannot call `setPrice` or `setActive` (returns `unauthorised`). Suspended store returns `business_rule` error.

- [ ] **Step 2: Run test to verify it fails**
  Run: `npm run test --workspace @myoon/seller-portal -- src/fixtures/inventory.test.ts`
  Expected: FAIL.

- [ ] **Step 3: Implement `SellerInventoryRepository` and `FixtureInventoryRepository`**
  - Define `SellerInventoryRepository` in `src/features/inventory/domain/inventory-repository.ts`.
  - Implement `FixtureInventoryRepository` in `src/fixtures/inventory.ts` reading and mutating `catalogRecords` from `src/fixtures/products.ts`.
  - Maintain an in-memory `adjustmentLedger` containing timestamps, user IDs, reasons, previous quantity, and new quantity.
  - Track `executedMutations: Map<string, any>` for idempotency.
  - Register `inventoryRepository` in `repositories.ts` and `not-configured-repositories.ts`.

- [ ] **Step 4: Run test to verify it passes**
  Run: `npm run test --workspace @myoon/seller-portal -- src/fixtures/inventory.test.ts`
  Expected: PASS.

---

### Task 3: Inventory Presentation Hooks and Utilities

**Files:**
- Create: `seller_portal/src/features/inventory/presentation/inventory-queries.ts`
- Create: `seller_portal/src/features/inventory/presentation/inventory-labels.ts`
- Test: `seller_portal/src/features/inventory/presentation/inventory-queries.test.ts`

**Interfaces:**
- Consumes: `SellerInventoryRepository`, `@tanstack/react-query`
- Produces:
  - `useInventoryList(storeId, query)`
  - `useInventoryHistory(storeId, variantId)`
  - `useSetStockMutation(storeId)`
  - `useAdjustStockMutation(storeId)`
  - `useSetPriceMutation(storeId)`
  - `useSetActiveMutation(storeId)`

- [ ] **Step 1: Write failing test for query keys and hook behaviours**
  - Verify query invalidations on stock/price/active mutations.
  - Verify labels and badge mapping for inventory statuses.

- [ ] **Step 2: Implement query hooks and label helpers**
  - Implement queries and mutations invalidating `queryKeys.inventory(storeId)` and `queryKeys.products(storeId)`.
  - Implement status labels and badge tone helpers.

- [ ] **Step 3: Run test to verify it passes**
  Run: `npm run test --workspace @myoon/seller-portal -- src/features/inventory/presentation/`
  Expected: PASS.

---

### Task 4: Stock Adjustment & Set Stock Dialogs

**Files:**
- Create: `seller_portal/src/features/inventory/presentation/StockModal.tsx`
- Create: `seller_portal/src/features/inventory/presentation/StockHistoryView.tsx`
- Modify: `seller_portal/src/shared/styles/inventory.css`
- Test: `seller_portal/src/features/inventory/presentation/StockModal.test.tsx`

**Interfaces:**
- Consumes: `useSetStockMutation`, `useAdjustStockMutation`, `useInventoryHistory`
- Produces:
  - `<StockModal item={item} onClose={...} />` component with "Set exact count" and "Adjust count (+/-)" tabs, conflict resolution notice, and history drawer.

- [ ] **Step 1: Write failing tests in `StockModal.test.tsx`**
  - Test form rendering with item details (name, variant size/colour, SKU, current stock).
  - Test validation: empty/negative quantity, missing reason on adjustments.
  - Test submitting set stock: calls mutation with `expectedRevision`, displays success feedback.
  - Test submitting adjustment: computes new stock preview, validates delta, enforces reason.
  - Test revision conflict error display ("This stock was changed somewhere else") with reload action.
  - Test viewing adjustment history list for the variant.

- [ ] **Step 2: Run test to verify it fails**
  Run: `npm run test --workspace @myoon/seller-portal -- StockModal.test.tsx`
  Expected: FAIL.

- [ ] **Step 3: Implement `StockModal.tsx` and `StockHistoryView.tsx`**
  - Tabbed interface: "Set exact quantity" vs "Adjust stock".
  - Numeric input with instant resulting quantity calculation.
  - Mandatory reason selector / text input for adjustments.
  - Clear conflict error handler displaying latest revision state.
  - Accessible dialog (`role="dialog"`, `aria-labelledby`, focus trap, escape key closing).

- [ ] **Step 4: Run test to verify it passes**
  Run: `npm run test --workspace @myoon/seller-portal -- StockModal.test.tsx`
  Expected: PASS.

---

### Task 5: Price Management & Confirmation Modal

**Files:**
- Create: `seller_portal/src/features/inventory/presentation/PriceModal.tsx`
- Modify: `seller_portal/src/shared/styles/inventory.css`
- Test: `seller_portal/src/features/inventory/presentation/PriceModal.test.tsx`

**Interfaces:**
- Consumes: `useSetPriceMutation`, `parseRupeesToPaise`, `paiseToRupeesInput`
- Produces:
  - `<PriceModal item={item} onClose={...} />` component

- [ ] **Step 1: Write failing tests in `PriceModal.test.tsx`**
  - Test input in rupees, converting to paise accurately.
  - Test validation: non-numeric, negative, original price <= selling price.
  - Test diff display: current selling price vs proposed price, discount calculation.
  - Test confirmation step before applying.
  - Test review notice: flags whether change is immediate or requires review under the proposed pricing policy contract.

- [ ] **Step 2: Run test to verify it fails**
  Run: `npm run test --workspace @myoon/seller-portal -- PriceModal.test.tsx`
  Expected: FAIL.

- [ ] **Step 3: Implement `PriceModal.tsx`**
  - Rupee inputs for Selling Price and optional Original Price.
  - Real-time formatted paise and discount calculation.
  - Two-stage flow: "Review price change" -> "Confirm & apply".
  - Policy badge: "Immediate update" vs "Requires MYOON Review (Configurable policy pending approval)".
  - Accessible dialog controls and focus management.

- [ ] **Step 4: Run test to verify it passes**
  Run: `npm run test --workspace @myoon/seller-portal -- PriceModal.test.tsx`
  Expected: PASS.

---

### Task 6: Product Availability Switch & Inventory List Page

**Files:**
- Create: `seller_portal/src/features/inventory/presentation/AvailabilitySwitch.tsx`
- Create: `seller_portal/src/features/inventory/presentation/InventoryListPage.tsx`
- Modify: `seller_portal/src/shared/styles/inventory.css`
- Test: `seller_portal/src/features/inventory/presentation/InventoryListPage.test.tsx`

**Interfaces:**
- Consumes: `useInventoryList`, `useSetActiveMutation`, `StockModal`, `PriceModal`
- Produces:
  - `<InventoryListPage />` mounted at `/s/:storeId/inventory`

- [ ] **Step 1: Write failing tests in `InventoryListPage.test.tsx`**
  - Test rendering product thumbnail, name, variants, SKU, available stock, low-stock warning (≤3), sold-out status, last updated.
  - Test search and status filtering (All, In Stock, Low Stock, Sold Out, Stock Not Entered).
  - Test sorting by product name, stock count, and last updated.
  - Test availability switch: listed vs not listed toggle.
  - Test moderation safeguard: if moderation is `rejected` or `suspended`, toggle is disabled with explanatory tooltip.
  - Test role restrictions: staff sees no price edit button or availability switch. Suspended store shows read-only banner.
  - Test pagination and empty/error/loading states.

- [ ] **Step 2: Run test to verify it fails**
  Run: `npm run test --workspace @myoon/seller-portal -- InventoryListPage.test.tsx`
  Expected: FAIL.

- [ ] **Step 3: Implement `AvailabilitySwitch.tsx` and `InventoryListPage.tsx`**
  - Responsive table on desktop (≥1024px) and cards on mobile/tablet.
  - URL-synchronized search, filter, sort, and pagination state.
  - Status badges with proper contrast and accessible labels.
  - Clear banner for suspended store and view-only notice for staff.
  - Wire up `StockModal` and `PriceModal` launchers.

- [ ] **Step 4: Run test to verify it passes**
  Run: `npm run test --workspace @myoon/seller-portal -- InventoryListPage.test.tsx`
  Expected: PASS.

---

### Task 7: Route Code-Splitting, App Routing & Performance

**Files:**
- Modify: `seller_portal/src/app/routes.tsx`
- Modify: `seller_portal/src/features/placeholders.tsx`
- Modify: `seller_portal/src/index.html` / `seller_portal/src/shared/styles/`
- Test: `seller_portal/src/app/app.test.tsx`

**Interfaces:**
- Route-level dynamic code splitting for all major page routes.

- [ ] **Step 1: Update `routes.tsx` with `React.lazy` and `Suspense`**
  - Lazy load `DashboardPage`, `ProductListPage`, `ProductDetailPage`, `ProductEditorPage`, `InventoryListPage`, `SelectStorePage`, `SignInPage`, and onboarding pages.
  - Mount `<InventoryListPage />` at `inventory` route under `/s/:storeId`.
  - Provide accessible `<Suspense fallback={<RouteLoadingSkeleton />}>`.

- [ ] **Step 2: Run unit and app integration tests**
  Run: `npm run test --workspace @myoon/seller-portal`
  Expected: PASS (all tests pass, app routing works seamlessly).

- [ ] **Step 3: Verify production build and bundle scan**
  Run: `npm run build --workspace @myoon/seller-portal && npm run scan:bundle --workspace @myoon/seller-portal`
  Expected: PASS (Vite chunk warning eliminated or major chunks cleanly split below 500 kB).

---

### Task 8: E2E Playwright Tests, Accessibility & Screenshots

**Files:**
- Create: `seller_portal/e2e/inventory.spec.ts`
- Create: `seller_portal/e2e/screenshots-inventory.spec.ts`
- Modify: `seller_portal/e2e/a11y.spec.ts`
- Output: `docs/screenshots/s1b2/` screenshots at 360, 768, 1280 px

- [ ] **Step 1: Write comprehensive E2E tests in `e2e/inventory.spec.ts`**
  - Owner workflow: view inventory, search/filter, set stock, adjust stock with reason, edit price with rupees/paise, toggle listing availability.
  - Conflict scenario: simulate revision mismatch conflict message and recovery.
  - Staff workflow: view inventory, adjust stock with reason; verify price edit and listing toggles are absent.
  - Suspended store: verify inventory is read-only.
  - Foreign store: verify not found / access denied.

- [ ] **Step 2: Update `e2e/a11y.spec.ts`**
  - Run axe-core WCAG 2.1 AA checks on `/s/:storeId/inventory`, `StockModal`, and `PriceModal` across 360, 768, and 1280 px viewports.

- [ ] **Step 3: Create screenshot test `e2e/screenshots-inventory.spec.ts`**
  - Capture desktop, tablet, and mobile views of inventory list, low-stock filter, stock modal, price modal, staff view, and suspended store view.
  - Save to `docs/screenshots/s1b2/`.

- [ ] **Step 4: Execute Playwright test suite**
  Run: `npm run test:e2e --workspace @myoon/seller-portal`
  Expected: PASS across all browser projects (mobile-360, tablet-768, desktop-1280).

---

### Task 9: Full Pipeline Verification & S1B-2 Documentation

**Files:**
- Create: `docs/MYOON_SELLER_S1B2_INVENTORY_PRICING.md`

- [ ] **Step 1: Run complete workspace verification**
  Run: `npm run verify:seller`
  Ensure: TypeScript passes, ESLint passes with 0 warnings, Vitest passes 100%, production build succeeds, bundle scanner passes.

- [ ] **Step 2: Compile documentation artifact**
  Document deliverables, test results, contract additions, screenshot catalog, and remaining S1B-3 work in `docs/MYOON_SELLER_S1B2_INVENTORY_PRICING.md`.

- [ ] **Step 3: Stop for owner review**
  Do not commit or push to git. Present summary and deliverables to the user.

---
