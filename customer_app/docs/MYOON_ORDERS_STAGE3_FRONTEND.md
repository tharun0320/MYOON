# MYOON Orders — Stage 3 frontend audit and implementation

9 November 2026. Frontend preview implementation; owner visual approval pending.
This work does not implement the Orders backend or enable Checkout submission.

## Existing implementation audit and gap checklist

Inspected Flutter Orders models, repositories/providers, cards, loading/empty/error
states, confirmation/details/tracking routes and existing tests. Read WN_UI
OrdersScreen.jsx, OrderSuccessScreen.jsx and its existing Flutter translations as
design references only. Reviewed the existing theme, locked components and
five-tab OriginalBottomNavigationBar. No WN_UI or navbar source was modified.

| Finding before implementation | Resolution |
|---|---|
| List tabs/count projection, stable IDs, missing-order handling and historical Money snapshots already work | Reused; regression coverage retained |
| Empty illustration/button approved, but wording says nearby boutiques | Kept composition; national marketplace wording |
| Active orders use a courier/map carousel, while past orders use different cards | Consistent reusable snapshot cards with image, reference/date, status, quantity, total and View Details |
| Separate tracking action duplicates the existing Details timeline | Main Orders and new success actions open Details with embedded timeline |
| Legacy USD WN_UI fixtures are useful reference snapshots, not current MYOON examples | Preserved originals; new clearly fictional INR/Home Delivery fixtures outside widgets |
| No cancellation state/workflow | Added reason selection, confirmation, success, review request and failure/retry; updates same sample repository |
| Historical tax metadata does not say whether tax was included | Added explicit taxIncluded field, default false; only supplied included tax is labelled Included GST |
| Success preview is disconnected from the new Orders records | Added success preview using the same repository and stable IDs |
| Debug-only query selection could expose mock records in a configured Auth build | Sample entries suppressed in configured Auth mode; legacy confirmation preview gated too |

Legacy carousel/tracking/confirmation components and fixtures remain for existing
references/tests; no new full-page tracking screen was introduced. They are not
used as the new primary Orders experience. Removing compatibility code was not
necessary for this task.

## Implemented behavior

- My Orders: All/Active/Past counts, preserved shopping-bag empty state, national
  copy, uniform cards and View Details, skeleton/error/retry, responsive scrolling.
- Order Details: boutique/reference/date, historical items/variants/quantities,
  separate payment method/status, Home Delivery address, subtotal/delivery/
  supplied included GST/total payable, embedded timeline and Help & Support.
- Timeline: Order Placed, Confirmed, Packing, Ready for Dispatch, Shipped,
  Out for Delivery, Delivered; cancelled preview actions show Cancelled instead
  of future delivery progress. Pending events have no fabricated timestamps.
- Cancellation: Placed/Confirmed cancel the full fictional order and move it to
  Past. Packing records a review request and stays Active. Dispatch and later,
  unknown states, and repeated requests cannot automatically cancel. Blank
  reasons and unavailable orders fail safely; test-injected submission failure
  leaves the order unchanged and supports retry.
- Success: explicit fictional-preview confirmation, reference, product/boutique,
  payment state, address, totals, Track Order to Details and Continue Shopping.
  An already-cancelled record is never selected as the success example.
- New sample items use the existing local kurta asset with a matching product
  name. No network imagery or external package was introduced.

State is intentionally session-local: cancellation persists across list/detail
navigation but resets when the app process restarts. The sheet says this clearly.
No fake customer orders appear in normal configured authentication. Repository
replacement is still required for real order records and backend eligibility.

## Files changed by this task

Source:

- `lib/core/theme/app_colors.dart` — added distinct order status badge colors and backgrounds.
- `lib/features/orders/domain/models/order_list_entry.dart` — added `readyForDelivery` status while maintaining `shipped`/`readyForDispatch` compatibility.
- `lib/features/orders/presentation/widgets/order_status_badge.dart` (new) — centralized, reusable order-status badge widget and style descriptors.
- `lib/features/orders/data/stage3_orders_repository.dart` — refined fixtures to 6-step MVP timeline (Placed → Confirmed → Packing → Ready for Delivery → Out for Delivery → Delivered).
- `lib/features/orders/presentation/widgets/orders_cards.dart` — integrated centralized `OrderStatusBadge` into `WnOrderCard`.
- `lib/features/orders/presentation/widgets/order_details_sections.dart` — integrated `OrderStatusBadge` into `_OrderIdentity`, refined `OrderEventsTimeline` to use status colors/icons, stop on cancellation, and gracefully filter redundant legacy `shipped`.
- `lib/features/orders/presentation/screens/order_tracking_screen.dart` — integrated `OrderStatusBadge` into `_TrackingHeader`.

Verification:

- `test/features/orders/order_status_badge_test.dart` (new) — verifies badge colors, backgrounds, icons, cancellation stopping, and legacy status compatibility.
- `test/features/orders/stage3_preview_test.dart` — updated timeline assertions to match the 6-step MVP flow.
- `integration_test/orders_stage3_test.dart` — updated journey to capture timeline and cancelled timeline screenshots.
- `test_driver/orders_stage3_driver.dart`

## Verification evidence

- Focused Orders unit/widget tests: **83 tests passed, 0 failed**.
- Full Flutter analyzer: **no issues found across the repository**.
- Pixel 8 emulator integration test: **passed**, capturing 10 high-fidelity review screenshots under `docs/screenshots/myoon_orders_stage3/`:
  - `01_empty.png` — empty state
  - `02_orders.png` — My Orders list showing distinct badges: Confirmed (green), Packing (amber), Placed (purple)
  - `03_details.png` — Order Details header showing Placed badge
  - `04_timeline.png` — refined 6-step delivery timeline: Placed → Confirmed → Packing → Ready for Delivery → Out for Delivery → Delivered
  - `05_cancel_reason.png` — cancellation reason sheet
  - `06_confirm.png` — cancellation confirmation step
  - `07_cancelled.png` — cancellation completed preview
  - `08_past.png` — Past tab showing Delivered (dark green) and Cancelled (red) badges
  - `08b_cancelled_timeline.png` — cancelled order detail timeline stopped at cancellation with red Cancelled event
  - `09_success.png` — Order Success preview screen with Confirmed status badge

Initial failures were compile/import and route-registration errors plus old tests
asserting deliberately replaced nearby/courier/separate-tracking UI. These were
corrected; meaningful navigation, historical-data and responsive assertions were
retained. No unrelated tests were weakened or skipped to obtain a pass.

## Boundaries and next stage

No Supabase connection, hosted change, migration, RLS edit, real order/payment,
physical-phone interaction or installation, Checkout Place Order change, package,
branch, Git stage/commit/push, or frozen-screen redesign occurred in this task.
The read-only WN_UI source and circular-ring navbar are unchanged.

Remaining decisions: owner visual approval; future authoritative order/payment/
delivery contracts, cancellation eligibility and review processing; real loading/
error integration. Return/exchange/refund workflows, seller/admin tools, live
tracking/maps and real order placement are excluded. No production-readiness claim.

Stop at visual review. Do not implement the Supabase Orders backend until the
owner explicitly approves the frontend and separately authorizes backend work.

