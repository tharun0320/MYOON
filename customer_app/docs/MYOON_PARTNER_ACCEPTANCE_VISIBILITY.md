# MYOON — Delivery partner visibility after acceptance

10 November 2026. Frontend/mock correction only; owner visual approval pending.

## Findings and correction

The restored Order Details already subscribed to the isolated assignment provider.
Accepting in the developer preview updates the customer card, and confirmation of
an order alone does not accept a partner. Two remaining weaknesses were corrected:

- Removed the pre-authorized Sample Delivery Partner from the base Orders fixtures.
  All fixtures now start without deliveryPartner. Only the existing mock acceptance
  operation creates the authorized active order-bound preview contact.
- The shared card previously hid buttons for unavailable assignments but could still
  show their name/avatar. It now rejects unavailable/unassigned contact before
  reading any identity or avatar data. Missing/revoked assignment shows
  Waiting for delivery partner; no contact controls appear.

The existing acceptance operation synchronously represents acceptance and confirmed
assignment in this in-memory demo. There is no hosted assignment confirmation.
Order status and six-stage timeline are independent and never advanced by acceptance.
A second partner receives Delivery already assigned. Unassign clears the contact;
subsequent acceptance by Partner B replaces A. Per-channel permissions remain
independent; invalid/unauthorized/wrong-order contact fails closed.

Delivered/cancelled orders retain the existing support fallback. Preview Call/Message
remain intercepted, including when a native launcher spy is supplied in unit tests.
The developer partner preview stays opt-in and absent from customer navigation.
Maps stay isolated; no new customer route was introduced.

## Visual preservation

Compared the shared card's entire visual widget subtree with the pre-edit checkpoint:
identical. No header, summary, timeline, card padding/style, cancellation button,
status colors, price, GST, navigation or cancellation-sheet edits were made.
Only waiting text and identity/contact eligibility changed. The generic person icon
is a neutral placeholder, never a fictional partner photograph.

## Verification

- Focused Orders: 125 passed, 0 failed.
- Analyzer: clean, no issues.
- Full regression: 1,108 passed, 0 failed.
- Pixel 8: resumed journey passed, 0 failures; four customer-state screenshots captured and inspected.
- Initial driver startup stalled. On continuation the emulator was stopped and no old test process remained; the existing AVD was restarted without a data wipe. The fresh run connected after a slow startup and completed all assertions. Root cause of the original stall is unconfirmed.
- Resume evidence: artifacts/partner_acceptance/emulator_resume.txt. Automated suites were not rerun unnecessarily.

New tests verify empty default fixture contact, the full A/B customer-screen journey
and unavailable-assignment identity/avatar suppression. Existing tests verify
independent call/message permissions, terminal statuses, unassignment, timeline
preservation, compact screens and preview launcher interception.

Checkpoint and logs: ignored artifacts/partner_acceptance/.

## Customer screenshots

- [Before acceptance](screenshots/myoon_partner_acceptance/01_before_acceptance.png)
- [After Partner A accepts](screenshots/myoon_partner_acceptance/02_after_partner_a_acceptance.png)
- [After unassignment](screenshots/myoon_partner_acceptance/03_after_unassignment.png)
- [After Partner B reassignment](screenshots/myoon_partner_acceptance/04_after_partner_b_reassignment.png)

The emulator harness controls the mock repository directly while keeping customer
Order Details open. It does not introduce acceptance controls into the customer UI.
The separate developer preview and its existing Accept/Decline tests remain intact.

## Files

- lib/features/orders/data/stage3_orders_repository.dart
- lib/features/orders/presentation/widgets/delivery_partner_contact_card.dart
- test/features/orders/partner_acceptance_visibility_test.dart (new)
- test/features/orders/delivery_partner_contact_card_test.dart
- test/features/orders/delivery_ux_correction_test.dart
- test/features/orders/orders_ui_restore_states_test.dart
- integration_test/partner_acceptance_test.dart and test_driver/partner_acceptance_driver.dart (new)
- integration_test/orders_delivery_contact_test.dart (waiting copy)
- This report, screenshots and shared HANDOFF/FEATURE_STATUS updates.

Future Supabase implementation must atomically authenticate/authorize a unique
active claim, confirm it, protect contact access, revoke old access on withdrawal,
and handle idempotency/retries/reassignment. Flutter state is not concurrency
protection or a security boundary. None of that backend work was implemented.

No Supabase/Auth/RLS/migration, real assignment/order/payment, physical-phone,
returns/exchanges, package, Git staging/commit/push or unrelated-screen changes.
Stop for visual approval.
