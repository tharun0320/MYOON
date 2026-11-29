# Store overview — implementation of the approved design (2026-11-22)

Route `/s/:storeId` (`DashboardPage`). Reference: `docs/screenshots/seller-dashboard-overview/reference.png`; build: `1440-viewport.png`; side by side: `compare.html`. Backups: `docs/recovery/2026-11-22-dashboard-overview/`.

## What is real, and where it comes from

| Area | Source |
|---|---|
| KPIs (delivered sales, orders received, orders requiring action, listed products) | `SellerDashboardSummary` (existing dashboard query) |
| Order pipeline, cancellation requests | summary `countsByStatus`, `openCancellationRequests` |
| Recent orders (5) | summary `recentOrders`; thumbnail = first item's product cover via existing order and product detail queries |
| Stock to check (5) | summary `inventoryWarnings`; thumbnail = product cover via product detail |
| Sales report 7 / 30 days | NEW portal port `SalesReportRepository` (PROPOSED, not deployed): fixture sums delivered orders per IST calendar day with the summary's rule; every other build refuses → "Sales history isn't available in this build yet." |
| Sidebar orders count | summary `awaitingAction` (same cached query) |
| Header line | store name + `openState` from the summary |

No growth percentages, comparison line only when previous-period sales exist, no search, no notifications, no Help/Returns/Payments/Analytics links (no routes or data).

## Shell (all store pages)

Light Pearl sidebar (Inter): Overview (was Dashboard), Orders, Products, Inventory | Store settings, Team (`team.view`). Header: Overview title via route `handle.shellTitle` (only the Overview sets it; other pages keep their own page header), store switcher showing store status (role moved into the switcher menu), avatar initial, fixture tag, Sign out icon. Other pages' content keeps Instrument Sans until they are redesigned.

## Accessibility and decisions

- Selected period button: dark teal `#006B6B` with white (6.3:1); turquoise `#00A8A8` with white would be 2.9:1. Turquoise is the hover outline and focus ring.
- Statuses: 8px dot + text. Dot colours: New/Ready purple, Confirmed/Delivered dark teal, Packing grey, Out for delivery turquoise, Cancelled red; stock: red Sold out, amber "Only N left".
- Chart: SVG lines with HTML points and labels; a visually hidden table gives the daily figures.
- Sidebar count sits outside the link so the link's name matches its visible label (WCAG 2.5.3).
- KPI icons hidden between 1280 and 1439px so labels stay on one line; KPIs 2×2 below 1280; rows stack below 1280; phones get a two-line orders list with the table header kept for screen readers.

## Known limitations

- 7-day chart uses calendar days (IST); the KPI total is the summary's rolling 7 days. Equal for the fixtures; can differ by a partial day.
- Fixture orders all fall within the last 5 days, so 7 and 30 days show the same total and no previous-period comparison.
- Thumbnails: fixture products have placeholder tiles (tinted initial), not photos; each recent order costs one order-detail request and each product one product-detail request (cached).
- "Ready for pickup" is the existing status name and is kept.
- The sidebar count triggers the summary request on every store page.
