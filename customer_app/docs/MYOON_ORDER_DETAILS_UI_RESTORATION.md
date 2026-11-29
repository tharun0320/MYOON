# MYOON — Restore previous Order Details appearance

10 November 2026. Targeted frontend restoration; visual approval pending.

## Reference and restoration

The latest attachment directory contains only Pasted text.txt, not the two images
mentioned in the request. Used the earlier verified
myoon_orders_delivery_contact/01_assigned_preview.png and 04_completed_support.png,
and the saved pre-assignment UI checkpoint at
artifacts/delivery_assignment/checkpoint/ as the available reference.
Exact comparison against the two missing new references is UNVERIFIED.

Restored the original customer composition: rounded Back/title header, original
historical summary, vertical six-stage timeline, Pearl White partner card and
full-width outlined Cancel Order button. Restored the earlier Placed label and
Sample Delivery Timeline / Delivery Timeline heading. No changes to prices, GST,
status colors, history, timestamps, cancellation branch or request/completion rules.
The customer Track Delivery button was removed; progress is complete without GPS.

The map implementation and mini timeline remain retained. The map route now exists
only in debug builds explicitly opting into MYOON_DELIVERY_MAP_PREVIEW=true.
The partner demo remains separately guarded by MYOON_DELIVERY_PARTNER_PREVIEW=true,
with no customer navigation link. Both flags default to false. Developer-only
map journey drivers require both flags when exercising partner and map routes.
Normal customer builds have neither entry.

No domain models or existing tests were deleted. Order-bound authorization,
per-channel availability, simulated Call/Message, unassignment revocation and
terminal-order support remain. Confirming a boutique does not create an assignment.
The test driver establishes an assignment directly in the isolated mock repository,
not through a customer selection control. Names differ legitimately from the old
screenshot: Partner A is now the mock partner who accepted, rather than a static
Sample Delivery Partner name. Preview labelling remains explicit.

## Verification

- Focused Orders: 122 passed, 0 failed.
- Eight new compact-screen checks cover Confirmed assigned/unassigned, Packing,
  Ready for Delivery, Out for Delivery, Delivered, Cancelled and Cancellation Requested.
- Existing tests cover cancellation/retry, historical timeline, navigation/back,
  authorization, simulated actions, unassignment and larger text/screens.
- Full Flutter regression: 1,105 passed, 0 failed.
- Final flutter analyze --no-pub: clean, no issues.
- Pixel 8: restoration journey passed, 0 failures; four captures inspected.
- Approved contact-card visual widget tree matches the saved pre-assignment source.
- Domain directory compared against the pre-edit checkpoint: unchanged.

Evidence/checkpoint: ignored artifacts/orders_ui_restore/.

## Screenshots

- [Confirmed with assigned partner](screenshots/myoon_orders_ui_restored/01_confirmed_assigned_restored.png)
- [Confirmed without assignment](screenshots/myoon_orders_ui_restored/02_confirmed_unassigned.png)
- [Delivered support fallback](screenshots/myoon_orders_ui_restored/03_delivered_support_restored.png)
- [Cancelled history](screenshots/myoon_orders_ui_restored/04_cancelled_history_restored.png)

## Files changed in this restoration

- lib/app/routes.dart (map route isolation)
- lib/features/orders/presentation/screens/order_details_screen.dart (composition)
- lib/features/orders/presentation/widgets/order_details_sections.dart (prior labels)
- test/features/orders/delivery_ux_correction_test.dart (preserved tests, new route/layout assertions)
- test/features/orders/order_tracking_test.dart and order_status_badge_test.dart (prior labels)
- test/features/orders/orders_ui_restore_states_test.dart (new eight-state coverage)
- integration_test/orders_ui_restore_test.dart and test_driver/orders_ui_restore_driver.dart (new)
- integration_test/delivery_assignment_test.dart and delivery_ux_correction_test.dart (retained map tests use developer route rather than removed customer action)
- This report, new screenshots, docs/ai/HANDOFF.md and FEATURE_STATUS.md.

All other existing edits are retained. No broad Git restore/reset/revert, domain
rollback, Supabase access, database changes, real delivery/order/payment operations,
physical-phone interaction, new dependencies, staging, commits or pushes.
My Orders tabs/cards, Success screen implementation, cancellation sheet, Auth,
Cart/Address/Checkout and five-tab ring navigation were not edited.
Stop here for owner visual review; do not start backend work.
