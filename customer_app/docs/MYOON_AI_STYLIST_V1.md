# MYOON AI Stylist V1

The existing Stylist tab now uses the owner’s reference for the welcome banner, quick prompts, chat bubbles, compact recommendations and composer. The banner uses the app’s bundled fashion portrait. The header reuses the shared centered title and Cart badge. The carousel shares catalog data, the wishlist provider and the Product Details route with the existing app.

## Repository and session behavior

- `StylistRepository` remains the provider-neutral reply contract. The local implementation matches catalog keywords and uses the supplied INR price when a supported budget is present.
- A disconnected debug session uses the existing demo catalog. Color and size come from existing preview variants with confirmed availability and positive numeric stock.
- An authenticated session can use only eligible products already loaded by the configured Home catalog. Stylist starts no catalog query. A missing cache yields an empty result. Available color and size are deferred to Product Details when the listing lacks that information.
- Prompts and replies stay in memory. Changing accounts clears the draft and conversation and discards replies from superseded requests.
- Product imagery uses the existing catalog URLs and bundled assets. The cards show the shared unavailable-image state if media fails.

## Changed files

- `lib/features/stylist/presentation/stylist_screen.dart`
- `lib/features/stylist/presentation/stylist_components.dart` (new)
- `lib/features/stylist/presentation/stylist_controller.dart`
- `lib/features/stylist/domain/stylist_repository.dart`
- `lib/features/stylist/data/preview_stylist_repository.dart`
- `test/features/stylist/stylist_test.dart`
- `integration_test/stylist_test.dart`
- This report and the project status and handoff entries.

## Future AI integration

A separately approved backend adapter can implement the same repository contract. It will need a defined catalog grounding and variant-availability contract, authenticated access controls, request limits and timeouts, and a decision about prompt retention. Client-side display continues to rely on existing catalog IDs and server-authoritative price fields.

## Verification

- `flutter analyze --no-pub` reported no issues.
- Focused Stylist tests passed 12 of 12. The full Flutter suite passed 1,183 of 1,183.
- The 320 × 560 logical-pixel widget test used 2× text scaling and a 260dp keyboard inset. The composer remained visible and sent a message through the keyboard action.
- Account-scope tests checked draft and history clearing and discarded a delayed reply after switching users. The configured-session test checked that an empty catalog cache cannot fall back to preview data.
- Android `assembleDebug` produced the debug APK. The documentation validator checked 20 skills, 40 frontmatters and 611 local links.
- SHA-256 comparison across 390 pre-existing `lib/` and `supabase/` files found changes only in the four existing Stylist source files. A fifth Stylist component file was added.
- Pixel 8 API 36 completed the debug preview journey. The test entered through the existing debug Home route, opened Stylist, entered a typed prompt, selected College look, checked three catalog cards, toggled wishlist, opened Product Details, and verified Back and tab restoration. The Flutter integration driver reported all tests passed for this one journey.
- The Pixel 8 opened Gboard’s floating toolbar with the composer visible. The docked keyboard resize was verified separately by the 320dp widget test.
- The preview reused the catalog's existing sample images. Two sample images pictured on the recommendations screen are generic footwear and denim placeholders that differ from the corresponding item names. The app renders the catalog references as supplied.
- Screenshots: [Welcome](screenshots/myoon_stylist_v1/01_welcome.png), [Composer focused](screenshots/myoon_stylist_v1/02_keyboard.png), [Recommendations](screenshots/myoon_stylist_v1/03_recommendations.png), [Product Details](screenshots/myoon_stylist_v1/04_product_details.png).

## Home ProductCard reuse

Stylist now renders the same [ProductCard](../lib/core/widgets/product_card.dart) as [Home](../lib/features/home/presentation/screens/home_screen.dart). Its horizontal carousel gives each card the width of one Home grid column with the same 12dp gap. The shared widget owns the image crop, ratings, prices and badges. It receives the original catalog product and listing values. The whole card opens Product Details, where the existing variant selection remains available. The heart uses the shared wishlist provider.

