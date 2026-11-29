# 03 — Frontend and UI Analysis

## 1. What can be known from outside

Only **public** pages were inspected (O1–O3 in [file 11](11_Sources_Evidence_and_Unknowns.md)). The check: look for framework internals attached to DOM nodes (React attaches `__reactFiber…` and `__reactProps…` properties), framework globals (`__NEXT_DATA__`, `__NUXT__`, `ng-version`), and the hosts scripts load from. This identifies the framework of the page *in front of us*. It says nothing about the logged-in seller app, which may be a different codebase, and nothing about the backend.

## 2. Technology claims

| Platform | Claim | Label | Evidence |
|---|---|---|---|
| Amazon Seller Central | Any frontend framework | UNKNOWN | Only the login landing page was reachable; not inspected beyond text (A6) |
| Amazon | Seller mobile app exists | VERIFIED | A6 |
| Flipkart seller marketing site | React (client-rendered root, `_reactRootContainer` marker) | VERIFIED | O1 |
| Flipkart | Not Next.js on that page (`__NEXT_DATA__` absent) | VERIFIED for that page | O1 |
| Flipkart | Session-replay analytics (Microsoft Clarity), Google Analytics, Tag Manager | VERIFIED | O1 |
| Flipkart Seller Hub (logged in) | React | WEAKLY INFERRED | Same company, same domain; dashboard not seen |
| Flipkart | Seller Hub mobile app (listings, orders, inventory, payments, ads, insights) | VERIFIED | F1 |
| Meesho supplier site | No React, Vue or Angular markers on the first 400 DOM nodes | VERIFIED (negative result, sample-limited) | O2 |
| Meesho | Framework of the public page | UNKNOWN | O2 negative result is not proof of "no framework" |
| Meesho | Akamai bot management on the public page | STRONGLY INFERRED | `/akam/` script path (O2); fetch tool got 403 (M2) |
| Myntra partner portal | React | VERIFIED | O3 |
| Myntra | Google reCAPTCHA on the portal | WEAKLY INFERRED | `gstatic.com` + `google.com` scripts (O3) |
| Myntra | Free web OMS for sellers | VERIFIED (existence) | Y1 |
| Shopify | App surfaces use Polaris, built on web components | VERIFIED | S25 |
| Shopify | Polaris React and web components can coexist during migration | VERIFIED | S26 |
| Shopify Admin itself | Framework | UNKNOWN | Not stated in docs or the engineering post read (S27) |

Topics the brief lists that **cannot** be observed without seller access, for every platform: rendering approach of the dashboards, routing, form library, state and cache management, table virtualisation, optimistic UI, accessibility quality, internationalisation, performance budgets, error monitoring tools inside the app. All UNKNOWN (G9). Guessing them from screenshots would violate the research rules.

## 3. UX patterns that *are* documented

These come from public pages and API docs, so they describe behaviour, not code.

| Pattern | Where | Why it matters for MIOON |
|---|---|---|
| Register first, verify later; selling gated on verification | Amazon (A1) | Matches MIOON's application → approval flow. Keep the seller moving; never block typing on a slow verification |
| "Match existing product" before "create new" | Flipkart (F1) | MIOON's product editor should start with search of the shared catalog (offer on an existing product) |
| Async jobs with a status the user can watch | Amazon feeds/reports (A20), Flipkart labels (F6), Shopify bulk (S5) | Exports, bulk uploads and invoice PDFs should show "Preparing… / Ready / Failed" rows, not a spinner on a request |
| Deadlines on every order | Myntra (O4) | Order queue sorted by `accept_by`, countdown chips, red at < 10 minutes |
| Per-field business errors | Shopify `userErrors` (S20) | Form fields show the server's reason next to the field |
| Mobile app for sellers | Amazon, Flipkart (A6, F1) | Boutique owners run their shop from a phone. The web portal must be fully usable at 360 px — already a rule in `seller_portal` (e2e runs at 360/768/1280, D4) |
| Bilingual education | Amazon Seller University, English and Hindi (A5) | Plan i18n structure now; translate later |
| Visible fraud warning | Myntra (Y1) | MIOON should state on the sign-in page that staff never ask for OTPs or money |

## 4. MIOON frontend: current state (D4)

