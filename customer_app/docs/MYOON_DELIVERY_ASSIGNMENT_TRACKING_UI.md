# MYOON — Delivery assignment and tracking frontend preview

10 November 2026. Owner visual approval pending. No delivery backend was implemented.

## Audit and implementation

The existing order-bound contact contract and guarded card were reused. The old
tracking timeline and six-stage order statuses remain intact. WN_UI's existing
OrderTrackingScreen.jsx was inspected read-only; its invented route positions and
historical five-step example were not copied. No screenshot reference was present
in the owner's attachment, so the existing MYOON theme provides the visual basis.

Added an isolated Riverpod mock repository/controller for a single synthetic request.
Partner A and Partner B can accept or decline; first local acceptance wins, a repeat
returns already-accepted feedback, and the other partner sees Already Assigned.
Unassignment immediately removes the generated order-bound contact. This is only an
in-process demonstration, not a concurrency or multi-device security guarantee.

Entry: unconfigured debug Orders sample view → Preview delivery assignment.
The fixture request is labelled Ready for Delivery; accepting it does not advance
existing order statuses. Only MY-PREVIEW-002 can receive this demo assignment.
Its Order Details observes the same preview state; Track Delivery is gated by
active order-bound authorization and explicit tracking capability.

The new map view has a static schematic background, Back/recenter controls and a
floating rounded Purple frame containing the reusable contact card. Details expand
and collapse; the card scrolls on small screens and respects safe areas. No GPS,
destination coordinates or route data exist, so it explicitly says No GPS available.
No fake markers, route, ETA, ratings or distances are drawn. Recenter only explains
why location is unavailable; it does not request device location.

Call/Message remain simulated, with native destinations blocked for fictional data.
Delivered/cancelled orders suppress contact and offer Help & Support. No real calls,
SMS, in-app chat, GPS permissions, new packages, real orders or payments were added.

## Files

- lib/features/orders/data/delivery_assignment_preview.dart (new)
- lib/features/orders/presentation/screens/delivery_map_screen.dart (new)
- lib/features/orders/domain/models/delivery_partner_contact.dart
- lib/features/orders/domain/models/order_list_entry.dart
- lib/features/orders/presentation/widgets/delivery_partner_contact_card.dart
- lib/features/orders/presentation/screens/order_details_screen.dart
- lib/features/orders/presentation/screens/orders_screen.dart
- lib/app/routes.dart (Orders routes only)
- test/features/orders/delivery_assignment_preview_test.dart (new)
- integration_test/delivery_assignment_test.dart (new)
- integration_test/orders_delivery_contact_test.dart (existing journey updated for explicit assignment)
- test_driver/delivery_assignment_driver.dart (new)
- docs/ai/HANDOFF.md and docs/ai/FEATURE_STATUS.md
- This report and docs/screenshots/myoon_delivery_assignment/.

Pre-edit Orders source and routes checkpoint: ignored artifacts/delivery_assignment/.
Existing unrelated application, database, screenshots and Git work were preserved.
No physical-phone commands, hosted connections, migrations, staging, commits or pushes.

## Verification

- Focused Orders: 109 passed, 0 failed.
- Full regression: 1,092 passed, 0 failed on final corrected files.
- Analyzer: clean, no issues.
- Pixel 8: final six-capture journey passed, 0 failures; Partner A identity asserted on customer map.
- Documentation validator: PASS (20 skills, 40 frontmatters, 558 local links).

An initial full run failed one mock order-binding assertion while that rule was
being tightened. A fresh full run passed after reconciliation. Visual review then
caught a stale sample partner on the map opened from Order Details; it was changed
to consume the same assignment state, with a specific Partner A assertion added.

Local evidence:
artifacts/delivery_assignment/focused_final.txt, full_final.txt,
analyze_final_clean.txt and emulator_final.txt.

Screenshots: [available requests](screenshots/myoon_delivery_assignment/01_available_requests.png),
[two partners](screenshots/myoon_delivery_assignment/02_two_partner_assignment.png),
[customer assignment](screenshots/myoon_delivery_assignment/03_customer_assigned.png),
[map preview](screenshots/myoon_delivery_assignment/04_map_floating_card.png),
[missing GPS expanded](screenshots/myoon_delivery_assignment/05_no_gps_expanded.png),
[delivered support](screenshots/myoon_delivery_assignment/06_delivered_support.png).

## Future backend requirements — separate approval required

- Authenticated eligible partner identities and order/store/customer binding.
- An atomic authorization-checked claim transaction, one active assignment per
  delivery enforced by the database, idempotent accept/retry and explicit decline.
- Defined readiness rules, offer expiry, cancellation/unassignment/reassignment,
  audit history and prompt revocation of old contact/location capabilities.
- Server-enforced customer/partner access policies. Frontend flags are not security.
- Authorized destination and timestamped partner location, consent, freshness and
  retention policy, revocation, network/offline handling and genuine route geometry.
- A separately approved map provider/SDK, routing API, API-key/billing controls and
  permission design. The current schematic has no geographic accuracy.
- Native dialer/SMS composer integration after explicit tap and fresh authorization;
  number masking and in-app chat remain outside this MVP implementation.

No production readiness or live tracking is claimed. Stop for visual approval.