### Files changed for card reuse

- `lib/features/stylist/presentation/stylist_components.dart`
- `test/features/stylist/stylist_test.dart`
- `integration_test/stylist_test.dart`
- `docs/MYOON_AI_STYLIST_V1.md`, `docs/AI_HANDOFF.md`, `docs/ai/FEATURE_STATUS.md` and `docs/ai/HANDOFF.md`
- New Pixel 8 captures under `docs/screenshots/myoon_stylist_shared_card/`.

At enlarged text sizes the Stylist carousel widens the card within the screen so the existing rating row can fit at 320dp. Home and the shared card source were unchanged, verified by comparing 264 existing Dart source files.

- [Before](screenshots/myoon_stylist_v1/03_recommendations.png)
- [After](screenshots/myoon_stylist_shared_card/04_recommendations.png)
- [Home reference](screenshots/myoon_stylist_shared_card/01_home_reference.png)
- [Carousel after a swipe](screenshots/myoon_stylist_shared_card/05_carousel_scrolled.png)
- [Product Details from Stylist](screenshots/myoon_stylist_shared_card/06_product_details.png)

Focused Flutter checks passed 19 of 19, including Stylist, ProductCard, the approved card golden and Product Details navigation. The full Flutter suite passed 1,183 of 1,183, and Flutter analyze reported no issues. The Pixel 8 integration journey passed. It measured the same product at equal width and height on Home and Stylist at standard text size, swiped to the third recommendation, toggled the shared wishlist without navigating, and opened the correct Product Details screen and returned to the conversation.

## Animated message composer refinement (11 November 2026)

`StylistMessageComposer` in `lib/features/stylist/presentation/stylist_components.dart` and its caller in `lib/features/stylist/presentation/stylist_screen.dart` were refined to the owner's animated conic-gradient border specification:

- **Camera button removed**: Removed the camera icon, vertical divider, and unused `_photoUnavailable` snackbar callback. The composer now contains only the text input (`"Ask about outfits or styles..."`), the circular Blueberry Purple (`#433B88`) send button with a subtle pressed-state scale animation (`0.92`), and the pill border.
- **Native MYOON conic-gradient border & glow**: `StylistComposerBorderPainter` paints a Pearl White (`#F8F8FC`) stadium surface with a `1.4dp` resting lavender border (`#CBCDEE`). When focused, a `4`-second seamlessly looping `SweepGradient` (`GradientRotation`) using Blueberry Purple (`#433B88`), Turquoise Blue (`#00A8A8`), Soft Lavender (`#B7B9E6`) and Pearl White (`#F8F8FC`) fades in over `280ms` (`Curves.easeOutCubic`) at `1.8dp` stroke width, accompanied by a soft rotating turquoise/purple outer glow. Losing focus fades back over `320ms` (`Curves.easeInOutCubic`) and stops the rotation ticker once dismissed.
- **Performance & accessibility safeguards**: Wrapped in a `RepaintBoundary` and driven via `CustomPainter(repaint: Listenable.merge([_rotationController, _focusController]))` so animation ticks never rebuild `StylistScreen` or `StylistMessageComposer`. Respects `MediaQuery.disableAnimationsOf(context)`, `TickerMode.valuesOf(context).enabled`, and `WidgetsBindingObserver` app lifecycle states (`inactive`/`paused` stop the rotation ticker).
- **Verification & captures**:
  - Focused Stylist suite (`test/features/stylist/stylist_test.dart`): **14 / 14 passed**.
  - Full Flutter test suite: **1,185 / 1,185 passed**.
  - Static analysis (`flutter analyze --no-pub`): **0 issues**.
  - Android debug APK (`flutter build apk --debug`): **passed**.
  - Pixel 8 (`emulator-5554`) integration journey (`integration_test/stylist_test.dart`): **passed**.
  - Captures: [Resting composer](screenshots/myoon_stylist_composer/01_composer_resting.png), [Focused glowing border](screenshots/myoon_stylist_composer/02_composer_focused_glow.png), [Keyboard-open composer](screenshots/myoon_stylist_composer/03_composer_keyboard_open.png), [Animation recording](screenshots/myoon_stylist_composer/04_composer_animation.mp4), [Recommendations](screenshots/myoon_stylist_composer/04_recommendations.png).

