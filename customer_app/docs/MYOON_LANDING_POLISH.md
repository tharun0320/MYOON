# Myoon landing-page polish

Owner scope: refine the existing fashion welcome composition using the five Myoon
brand tokens; retain the model, floating product cards and existing sign-in flows.
Implemented 3 November; verification resumed 4 November 2026.

## Changes

- Reduced safe-area inner top padding from 12 to 6 dp and wordmark/headline spacing
  from 16 to 10 dp. Removed the page's entrance wrappers so branding and controls
  paint immediately, including when delayed animations cannot complete.
- Aligned the hero to the top of its available space and bounded its illustration
  to a 1.05 width/height ratio. Repositioned the garment, bag, shoe and inspiration
  badge with consistent framing around the unchanged female model.
- Used ivory surface cards, subtle brown shadows, peach background highlights,
  brown title/body copy and the existing Plus Jakarta Sans typeface. Myoon wordmark,
  routes, callbacks, consent and sign-in controls retain their existing roles.
- Preserved scroll fallback for compact/large-text layouts and the existing
  landscape layout. Added regression checks for immediate visibility and bounded
  hero proportions; existing responsive/navigation coverage remains.

## Asset treatment

4 November owner follow-up requested different product image colours. Three
transparent colour-edited PNG variants now replace the earlier render-time duotone:
`peach_hoodie.png`, `chocolate_handbag.png` and `terracotta_sneaker.png`, under
`assets/images/auth/`. The hoodie is soft peach, the bag chocolate brown with gold
hardware, and the sneaker ivory/peach with terracotta overlays and caramel outsole.
Generated using imagegen edits of the original product cutouts; the original WebP
files remain available. All variants have verified transparent corners and were
visually inspected. The previous colour filter was removed, so material colours
and hardware are preserved in the displayed artwork. The model is unchanged.

## Verification

4 November: formatting check passed; Flutter analysis clean; full suite **658
passed**. Local logs: `artifacts/myoon_hero_resume/`. Earlier 3 November full suite
passed 651 tests before unrelated Home/category additions; its automated Android
driver stalled, followed by a successful normal preview launch and inspected
[Pixel 8 screenshot](screenshots/myoon_hero/after.png).

4 November Pixel 8 Android journey passed using `integration_test/login_polish_test.dart`
and `test_driver/myoon_rebrand_driver.dart` in unconfigured preview mode. Mobile
and Email entry navigation passed, with no framework exceptions. Inspected normal,
1.5x text and scrolled 1.5x captures under
`docs/screenshots/myoon_hero/review_20261104/`; controls fit the normal viewport,
and enlarged text/footer remain accessible by scrolling. This successful run
supersedes the previous driver's stalled attempt. No live authentication or backend
verification is implied. Owner visual review remains pending.

## Task files

- `lib/features/auth/presentation/screens/login_screen.dart`
- `test/features/auth/login_reference_hero_test.dart`
- Three product PNG variants under `assets/images/auth/`.
- This report, shared handoffs/status and task screenshots.

Original task checkpoint: `backups/myoon_hero/`; continuation documentation
checkpoint: `backups/myoon_hero_resume/`. Other editors' rebrand, Home, navigation
and category work was preserved. No commit or push is part of this refinement.

Product-colour follow-up: `backups/myoon_product_colors/`. Formatting and analysis
passed; all 26 landing/hero tests passed (including compact and enlarged-text
layouts). This asset-only follow-up did not repeat the full 658-test suite. Logs:
`artifacts/myoon_product_colors/`. Android visual result is in the latest handoff.
