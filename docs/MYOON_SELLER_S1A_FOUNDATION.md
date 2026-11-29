# MYOON Seller Portal — Stage S1A: Foundation

Prepared 12 November 2026 by Claude. Frontend only. Built on the approved S0 report (`docs/MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md`).

**Status: complete, stopped for owner review.** No full feature screens were built. No database, Supabase, Orders or Cashfree change was made. Nothing was committed or pushed.

## 1. What was created

| Path | Contents |
|---|---|
| `package.json`, `package-lock.json` (workspace root) | npm workspace containing only `packages/contracts` and `seller_portal`. The Flutter apps are not part of it |
| `packages/contracts/` | Shared framework-free TypeScript: domain types, Zod schemas, error mapper, RPC catalog, 24 unit tests, README |
| `seller_portal/` | React app: shell, routes, guards, design system, fixture repositories, dashboard, 39 unit/component tests, 27 Playwright browser tests, bundle scan script, README |
| `docs/screenshots/s1a/` | 34 review screenshots at 360, 768 and 1280 px |
| `docs/MYOON_SELLER_S1A_FOUNDATION.md` | This report |

Not touched: `customer_app` (read only, for schema facts), `admin_panel`, `rider_app`, `infrastructure`, the S0 report, every SQL migration and proposal, and the old recovery copy at `C:\Users\Tharun\customer_app` (never opened).

## 2. Technology (exact versions)

| Package | Version | Note |
|---|---|---|
| React / React DOM | 19.3.1 | |
| TypeScript | 6.0.3 | 7.0 is the latest release, but `typescript-eslint` 8.72 supports `<6.1`, so 6.0 is the newest compatible |
| Vite / `@vitejs/plugin-react` | 8.3.8 / 6.3.0 | |
| React Router | 8.5.1 | Data router (`createBrowserRouter`) |
| TanStack Query | 5.107.1 | |
| Zod | 4.6.7 | |
| Vitest / Testing Library / jsdom | 5.1.0 / 16.3.3 / 31.0.0 | |
| ESLint / typescript-eslint | 10.14.0 / 8.72.2 | `strictTypeChecked`, zero warnings allowed |
| Playwright | 1.65.0 | |
| Fonts | `@fontsource-variable/instrument-sans`, `@fontsource-variable/fraunces` 5.3.0 | Self-hosted in the bundle; no Google Fonts request |

All versions are pinned exactly.

## 3. Shared contracts (`packages/contracts`)

Every type is derived from the MYOON SQL, with the source cited in the code.

| Requested | Implemented as | Source |
|---|---|---|
| Store ID, store summary | `StoreId` (slug brand), `StoreSummary`, `StoreStatus` | `stores` check constraints, migration 20261104060738 |
| Seller membership | `SellerMembership`, `SellerContext` | `store_staff` (Proposal 011); response shape of **proposed** `seller_context()` |
| Owner / manager / staff | `StoreStaffRole` | `store_staff.role` check |
| Seller capabilities | `SellerCapability`, `roleHasCapabilityHint()` | **Proposed** matrix, S0 §8.2, including store-status rules. Fails closed. Named "hint" on purpose |
| Product and variant summary | `ProductSummary`, `VariantSummary` | `products`, `product_offers`, `product_variants`, `offer_variant_stock` |
| Inventory quantity | `InventoryQuantity` (`stockQuantity` nullable int ≥ 0, `inStock`), `classifyInventory()` | `stock_quantity` columns |
| Money in paise | `Paise` (safe integer brand), positive / non-negative variants, `formatPaise()` (display only) | `*_paise bigint`, `currency = 'INR'` |
| Order and payment status | `OrderStatus`, `OrderEventStatus`, `PaymentMethod`, `PaymentStatus`, `CancellationActor`, `SellerOrderSummary` | Proposal 011, widened by Proposal 021 |
| Typed repository errors | `RepositoryError` with kinds, `repositoryErrorFromSqlState()`, `describeRepositoryError()` | SQLSTATEs raised in Proposals 011–020 (42501, 22023, 55000, 40001) plus 40P01; S0 §9.5 |