## Slower composer gradient

The focused border now rotates forward once every 10 seconds with linear timing. The matching sweep endpoints preserve the color at wraparound. The unfocused border uses a quiet purple, lavender and turquoise gradient. A separate focus-driven layer paints the softer glow, so steady animation repaints only the 1.8dp stroke. Reduced motion retains a static focused treatment. The composer layout, input and centered send button use their existing sizing and behavior.

[Full-cycle recording](screenshots/myoon_stylist_gradient_10s/04_gradient_full_cycle.mp4) · [Focused border](screenshots/myoon_stylist_gradient_10s/02_composer_focused_glow.png) · [Keyboard-opening state](screenshots/myoon_stylist_gradient_10s/03_composer_keyboard_open.png)

All 14 focused Stylist tests passed, and Flutter analyze reported no issues. The Pixel 8 preview journey passed on its 60 Hz display. In the run without screen recording, Flutter reported 59.2 FPS during steady rotation and 51.9 FPS during the keyboard-opening sample. Gboard opened its floating toolbar in this run. With recording active, steady rotation measured 41.2 FPS. The MP4 runs for 12.6 seconds and includes a full 10-second sweep.

## Original Uiverse layered animation recreation (11 November 2026)

Recreated the original Uiverse CSS animation by Lakshay-art natively in Flutter using MYOON brand colors, replacing the continuous 10-second single gradient rotation.

- **Four distinct native rendering layers**:
  1. *Layer 1 (Outer soft glow)*: Purple (`#433B88`) and Turquoise (`#00A8A8`) conic gradient with moderate diffusion (blur 4) and soft halo opacity (0.06 resting -> 0.26 focused), starting at 60° and transitioning 360° on focus.
  2. *Layer 2 (Outer accent gradient)*: Deep Blueberry Purple highlights at 1.7dp stroke width with blur 0.7, starting at 82° and transitioning 348° with staggered timing (`Interval(0.06, 0.99)`).
  3. *Layer 3 (Main crisp border)*: Thin 1.8dp outline with distinct Purple (`#433B88`) and Turquoise (`#00A8A8`) highlight regions, starting at 70° and transitioning 370° (`Interval(0.02, 0.96)`).
  4. *Layer 4 (Inner soft highlight)*: Soft Lavender (`#B7B9E6`) and Turquoise (`#00A8A8`) 1.5dp stroke deflated inside the pill, starting at 83° and transitioning 354° (`Interval(0.10, 1.0)`).
- **Interaction-driven transitions (No perpetual loop)**:
  - Resting: Calm, static border with subtle lavender/purple highlights (no continuous CPU/GPU looping).
  - Focus in: Smooth 4-second transition (`Cubic(0.25, 0.1, 0.25, 1)`) animating all four layers through their staggered angular paths, flowing around the composer.
  - Focus out (blur): Smooth 2-second transition gracefully returning layers to their resting configuration without flashing.
  - Hover: Subtle -180° rotation shift and 0.4 emphasis on pointer hover.
- **Layout & performance safeguards**:
  - Entire composer surrounded by the animated border; Pearl White (`#F8F8FC`) surface and fixed circular 48dp send button with centered Lucide paper-plane icon remain completely stationary.
  - Isolated via `RepaintBoundary` and rendered by `StylistComposerBorderPainter` subscribing only to the transition controller.
  - Ticker stops immediately when resting or inactive; respects `MediaQuery.disableAnimationsOf(context)` and `WidgetsBindingObserver` lifecycle states.
