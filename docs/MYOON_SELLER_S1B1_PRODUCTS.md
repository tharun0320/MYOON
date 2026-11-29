# MYOON Seller Portal — Stage S1B-1: Product Management UI

Prepared 12 November 2026 by Claude. Frontend only, synthetic fixtures only. Builds on S1A (`docs/MYOON_SELLER_S1A_FOUNDATION.md`) and the S0 catalog design (`docs/MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md` §2.4–2.5, §7.4–7.5, §8.4, §9.3).

**Status: complete, stopped for owner review.** No SQL was written, nothing connects to Supabase, nothing was committed or pushed. `customer_app` (read only, for schema facts), `admin_panel` and the old recovery copy were not touched.

## 1. Deliverables

| # | Deliverable | Where |
|---|---|---|
| 1 | Product management screen | `/s/:storeId/products` — `seller_portal/src/features/products/presentation/ProductListPage.tsx` |
| 2 | Product editor | `/products/new`, `/products/:productId/edit` — `ProductEditorPage.tsx`, `product-form.ts` |
| 3 | Variant editor | `VariantEditor.tsx` (plus `ImagesEditor.tsx` for photo placeholders) |
| 4 | Moderation-state UI | `ModerationBanner.tsx`, `ProductDetailPage.tsx` (`/products/:productId`), change-request panel |
| 5 | Responsive screenshots | `docs/screenshots/s1b1/` — 45 images at 360, 768, 1280 px |
| 6 | Test and build results | Section 7 |
| 7 | Updated proposed API contracts | `packages/contracts/src/domain/product-management.ts`, `src/rpc/seller-products.ts`, `src/rpc/catalog.ts`, README |
| 8 | Remaining work for S1B-2 | Section 9 |

## 2. Product list (Task 1)

- **Thumbnail with fallbacks:** published `https://` image, otherwise a tinted placeholder tile with the product's initial, otherwise a neutral "no photo" tile. Each has an accessible name. No external image host is ever requested.
- **Each row shows:** name (links to the product), category and brand, review status, customer visibility ("Listed", "Not listed", "Hidden from customers"), "Change in review" and "MYOON catalog" badges, price formatted from integer paise, sizes and colours, a stock summary ("9 in stock, 2 low", "Stock not entered", "Sold out"), and when it was last updated.
- **Search** by name, brand or category, **filters** by review status (all five states) and stock (any, running low, sold-out sizes), and **sort** by recently updated, name, price either way, or lowest stock.
- **Pagination:** numbered pages with Previous and Next, "Showing 1–10 of 24", and a choice of 10, 20 or 50 per page. All list state lives in the URL, so refresh, back and shared links work. Invalid URL values fall back to defaults.
- **Layout:** a table at 1024 px and wider; cards below that (one column on phones, two on tablets). The six-column table was too wide for a tablet's content area, which the browser overflow test caught.
- **States:** a loading skeleton; an empty catalog (with "Add your first product" when allowed); no filter matches (with "Clear filters"); a page past the end; and errors with a retry.
- **Store scoping is explicit** in `SellerProductRepository`: every method takes `storeId`. Every result carries `storeId` and `ownerStoreId`, and query keys include user and store.

## 3. Editor and variant editor (Task 2)

React Hook Form with the Zod resolver (`@hookform/resolvers` 7.0.6, `react-hook-form` 7.92.0). Inputs stay as text while the user types; `ProductFormSchema` validates the text, and `toContent` / `toOffer` convert it to contract types.

| Section | Fields and rules |
|---|---|
| Basics | Name (required, ≤160), brand (optional, ≤80), category (from the repository), description (≤4,000) |
| Photos | Up to 8 placeholders (S0 recommends 8): add, reorder, remove, describe; the first is the cover. **No file is selected or uploaded.** The page says so |
| Price | Selling price and an optional price before discount, typed in rupees and parsed to integer paise with string arithmetic only (`parseRupeesToPaise`). At most two decimals and at most ₹10,00,000; the price before discount must be higher. The page states that the server decides |
| Sizes, colours and stock | Either "comes in sizes or colours" (rows of size, colour, SKU and stock, up to 50) or "one option only" (one SKU and stock). Each row needs a size or a colour. Duplicate size/colour pairs and duplicate SKUs are rejected. A quick-add builds several sizes in one colour |
| SKU | Letters, numbers, dots, dashes and underscores, up to 40. **SKU is proposed: no SKU column exists in MYOON SQL today** |
| Tax classification | HSN code, 4–8 digits (same pattern as `product_tax_classifications` and `order_items`). Status badge: "No code entered", "Not verified yet", or "Verified by MYOON" only when an already-verified code is unchanged |