**Deployed versus proposed** is recorded in two places: `src/rpc/catalog.ts` (machine-readable, tested) and the package README. Summary:

- **Hosted:** no seller RPC exists on hosted Supabase.
- **Written but not deployed** (`local_proposal_on_hold`, Orders bundle on hold): `order_details`, `order_seller_advance_status`, `order_confirm`, `order_pack`, `order_ready_for_delivery`, `order_cancel_by_seller`, `order_cancellation_review`, `order_acknowledge_handover`, `order_dispatch_create_wave`.
- **Proposed only, no SQL** (`proposed_s0`): `seller_context`, `seller_application_save`, `seller_application_submit`, `seller_staff_list`, `seller_store_get`, `seller_products_list`, `seller_stock_set`, `seller_stock_adjust`, `seller_orders_list`, `seller_dashboard_summary`.

A unit test fails if any seller RPC is ever marked hosted without a deliberate change. The placeholder screens display each RPC's stage, so reviewers see it in the UI too.

No Supabase URL, key or client exists anywhere in the package.

## 4. Seller application

### Routes

| Route | Screen | Notes |
|---|---|---|
| `/` | Landing redirect | S0 §9.4 step 3: no session → sign-in; one store → its dashboard; several → picker; application → status; none → apply |
| `/sign-in` | Sign-in layout | Real form shown **disabled** with a plain notice. Fixture personas are a separate, labelled section |
| `/apply` | Placeholder | Lists what the application will ask for; cannot submit |
| `/apply/status` | Application status | Reads the application from the seller context; empty state if none |
| `/select-store` | Store picker | Store name, status, role |
| `/s/:storeId` | Dashboard | Section 5 |
| `/s/:storeId/products`, `/inventory`, `/orders`, `/store`, `/team` | Placeholders | What S1B will build and which server contracts it needs, with stage badges |
| anything else | Not found | |

The request listed the store routes as `/s//products` etc.; the empty segment was read as the `:storeId` parameter from S0 §9.2.

### Shell and states

- Desktop (≥1024 px): indigo sidebar with labels. Tablet (768–1023 px): icon rail with short labels. Phone (<768 px): bottom bar with Home, Orders, Products, Stock and More (Store settings, Team, All stores, Sign out).
- Store selector placeholder in the top bar lists the user's other stores and links to the picker.
- Shared states: `LoadingState` (content-shaped skeleton), `EmptyState`, `ErrorState` (typed error wording, staleness note, retry), `PermissionDeniedState`, `AuthRequiredState`. A malformed or foreign store id shows "not available", the same as a store that does not exist (S0 §8.1 principle 5).
- Reusable components: `Button`/`ButtonLink`, `Panel` (card), `Badge`, `TextField`/`SelectField` (label, hint and error wired with ARIA), `DataTable` (collapses to labelled rows when its container is under 640 px), `PageHeader`, original SVG `Icon` set.

### Fixture mode is visible and honest

- A striped teal banner on **every** page reads "Fixture preview. Synthetic stores and orders. Not connected to MYOON servers; nothing here is saved." It carries a developer "Data state" switch: normal, empty, network error, slow.
- Personas are buttons labelled "Preview as: …" with `@fixture.invalid` addresses and a "fixture" tag beside the account in the top bar. No password field is ever accepted, and nothing resembles a working login.
- With `VITE_MYOON_SELLER_BACKEND=supabase`, every repository fails closed with `not_configured`, no personas appear and no banner shows, because no Supabase adapter exists yet.

## 5. Dashboard

Built mobile-first from a single server-shaped summary (`SellerDashboardSummary`, the shape proposed for `seller_dashboard_summary`).

