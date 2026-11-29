# MYOON Seller Portal — Phase 10 Analytics

**25 November 2026 · Phase 10 implemented · Awaiting visual approval**

## Approved scope

Before implementation, Store Overview had a 7- and 30-day fixture sales report. The portal had no Analytics route, dedicated Analytics read repository, or permission for the broader report. The existing order, product, and inventory ports serve operational screens. They lack a single bounded, authorization-aware reporting read and an explicit history coverage model.

The owner approved a portal-local, fixture-only, read-only Analytics page for active Owners and Managers. The implementation uses a separate Analytics read port and preserves the established revenue capability. It uses the existing gross-order-value definition and keeps `dashboard.view_revenue` as a required gate. Phase 9 remains the location for owner-only finance data. 

## Pre-implementation architecture and data audit

| Capability | Status and evidence | Phase 10 implication |
| --- | --- | --- |
| Store Overview | The shared response shape and fixture summary cover a rolling seven-day placement window, status counts, gross delivered totals, recent orders, and current catalog/stock warnings. The production port refuses with `not_configured`. Proposal 029 names seller order reads and `seller_dashboard_summary`, with no Analytics RPC. [Dashboard contract](../packages/contracts/src/domain/dashboard.ts) · [Fixture repository](../seller_portal/src/fixtures/index.ts) · [Proposal 029](MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md#76-proposal-029--seller-order-read-models) | Reuse definitions and UI patterns. The rolling summary cannot cover arbitrary calendar ranges or item aggregates. |
| Sales report | The fixture-only `SalesReportRepository` supports 7 or 30 Asia/Kolkata calendar days ending today and a preceding equal window. It groups delivered orders by placement date and sums recorded gross payable. It zero-fills dates without delivered fixture records and checks active membership and `dashboard.view_revenue`. [Sales report port](../seller_portal/src/features/dashboard/domain/sales-report-repository.ts) · [Aggregation](../seller_portal/src/fixtures/sales-report.ts) · [Repository wiring](../seller_portal/src/fixtures/index.ts) | Preserve the existing report. Analytics needs explicit date bounds, coverage semantics and additional aggregates. Existing zero-filling establishes no historical coverage. |
| Orders and lifecycle | Seven statuses include the terminal delivered and cancelled outcomes. Seller detail carries order/item IDs, recorded totals, snapshots, events and cancellation metadata. The queue filters status, payment and reference with keyset pagination. It has no bounded date read or aggregation. SQL 011–023 are local proposals on hold. [Statuses](../packages/contracts/src/domain/orders.ts) · [Order read models](../packages/contracts/src/domain/seller-orders.ts) · [Local schema](../customer_app/supabase/proposals/011_orders_foundation.sql) · [Cancellation](../customer_app/supabase/proposals/013_order_cancellation.sql) | Fixture counts are derivable. Placement and delivery-event cohorts are distinct. Seeded delivery transition timing cannot establish real fulfilment performance. |
| Order items | The snapshot has quantity, product ID/name, nullable variant ID, size, colour, unit price, line total and tax. Fixture records take these snapshots at initialization and retain them through catalog changes. [Order item contract](../packages/contracts/src/domain/seller-orders.ts) · [Fixture records](../seller_portal/src/fixtures/orders.ts) · [Order snapshot SQL](../customer_app/supabase/proposals/011_atomic_order_creation.sql) | Delivered product units and order counts are derivable. A recorded merchandise subtotal is technically derivable but needs separate approval for exposure and has a different basis from the recorded gross payable amount. |
| Catalog and variants | Product management holds category IDs, images, current variants and mutable SKUs. Order items carry no category-at-order, SKU-at-order or sizing-system identifier. [Catalog variants](../packages/contracts/src/domain/catalog.ts) · [Product management](../packages/contracts/src/domain/product-management.ts) · [Order snapshots](../packages/contracts/src/domain/seller-orders.ts) | Group units using explicitly labeled current category if approved. Use order-time size and colour within the same product. Historical category and SKU are unavailable. |
| Inventory and movements | Stock is current per offer and variant/base row, with unentered quantity represented by null. Fixture adjustment history starts empty and records session stock sets and deltas. Order cancellation can restore stock separately. Proposal 027 documents an append-only seller adjustment ledger. The local checkout proposals cover order stock and reservation transitions. [Inventory model](../packages/contracts/src/domain/inventory.ts) · [Repository](../seller_portal/src/features/inventory/domain/inventory-repository.ts) · [Adjustment fixture](../seller_portal/src/fixtures/inventory.ts) · [Order stock proposal](../customer_app/supabase/proposals/021_online_payments_foundation.sql) · [Proposal 027](MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md#74-proposal-027--product-ownership-moderation-and-catalog-writes) | Current stock and warnings are derivable. Complete historical movements, opening stock, turnover, sell-through and stockout history are unavailable. |
| Cancellation metadata | The final actor, cancellation timestamp and optional free-text reason are separate from requests. The actor enum includes customer, seller, system and admin. [Cancellation fields](../packages/contracts/src/domain/seller-orders.ts) · [Actor enum](../packages/contracts/src/domain/orders.ts) | Derive terminal counts and recorded actors, preserving Unknown. Free-text reasons may contain personal data. Defer reason categories until there are approved structured codes. |
| Chart and design | No charting package is installed in the portal. Overview uses SVG with HTML axes and legends, a 7/30 control, paise chart helpers, and a screen-reader data table. Self-hosted Inter, brand tokens, KPI cards, responsive tables and shared state components already exist. [Chart](../seller_portal/src/features/dashboard/presentation/SalesReport.tsx) · [Helpers](../seller_portal/src/features/dashboard/sales-chart.ts) · [Dependencies](../seller_portal/package.json) · [Font](../seller_portal/src/shared/styles/base.css) · [Tokens](../seller_portal/src/shared/styles/tokens.css) | Reuse the primitives and preserve the approved screens. |
| Permissions and scope | Owners and Managers have `dashboard.view_revenue` and keep it when suspended. Staff lack it. The shared revenue hint allows it on draft/pending stores. The route guard resolves active membership, the session actions clear React Query state, and the Overview report keys by user, store and range. No dedicated Analytics access exists. [Roles](../packages/contracts/src/domain/roles.ts) · [Store scope](../seller_portal/src/app/guards/StoreScope.tsx) · [Session cache](../seller_portal/src/features/auth/session-queries.ts) · [Query keys](../seller_portal/src/shared/lib/query-keys.ts) · [Navigation](../seller_portal/src/app/layout/nav-items.ts) | A portal-local Analytics rule needs approval. Preserve shared revenue access and Phase 9 Owner-only access. |
| Production | Release bootstraps unconfigured repositories. Vite separates explicit fixture builds and refuses a fixture-configured release. There is no authoritative Analytics port, endpoint, or coverage feed in the inspected code. [Registry](../seller_portal/src/app/repositories.ts) · [Bootstrap](../seller_portal/src/app/bootstrap.ts) · [Refusing adapter](../seller_portal/src/app/not-configured-repositories.ts) · [Build guard](../seller_portal/vite.config.ts) | Production remains unavailable until an approved server read exists. |

The fixture seed contains 26 orders. Indigo Loom Studio has 22, including five delivered and two cancelled. Kora Threads has two, including one delivered. Suspended Mira Handloom has two in progress. The oldest seeded placement is 6,100 minutes before initialization. The catalog includes variant, unentered stock, and draft records. The existing fixture controls simulate normal, empty, error and slow states. Many longer or comparison windows will lack evidence. [Order seed](../seller_portal/src/fixtures/orders-seed.ts) · [Catalog seed](../seller_portal/src/fixtures/catalog-seed.ts) · [Fixture notice](../seller_portal/src/app/layout/FixtureBanner.tsx)


## Marketplace and interface research

| Reference | Finding and proposed MYOON application |
| --- | --- |
| Amazon Seller Central Business Reports | Sales Dashboard supports period comparisons. By-date reporting has charts and tables. Product and variation detail gets its own report. Put a concise trend above product and variant detail. [Amazon Business Reports](https://sellercentral.amazon.com/seller-forums/discussions/t/e30a3017-aafc-46d6-845a-8035511d834f) |
| Flipkart Seller Hub | The public Seller Hub page lists Business Insights alongside orders, inventory and payments in the seller app. Use a distinct Analytics destination with links to the relevant MYOON tools. The private charts and formulas could not be verified publicly. [Flipkart Seller Hub](https://seller.flipkart.com/sell-online?login=true) |
| Meesho Supplier Panel | The training guide distinguishes current inventory status from orders and payments. Follow that distinction for stock snapshots and period sales. [Meesho Supplier Panel](https://supplier.int.meeshogcp.in/learning-hub/lessons/how-to-use-the-supplier-panel) |
| Shopify Analytics | A report-wide date selector, comparison windows, summary metrics and detailed reports establish a clear hierarchy. Use consistent windows and visible metric definitions. [Shopify Analytics](https://help.shopify.com/en/manual/reports-and-analytics/shopify-reports/overview-dashboard) |
| Myntra Partner Portal | Public seller training shows report type and date range controls in distinct transactional, inventory and settlement areas. Keep fashion detail in Analytics and settlements in Phase 9. The private dashboards were outside the public source scope. [Myntra Seller University](https://myntrascmuistatic.myntassets.com/selleruniversityassets/documents/Dry-Run-B2C.pdf) |
| Stripe | The home charts point to dedicated financial reports for exact accounting. Keep the MYOON trend about gross order value and label its basis. [Dashboard charts](https://support.stripe.com/questions/dashboard-home-page-charts-for-business-insights) · [Balance reporting](https://docs.stripe.com/reports/balance) |
| Square | The Dashboard uses date controls and separate summary and item-report views. Use the same period controls consistently and keep item performance easy to scan. [Square Dashboard reports](https://squareup.com/help/us/en/article/5072-summaries-and-reports-from-the-online-dashboard) |
| Saledash and Finexy | The designers’ concepts suggest a compact KPI area and a larger primary trend followed by detailed tables. Use the established MYOON shell, brand and component patterns. [Saledash by Korsa](https://dribbble.com/shots/21972612-Saledash-Admin-E-Commerce-Dashboard) · [Finexy](https://dribbble.com/shots/26723736-Finexy-Finance-SaaS-Dashboard-Design) |
| Linear and Vercel | Linear combines measures, segmentation and explicit date settings. Vercel groups an overview with dimensions tied to the selected scope. Keep filter and measure state visible near the chart. [Linear Insights](https://linear.app/docs/insights) · [Vercel Analytics](https://vercel.com/docs/analytics/using-web-analytics) |
| Shopify Polaris | Clear headers, alignment, row semantics and focused empty states inform table-to-card transitions. [Polaris table](https://shopify.dev/docs/api/app-home/latest/web-components/layout-and-structure/table) · [Polaris empty state](https://shopify.dev/docs/api/app-home/latest/web-components/feedback-and-status-indicators/empty-state) |

The named design skills were not available in the active skill inventory. Their publishers’ material was consulted without installation. UI/UX Pro Max informed hierarchy and responsive checks. Anthropic Frontend Design, Impeccable, Taste Skills and Hallmark reinforced a deliberate composition, restrained card styling and consistent design tokens. The Antigravity catalog served as a public reference. [UI/UX Pro Max](https://github.com/nextlevelbuilder/ui-ux-pro-max-skill) · [Anthropic Frontend Design](https://github.com/anthropics/skills/blob/main/skills/frontend-design/SKILL.md) · [Impeccable](https://impeccable.style/docs/) · [Taste Skills](https://github.com/Leonxlnx/taste-skill) · [Hallmark](https://github.com/nutlope/hallmark) · [Antigravity catalog](https://sickn33.github.io/antigravity-awesome-skills/)

Vercel, W3C and Playwright guide keyboard interaction, reflow, chart alternatives and axe coverage. Local Superpowers brainstorming and verification skills guide the proposal and baseline. Browser verification uses the portal’s existing Edge/Playwright and axe setup. [Vercel Web Interface Guidelines](https://vercel.com/design/guidelines) · [W3C chart alternatives](https://www.w3.org/WAI/tutorials/images/complex/) · [WCAG reflow](https://www.w3.org/WAI/WCAG22/Understanding/reflow.html) · [Playwright accessibility testing](https://playwright.dev/docs/accessibility-testing)

## Design approaches

| Approach | Trade-off |
| --- | --- |
| Existing sales report only | A 7/30 read could reuse the current fixture report, with limited value beyond Overview and no date-bounded order, fashion or inventory insights. An Analytics route permission would still need approval. |
| **Recommended · Portal-local fixture report** | One read-only adapter derives approved aggregates from existing order, catalog and inventory fixtures. The adapter controls permissions, reporting bounds and data coverage. |
| Server reporting first | Authoritative store history needs approved contracts, backing reads and deployment. This belongs to a later backend phase. |

## Approved screen

1. **Date controls.** Title the page “Analytics” with the supporting line “Understand your store's performance and make informed business decisions.” Default to Last 7 days. Offer Today, Last 7, Last 30, Last 90, custom up to 90 days, and optional previous-period comparison. Display the IST dates, coverage and a validation message for invalid, reversed or future ranges.
2. **KPIs.** Show delivered gross order value, total and delivered orders, delivered units, average delivered order value and cancellation rate as a compact set. Show the cancellation count and denominator.
3. **Trends and order outcomes.** Use a line chart with a metric selector for delivered gross order value, placed order counts, and delivered units. Use a zero-origin axis, directly labeled series, keyboard and touch access to values, and a visible daily/weekly data table. Show one valid day as a point and value. Add a compact status and cancellation-actor breakdown.
4. **Products and fashion.** Sort by delivered units, distinct delivered orders or name. Use current authorized thumbnails and link to existing Product Details when permitted. Use historical names when catalog data is unavailable. Include “Units by current category” and per-product variant detail, using recorded size and colour. Keep size scales product-specific.
5. **Inventory now.** A separately dated snapshot shows known available units, low-stock and out-of-stock rows, with an Inventory link. Compare current assortment to the date-filtered delivered product IDs only when covered. Analytics is read-only.
6. **Responsive and accessible layout.** Use the existing shell and Inter. Use Blueberry Purple `#433B88` and Accessible Dark Teal `#006B6B` as legible chart series with Turquoise Blue `#00A8A8` accents. Retain the approved Icy Glaze `#E9EDF8`, Pearl White `#F8F8FC`, Chocolate Brown `#462A20`, Slate Gray `#788397`, Silver `#DDE3EF` and Soft Lavender `#B7B9E6` roles. Use readable axes, controlled density, text alongside status dots and clear focus. Desktop uses a grid, tablet reflows, and mobile stacks the charts and cards. Add the authorized route to the sidebar and mobile More while retaining the five-tab mobile bar.

### Date and coverage rules

- Use a **placed-date cohort** across historical metrics. Count statuses as of report generation. Label it “By order date (IST)” and show when status was evaluated. A delivery recorded today on an older order updates the earlier placement cohort. Delivery-event reporting is a later decision.
- Represent IST dates as half-open intervals, inclusive start and exclusive end. Cap a partial current day at snapshot time. The previous period immediately precedes the selected period, has the same number of calendar days, and aligns the last partial day to the equivalent local time. Display both date ranges. Older cohorts may have had longer to reach terminal status.
- Bucket daily up to 30 days. Above 30 days, use contiguous seven-day buckets from the window start and label any partial final bucket. Align comparison bins by position. Use exact visible date labels in the data table.
- The existing fixtures provide order records and timestamps without a certified coverage interval. The first order date establishes the start of observed activity only. The proposed default Last 7 days shows “Observed fixture records” with a partial-coverage notice and the first and last observed dates, even when the seed spans fewer days than the filter. Sum or count only observed rows and label those results as partial. A zero calculated from observed rows applies only to those rows. Days without observations stay gaps unless a trusted source attests to complete coverage. An empty range shows “No fixture orders recorded in this period.” A new store shows “No sales history yet.” The explicit empty scenario shows an empty state.
- Compute relative period change as `(current − previous) ÷ previous × 100` only with complete and compatible coverage in both windows and an available, nonzero prior value. The existing seed supports separate observed-period values where records exist. It cannot establish a complete comparison, so percentage deltas remain unavailable with the existing seed. Label a future relative change in a rate as such.

### Approved permissions and isolation

| Scope | Analytics | Phase 9 finance |
| --- | --- | --- |
| Approved store, active Owner or Manager with `dashboard.view_revenue` | Allow the proposed read-only operational and existing gross-value reports | Existing Owner-only policy |
| Suspended store, active Owner or Manager with `dashboard.view_revenue` | Read-only historical cohorts and snapshot with a suspension notice | Existing Phase 9 lifecycle policy |
| Staff, draft/pending, inactive or foreign membership, signed out, unknown capability | Deny and hide navigation where applicable | Existing Phase 9 restrictions |
| Non-fixture or unconfigured | Fail closed with unavailable state | Existing Phase 9 restrictions |

The fixture adapter checks active session, current store scope and lifecycle, active membership and revenue capability on every repository read. Route authorization is independent of navigation visibility. Create a scoped aggregate snapshot after authorization. Capture the request session instance and verify it and current authorization after any simulated latency, including sign-out and sign-in as the same user. Cancel stale reads where supported and discard results with stale client context. Use query keys scoped by user, store, canonical date range and comparison mode. Invalidate scoped data on membership and relevant fixture changes, clear caches on account changes, and use loading states on scope changes with no prior-context placeholders.

Use `/s/:storeId/analytics`, a portal-local fixture read adapter and a release adapter that refuses reads. Return aggregate data only. The current release adapter yields no authenticated session, so the live protected route stops at sign-in. Verify the refusal in a repository test and exercise the Analytics unavailable state using an injected signed-in context with a refusing adapter. The report excludes collections, payment details, fees, deductions, margins, seller earnings, net settlements, bank data, raw cancellation reasons, personal identifiers and location. Product and category monetary rollups would be a new financial reporting surface requiring separate approval. Keep the initial product/category slice in units and counts.


## Metric-definition register

**Cohort** means unique orders placed in the authorized store within the chosen IST window. **Delivered** means current terminal status `delivered` within that cohort. **Read** requires the proposed Analytics access rule. **Gross** additionally requires `dashboard.view_revenue` for the monetary response. Catalog and inventory reflect report generation time. The derivations below require approval with the new read model.

| Metric | Meaning and source | Formula and included or excluded statuses | Date and access | Missing-data behavior and limitations |
| --- | --- | --- | --- | --- |
| Total orders | Fixture order activity | Count distinct cohort order IDs in all seven statuses. | Cohort placement · Read | An observed subtotal may be shown with a partial-coverage label. Zero for the entire cohort requires complete coverage. |
| Delivered orders | Cohort orders that reached delivery | Count distinct delivered order IDs. Exclude other statuses. | Cohort placement · Read | An observed count can be zero for the observed rows only. Zero for the entire cohort requires complete coverage. |
| In-progress orders | Orders still in the pipeline | Count distinct IDs with `placed`, `confirmed`, `packing`, `ready_for_delivery`, or `out_for_delivery`. Exclude delivered and cancelled. | Cohort placement · Read | Status is evaluated at generation time. |
| Order status distribution | Current outcomes of historical placements | Count each unique order once by its current status. Buckets reconcile to total orders. | Cohort placement · Read | Inconsistent or absent status makes the affected breakdown unavailable. |
| Delivered order value | Customer-facing gross recorded on the order | Sum `totalPayablePaise` once per delivered ID, including tax and delivery as recorded. Exclude cancelled and non-delivered orders. | Cohort placement · Gross | Missing recorded totals make the value unavailable. When history is partial, show only the observed amount with a coverage label. Payment collection and seller net are outside this measure. |
| Average delivered order value | Gross per delivered order | Divide delivered gross by distinct delivered orders. Round once to whole paise. | Cohort placement · Gross | Unavailable with a zero denominator or missing inputs. |
| Delivered units | Qualifying quantities from recorded order lines | Sum positive quantity once per unique delivered order item ID. Exclude all non-delivered items. | Cohort placement · Read | Missing lines or quantities make unit coverage partial or unavailable. |
| Product performance | Delivered activity per recorded product ID | Sum delivered units per product. Count distinct orders independently per product. | Cohort placement · Read | Historical name and optional authorized current thumbnails. A multi-product order can count once for each product it contains. |
| Units by current category | Delivered units grouped by today’s authorized category taxonomy | Join delivered product IDs to current catalog category IDs, keeping uncategorized/unavailable metadata in an explicit bucket. Optional share divides by all delivered units including that bucket. | Cohort and catalog snapshot · Read | Historical category unavailable. Category units reconcile to delivered units when item coverage is complete. No share on a missing or zero denominator. |
| Variant, size and colour performance | Recorded variation demand within a product | Sum delivered quantities by product, recorded variant identity and snapshot labels. Keep changed snapshot labels distinct and size scales within products. | Cohort placement · Read | Keep missing evidence as Unknown. A variantless classification requires evidence. Historical SKU unavailable. |
| Cancellation count and rate | Pre-delivery terminal cancellations among placed orders | Count distinct `cancelled` orders. Divide by all distinct orders in the same cohort. Pending and rejected requests are excluded from the numerator. | Cohort placement · Read | Rate unavailable if denominator is zero or unknown. Cancellation time is a separate event field. |
| Cancellation actor | Recorded origin of terminal cancellation | Group cancelled IDs by recorded customer, seller, system, admin or Unknown. | Cohort placement · Read | No inferred origin. Structured reason codes are pending. |
| Current available units, low stock and out-of-stock variants | Current inventory for listed, approved offers | Aggregate stock-keeping rows by offer and variant or base. Sum known quantities and reuse the existing inventory classification, including the current display threshold of three units. Sold out requires recorded zero. Count actual variants separately from base rows. | Inventory snapshot · Read | Null remains unentered. Show coverage when stock is partly known. Suspended on-hand inventory conveys no ability to accept orders. |
| Current products with or without recorded deliveries | Sales activity for the current listed, approved assortment | Intersect current listed product IDs with delivered item product IDs. Derive the complement only if the cohort is complete. | Cohort plus current catalog snapshot · Read | Withhold the no-delivery count if evidence is incomplete. No dead-stock classification. |
| Previous-period change | Comparison of a metric across aligned windows | Use the relative change formula with the same metric filters, qualification and coverage rules. | Current and preceding IST windows · Same as metric | No percentage with a zero, incompatible, incomplete or absent baseline. |

Use safe-integer paise and quantities. Count identical duplicate rows once and flag conflicting duplicates as a data-quality failure for affected metrics. Keep order and line IDs distinct, including baskets with multiple items in the same category. Any future authorized merchandise value uses recorded `lineTotalPaise` and never current catalog price.

## Verification approach

- Unit-test IST midnight and partial-day comparison, invalid ranges, zero denominators, missing values, conflicting duplicates, recorded quantities and prices, category reconciliation, variant attribution and cancellation cohorts.
- Test allowed and denied route and repository reads, rapid store/account/date changes during delayed and out-of-order responses, stale cache, suspension and inactive membership. Verify aggregate-only responses, same-user sign-out/sign-in during a pending read, fail-closed release reads and no fixture code in the production bundle.
- In Chromium or Edge, verify normal data, no sales history, an empty selected period, missing comparison and variant data, zero sales, loading, retryable failure, denied access, suspension, draft/pending and repository unavailable. Verify keyboard/touch chart operation, axes, legends, the exact data table, responsive navigation, focus, overflow and mobile clearance. Compare with approved Overview, Orders, Products and Payments before visual sign-off.
- Review 1920×1080, 1440×900, 1366×768, 1280×800, 1200×800, 1100×800, 1024×768, 768×1024, 390×844 and 360×800. Save screenshots in `docs/screenshots/analytics/` and a single visual verification PDF after implementation approval and verification.
- Rerun shared and portal tests, TypeScript, zero-warning ESLint, Analytics unit/browser/axe tests, full Playwright, repeated isolation, both builds and the bundle scan. Report first attempts and retries separately.

## Outstanding backend requirements

Approve a bounded server-side aggregate read that derives identity from authentication and checks store, active membership, lifecycle and Analytics/revenue permissions on every request. Return only permitted aggregates, with a reporting timestamp and coverage metadata. Review privacy, access changes, consistency and load before production. Capture reliable delivery events, immutable categories and SKU/sizing-system snapshots, structured privacy-safe cancellation reasons and complete inventory movements before adding metrics that rely on them.

Defer fulfilment-time, SLA and rider metrics, stock turnover, days of inventory, sell-through, dead-stock labels, stockout prediction, returns and post-delivery refunds, cancellation losses, impressions, views, conversion, abandonment, acquisition cost, repeat purchase, lifetime value, profit, prediction, AI recommendations, demographics and geographic tracking. All 13 Phase 9 financial policies remain pending. [Phase 9 policy register](MYOON_SELLER_PHASE9_PAYMENTS_SETTLEMENTS.md#6-owner-financial-policy-decision-register-11)

## Actual pre-implementation baseline

Fresh runs on 25 November 2026, before changing application code or writing the final audit. Counts below are first-attempt results. No retries were needed.

| Check | Command or scope | Result |
| --- | --- | --- |
| Shared contracts | `npm run verify --workspace @myoon/contracts` | TypeScript passed and **111/111 tests passed** across 10 files. |
| Seller Portal TypeScript | `npm run typecheck --workspace @myoon/seller-portal` | Passed with zero errors. |
| Seller Portal ESLint | `npm run lint --workspace @myoon/seller-portal` | Passed with zero warnings under `--max-warnings 0`. |
| Seller Portal unit and integration | `npx vitest run --maxWorkers 4` | **512/512 passed** across 45 files. |
| Focused Finance | `npx vitest run src/fixtures/payments.test.ts src/features/payments/payments.test.tsx --maxWorkers=2` | **10/10 passed**. |
| Full Playwright | `npx playwright test --workers=2` | **412 passed, 2 intentional skips, 0 failed** across the three configured projects in 15.4 minutes. |
| Accessibility | Existing Playwright axe suite in mobile, tablet and desktop projects | **36/36 passed** within the full run. |
| Repeated Payments isolation | `playwright test e2e/payments.spec.ts -g isolation --repeat-each=10 --workers=2`, using the same fixture preview and project settings with a temporary config and isolated results path | **30/30 passed**, covering Payments authorization, cross-store isolation and the staff session transition. |
| Production build | `npm run build` | Passed. |
| Fixture build | `npm run build:fixtures -- --outDir <temporary-folder>` | Passed. The out-of-project directory notice reflects the isolated output location. |
| Bundle scan | `npm run scan:bundle` | Passed. 69 files checked against 21 rules. No fixture backend chunk. |

The two skips are the mobile-360 and tablet-768 copies of the Payments responsive matrix. The desktop-1280 copy passed all ten explicit viewport sizes. Role authorization and axe tests ran in all three projects. [Skip guard](../seller_portal/e2e/payments.spec.ts#L159) · [Axe suite](../seller_portal/e2e/a11y.spec.ts)

The previous Store Settings 250 ms fixture-latency race remains documented. Its test and behavior are unchanged. [Store Settings test](../seller_portal/src/features/store/store.test.tsx#L221) · [Phase 9 verification record](MYOON_SELLER_PHASE9_PAYMENTS_SETTLEMENTS.md)

## Recovery and handoff

[Preapproval recovery ZIP](recovery/2026-11-25-analytics-phase10-preapproval.zip) contains 336 original workspace files covering Seller Portal sources, public assets, test/config/script files and shared contracts. It includes restore instructions and a per-file SHA-256 manifest. The ZIP is verified against current source. The archive SHA-256 is `b1cc0dcc1d3a11bd8a38013a2f9320b998b40d8b290fbc645af62a82255e33ad`.

The recovery ZIP remains unchanged. After regression, generated screenshots for previously approved modules were restored to the verified originals.

Phase 10 is ready for visual approval. Phase 11 — Help & Support remains outside this handoff.

## Implementation details

- The route is `/s/:storeId/analytics`. Eligible Owners and Managers see Analytics in the existing desktop sidebar and mobile More menu. The fixed mobile bar still has five items. Pending/draft, Staff and unavailable memberships are blocked.
- The fixture adapter checks session generation, live role and store lifecycle both before and after simulated latency. An Analytics response contains aggregates and authorized current catalog display fields. Restricted payment, settlement and bank details, raw order rows and free-text cancellation reasons are excluded. Shared Overview queries and Phase 9 access keep their existing behavior.
- Report keys include account ID, store ID, membership context, canonical date bounds and comparison mode. Scope changes abort obsolete reads. Scoped mutation refreshes cover orders, product, inventory and team data. Changing the fixture scenario restarts an in-flight Analytics request instead of accepting a report generated under the earlier scenario.
- The date picker uses Asia/Kolkata calendar dates and refreshes automatic presets at IST midnight or when the tab wakes. Applied custom dates remain stable. The trend leaves blank buckets as gaps, lists the exact values in a keyboard-accessible table, and supports keyboard and touch inspection. Observed and missing values are distinct and this fixture dataset cannot produce growth percentages.
- Product results use recorded names and distinct order counts. Category reports use today's taxonomy and retain a fallback bucket. Variant rows use the selected product and order-time size and colour. Current inventory uses listed, approved offers with the existing stock classifications. The assortment panel shows observed delivered products where available. The count without deliveries is withheld because the fixture history is partial.
- The authenticated release adapter returns `not_configured`. The present release has no authenticated session, so an unauthenticated direct URL shows the sign-in requirement before any report. Future server-side authorization requirements remain above.

### Reconciled fixture example

With the existing Indigo Loom Studio fixture clock fixed to 25 November 2026 at 12:00 IST, the 19–25 November placement cohort contains **22 observed orders**, with **5 delivered**, **15 in progress** and **2 cancelled**. Delivered order value is **₹14,939**, the average delivered order value is **₹2,987.80**, and **10 delivered units** reconcile across products and current categories. One cancellation is recorded as customer-initiated and one as seller-initiated. The cancellation rate displays **9.1%** from 2 ÷ 22. This historical selection says nothing about unobserved November dates.

## Post-implementation verification results

| Check | First result | Follow-up |
| --- | --- | --- |
| Shared contracts and TypeScript | 111/111 passed, 10 files, contract typecheck passed | — |
| Portal TypeScript and ESLint | Passed, zero type errors and zero ESLint warnings | — |
| Portal Vitest after final changes | 552/553 passed, 50/51 files | 553/553 passed with `--retry 2`, 51/51 files |
| Analytics-focused Vitest | 41/41 passed, six files | — |
| Finance-focused Vitest | 10/10 passed, two files | — |
| Focused Analytics Playwright during integration | 9 passed and 6 failed | 15/15 passed after correcting the Inventory heading locator and the viewport measurement for the SVG axis |
| Full Playwright after all source and test corrections | 427 passed, 2 skipped, 0 failed in 16.3m | 15 Analytics tests passed across desktop, tablet and mobile with no Analytics skips |
| Existing and Analytics axe | 36 existing checks and 3 Analytics checks passed within the full run | — |
| Repeated Analytics browser isolation | 30/30 passed | Ten runs per browser project |
| Production and explicit fixture builds | Both passed | Release bundle scan passed, 73 files against 21 rules |
| Additional compiled Edge checks | Release direct URL showed the sign-in requirement, with no fixture UI or external network requests | A synthetic stock adjustment changed observed stock from 138 to 142. A fixture cancellation changed the cohort from 2 to 3 cancellations in 22 orders. Its reason was absent from Analytics. |

The previous Payments responsive test skips its mobile and tablet copies because the desktop instance runs the ten-size sweep explicitly. That instance passed. The new Analytics responsive test runs its configured viewport in each project and expands to ten explicit sizes on desktop. No previous security or accessibility assertion was relaxed. The existing Overview navigation assertion now requires the approved Analytics link and continues to assert that Returns and Help are absent.

The first post-implementation Vitest attempt failed only on the known Store Settings 250 ms profile latency race at line 221. The retry passed all 553 tests. Store Settings source and tests were preserved. Earlier red and partially assembled test runs served implementation checks and are separate from the final baseline above. [Store Settings test](../seller_portal/src/features/store/store.test.tsx#L221)

The isolated release browser check first expected an immediate redirect. The existing signed-out guard instead shows a sign-in link on the protected URL. The corrected browser check verified that behavior without altering the application.

## Visual evidence

The compiled fixture preview was opened in Microsoft Edge. The gallery includes the ten required overview sizes plus custom period comparison, exact trend values, outcomes and cancellations, product and variant performance, inventory, access states, mobile More and mobile bottom clearance. Each of the 25 screenshots is captured at 2× device scale. Each PDF page contains one unchanged browser image. [Visual verification PDF](screenshots/analytics/MYOON-Analytics-Verification.pdf)

## Exact changed files

### Modified

- `docs/MYOON_SELLER_PHASE10_ANALYTICS.md`
- `seller_portal/src/app/layout/AppShell.tsx`
- `seller_portal/src/app/layout/FixtureBanner.tsx`
- `seller_portal/src/app/layout/nav-items.ts`
- `seller_portal/src/app/lazy-routes.tsx`
- `seller_portal/src/app/not-configured-repositories.ts`
- `seller_portal/src/app/repositories.ts`
- `seller_portal/src/app/routes.tsx`
- `seller_portal/src/features/dashboard/presentation/dashboard.test.tsx`
- `seller_portal/src/features/inventory/presentation/inventory-queries.ts`
- `seller_portal/src/features/orders/order-queries.ts`
- `seller_portal/src/features/products/product-queries.ts`
- `seller_portal/src/features/team/team-queries.ts`
- `seller_portal/src/fixtures/index.ts`
- `seller_portal/src/shared/lib/query-keys.ts`
- `seller_portal/src/shared/ui/Icon.tsx`

### Added application and test files

- `seller_portal/e2e/analytics.spec.ts`
- `seller_portal/src/features/analytics/AnalyticsRoute.tsx`
- `seller_portal/src/features/analytics/adapters/analytics-repository.test.ts`
- `seller_portal/src/features/analytics/adapters/fixture-analytics-repository.ts`
- `seller_portal/src/features/analytics/analytics-queries.test.tsx`
- `seller_portal/src/features/analytics/analytics-queries.ts`
- `seller_portal/src/features/analytics/domain/analytics-access.ts`
- `seller_portal/src/features/analytics/domain/analytics-dates.test.ts`
- `seller_portal/src/features/analytics/domain/analytics-dates.ts`
- `seller_portal/src/features/analytics/domain/analytics-report.test.ts`
- `seller_portal/src/features/analytics/domain/analytics-report.ts`
- `seller_portal/src/features/analytics/domain/analytics-types.ts`
- `seller_portal/src/features/analytics/presentation/AnalyticsFashion.tsx`
- `seller_portal/src/features/analytics/presentation/AnalyticsPage.test.tsx`
- `seller_portal/src/features/analytics/presentation/AnalyticsPage.tsx`
- `seller_portal/src/features/analytics/presentation/AnalyticsTrend.test.tsx`
- `seller_portal/src/features/analytics/presentation/AnalyticsTrend.tsx`
- `seller_portal/src/features/analytics/presentation/analytics-format.ts`
- `seller_portal/src/features/analytics/presentation/analytics.css`
- `seller_portal/src/fixtures/analytics-data.ts`

### Added visual evidence

- `docs/screenshots/analytics/01-overview-1920x1080.png`
- `docs/screenshots/analytics/02-overview-1440x900.png`
- `docs/screenshots/analytics/03-overview-1366x768.png`
- `docs/screenshots/analytics/04-overview-1280x800.png`
- `docs/screenshots/analytics/05-overview-1200x800.png`
- `docs/screenshots/analytics/06-overview-1100x800.png`
- `docs/screenshots/analytics/07-overview-1024x768.png`
- `docs/screenshots/analytics/08-overview-768x1024.png`
- `docs/screenshots/analytics/09-overview-390x844.png`
- `docs/screenshots/analytics/10-overview-360x800.png`
- `docs/screenshots/analytics/11-observed-sales-trend.png`
- `docs/screenshots/analytics/12-custom-coverage-comparison.png`
- `docs/screenshots/analytics/13-exact-trend-comparison.png`
- `docs/screenshots/analytics/14-order-outcomes-and-cancellations.png`
- `docs/screenshots/analytics/15-product-performance.png`
- `docs/screenshots/analytics/16-category-and-variant-performance.png`
- `docs/screenshots/analytics/17-current-inventory.png`
- `docs/screenshots/analytics/18-manager-access.png`
- `docs/screenshots/analytics/19-suspended-read-only.png`
- `docs/screenshots/analytics/20-pending-store-denied.png`
- `docs/screenshots/analytics/21-staff-access-denied.png`
- `docs/screenshots/analytics/22-empty-period.png`
- `docs/screenshots/analytics/23-mobile-trend.png`
- `docs/screenshots/analytics/24-mobile-more.png`
- `docs/screenshots/analytics/25-mobile-bottom-clearance.png`
- `docs/screenshots/analytics/MYOON-Analytics-Verification.pdf`

The shared contract files and package manifests match the recovery manifest, and the recovery archive hash is unchanged. SQL proposals and backend files were untouched. Previously approved screenshots were restored to their original bytes after the suite.

## Final polish · Analytics KPI wrapping

The 1280 × 800 fixture capture reproduced the wrapped ₹2,987.80 average. The 1440 × 900 suspended-store capture reproduced the split Unavailable label. The six-column grid used the browser width even when the report's usable area was narrower. Inline wrapping split the value to fit beside the icon.

The Analytics grid now uses its report container width. Normal cards remain six across at 1920 and 1440, three across from 1366 through the 768 tablet case, and two across at 390 and 360. The grid reserves more space when an exact current or previous value needs it. At phone sizes, the wide-value layout uses one card per row. Value text stays on one line, and the previous-period label can wrap before the number. The existing exact-paise formatter is unchanged.

Edge verified the normal report, the suspended state, previous-period comparison, and the maximum supported display value at all ten requested viewports. The browser checks use text-fragment rectangles to detect wrapping, card overflow and icon overlap, and check for page overflow. Additional display-only probes used ₹9,999.99, ₹99,999.99 and ₹1,23,456.78 at all ten viewports. Larger values were injected for presentation verification only. The KPI unit test uses a mocked report with `Number.MAX_SAFE_INTEGER` paise and asserts the exact ₹9,00,71,99,25,47,409.91 string in both periods. No order or historical record was added.

The dated cohorts, aggregation, chart, stock, permission, cache-isolation and production-refusal behavior are unchanged. Shared KPI components were untouched.

### Final-polish verification

| Check | First verification after the correction | Retry or detail |
| --- | --- | --- |
| Shared contract tests and typecheck | **111/111 passed** | — |
| Portal TypeScript and ESLint | **Passed**, zero errors and warnings | — |
| Analytics unit tests | **42/42 passed** | The new test failed before the correction at the required wide-layout marker |
| Full portal unit tests | **553/554 passed** | **554/554 passed** with `--retry 2` |
| Analytics Playwright | **15/15 passed** | Mobile, tablet and desktop. Includes axe and the expanded KPI width sweep |
| Full Playwright `npx playwright test --workers=2` | **427 passed, 2 intentional skips, 0 failed** in 15.2m | No retry |
| Axe accessibility within full regression | **39/39 passed** | 36 existing checks and 3 Analytics checks |
| Production build and explicit fixture build | **Both passed** | — |
| Bundle security scan | **Passed** | Existing release checks and fixture-exclusion checks passed |

The Payments responsive matrix runs its ten sizes on desktop. Its mobile and tablet copies are the two established skips. No previous assertions were relaxed. The portal unit first-attempt failure was the documented Store Settings 250 ms latency race at line 221. The Store Settings test and race documentation are unchanged. [Store Settings test](../seller_portal/src/features/store/store.test.tsx#L221)

The original Analytics verification PDF and recovery archive were checked against their existing hashes. The new gallery contains 13 pairs of 2× browser captures and a six-page comparison PDF. [Final-polish visual verification](screenshots/analytics-final-polish/MYOON-Analytics-Final-Polish.pdf)

### Exact final-polish changes

- `seller_portal/src/features/analytics/presentation/AnalyticsPage.tsx`
- `seller_portal/src/features/analytics/presentation/analytics.css`
- `seller_portal/src/features/analytics/presentation/AnalyticsPage.test.tsx`
- `seller_portal/e2e/analytics.spec.ts`
- `docs/MYOON_SELLER_PHASE10_ANALYTICS.md`

Added visual evidence:

- `docs/screenshots/analytics-final-polish/after-comparison-1280.png`
- `docs/screenshots/analytics-final-polish/after-owner-1024.png`
- `docs/screenshots/analytics-final-polish/after-owner-1100.png`
- `docs/screenshots/analytics-final-polish/after-owner-1200.png`
- `docs/screenshots/analytics-final-polish/after-owner-1280.png`
- `docs/screenshots/analytics-final-polish/after-owner-1366.png`
- `docs/screenshots/analytics-final-polish/after-owner-1440.png`
- `docs/screenshots/analytics-final-polish/after-owner-1920.png`
- `docs/screenshots/analytics-final-polish/after-owner-360.png`
- `docs/screenshots/analytics-final-polish/after-owner-390.png`
- `docs/screenshots/analytics-final-polish/after-owner-768.png`
- `docs/screenshots/analytics-final-polish/after-stress-360.png`
- `docs/screenshots/analytics-final-polish/after-suspended-1440.png`
- `docs/screenshots/analytics-final-polish/before-comparison-1280.png`
- `docs/screenshots/analytics-final-polish/before-owner-1024.png`
- `docs/screenshots/analytics-final-polish/before-owner-1100.png`
- `docs/screenshots/analytics-final-polish/before-owner-1200.png`
- `docs/screenshots/analytics-final-polish/before-owner-1280.png`
- `docs/screenshots/analytics-final-polish/before-owner-1366.png`
- `docs/screenshots/analytics-final-polish/before-owner-1440.png`
- `docs/screenshots/analytics-final-polish/before-owner-1920.png`
- `docs/screenshots/analytics-final-polish/before-owner-360.png`
- `docs/screenshots/analytics-final-polish/before-owner-390.png`
- `docs/screenshots/analytics-final-polish/before-owner-768.png`
- `docs/screenshots/analytics-final-polish/before-stress-360.png`
- `docs/screenshots/analytics-final-polish/before-suspended-1440.png`
- `docs/screenshots/analytics-final-polish/MYOON-Analytics-Final-Polish.pdf`

Phase 10 awaits final visual approval. Phase 11 remains outside this handoff.