**Save draft** needs only a valid name. **Submit for review** also runs `submissionIssues`, which mirrors the checks S0 §7.4 and §9.3 assign to `seller_product_submit`: description, category, at least one photo, price, HSN code, and stock and SKU on every sellable row. Problems show both next to each field and in an error summary at the top. The summary is focused, announced, and each item moves focus to its field.

HSN honesty: the browser never sets verification. The fixture "server" forces a seller-entered or changed code to `unverified`, and the UI says verification happens during MYOON review.

Every mutation carries a request ID. A retry of the same payload reuses the same ID. Content writes send the revision the seller last saw; a mismatch shows "This product was changed somewhere else" and offers to load the latest version. Drafts are always unlisted.

## 4. Moderation experience (Task 3)

| State | Seller sees | Can do |
|---|---|---|
| Draft | "Only your store can see this draft" plus a "Ready for review?" checklist | Edit, save, submit (once the checklist is complete) |
| In review | "Waiting for MYOON to review. Editing is paused" | Nothing; the editor route shows the locked state |
| Approved | Visible to customers while listed | "Request changes" opens the editor in change-request mode |
| Changes needed (`rejected`) | Red banner with **the reviewer's note** and date | Edit and submit again |
| Suspended | Red banner with **the reviewer's note**; hidden from customers | Nothing |

**Change requests (proposed `product_change_requests`):** for approved products, edits to customer-visible fields (name, description, category, brand, photos, sizes and colours, HSN) are sent as a change request. Live content stays the same until approved. Price is read-only in this mode and existing rows' stock is locked, because S0 puts price, stock and listing on their own controls rather than on change requests. The page lists which fields changed, allows one pending request per product, and the request can be withdrawn. Sending a request with nothing changed is refused.

**Never implying a real backend:** every product page shows a dashed note: "Review states, reviewer notes and checks on this page are simulated with fixture data. MYOON does not review or enforce seller products yet." This sits alongside the S1A fixture banner. Reviewer notes in the fixtures are labelled as fixture text in the seed file.

## 5. Role-aware behaviour (Task 4)

Driven by the S1A `roleHasCapabilityHint('catalog.manage', …)` for presentation only. The fixture repository enforces the same rules again, as the server will.

| Who | List | Product page | Editor routes | Fixture "server" |
|---|---|---|---|---|
| Owner, manager (approved or pending store) | "New product" | Edit or submit, request changes, withdraw | Form | Allowed |
| Staff | "View only" notice, no "New product" | No actions | Permission-denied state | `unauthorised` (42501) |
| Suspended store | "Catalog changes are paused" notice | No actions | Restricted notice, no form | `business_rule` (55000) |
| Another store's product ID | — | "This product is not available in this store" | Same | `not_found` |
| A store that isn't the user's | S1A "store not available" | Same | Same | `not_found` |
| MYOON catalog product (`ownerStoreId` null) | "MYOON catalog" badge | Read-only notice | Read-only notice | `unauthorised` |

A new fixture store, **Mira Handloom** (suspended, owned by the multi-store persona), demonstrates the suspended-store state.

## 6. Contracts (Task 5)

Added to `@myoon/contracts`, all marked proposed where they are:

- `domain/product-management.ts`: the types listed in section 1, plus `submissionIssues`, `duplicateVariantIssues`, `changedContentFields` and `contentEditMode`. Each says which existing table it comes from or that it is proposed.
- `domain/money.ts`: `parseRupeesToPaise`, `paiseToRupeesInput` and `MAX_INPUT_PAISE`. These parse input only and calculate no prices.
- `rpc/seller-products.ts`: `SellerProductRpc`, typed Zod `params` and `returns` for `seller_products_list`, `seller_product_get`, `seller_product_create_draft`, `seller_product_update_draft`, `seller_product_submit`, `seller_product_change_request_create`, `seller_product_change_request_cancel` and `seller_categories_list`. The file header lists the server rules each must enforce. A test fails if any of them is missing from the catalog or not marked proposed, or if a mutation lacks `p_request_id`.
- `rpc/catalog.ts`: 12 new names, all `proposed_s0`. No seller RPC is marked hosted.