- **Verification**:
  - Focused Stylist suite (`test/features/stylist/stylist_test.dart`): **15 / 15 passed**.
  - Full Flutter test suite: **1,186 / 1,186 passed**.
  - Static analysis (`flutter analyze --no-pub`): **0 issues**.
  - Android debug build: **passed**.
  - Pixel 8 emulator-5554 verification: **passed** (all 7 screenshots & 11s MP4 recording captured).
  - Captures: [01_composer_resting.png](screenshots/myoon_stylist_uiverse/01_composer_resting.png), [02_composer_focus_start.png](screenshots/myoon_stylist_uiverse/02_composer_focus_start.png), [03_composer_focus_halfway.png](screenshots/myoon_stylist_uiverse/03_composer_focus_halfway.png), [04_composer_focused.png](screenshots/myoon_stylist_uiverse/04_composer_focused.png), [05_composer_blur.png](screenshots/myoon_stylist_uiverse/05_composer_blur.png), [06_composer_focus_and_blur.mp4](screenshots/myoon_stylist_uiverse/06_composer_focus_and_blur.mp4).

## Continuous idle border animation & vivid color vibrancy (11 November 2026)

Refined `StylistMessageComposer` to feature continuous idle rotation immediately upon screen visibility, vivid saturated brand colors, and seamless focus/unfocus intensity bloom:

- **Continuous idle rotation**:
  - Automatically animates on screen mount without waiting for focus, keyboard, tap, or hover.
  - Multi-controller asynchronous rotation: Primary highlight Layer 2 rotates over an `8.0s` cycle, outer glow/accent Layers 0 and 1 rotate over an `11.0s` cycle, and inner highlight Layer 3 rotates over a `9.5s` cycle.
  - Seamless 360-degree looping without jumps, snapping, cycle pauses, or reverse rotation (`(layer.restAngle + 360.0 * progress) % 360.0`).
- **Vivid color vibrancy & crisp border**:
  - Blueberry Purple (`#433B88`) and Turquoise (`#00A8A8`) highlights expanded to dedicated ~50–65° arcs.
  - Layer 2 crisp border rendered at `2.0dp` stroke with `0.85` resting and `1.00` focused opacity.
  - Soft Lavender (`#B7B9E6`) bridges color transitions; pale lavender dominance and transparent gaps replaced with a subtle continuous base line (`#47CBCDEE`).
  - Removed heavy Material elevation 4 shadow; replaced with subtle `1.5dp` elevation shadow (`AppColors.shadowXs`), eliminating diffuse gray haze over the glow.
- **Decoupled focus & unfocus transitions**:
  - Angular rotation continues unbroken when focus changes.
  - Focusing smoothly ramps highlight intensity and glow over `400ms` (`Curves.easeOutCubic`) without resetting angular phase.
  - Unfocusing smoothly returns to resting brightness over `400ms` (`Curves.easeInOutCubic`) while maintaining continuous rotation.
- **Verification & captures**:
  - Focused Stylist suite (`test/features/stylist/stylist_test.dart`): **15 / 15 passed**.
  - Static analysis (`flutter analyze`): **0 issues**.
  - Android debug build & installation on Pixel 8 (`emulator-5554`): **passed**.
  - Captures: [01_continuous_composer_idle.png](screenshots/myoon_stylist_uiverse/01_continuous_composer_idle.png), [02_continuous_composer_focused.png](screenshots/myoon_stylist_uiverse/02_continuous_composer_focused.png), [01_continuous_idle_flow_20s.mp4](screenshots/myoon_stylist_uiverse/01_continuous_idle_flow_20s.mp4), [02_focus_unfocus_flow.mp4](screenshots/myoon_stylist_uiverse/02_focus_unfocus_flow.mp4).

