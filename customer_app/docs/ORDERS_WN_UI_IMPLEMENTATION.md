# Existing WN_UI Orders screen — native Flutter

## Actual source inspected

Read-only WN_UI files:

- `C:/Users/Tharun/WN_UI/src/screens/OrdersScreen.jsx`
- `src/components/ui/OrderCard.jsx`
- `src/components/ui/PageHeader.jsx`
- `src/components/ui/EmptyState.jsx`
- `src/components/ui/WearNowSectionHeading.jsx`
- `src/components/ui/WearNowSkeleton.jsx` (`OrderCardSkeleton`)
- `src/components/ui/WearNowImage.jsx`
- `src/components/ui/PrimaryButton.jsx`
- `src/data/mockData.js` (`MOCK_ORDERS`, related store identities)
- `src/context/AppContext.jsx` (source navigation/state behavior)
- Existing WN_UI design tokens and animation styles

The source has exactly **All / Active / Past** tabs, status-priority sorting,
a horizontal active-delivery highlight with a five-step tracker and courier
controls, and white past-order cards. It has no separate Order Details action
in this screen. Past delivered cards call Reorder; other order-card actions
lead to tracking. Courier call/message buttons are source no-ops. Empty states
use the shopping-bag illustration and Explore Boutiques action. The source
shows three order-card skeletons while its 800 ms loading timer runs.

## React-to-Flutter mapping

| WN_UI | Flutter |
| --- | --- |
| OrdersScreen | `OrdersScreen`, `OrdersProjection`, Riverpod repositories/providers |
| PageHeader | white fixed My Orders header, 18 dp / 700 typography |
| Filter Tabs | `OrdersFilterTabs`, same labels/counts and gray/white segmented surface |
| Active Delivery Highlight | `OrdersActiveCarousel`, `WnActiveOrderCard` |
| Five-step tracker | supplied-status progress line and Lucide stage nodes |
| OrderCard | `WnOrderCard`, same store/status, overlapping 42 dp thumbnails, count, total/action rows |
| WearNowSectionHeading | original uppercase YOUR ORDERS label |
| EmptyState | `WnOrdersEmptyState`, original text, purple bag circle and action |
| OrderCardSkeleton | `OrdersLoadingSkeleton`, three soft neutral placeholder cards |
| WearNowImage | `OrderSnapshotImage`, original remote images plus compact loading/error fallback |

The active card preserves the indigo/purple diagonal and radial gradients,
orange stage highlight, subtle 24 dp grid, 20 dp corners, courier avatar and
round contact controls. Progress animates over 800 ms; current status/glow
pulses gently and respects reduced motion. Past cards retain their thin border,
soft shadow, delivered/cancelled/active colors, 12 dp internal gaps and 0.98
press effect. Plus Jakarta Sans comes from the existing app theme.

## Data and preview boundary

`OrdersRepository` is a read-only interface. The default
`EmptyOrdersRepository` returns no customer orders because authentication and
order APIs are not integrated. The normal Orders tab therefore uses the exact
WN_UI empty state rather than representing sample purchases as the customer's.

For visual review only, `/orders?preview=sample` explicitly selects the debug
fixture. The screen header says **Development preview · sample orders, not
purchases**; the active section and courier are labeled sample, and the past
card says **Sample order #WN-78190**. The fixture loader is guarded by
`kDebugMode`, the screen ignores sample mode outside debug, and the existing
release/profile shopping-route redirect denies `/orders`.

`wn_ui_orders_fixture.dart` preserves the two original WN_UI sample orders,
including source IDs, store names, status labels, relative date text, USD totals,
ETA text and original Unsplash product URLs. The active avatar matches the
source screen's pravatar fallback. These are historical sample snapshots, not
new catalog products, order creations or customer records. No fake current date,
order identifier, phone contact, price conversion or transaction was generated.
The source's `Today, 10:15 AM` remains sample text; it is not a generated timestamp.

`OrderListEntry` enforces one boutique per order. Item snapshots hold their own
store identity, supplied prices and selected options. Payment status is a
separate optional field and is never inferred from delivery status. Fulfillment
uses the existing typed Home Delivery / Store Pickup enum. A pickup record can
use the same active surface with its store/address; delivery-only courier/ETA
elements and unsupported delivery stages are omitted. Unknown status never
defaults to an invented Order Placed stage.

