# MYOON — Customer tracking and developer partner-preview correction

10 November 2026. UI/UX only. Owner visual approval pending.

## Findings and corrections

The six-stage timeline was already present. The Partner A/B demo had been linked
from the customer Orders sample header; that entry has been removed. The former
/delivery-assignment/preview route no longer exists. Its replacement is
/developer/delivery-partner-preview, included only in debug builds with
MYOON_DELIVERY_PARTNER_PREVIEW=true (false by default). No bottom tab or customer
menu opens it. The screen explicitly identifies itself as a developer preview of
the future partner app. This build flag is preview isolation, not partner authentication.

Customers see only the supplied active assignment, never Accept/Decline controls.
Customer Order Details retains the embedded vertical history and now calls it
Order Tracking, with Order Placed as the first display label. Original historical
events, timestamps, current/completed/upcoming markers, six stages, colors and
cancellation branches remain intact. Cancelled history retains its Order Activity
heading. No Shipped stage has been added.

The contact card stays below that timeline; Track Delivery follows the card.
Unassigned ready-for-delivery orders say Finding a delivery partner and offer
support without Call/Message. Earlier stages do not imply assignment. Unassignment
removes contact and tracking access immediately in the same preview state.
Delivered/cancelled orders keep their support fallback.

The separate static map view now always shows the current order-status badge,
independently of assignment. Expanding its Purple card includes the existing
Order Tracking widget, not a second set of event/status rules. The main Order
Details history stays in place. No destination/partner markers or route are invented
when trusted coordinates and geometry are unavailable. Call/Message remain simulated.

## Verification

- Focused Orders tests: 114 passed, 0 failed.
- Full suite, analyzer and Pixel 8 results: pending final runs below.
- New tests cover default route isolation, absence of customer selection controls,
  retained timeline before/after assignment, contact revocation, waiting copy and
  unchanged order lifecycle after mock acceptance. Existing tests cover terminal
  states, invalid authorization, preview call interception and narrow/large-text layouts.
- Initial test-harness errors were corrected to pass Uri to the current GoRouter
  inspection API. Expected labels were updated for Order Tracking / Order Placed.

Local logs/checkpoint: ignored artifacts/delivery_ux_correction/.

## Screenshots

- [Customer timeline before assignment](screenshots/myoon_delivery_ux_correction/01_customer_timeline_before.png)
- [Separate developer partner acceptance](screenshots/myoon_delivery_ux_correction/02_separate_developer_partner_preview.png)
- [Customer timeline after assignment and contact card](screenshots/myoon_delivery_ux_correction/03_customer_timeline_after_and_contact.png)
- [Map current-order progress](screenshots/myoon_delivery_ux_correction/04_map_current_order_progress.png)
- [Map expanded timeline](screenshots/myoon_delivery_ux_correction/05_map_expanded_timeline.png)
- [Delivered support fallback](screenshots/myoon_delivery_ux_correction/06_delivered_support.png)

## Files

Updated lib/app/routes.dart; Orders screens orders_screen.dart,
order_details_screen.dart and delivery_map_screen.dart; widgets
order_details_sections.dart and delivery_partner_contact_card.dart;
test/features/orders/order_tracking_test.dart and order_status_badge_test.dart;
integration_test/delivery_assignment_test.dart (developer route renamed).
Added test/features/orders/delivery_ux_correction_test.dart,
integration_test/delivery_ux_correction_test.dart and
test_driver/delivery_ux_correction_driver.dart, this report and screenshot folder.
Shared HANDOFF/FEATURE_STATUS receive a small status entry.

## Future workflow and safety boundary

Customer order → boutique confirms → prepares → ready for delivery → offer to
eligible partners → one accepts → backend confirms assignment → customer sees
contact → out for delivery → delivered. These are separate lifecycle and assignment
events. Mock acceptance never advances the order status or adds historical timestamps.

The future partner app must authenticate eligible partners and use an atomic,
order-bound, authorization-checked claim operation with database uniqueness,
idempotency and safe revocation/reassignment. Flutter mock state supplies none
of those concurrency/security guarantees. It is not a production assignment service.

No Supabase connections/mutations, migrations, RPCs, real orders/payments, phone
interaction, Android permissions, packages, returns/exchanges, commits or pushes.
Other screens, authentication, Cart/Address/Checkout and circular navigation are
untouched. Existing unrelated edits and screenshots remain in place.
Stop for visual approval; no backend implementation authorized by this correction.
