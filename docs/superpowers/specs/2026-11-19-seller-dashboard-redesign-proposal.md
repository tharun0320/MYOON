# Seller dashboard redesign — prototype v1 proposal (2026-11-19)

Prototype (isolated, not app code): `docs/design-previews/seller-dashboard-v1/index.html`
Renders: `docs/screenshots/seller-dashboard-prototype-v1/` (1920, 1440, 1366, 1280, 1024, 768, 390, 360; `-viewport` and `-full`)
Current dashboard ("before"): `docs/screenshots/seller-dashboard-before/` (owner and staff at 1440)

Figures are the Indigo Loom Studio fixture summary. The daily sales bars are sample data (see Limitations).

## 1. Reference analysis

**Saledash (overall structure).** Light labelled sidebar with grouped sections; compact header; four metric tiles in one row; a wide sales section with the period total beside the chart; a compact date-range control; a transactions table under it with a side panel. Taken: the structure, light sidebar, total-beside-chart, period control, table + side panel row. Not taken: greeting banner, marketplace integrations (Shopee/TikTok), "Congratulations" product carousel, notification bell, growth percentages.

**Finexy (component styling).** Soft neutral canvas, white surfaces with a hairline border, one radius family, strong tabular numerals, small outline icon chips in metric cards, a quiet table header band, dot-plus-text statuses instead of pills. Taken: card surface, metric typography, icon chips, table header band, dot statuses, restraint with accent colour. Not taken: orange/black branding, wallets, cards, transfers, spending limits.

## 2. Current dashboard audit

- Route `/s/:storeId` (`DashboardPage`) inside `AppShell` (purple sidebar, top bar with `StoreSwitcher`, phone bottom bar + "More" sheet). Guarded by `StoreScope` (active membership) and per-widget `can()` hints.
- Data: `SellerDashboardRepository.getSummary(storeId)` → `SellerDashboardSummary` (PROPOSED RPC 029): store summary and verification flags, today's open state, a 7-day range, order counts by status (`placed, confirmed, packing, ready_for_delivery, out_for_delivery, delivered, cancelled`), `awaitingAction`, `openCancellationRequests`, `deliveredRevenuePaise` (null without `dashboard.view_revenue`), product counts (total, listed, unlisted, hidden by moderation), inventory warnings, up to 10 recent orders, `generatedAt`.
- Recent order rows carry reference, status, payment method/status, item count, total, placed time, cancellation flag. No item names and no customer details (by design).
- Navigation (`nav-items.ts`): Dashboard, Orders, Products, Inventory, Store settings (+ hours), Team (`team.view`). No routes for returns, payments/settlements, analytics or help.
- States already handled: approved, pending (orders blocked before approval), suspended, staff without revenue/orders, multiple stores (switcher), empty store, network/empty fixture scenarios.

## 3. Navigation

Overview (renamed from Dashboard), Orders (count = `awaitingAction`, the only real count), Products, Inventory; group "Manage": Store settings, Team (only with `team.view`). Account and sign-out at the sidebar foot; store switcher in the header. Returns, payments, analytics and help are left out until they exist.

## 4. Widgets and data sources

| Widget | Source | Notes |
|---|---|---|
| Header: store switcher with status, open-now line | `StoreSwitcher`, `store.status`, `openState` | verification flags move to Store settings |
| Delivered sales | `deliveredRevenuePaise`, `countsByStatus.delivered` | hidden without `dashboard.view_revenue`; replaced by "Delivered orders" |
| Orders received | sum of `countsByStatus`, `cancelled` | |
| Waiting for you | `awaitingAction`, `openCancellationRequests` | |
| Listed products | `products.listed/total/hiddenByModeration` | |
| Delivered sales card | total, delivered count, average (derived) | **daily bars and "best day" need a daily series the contract lacks** |
| Order pipeline | `countsByStatus` | "Ready for collection" (delivery partner), not "Ready for pickup" |
| Recent orders | `recentOrders` | reference + item count, placed, total, payment, dot status, cancel flag |
| Stock to check | `inventoryWarnings` | first five, "n more" link to Inventory |
| Footer | `generatedAt` | |

## 5. Responsive proposal

- ≥1280: 248px labelled sidebar; 12-column grid: 4 metrics; sales (8) + pipeline (4); orders (8) + stock (4).
- 1024–1279: 76px icon rail (labels kept for screen readers, tooltip on hover); sales full width; pipeline + stock side by side; orders full width.
- 768–1023: no rail; header menu button opens the existing navigation sheet; metrics 2×2.
- <640: existing bottom bar (Overview, Orders, Products, Inventory, More); metrics 2×2 without icons; chart compact without the facts column; orders table becomes a two-line list; stock last.

## 6. Design decisions

- Light sidebar instead of the current purple one: purple becomes emphasis (active item, best day, primary series), not a background.
- No growth percentages or comparison series: there is no previous-period data.
- One highlighted bar (best day) with a tooltip; everything else Soft Lavender. Turquoise marks delivered and open-now only.
- Statuses as dot + text; badges only where action is needed (cancel requested, sold out, low stock in text colour).
- Store verification badges and the large serif store banner are removed from the overview; the store name lives in the switcher.
- Chart built in HTML/CSS, no charting dependency.

## 7. Files expected to change (implementation, after approval)

`app/layout/AppShell.tsx`, `app/layout/nav-items.ts`, `app/layout/StoreSwitcher.tsx`, `app/layout/Brand.tsx` (if needed), the shell styles in `shared/styles/`, `features/dashboard/presentation/DashboardPage.tsx` (+ a new `dashboard.css`), possibly `shared/lib/labels.ts` (copy for `ready_for_delivery`, shared with Orders: needs approval), and their unit, e2e and screenshot tests. Onboarding screens are untouched: `OnboardingShell` does not use `AppShell`.

Before any shared component changes: complete the seven-screen onboarding acceptance review and record the approved baseline (screenshots + test counts).

## 8. Limitations and decisions needed

1. **Sales chart:** no daily series in `SellerDashboardSummary`. Options: (a) ship without the chart (total + facts only), (b) show it in fixture builds only, labelled sample, (c) approve a contract addition (daily delivered totals) for Proposal 029.
2. **7 / 30 days control:** the summary carries a range, but `getSummary` takes no range. Adding a range parameter changes the portal port and the fixture adapter.
3. **Orders count in the sidebar:** comes from the dashboard summary; showing it on every page means one more summary request per store page (or omit outside the overview).
4. "Ready for pickup" label for `ready_for_delivery` is used across Orders; renaming it to "Ready for collection" is a copy change outside the dashboard.
5. Returns, payments, analytics, help: no routes or data; not shown.