| Requested | On screen |
|---|---|
| Boutique information | Store name (display serif), address, today's hours and open state, closure note, the user's role |
| Store status | Status, business-verified and location-verified badges; a plain explanation when the store is not approved |
| Order summary | Fulfilment rail New → Confirmed → Packing → Ready for pickup → Out for delivery → Delivered, steps needing the seller highlighted; count waiting; cancellation requests; cancelled; delivered sales (owners and managers only) |
| Product summary | Listed for customers, switched off by the seller, hidden until MYOON review |
| Inventory warnings | Low and sold-out products and variants |
| Recent orders preview | Reference, time, items, total, payment state, status. **No customer name, phone or address** |
| Navigation to sections | "Manage your store" links, filtered by role |

Role behaviour mirrors the proposed matrix: staff see no sales figure and no Team entry, and get the permission-denied state if they open `/team` directly. A pending store shows "Orders start after approval". The fixture repository, standing in for the server, nulls revenue for staff and returns not-found for foreign stores, so the UI is built against server-decided behaviour rather than client checks.

## 6. Design system

Tokens in `src/shared/styles/tokens.css` use the brief's palette exactly: primary `#433B88`, secondary `#00A8A8`, text `#462A20`, background `#E9EDF8`, surface `#F8F8FC`, muted `#788397`, border `#DDE3EF`, accent `#B7B9E6`. Warning and danger tones were added for status badges. Small muted text uses a darker derived tone (`#5B6578`) so it meets 4.5:1 on the surface colour; `#788397` itself is used for larger or decorative elements.

Typography: Instrument Sans for the interface; Fraunces only for store names and the sign-in headline, so a boutique's own name is the one expressive element on the page. 44 px minimum touch targets, visible focus ring, skip link, reduced-motion support. No third-party UI source was copied; components and icons were written for this project.

## 7. Integration boundaries

- Screens depend on repository interfaces (`SessionRepository`, `SellerContextRepository`, `SellerDashboardRepository`). `app/bootstrap.ts` is the only module allowed to import fixtures (enforced by ESLint), and loads them with a dynamic import so they are a separate chunk.
- ESLint forbids importing `@supabase/supabase-js` during S1A.
- No table reads or writes of any kind. Mutations default to no retry. Queries retry only errors the mapper marks retryable, at most twice.
- Cache keys include user id and store id. Sign-out and persona change clear the whole query cache (T8).
- Session identity carries no role or store; roles come from the seller context and are used only for rendering.
- Only `VITE_MYOON_*` variables can reach the browser (`envPrefix`). `.env.example` contains only the backend flag. Production builds have no source maps.

## 8. Verification (all run on 12 November 2026)

| Check | Command | Result |
|---|---|---|
| Contracts type check | `tsc --noEmit` | Pass |
| Contracts tests | `vitest run` | **24 / 24 pass** |
| Seller type check | `tsc -b --noEmit` (strict, `noUncheckedIndexedAccess`, `exactOptionalPropertyTypes`) | Pass |
| ESLint | `eslint . --max-warnings 0` (`strictTypeChecked`, react-hooks) | Pass, 0 warnings |
| Unit and component tests | `vitest run` | **39 / 39 pass**, no React warnings in output |
| Production build | `vite build` | Pass. Main JS 486 kB (148 kB gzip); fixtures chunk 10 kB; CSS 25 kB |
| Bundle scan | `node scripts/scan-bundle.mjs` | Pass. Proven to catch problems: a planted phone number, Gmail address and `service_role` string were all detected, then removed |
| Browser tests | `playwright test` (Edge) at 360, 768, 1280 | **27 / 27 pass** |
| Whole pipeline | `npm run verify:seller` from the workspace root | Exit 0 |

Browser tests cover: landing redirects for all four personas; every store section through the visible navigation (bottom bar and More sheet on phones); store switching; sign-out then the auth-required state; staff permission denial and foreign-store not-found; empty, error and recovery via the data-state switch; **no horizontal scroll** on every visited page at all three widths; and **no network request leaves the app's own origin** (no Supabase calls) with no environment variables set.