All / Active / Past filtering and the original status-priority/newest-first
sorting live outside presentation. Equal-priority/equal-date records retain
their input order, replacing the source's inconsistent `return -1` tie-break.
There is no Cart or Checkout mutation and no authenticated session is fabricated.

## Navigation and safe interactions

Orders is branch 2 of the existing GoRouter StatefulShellRoute; its visible tab
remains index 3 in the original five-tab bar. Only the existing Orders tab's
branch mapping and route were added. The bottom-navigation implementation,
icons, indicator and layout were not edited. Home, Categories and Orders remain
mounted with their viewport/filter state while switching branches.

Explore Boutiques selects the existing Home branch through the stateful shell
so the Home widget and viewport are retained. Reorder preserves the
original visual action but displays honest unavailable feedback and keeps all
store carts unchanged. Track Delivery preserves its source action label and
reports that tracking is not implemented. Courier call/message controls report
that no contact was initiated. No Order Details, Tracking, rider, payment or
order-submission screen/service was added.

## Necessary platform adaptations

- Filter, action and courier touch targets are at least 48 dp (source contact
  circles are 38 px); icon sizes remain source-sized.
- Long labels wrap; card rows stack when needed for large text.
- The header is fixed at normal sizes and scrolls at very large text/short
  window heights so it cannot consume the whole viewport.
- Flutter's horizontal carousel sizes to content and snaps on scroll end,
  allowing courier information to wrap without a fixed-height overflow.
- The loading placeholders use a subtle native fade during the source's brief
  preview load rather than its CSS shimmer implementation.
- The existing shell already reserves bottom-navigation space, so the source's
  extra 100 px bottom padding is replaced with 24 dp trailing content space.
- The source offers only delivery mock orders. Pickup handling is truthful and
  conditional; no pickup sample or additional status filter was invented.
- Supplied USD sample totals retain the original dollar format; production INR
  values use the shared Money formatter and integer minor units.

## Verification

Baseline: 401 passing Flutter tests. Twenty new tests verify source structure,
fixtures, filter counts and priority, empty/loading/error states, sample labels,
card information, action feedback, no Cart/auth mutation, Orders tab selection,
Home/Categories/Orders state preservation, scroll retention, and 320/412/800 dp
layouts at 1×/2×/3× text. The existing navigation test's branch expectation was
updated to recognize Orders as implemented; remaining placeholder behavior is
still tested.

`dart format`, `flutter analyze` and all **421 Flutter tests** pass. The Android
journey is `integration_test/orders_test.dart` with
`test_driver/orders_driver.dart` on WearNow_Pixel_8_API_36 (`emulator-5554`).
It opens Home through the normal debug entry, selects Orders, checks the WN_UI
empty state, opts into source samples, exercises filters and action feedback,
switches the three implemented tabs, and verifies scroll/state and unchanged
Cart data. Screenshots are in `docs/screenshots/orders/`:

- `01_orders_initial_empty.png`
- `02_orders_sample_all.png`
- `03_orders_active.png`
- `04_orders_past.png`
- `05_orders_large_text.png`
- `06_orders_scrolled.png`
- `07_orders_empty_tab_selected.png`
- `08_normal_app_orders.png`: regular app restored with Orders selected

Captures are checked against the inspected WN_UI component structure, colors,
spacing and interactions. Product/courier images use the same remote URLs and
have safe fallbacks when unavailable. Source originals and all locked components
remain untouched. The recoverable checkpoint is `backups/orders_before/`.
The final Pixel 8 integration journey passed; the regular `lib/main.dart` app
was then launched through its normal debug Home entry and left on Orders.
The library hash audit is `artifacts/orders_changed_existing_lib.txt`: only
`lib/app/routes.dart` and `lib/app/navigation/customer_tabs.dart` changed among
existing library files. The new feature implementation is under orders; the
bottom-navigation widget and every previously completed screen are unchanged.

## Future backend contracts

A future authenticated repository can provide typed historical order records,
authoritative totals, separate payment/fulfillment statuses and actual courier
data through `OrdersRepository`. It must enforce ownership and one boutique per
order. Order Details, reordering eligibility, inventory validation, live tracking,
delivery contact and payment APIs require separate approved integration work.
