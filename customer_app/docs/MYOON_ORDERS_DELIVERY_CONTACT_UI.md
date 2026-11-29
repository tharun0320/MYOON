# MYOON Orders — Delivery Partner Contact UI

10 November 2026. Frontend-only development preview; owner visual approval pending.

## Implementation

- Reusable Pearl White contact card after the embedded Order Details timeline.
  Uses the existing Blueberry Purple Call action and Turquoise Message outline/icon;
  Message text uses the accessible darker Turquoise token. Avatar falls back to a
  neutral person icon. Long supplied names wrap; no name is invented when absent.
- Added an immutable, order-bound assignment/contact contract with assignment ID,
  authorization, availability, optional name/avatar, channel capabilities and E.164
  contact validation. Missing/invalid/mismatched/unauthorized contact fails closed.
- Contact actions are absent for cancelled, delivered, unknown and non-delivery
  orders. Missing/unavailable assignments offer the existing Help & Support route.
- One existing debug sample (MY-PREVIEW-002) supplies an explicitly fictional
  partner. Preview taps only display an explanatory snackbar. Both the widget and
  destination contract block native actions for preview contact. Sample orders
  cannot invoke a native launcher even if their contact is incorrectly unmarked.
- The legacy tracking courier-row adapter now reuses the guarded card; a historical
  courier name never grants contact access. The legacy domain model remains intact.
- A future launcher interface prepares explicit dialer/SMS-composer destinations.
  **No native implementation, package, permissions, calls, SMS or chat were added.**
  Normal mode without that future integration explains that contact is unavailable.

The authorization flag is a presentation contract, not a replacement for future
server-side assignment/ownership enforcement. A future backend must provide and
revalidate authorized, current contacts; no such backend exists in this task.

## Scope and preservation

Preserved the existing six-stage timeline, status colors, cancellation behavior,
historical prices and five-tab circular-ring navigation. Timeline/timestamp source
was compared with the pre-edit checkpoint and is unchanged. No real order placement,
payment, returns, exchange, courier service or live tracking was implemented.

No hosted tools/connections, backend changes, migrations, physical-phone commands,
new dependencies, staging, commits or pushes. All Android commands explicitly target
the Pixel 8 emulator. Existing unrelated working-tree edits remain in place.

Pre-edit Orders source/tests checkpoint: ignored local
`artifacts/orders_delivery_contact/checkpoint-20261110-004030/`.

## Task files

Updated:

- `lib/features/orders/domain/models/order_list_entry.dart`
- `lib/features/orders/data/stage3_orders_repository.dart`
- `lib/features/orders/presentation/screens/order_details_screen.dart`
- `lib/features/orders/presentation/widgets/order_details_sections.dart`
- `docs/ai/HANDOFF.md`, `docs/ai/FEATURE_STATUS.md`

Added:

- `lib/features/orders/domain/models/delivery_partner_contact.dart`
- `lib/features/orders/presentation/widgets/delivery_partner_contact_card.dart`
- `test/features/orders/delivery_partner_contact_test.dart`
- `test/features/orders/delivery_partner_contact_card_test.dart`
- `integration_test/orders_delivery_contact_test.dart`
- `test_driver/orders_delivery_contact_driver.dart`
- This report and `docs/screenshots/myoon_orders_delivery_contact/` captures.

## Verification

| Check | Result |
|---|---|
| New contact domain/widget coverage | 15 passed, 0 failed, included below |
| `flutter test --no-pub test/features/orders --reporter expanded` | 104 passed, 0 failed |
| `flutter test --no-pub --reporter expanded` | 1,087 passed, 0 failed |
| `flutter analyze --no-pub` | Clean, no issues |
| Pixel 8 contact/support journey | Passed, 1 journey, 0 failures (driver also reports framework teardown) |
| Project documentation validator | PASS: 20 mirrored skills, required docs, 40 frontmatters, 556 local links |

Tests cover assigned preview actions, launcher interception, missing/legacy contact,
authorization and order binding, unavailable/invalid contacts, preview isolation,
terminal orders, independent channels, missing name, future explicit-tap contract,
48dp actions, 320dp width with 1–3x text, cancellation snapshot preservation and
existing Orders navigation/state/timeline regressions. A fake launcher is a unit-test
spy only; it does not launch external applications. No real contact acceptance is claimed.

Initial expected red test proved the new contract was absent. Test-harness compile
names were corrected to existing theme/fulfilment/view APIs before the passing runs.

Logs (ignored local artifacts): `artifacts/orders_delivery_contact/` contains
`orders_tests_final.txt`, `full_tests.txt`, `analyze_final.txt`, `emulator_final.txt`.

## Visual review

Capture directory: [delivery contact screenshots](screenshots/myoon_orders_delivery_contact).

Four final captures inspected. Assigned and completed cards, primary/secondary actions,
preview-only feedback, timeline colors and text wrapping use the approved tokens.
The emulator journey verified Help & Support navigation from the unassigned state.
No layout exceptions were reported. Native contact handling was not exercised.

- [Assigned preview](screenshots/myoon_orders_delivery_contact/01_assigned_preview.png)
- [Preview actions remain in MYOON](screenshots/myoon_orders_delivery_contact/02_preview_actions_stay_in_myoon.png)
- [Unassigned support](screenshots/myoon_orders_delivery_contact/03_unassigned_support.png)
- [Completed support](screenshots/myoon_orders_delivery_contact/04_completed_support.png)

Native contact handling and trusted live delivery assignment/availability remain future
work requiring separate approval. Stop here for owner visual review; no backend started.