Open design point recorded in the contract: S0 names separate `seller_product_update_draft`, `seller_variant_upsert` and `seller_variant_remove`. The portal saves a whole draft, so Proposal 027 must decide between one combined RPC and three calls from the adapter.

Price and stock stay server-side. The browser computes no totals, and stock summaries come from the repository. Price is a request the server validates.

## 7. Verification (12 November 2026)

| Check | Result |
|---|---|
| Contracts type check and tests | Pass, **44 / 44** (was 24) |
| Seller type check (strict) | Pass |
| ESLint, zero warnings | Pass |
| Unit and component tests | **75 / 75** (was 39), stable across three consecutive runs, no React warnings |
| Production (fixture) build | Pass. Main JS 585 kB (178 kB gzip); fixtures chunk 26 kB; CSS 35 kB |
| Bundle scan | Pass |
| Browser tests, Edge at 360 / 768 / 1280 | **63 / 63** (27 S1A + 18 product + 12 accessibility + 6 screenshot runs) |
| Whole pipeline `npm run verify:seller` | Exit 0 |

Covered by tests:
- **Draft editing:** save a draft and see it in the detail and the list; create and submit a full product.
- **Validation failures:** missing name, every submission requirement, bad money, HSN, SKU and stock formats, a discount price that isn't higher, duplicate sizes.
- **Role restrictions:** staff, suspended store, foreign product and store, MYOON catalog products.
- **Store and account switching:** each store's catalog stays separate; sign-out clears the cache (S1A test).
- **States:** loading, empty and error on list and dashboard.
- **Moderation:** all five states, the reviewer note, change request create and withdraw.
- **Concurrency and contracts:** revision conflict and reload; idempotent request IDs; HSN never verified by the browser; drafts forced unlisted.
- **Layout:** no horizontal scroll on list, editor and detail at every width.
- **Unchanged S1A routes:** all S1A routes still pass.

**Accessibility (axe-core 4.14, WCAG 2.1 A/AA rules)** on sign-in, store picker, dashboard, product list, product detail, the editor (with and without the error summary), the staff list and permission denied, at all three widths: **no violations after fixes**. It found three real issues, fixed rather than suppressed:
1. **Contrast:** the darker teal used for "Approved" badges and the fixture labels measured about 4.47:1, just under 4.5:1. Darkened from `#007A7A` to `#006B6B` (about 5.4:1).
2. **Phone navigation names:** the bar showed "Home" and "Stock" while screen readers heard "Dashboard" and "Inventory". The visible labels now match.
3. **Brand link:** its visible text read "MYOONSeller" with no space, which didn't match its label. Added the space and removed the extra label.

Automated rules cover part of WCAG only; a manual screen-reader pass has not been done.

## 8. Changes to S1A files (all intentional)

- `Field.tsx`: accepts refs for React Hook Form, adds `TextAreaField` and an optional label note, and aligns fields to the top. Per-field `role="alert"` was removed because forms now announce errors once through the error summary; the S1A test was updated to check the linked error instead.
- `FixtureBanner.tsx`: **bug fix.** The "Data state" switch refreshed only dashboard data; it now refreshes product data too. The screenshot run caught this.
- `tokens.css`, `nav-items.ts`, `Brand.tsx`, `CenteredLayout.tsx`: the accessibility fixes above.
- Fixture data: the dashboard now reads the same mutable catalog as the product screens, so a saved draft shows up in both. "Products" counts follow moderation (only approved products are visible to customers).
- `docs/screenshots/s1a/` was regenerated by the S1A screenshot test, so it reflects the colour and label fixes.

## 9. Remaining work for S1B-2

