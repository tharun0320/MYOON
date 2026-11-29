# MYOON — Orders headers matched to Categories

10 November 2026. Frontend header refinement; owner visual approval pending.

## Implementation and reference

Inspected the actual CategoriesHeader and CartButton. Categories remains unchanged
(source SHA-256 matched before/after). There was no generic centered header to reuse.
Added CenteredPageHeader for both Orders screens, reusing the existing CartButton,
cartTotalQuantityProvider and openCartPreview navigation without copying cart state.

My Orders now has an empty left slot, a centered title and the shared right-hand
cart action. Removed its old white background/divider. Existing debug sample labels
and success-preview link remain in scrolling preview content rather than in the
header. Normal Orders has no such developer controls.

Order Details replaces the pill title/rounded back-button treatment with a plain
Turquoise arrow and centered Categories-style title. The existing _back routing is
unchanged. Its back target is at least 48dp. No content below that header changed.

Equal side slots prevent actions/badges from moving the title. At large text sizes,
titles wrap and the header grows to avoid clipping. The small fixed-size cart badge
keeps its normal text size for legibility; full live quantity remains in semantics.

## Side-by-side geometry/style comparison (normal text)

| Property | Categories (reference) | My Orders | Order Details |
|---|---|---|---|
| Background | Icy Glaze | Icy Glaze | Icy Glaze |
| Normal height excluding OS safe inset | 78dp | 78dp | 78dp |
| Title font | PlusJakartaSans 20 / 700 | Identical | Identical |
| Title color | Chocolate Brown token | Identical | Identical |
| Letter spacing | -0.4 | -0.4 | -0.4 |
| Horizontal outer padding | 16dp | 16dp | 16dp |
| Title vertical center from safe-area top | 41dp | 41dp | 41dp |
| Header divider/shadow | None | None | None |
| Right action | Shared 42dp CartButton | Same | Empty balanced slot |
| Left action | Empty | Empty | 48dp Back target |
| Safe area | Screen-owned | Screen-owned | Screen-owned |

The Orders layout uses 17 + 48 + 13dp to provide an accessible back target while
matching Categories' 20 + 42 + 16dp height and visual center. Cart circles remain
42dp and align with Categories. At enlarged text, safety takes precedence over a
fixed height; Categories' source was not changed.

## Verification

- Focused run: 141 passed, 0 failed (131 Orders including 6 header tests; 10 Categories).
- Header tests check exact height/style/centering against Categories, 48dp Back,
  320dp at 1x/1.5x/2x/3x text, badge/title separation with 9+, live quantity changes
  from 3 to 7, and existing cart navigation.
- An additional six-test geometry check confirmed the Cart button's 42dp size and
  right-hand coordinate.
- Flutter analyze --no-pub: clean, no issues.
- Pixel 8: final three-header screenshot comparison, Details Back and actual shared Cart navigation passed. All three final captures visually inspected.
- Full Flutter suite was not repeated for this localized header-only change.

Existing Orders tests cover back/navigation, tab state, status colors, cancellation,
historical totals, partner visibility/reassignment, compact/large-text layouts.
Emulator screenshots use the existing unconfigured development preview; no hosted
reads/writes or physical-phone operations. A zero-item cart correctly has no count
badge; widget tests verify nonzero counts rather than hardcoding the screenshot.

## Screenshots

| Categories reference | My Orders | Order Details |
|---|---|---|
| [Reference](screenshots/myoon_orders_headers/01_categories_header_reference.png) | [Orders](screenshots/myoon_orders_headers/02_my_orders_header.png) | [Details](screenshots/myoon_orders_headers/03_order_details_header.png) |

## Exact task files

- lib/core/widgets/centered_page_header.dart (new reusable header)
- lib/features/orders/presentation/screens/orders_screen.dart
- lib/features/orders/presentation/screens/order_details_screen.dart
- test/features/orders/orders_headers_test.dart (new)
- integration_test/orders_headers_test.dart (new)
- test_driver/orders_headers_driver.dart (new)
- This report, docs/ai/HANDOFF.md, docs/ai/FEATURE_STATUS.md
- Three captures under docs/screenshots/myoon_orders_headers/.

Private local checkpoint/logs: ignored artifacts/orders_headers/.
No Categories, shared CartButton/provider, business models, timeline, card designs,
backend, Auth, Supabase/RLS/migrations, phone data, checkout/payments, dependencies,
Git staging, commits or pushes changed. Unrelated edits preserved. Stop for visual review.