| Concern | Current choice | Assessment |
|---|---|---|
| Framework | React 19.3, TypeScript 6, Vite 8 | Keep. Matches the stack observed on the Flipkart and Myntra public sites; mainstream hiring pool |
| Rendering | Client-side SPA | Keep. A logged-in seller tool gains nothing from SSR; no SEO need |
| Routing | React Router 8 with lazy routes and guards | Keep |
| Server state | TanStack Query 5; keys include user id and store id; cache cleared on sign-out | Keep. This is the correct place for caching |
| Forms | react-hook-form + zod 4 resolvers | Keep. Mirror the server's field error codes into zod messages |
| Shared contracts | `@myoon/contracts` (integer paise) | Keep; extend with API error codes (file 04 §5) |
| Data layer | Repository interfaces per feature; fixtures opt-in; Supabase adapters planned in S6 | Keep. This is what makes the backend swap safe |
| Styling | Own UI kit (`shared/ui`), CSS, Instrument Sans / Fraunces fonts, brand palette | Keep. Do **not** adopt a competitor's design system |
| Testing | Vitest, Testing Library, Playwright on Edge, axe-core | Keep |
| Guard rails | ESLint blocks `@supabase/supabase-js` outside repositories; bundle scan for secrets and fixture text | Keep. Rare discipline; extend the scan to the S6 adapters |

## 5. Frontend decisions still open (PROPOSAL)

| Decision | Recommendation | Alternatives | Why |
|---|---|---|---|
| Live order updates | Supabase Realtime subscription on a per-store **broadcast** channel that sends only "something changed: order X" and triggers a TanStack Query refetch. Fallback: refetch every 30 s while the orders page is visible | Realtime `postgres_changes` on `orders` (sends row data; harder to keep PII-safe); polling only | The event carries no data, so authorisation stays in the RPC that reads the order. Matches Shopify's advice that events are hints and state must be reconciled (S17) |
| Tables | Keep the house `DataTable`; add keyset "Load more" | TanStack Table; AG Grid | Boutique catalogs are small (tens to hundreds of products). Add virtualisation only if a list passes ~500 rows on screen |
| Optimistic UI | None for money, stock or order status (already a rule, D4). Allowed for harmless toggles such as marking a notification read | Optimistic everywhere | A wrong optimistic stock number leads to overselling |
| Internationalisation | Wrap visible strings in one `t()` helper now, English only; add Hindi and Tamil after launch with i18next | No i18n until needed | Retro-fitting strings across 40 screens is the expensive part; the helper costs almost nothing today |
| Error monitoring | Sentry (browser SDK) with PII scrubbing and release tagging | LogRocket, Highlight | Mature, free tier, works with Vite source maps. Do **not** add session replay on seller screens: they show customer addresses |
| Product analytics | None at launch. Later, PostHog with autocapture **off** and explicit events only | Google Analytics; Clarity | Competitors use session replay on *marketing* pages (O1). Seller screens carry customer PII; recording them is a privacy liability |
| Image upload UI | Client-side resize and preview, then direct upload to a signed Supabase Storage URL | Upload through an Edge Function | Keeps large files off the function runtime; server re-verifies anyway (S0 §8.4) |
| Accessibility | WCAG 2.2 AA; axe checks already in Playwright | — | Keep |

## 6. Component inventory MIOON still needs

Grouped by phase; each reuses `shared/ui` primitives.

| Phase | Components |
|---|---|
| 1 | `DeadlineChip` (countdown to `accept_by`), `PendingActionsList`, `NotificationBell`, `DocumentUploadField` (private, with status), `BankVerificationStatus` |
| 2 | `CategoryPicker` (search + tree), `AttributeForm` (rendered from category schema), `VariantGrid`, `CatalogMatchSearch` ("Is this product already on MYOON?") |
| 3 | `ReturnRequestCard`, `ReturnInspectionDialog` (accept / reject with photo), `InvoicePrintView` |
| 4 | `SettlementStatement` (ledger table with running balance), `PayoutBatchRow`, `ExportJobRow` |
| 5 | `PerformanceScorecard`, `SupportTicketForm`, `NotificationPreferences` |
| 6 | `BulkUploadWizard`, `PromotionEditor`, `ProductInsightsChart` |
