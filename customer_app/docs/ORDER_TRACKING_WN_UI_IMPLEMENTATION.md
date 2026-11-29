# Order Tracking — frontend implementation

## WN_UI source and adaptations
Read-only src/screens/OrderTrackingScreen.jsx has a separate Tracking screen,
floating header, schematic map, white 28dp rounded sheet, boutique/status and
purple/orange event timeline. Its default mock order, route/courier positions,
fallback courier identity, times and call/message toasts are not production data.
Native Flutter keeps the header, soft gray hero, boutique identity/status and
white rounded sheet. Reuses the existing OrderEventsTimeline, already ported from
this source, including completed/current/upcoming semantics and reduced-motion
handling. Replaces the simulated map with a clean unavailable panel. No fake map,
rider marker, courier fallback, ETA or contact action was introduced.

## Navigation and state
New /orders/:orderId/tracking route. Orders cards already open Order Details;
its only UI addition is Track Order, passing the selected stable ID and explicit
debug sample flag. Back pops to the same Details; direct entry falls back to that
order's Details route. Existing OrdersRepository, ordersEntriesProvider and
orderDetailsProvider are reused. No second order state/repository exists.
Existing /orders route protection applies to tracking descendants.

## Timelines and limits
The screen renders supplied OrderEventSnapshot labels, states and optional
supplied timeLabel only. Never fabricates missing history or marks earlier stages
complete based on current status. Delivery records may supply Order Placed,
Confirmed, Preparing, Out for Delivery, Delivered; pickup records may supply
Order Placed, Confirmed, Preparing, Ready for Pickup, Picked Up. Generic existing
event IDs/labels support both without changing order status semantics elsewhere.
Missing events show No order events supplied; unknown IDs show unavailable.
Cancellation status is explicit and retained history remains historical. Existing
domain has no separate fulfillment-failure enum; supplied status labels and
load/error/retry states remain truthful, without inventing failure transitions.
No timeline freshness or live status updates are claimed.

## Future rider boundary
RiderTrackingSnapshot carries order/assignment/rider identity, nullable coordinates,
updatedAt and unavailable/awaitingAssignment/active/stale/ended status. Validates
coordinate pairs/ranges and requires identity/time for active payloads. hasLocation
indicates payload presence, not authorization or freshness. The separate
riderTrackingProvider always returns unavailable today; no service/repository/SDK
was added. Home Delivery displays Live location unavailable; pickup says rider
location is not used. No coordinates are displayed, even if future provider
substitution occurs, until authorized integration/rendering is implemented.
Future integration needs server-authenticated order/rider assignment, authorized
read access, timestamp/freshness and stale/error rules, privacy controls and an
approved map design. Payload validation alone cannot establish authorization.

## Files and verification
New domain/models/rider_tracking.dart and presentation/screens/order_tracking_screen.dart.
Existing lib delta: app/routes.dart, OrderDetailsScreen Track action and the old past-order tracking callback in OrdersScreen. That callback now opens existing Details; Reorder behavior and card design are unchanged.
No locked components or other screens modified. Checkpoint backups/tracking_before.
New unit/widget suite test/features/orders/order_tracking_test.dart covers typed
payload validation/default unavailable, supplied delivery/pickup states, cancelled,
missing events/ID, loading failure/retry, stable ID/Back and 320dp 1x/2x/3x layouts.
Android integration_test/order_tracking_test.dart and matching driver exercise
Orders → Details → Tracking, delivery, pickup and missing IDs. Delivery uses the
existing opt-in WN_UI fixture; pickup uses an explicitly labeled fixture isolated
to the integration test. Normal repository remains empty. No purchase created.

Logs artifacts/tracking_*; screenshots docs/screenshots/order_tracking.
[Delivery](screenshots/order_tracking/01_delivery_tracking.png) ·
[Delivery timeline](screenshots/order_tracking/02_delivery_timeline.png) ·
[Pickup](screenshots/order_tracking/03_pickup_tracking.png) ·
[Pickup timeline](screenshots/order_tracking/04_pickup_timeline.png).
Final executed results: [current handoff](ai/HANDOFF.md).
Stop for visual review; Stylist AI is not started.


Final checks: clean analysis; all **517 tests passed**; Pixel 8 journey passed.
Delivery/pickup captures manually inspected. Existing library delta is limited
to routes and necessary Details/Orders navigation callbacks; no card/timeline
visual design changes. Normal app restored after integration tests.
