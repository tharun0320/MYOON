# MYOON — Color-first size selection in Product Details (7 Nov 2026)

Status: **approved by the owner on 7 Nov 2026 (chat: "Approve").** No
migrations, schema, hosted stock or price changes. Nothing committed.

## Files changed
- `lib/features/products/presentation/providers/product_selection_controller.dart`
  — `selectSize` never changes the color; `selectColor` keeps the color and
  re-chooses the size; new `ProductSelectionController.sizeSelectable`.
- `lib/features/products/presentation/widgets/product_variant_selectors.dart`
  — sizes judged from the selected color's stock; faded Slate Gray + slash for
  sold-out sizes; color swatches always choosable (sold-out mark only when a
  color has no purchasable size); "Select Size / Size Guide" row no longer
  overflows at 320 dp + 2× text (pre-existing; the link scales down only then —
  the Size Guide widget itself is unchanged).
- `lib/features/products/presentation/screens/product_details_screen.dart`
  — purchase disabled while the selected color has no purchasable size.
- Tests updated to the new rules: `test/support/catalog_product_journey.dart`,
  `test/features/products/catalog_product_details_test.dart`,
  `test/features/products/product_variants_and_reviews_test.dart`,
  `test/features/products/live_variant_fixtures_test.dart` (critical
  acceptance + overflow test), `integration_test/myoon_product_fixtures_live_test.dart`.

## Selection rules
- **Initial load (unchanged):** S first when an available S combination exists,
  else the first in-stock combination; sold-out never chosen.
- **Size tap:** only sizes in stock for the selected color are enabled; the color
  never changes; disabled taps do nothing (price, gallery, cart unchanged).
- **Color tap:** the chosen color is kept; size = previous size if available in
  it → else S if available → else first available → else none. Gallery goes to
  that color's first photo; price/stock follow the resulting variant.
- **Color with no purchasable size:** still selectable (to view its photos),
  marked sold out, no size selected, Add to Cart disabled.

## Disabled size styling
Visible; 55% opacity; Slate Gray (`AppColors.slate`) label, border and diagonal
slash on the subtle surface; tap disabled; semantics "Size L, sold out in Red".
Available: Pearl White surface, Slate outline; selected: Blueberry Purple. No
red warning colors.

## Results (hosted dev fixture: Red S3 M2 L0 · Blue S4 M0 L1)
| Combination | Result |
|---|---|
| Red S / Red M | valid |
| Red L | faded, slashed, disabled; tap keeps Red/S/₹2,499/red photo |
| Blue S / Blue L | valid (S/Blue ₹2,599) |
| Blue M | faded, slashed, disabled; tap keeps Blue/S/₹2,599/blue photo |

## Tests
- `flutter analyze --no-pub`: no issues.
- `flutter test --no-pub`: **866 passed** (Products 104, Home 67, Search 104,
  Categories 40; cart suite included).
- Pixel 8 emulator, live hosted fixtures
  (`myoon_product_fixtures_live_test`): all steps passed incl. the critical
  Red+L and Blue+M checks; captures in
  `docs/screenshots/myoon_product_color_first_sizes/`
  (`03_red_sizes_l_sold_out.png`, `03a_blue_sizes_m_sold_out.png`, …).
- Phone (vivo, after call-state/foreground gate; `install -r`, data and session
  kept): opened the fixture via Categories → Women; tapped L on Red (stayed
  Red/S/₹2,499) and M on Blue (stayed Blue/S/₹2,599). Captures in
  `docs/screenshots/myoon_product_color_first_sizes/phone/`.

## Remaining
- Owner approved the selection rules and sold-out size style (7 Nov 2026).
- Note: the Home/Search card for the fixture shows "DEMO" (is_demo data), as
  before.