Bundle scan rules: `service_role`, `sb_secret_`, `sb_publishable_`, JWTs, `*.supabase.co` URLs, secret variable names (service role, JWT, Cashfree, cron), Indian mobile numbers, and any email address not ending in `.invalid`.

### Visual review

I reviewed the screenshots and fixed what they showed before finishing: recent-order rows wrapped badly in narrow panels (the table now switches to stacked rows based on its container width, and the panel spans the full width on wider screens), the sidebar colour stopped short on long pages, status badges were misaligned, and panel headers were cramped on phones. Owner review is still needed.

Screenshots (`docs/screenshots/s1a/`, prefixed `mobile-360-`, `tablet-768-`, `desktop-1280-`): `01-sign-in`, `02-select-store`, `03-dashboard-owner` (full page) and `03b-…-first-screen` (what is visible without scrolling), `04-orders-placeholder`, `05-dashboard-pending-store`, `06-mobile-more-sheet` (phone only), `07-auth-required`, `08-dashboard-staff`, `09-permission-denied`, `10-error-state`, `11-empty-state`.

Full-page phone captures show the fixed bottom bar part-way down the image; that is how the screenshot tool paints fixed elements. The `03b` captures show the real first screen.

## 9. Findings and limits

1. **Smart App Control blocks Playwright's bundled Chromium** on this PC (`spawn UNKNOWN`; the Windows policy state reads 1, meaning enforced). The suite therefore drives the installed, signed Microsoft Edge by default. CI can use `PW_CHANNEL=chromium`. The Chromium download stays in `%LOCALAPPDATA%\ms-playwright` and can be deleted.
2. **`npm audit` reports 10 moderate findings**, all in the ESLint toolchain (minimatch ReDoS through `eslint` 10 and `typescript-eslint`). They are development dependencies and absent from the shipped bundle. The suggested fix downgrades to ESLint 9; I left it for a decision.
3. **Fixtures ship in the fixture build.** S0 §9.7 asks production builds to exclude fixtures. In S1A the fixture build is the only working build, so they are present as a separate lazy chunk. A Supabase-mode build drops them. Add a build guard in S6.
4. **Main bundle is 486 kB** (148 kB gzip), mostly React, Router, Query and Zod. Route-level code splitting is worth doing once the S1B screens exist.
5. Accessibility was checked through semantic roles in tests, keyboard focus styles and contrast choices. No automated audit (axe) was run.

## 10. Remaining work for S1B

Each needs owner review of S1A first.

1. **Orders:** queue with status filter and keyset-style pagination; order detail (items, status history, cancellation request); confirm / pack / ready actions that show the server's answer with the same request id on retry; cancellation review; handover acknowledgement. Fixture repository implementing the S0 `SellerOrdersRepository` shape, including `ALREADY_IN_TARGET_STATUS` and conflict paths.
2. **Products:** list with listing and moderation state; draft create/edit form (variants, price in paise, numeric stock, HSN, category, images as upload placeholders); submit for review; change-request view for live products; read-only mode for staff.
3. **Inventory:** per-variant stock table with low/out filters; compare-and-set "set count" and signed "adjust with reason" forms; conflict state when the count changed elsewhere.
4. **Store settings:** profile, weekly hours, one-off closures; delivery and tax "propose" forms marked as reviewed by MYOON.
5. **Team:** member list, invite form (no owner role), change role, remove, transfer ownership, each owner-only.
6. **Onboarding:** the real application form on `/apply` with Zod validation (GSTIN, pincode, phone formats), and status timeline.
7. **Contracts:** add Zod input/output schemas per RPC (`src/rpc/*`) for every screen above, still marked proposed or on hold.
8. **Hardening:** React Hook Form (S0 §9.1), route-level code splitting, an automated accessibility audit, a production build guard against fixture imports, and the account-switch browser test (T8) across two personas.

Owner decisions still open from S0 that affect S1B: sign-in method and multi-store membership (8), price-change review policy (4), closed-store ordering (5).

**Stopped after S1A. Waiting for owner review before building the full seller feature screens.**
