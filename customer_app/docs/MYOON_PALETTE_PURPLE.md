# Myoon final palette — 5 November 2026 (Claude)

Client-approved palette applied as a colour-system update. No layout,
component structure, animation, navigation, auth, backend or database change.
Recoverable checkpoint: `backups/palette_purple_before/`.

## Tokens
Single source [AppColors](../lib/core/theme/app_colors.dart), mapped once in
[AppTheme](../lib/core/theme/app_theme.dart). Full token table and contrast
ratios: [UI design system](ai/UI_DESIGN_SYSTEM.md). The eight approved hex
values are exact and pinned by `test/core/theme/app_colors_test.dart`, which
also asserts AA (4.5:1) for every text token on Pearl White and Icy Glaze.

## What changed
- `app_colors.dart`: new brand values and derived tokens; peach tint family
  renamed to `lavenderTint` / `lavenderSubtle` / `lavenderBorder` /
  `lavenderClear` (every former use was a soft selected/highlight background,
  checked one by one); `secondary` is now turquoise; new `slate`, `lavender`,
  `secondaryDark`. Shadows/scrim tinted deep purple, photo scrims chocolate.
- `app_theme.dart`: ColorScheme.secondary = AA turquoise, shadow/scrim deep
  purple, default `TextButton` links turquoise (`secondaryDark`).
- 42 Dart files across lib and tests: mechanical token rename only (same meaning).
- Bottom bar: Soft Lavender liquid selection, purple selected icon and label,
  chocolate inactive; animation physics, sizes and routing untouched.
- Category pills: Silver unselected border; unselected owner icons are tinted
  with `textPrimary` at render time (`CategoryPillSelector.iconTint`), so the
  SVG files are untouched; selected pill purple with the white icon variant.
- Home "See all" links turquoise (`secondaryDark`).
- Stylist banner fade ends on Pearl White instead of pure white.
- Auth palette aliases renamed `peach*` → `tint*` (same values).
- Android launch window colour → Icy Glaze. Stale palette wording in comments
  updated.

## Accessibility
- Turquoise #00A8A8 is 2.8:1 on Pearl White and white on it is 2.9:1, so it is
  used for accents only; text/links use #007373 (5.4:1).
- Slate Gray #788397 is 3.6:1 (3.3:1 on Icy Glaze): used for control outlines
  (≥3:1 non-text). Small secondary text uses slate-derived #525C70 / #5F697D.
- Silver #DDE3EF and Soft Lavender are decorative (1.2–1.8:1); they never carry
  meaning alone. Selected bar items are purple on lavender (5.0:1).
- `textMuted` on `lavenderTint` is 4.4:1 (slightly under 4.5:1); avoid pairing
  small muted text on lavender tints.

## Remaining old-palette items (intentional)
- Login art `peach_hoodie.png` / `terracotta_sneaker.png`: owner product
  illustrations (imagery, not UI colour); not recoloured.
- `assets/icons/categories/*_default.svg` still contain #3E2C23 (rendered in
  chocolate via the tint), and the unused `*_selected.svg` variants are
  terracotta. Owner assets left untouched.
- Historical docs and screenshots keep the old palette as history.

## Verification
- `dart format --set-exit-if-changed lib test integration_test`: clean.
- `flutter analyze --no-pub`: no issues. `flutter test --no-pub`: 705 passed.
- Approved-cards golden regenerated after inspection (colour-only diff).
- Pixel 8 emulator: `myoon_rebrand_tour_test` (24 screens) and
  `myoon_store_card_reference_test` passed; captures in
  `docs/screenshots/myoon_palette_purple/`. Order Tracking's "Order not found"
  in the tour is pre-existing (same in the 3 November tour).
- Not run: live signed-in Home on a device with the new palette (colour-only;
  Home repository/RPC untouched). Dark mode is not implemented in the app.

## Approval
Owner approved the palette implementation on 5 November 2026 (chat).