1. **Inventory and pricing:** a stock table per variant with low and sold-out filters; compare-and-set "set count" and signed "adjust with reason" forms (proposed `seller_stock_set` / `seller_stock_adjust`); the live-price control (`seller_offer_set_price`) once the owner decides the price-change policy (S0 decision 4); the listing switch (`seller_offer_set_active`).
2. **Orders:** queue, detail, confirm / pack / ready, cancellation review, handover (S1A placeholder).
3. **Store settings and Team** screens (S1A placeholders).
4. **Onboarding form** on `/apply`.
5. **Product follow-ups:** show the proposed values of a pending change request (the contract returns only changed field names today); a "leave without saving?" guard on the editor; withdraw a submission still in review if the owner wants it (no RPC proposed yet); per-colour photo tagging (`product_images.color_name` exists); a category read path decision.
6. **Media (Proposal 028):** real upload UI against the quarantine-bucket flow once the server design is approved.
7. **Hardening:** route-level code splitting (the main chunk now exceeds Vite's 500 kB advisory); a manual screen-reader pass; a production build guard against fixture imports (S6).

Owner decisions that affect S1B-2: price-change review policy (S0 decision 4), whether staff may adjust stock (proposed matrix says yes), and the low-stock threshold (the UI uses 3).

**Stopped after S1B-1. Waiting for owner review before S1B-2.**

---

## 10. Phase 4: Products Management Upgrade (22 November 2026)

Upgraded the Products Management module (`/products`, `/products/new`, `/products/:productId`, `/products/:productId/edit`) to match the approved **Store Overview** and **Orders** commercial SaaS UI while preserving existing `@myoon/contracts`, role permissions, fixture isolation, and all S1B-1 / S1B-2 tests.

### Visual & Functional Additions

- **Shell & Surfaces**: Full-width `.shell__main:has(> .prd | .prd-detail-page | .prd-editor-page)` layout with `ShellHeading` on `/s/:storeId/products`, crisp `#FFFFFF` cards over `#F8F8FC` / `#E9EDF8`, `#433B88` Blueberry Purple primary actions, `#00A8A8` / `#006B6B` active filters & positive highlights, dot+label review indicators, and self-hosted `Inter`.
- **5 Catalog Summary KPIs**: `Total products`, `Active products` (listed to customers + unlisted count), `Pending MYOON review` (+ pending change requests), `Changes needed` (+ suspended count), and `Draft products`, computed directly from store catalog items with zero fabricated metrics.
- **Enhanced Products Listing (`ProductListPage.tsx`)**:
  - Horizontal quick-filter tabs (`All`, `Approved`, `In review`, `Changes needed`, `Draft`, `Suspended`) synced with the `Review status` selector and URL query params (`?q=`, `?category=`, `?status=`, `?stock=`, `?sort=`, `?page=`, `?pageSize=`).
  - Category dropdown filter, active removable filter chips + `Reset all`, refresh button, 8-column desktop table (`Product` with `40×40` photorealistic fixture preview / fallback + primary SKU + brand + `MYOON catalog` tag, `Category`, `Variants`, `Price / MRP` with struck-through MRP and %-off badge, `Availability`, dot+label `Review status`, `Updated`, and permission-aware `Actions`: `Edit`/`Changes`, `Unlist`/`Re-list` via `ProductActionDialog`, and `View`).
  - Clean responsive 2-column compact desktop/tablet cards (`<= 1200px`, down to `640px`) and 1-column mobile cards (`< 640px`) with 44px touch targets and verified mobile bottom-nav clearance, preserving full-size (`14px` / `13px`) 8-column table typography above `1200px` without squeezing fonts.
- **2-Column Product Creation & Editing Workflow (`ProductEditorPage.tsx`, `ImagesEditor.tsx`, `VariantEditor.tsx`, `ProductSpecsHelper.tsx`, `ProductSummaryRail.tsx`)**:
  - **Section A (Basic information)**: Live character counts (`160` name, `80` brand, `4,000` description), single-level category selector.
  - **Section B (Product images)**: Local browser file preview uploader + drag-and-drop zone (`JPEG`/`PNG`/`WebP`, `<= 5 MB`, up to `8` photos) kept strictly in browser memory (`local-image-previews.ts`) alongside `Add photo placeholder`, `Set as main` cover promotion, `Earlier`/`Later` reorder, `Remove`, and per-slot alt descriptions.
  - **Section C (Product variants)**: Multi-colour × size matrix builder (`Indigo, Ivory` comma-separated or preset pills × `XS–XXL` size chips), duplicate detection, `50`-option counter, and `Auto-fill empty SKUs` helper.
  - **Section D (Pricing & tax)**: Live MRP comparison & discount percentage preview (`DiscountPreviewBar`), HSN code (`4–8` digits) with server-respecting verification status (`No code entered`, `Not verified yet`, or plain turquoise dot + `Verified (sample data)` in fixture mode / `Verified` in production only when backed by genuine backend verification), never computing GST tax rates client-side.
  - **Section E (Product information helper)**: Optional inputs for Material/fabric, Pattern/style, Care instructions, Gender/age group, and Country of origin that append formatted text into `description`.
  - **Section F (Sticky Review & summary sidebar + docked footer)**: Live product preview card, image/variant/unit/HSN counts, `0 / 7` live submission readiness progress checklist (or live changed-fields list in change-request mode), soft-gated `Submit for review` (`aria-disabled` + clickable validation summary), and rejected moderation banner with quick section jump links.
- **Product Detail Page (`ProductDetailPage.tsx`)**: Interactive thumbnail gallery stage with cover selector, `Unlist` / `Re-list` confirmation modal (`repositories.inventory.setActive`), inventory deep-links for approved products, reviewer feedback section jumps, and non-fabricated dates (`Submitted`, `Reviewed`, `Last updated`).

### Contract & Schema Gaps Documented Transparently

Because `@myoon/contracts` was intentionally untouched:

| Requested Capability | Current Contract Reality | Phase 4 Handling | Proposed Future Extension |
|---|---|---|---|
| `Archived` status vs `Unlisted` | `ModerationStatus` is `draft \| pending_review \| approved \| rejected \| suspended` | Uses `offer.isListed` via `inventory.setActive` (`Unlist` / `Re-list`) with confirmation dialog | Add store archive flag or lifecycle state if sellers must hide rejected/draft items permanently |
| Duplicate product action | `SellerProductRepository` exposes no duplicate RPC | Not exposed cleanly; no uncontracted mutation invented | Add `seller_product_duplicate(storeId, productId, p_request_id)` returning a fresh draft |
| Server-side Category filter & List SKU/MRP columns | `ProductListQuerySchema` lacks `categoryId`; list item omits `baseSku`, variant SKUs, and `originalPricePaise` | Client-side category filter via `useCategoryFilteredProductList`; visible page rows hydrate SKU/MRP cleanly via `useProductDetailsMap` | Add optional `categoryId` filter and list projection fields (`primarySku`, `originalPricePaise`) to `seller_products_list` |
| Subcategory & Fashion Specs (`Fabric`, `Pattern`, `Style`, `Material`, `Care`, `Gender`, `Origin`) | `ProductContentSchema` has single-level `categoryId` and free-text `description` | Documented inline; `ProductSpecsHelper` appends structured lines cleanly into `content.description` | Extend catalog tables/contracts with category hierarchy and structured `attributes` JSON/columns |
| GST classification & rate math | Only 4–8 digit HSN code + server `verification` status exist | HSN code UI preserved honestly; browser performs zero GST rate math | Platform admin HSN/GST slab verification in backend |

### Verification Summary (23 November 2026)

| Check | Command | Scope | Result |
| --- | --- | --- | --- |
| Shared contracts verify | `npm run verify` (`packages/contracts`) | Schema & contract tests | `10 passed (10)` files, `111 passed (111)` tests |
| Seller portal verify & build | `npm run verify` (`seller_portal`) | `tsc --noEmit`, `eslint . --max-warnings 0`, `vitest run`, `vite build`, `scan:bundle` | `0` TS errors, `0` lint warnings, `41 passed (41)` test files / `467 passed (467)` tests (`35.22s`), build `325ms`, `66 files` / `21 rules` (`0` findings), `0` `.jpg` assets in `dist/assets` |
| Fixture build check | `npm run build:fixtures` (`seller_portal`) | Fixture bundle check for preview/E2E | Built cleanly (`344ms`) |
| Multi-viewport screenshot telemetry | `capture-products-after.mjs` | 13 screenshots across 8 viewports + New Product, Detail, Approved Detail, Change Request | `overflow=0`, `broken=0`, and `0` console/page errors across all 13 captures |
| Full E2E & Axe WCAG 2.1 AA regression | `npx playwright test --workers=2` (`seller_portal`) | All specs across `mobile-360`, `tablet-768`, and `desktop-1280` | `375 passed (12.6m)` (`0` failed, `0` skipped) |

---

## 11. Phase 4 Final Polish (24 November 2026)

Implemented two targeted refinements without redesigning Products or changing contracts, fixtures, Onboarding, Store Overview, Orders, Inventory, Store Settings, Team, `AppShell.tsx`, or `shell.css`.

### 1. Responsive Product Listing Breakpoint (`<= 1200px`)

- **Chosen breakpoint (`PRODUCT_CARDS_MEDIA_QUERY = '(max-width: 1200px)'`)**: Switches [ProductListPage.tsx](file:///c:/Users/Tharun/MYOON/seller_portal/src/features/products/presentation/ProductListPage.tsx) from the 8-column desktop `<ProductTable>` to the existing 2-column `<ProductCards>` layout (`grid-template-columns: repeat(2, minmax(0, 1fr))` from `640px` to `1200px`, single-column below `640px`) while keeping search, category/review/stock filters, sort, pagination, row actions (`Edit`, `Changes`, `Unlist`, `Re-list`, `View`), and role permissions identical.
- **Content-width justification**: Between `1024px` and `1200px`, the persistent `224px` sidebar plus `.shell__main` (`40px`) and `.prd-table-wrap` (`32px`) padding leaves only `728px–904px` (`91px–113px` average per column across 8 columns), forcing multi-line SKU/date/button wrapping and previously shrunk font sizes (`0.78125rem` / `0.75rem`). At `1280px` and wider (`986px+` available table width), all 8 columns fit cleanly at full `0.875rem` (`14px`) cell and `0.8125rem` (`13px`) header/button typography with `40×40px` thumbnails and zero horizontal overflow. At `1024px–1200px`, each card in the 2-column grid has `358px–446px` of width.

### 2. Simplified HSN Verification Labels (`HsnVerifiedStatus`)

- **Fixture mode**: Added `HsnVerifiedStatus` in [CatalogNotices.tsx](file:///c:/Users/Tharun/MYOON/seller_portal/src/features/products/presentation/CatalogNotices.tsx) and applied it in both [ProductDetailPage.tsx](file:///c:/Users/Tharun/MYOON/seller_portal/src/features/products/presentation/ProductDetailPage.tsx) (`Tax classification`) and [ProductEditorPage.tsx](file:///c:/Users/Tharun/MYOON/seller_portal/src/features/products/presentation/ProductEditorPage.tsx) (`HsnStatus`), rendering a small `#00A8A8` turquoise dot (`.prd-dot--turquoise`) and plain Chocolate Brown text `Verified (sample data)` instead of a rounded `Verified by MYOON` badge, while preserving `<SimulatedModerationNote />`.
- **Production safety**: When `IS_FIXTURE_BUILD` is false or `mode !== 'fixtures'`, `HsnVerifiedStatus` renders plain `Verified` (and `Verified (sample data)` is statically dead-code eliminated from production `dist/`), strictly gated on non-empty matching `hsn.code` and `hsn.verification === 'verified'`. Any seller-entered, blank, or modified HSN code continues to show `No code entered` or `Not verified yet`.

### Verification Summary (24 November 2026)

| Check | Command | Baseline | Final Result |
| --- | --- | --- | --- |
| Shared contracts verify | `npm run verify` (`packages/contracts`) | `111 / 111` | `10 passed (10)` files, `111 passed (111)` tests |
| Portal typecheck & lint | `npm run typecheck && npm run lint` (`seller_portal`) | Pass (`0` warnings) | Pass (`0` TS errors, `0` ESLint warnings/errors) |
| Portal unit & component suite | `npm run test` (`vitest run`) | `467 / 467` | `41 passed (41)` files, `470 passed (470)` tests (`38.79s`) |
| Production build & bundle scan | `npm run build && npm run scan:bundle` (`seller_portal`) | Pass (`66` files, `0` findings) | Built in `365ms`; `scan:bundle` scanned `66` files against `21` rules (`0` findings); `0` `.jpg` assets in `dist/assets`; `0` `"Verified (sample data)"` matches in `dist/` |
| Fixture bundle build | `npm run build:fixtures` (`seller_portal`) | Pass | Built cleanly in `372ms` |
| Responsive & verification captures | `capture-products-polish-after.mjs` | — | All `12` PNGs across `10` viewports (`1920`, `1440`, `1366`, `1280`, `1200`, `1100`, `1024`, `768`, `390`, `360`) + Detail & Editor HSN views passed (`overflow=0`, `broken=0`, `0` runtime errors; `.prd-table` `14px` at `>= 1280px`; `2` card columns at `768px–1200px`; `1` card column at `<= 390px`) |
| Full Playwright + Axe WCAG 2.1 AA regression | `npx playwright test --workers=2` (`seller_portal`) | `375 / 375` | `378 passed (12.8m)` (`0` failed, `0` skipped) |

