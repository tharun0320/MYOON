# Myoon category micro-animations

Owner scope: preserve the approved category pills, owner SVG assets, dimensions,
typography, filtering and navigation while refining motion. Implemented 4 November
2026 in the existing Home category selector; no category/backend/auth redesign.

## Implementation

- Each pill background has a stable category key and an AnimatedContainer: 200 ms,
  easeInOut for ivory/terracotta fill, border and shadow. The existing icon variants
  cross-fade with label colour over the same 200 ms curve; icons do not move alone.
- The whole pill uses the existing PressEffect at 0.98 scale, 100 ms down/up. An
  optional releaseDuration parameter preserves the shared default for other callers.
  Cancellation reverses the existing controller; reduced motion disables scale.
- A disposed-with-state ScrollController reveals only clipped selections using
  bounded animateTo (280 ms, easeOutCubic). Visible items do not trigger scrolling.
  Manual drag cancels pending reveals; revisions discard obsolete callbacks. A new
  selection cancels any older automatic scroll even when the new pill is visible.
- Existing HomeContentTransition retains its keyed state/loading/error structure
  and section sizing but uses a 200 ms easeInOut fade, removing the slide. Reduced
  motion returns content immediately. Home's existing request revisions reject
  older category responses; repository and filtering behavior are unchanged.

## Files

- lib/core/widgets/category_pill_selector.dart
- lib/core/widgets/press_effect.dart
- lib/features/home/presentation/widgets/home_content_transition.dart
- test/core/widgets/category_pill_selector_test.dart
- integration_test/myoon_categories_test.dart
- This report, handoff/status and task captures.

Checkpoint: backups/category_animation. Logs: artifacts/category_animation.
Verification results and visual-review status are recorded in the latest handoff.
Static screenshots cannot establish frame pacing; no 60 fps benchmark is claimed.

## Verification — 4 November

- Formatting and Flutter analysis passed; full Flutter suite **661 passed**.
- New widget checks cover rapid selection interrupting an older reveal, immediate
  reduced-motion selection, and cancelled press returning from 0.98 to 1.0 without
  selection. Existing size, icon, semantics and responsive tests remain passing.
- Pixel 8 `myoon_categories_test.dart` via `myoon_rebrand_driver.dart` passed in
  preview mode. It exercises rapid category changes, repeated taps, a partially
  hidden pill revealed by the selector, and reduced-motion reveal within the
  existing AppSpacing.screen gutter. Filters produce six all-category products,
  three Womenswear products and two Accessories products. Home provider tests
  continue to verify older asynchronous responses cannot replace current content.
- Inspected selected/scroll/reduced-motion captures under
  `docs/screenshots/category_animation/final/`: custom icons, text, pill size and
  surrounding layout preserved. No framework overflow exceptions were reported.
- Initial checks caught a repeated-tap callback regression and an older reveal
  continuing after rapid selection; both corrected. A gutter assertion was changed
  to use the approved spacing token (16 dp) rather than an assumed 20 dp. Final
  runs passed. Debug emulator logs include skipped frames around driver/screenshot
  work; smooth 60 fps operation has not been independently profiled.

Owner visual review pending. No package, backend, database or auth changes.
