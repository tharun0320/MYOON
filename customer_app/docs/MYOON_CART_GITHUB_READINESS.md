# MYOON — Cart final review and GitHub readiness (7 Nov 2026)

Status: **approved by the owner (7 Nov 2026) and committed as two checkpoints on
`main` (A then B).** The authenticated Cart is completed and verified for
development — not production-ready (limitations below). No hosted, production or
data changes in this review (hosted dev has no cart records).

## 1. Verification (7 Nov 2026)
| Check | Result |
|---|---|
| `flutter analyze --no-pub` | No issues |
| Full `flutter test --no-pub` (working tree) | **906 passed, 0 failed** |
| Cart SQL suite, fresh Supabase Postgres 17.11 (`cart_run_local_only.ps1`, 001–006 + versioned 008) | behaviour 82 + rollback 2 + recovery 82 + concurrency 22 = **188 passed, 0 failed** |
| Release APK (Home/Search/Product/Cart live flags) | Built, 72.1 MB; `pubspec` unchanged |
| Clean worktree `490b9ce` + commits A+B only | analyze clean; **904 passed** (the 2 excluded tests belong to the excluded distance experiment) |
| Clean worktree `490b9ce` + commit A only | analyze clean; 298 related tests passed |
| Physical phone (vivo V2117) | Passed earlier today; not repeated |
| Hosted | `20261107071409_cart` applied and verified; 0 cart rows |

## 2. Known limitations (not implemented now)
- Guest-to-account merge is verified server-side (rolled-back hosted acceptance
  and local races) but **not yet on a device** (needs an isolated install and a
  test account).
- Checkout and Orders remain unimplemented (Checkout stays a preview; Buy Now
  "Coming soon").
- Adding to Cart does **not** reserve stock; stock and price are revalidated
  (`cart_validate`), never reserved.
- Delivery fees/quotes are not available ("Calculated at checkout").
- `cart_private.requests` (retry journal) has no retention policy yet; it needs an
  approved archival plan that keeps retries safe.
- Other notes: catalog hard-deletes of carted items are blocked by design (clear
  cart lines first); cart reads must be read-write calls (the app uses POST);
  cart FK covering indexes may be added later (advisor INFO only).

## 3. Proposed commits (in order)
**A — shared store-status colours (owner approved 6 Nov 2026, "Approve colours"),
required by the Cart store header's `StoreOpenStatusBadge`:**
`lib/core/theme/app_colors.dart`, `lib/core/widgets/store_card.dart`,
`lib/features/stores/presentation/widgets/store_information.dart`,
`test/core/theme/app_colors_test.dart`, `test/core/widgets/store_logo_card_test.dart`,
`test/features/nearby_products/goldens/approved_product_and_store_cards.png`.
Badge/colour scope only (no distance logic); golden passes without the
distance experiment.

**B — Cart:**
- App: `lib/app/routes.dart`, `lib/main.dart`, `lib/features/auth/domain/auth_redirect.dart`
  (guest public/Cart browsing only when the live gate is on), `lib/core/theme/app_motion.dart`,
  `lib/core/widgets/animated_number.dart`, `lib/core/widgets/feedback/skeleton.dart`,
  `lib/features/cart/**` (data/cart_repository.dart, domain, providers, screen,
  widgets incl. cart_skeleton.dart), `lib/features/checkout/presentation/screens/checkout_screen.dart`
  (null-safe variant access only), `lib/features/products/domain/models/product_details.dart`
  and `lib/features/products/data/repositories/supabase_product_repository.dart`
  (offer-ID metadata only; Product Details screen untouched).
- Tests: `test/core/widgets/{animated_number,skeleton}_test.dart`, `test/features/cart/*`
  (+ `fixtures/cart_get_local_contract.json`), `test/support/cart_journey.dart`,
  `integration_test/cart_backend_local_test.dart`, `test_driver/cart_backend_local_driver.dart`.
- Supabase: `supabase/migrations/20261107071409_cart.sql` (versioned 008),
  `supabase/proposals/008_cart.sql` (marked applied),
  `supabase/proposals/data_hosted_dev_product_fixtures.sql` (post-008 cleanup note),
  `supabase/tests/cart_{local_only,rollback_local_only,concurrency_setup_local_only}.sql`,
  `supabase/tests/cart_run_local_only.ps1`.
- Docs: `docs/MYOON_CART_{AUDIT,UI,BACKEND,008_SECURITY_REVIEW,PHONE_ACCEPTANCE,GITHUB_READINESS}.md`,
  `docs/AI_HANDOFF.md`, `docs/ai/FEATURE_STATUS.md`, `docs/ai/HANDOFF.md`
  (the last three also carry entries for other approved work — doc-only).
- Screenshots (emulator): `docs/screenshots/myoon_cart_audit/`, `docs/screenshots/myoon_cart_ui/`.

## 4. Excluded (left uncommitted)
- Proposal 007: `supabase/proposals/007_review_helpful_votes.sql`,
  `supabase/tests/review_helpful_votes_local_only.sql`.
- ProductCard distance experiment: `lib/core/utils/distance_formatter.dart`,
  `test/core/utils/distance_formatter_test.dart`, `test/core/widgets/product_card_distance_test.dart`.
- Personal-phone captures: `docs/screenshots/myoon_cart_phone/` and earlier phone
  folders; other untracked screenshot folders; modified `docs/screenshots/current_screen.png`.
- `config/*.local.json`, `artifacts/` (git-ignored). No unapproved index migration exists.
Secret/personal-data scan of all proposed files: clean.

## 5. Suggested commit messages
A:
```
feat(stores): approved semantic store open/closed/unknown status colours

Shared StoreOpenStatusBadge with open/closed/unknown pills on matching tints
(approved 6 Nov 2026); used by StoreCard, Store Details and the Cart header.
```
B:
```
feat(cart): live Supabase cart with guest persistence and polished Cart UI

- Migration 008 (20261107071409_cart): user-owned store carts, offer/variant
  lines, server-side stock/price validation, idempotent retry journal, atomic
  guest merge, RLS and minimal grants; applied to wearnow-customer-dev
- Flutter: CartRepository behind MYOON_CART_BACKEND, durable guest cart,
  offer-ID metadata, guest Cart browsing only when the gate is on
- Cart UI: rolling numbers, skeleton loading, compact Your Stores row, store
  logo/status pill, remove + Undo, subtotal-led summary
- Reusable AnimatedNumber, Skeleton and AppMotion tokens
- 906 Flutter tests; 188 SQL/security/concurrency checks; phone acceptance
```
