# Screen 01 — Login / Welcome polish

Date: 25 October 2026. Project: `C:\Users\Tharun\customer_app`.

## Visual refinements

The existing screen and widget hierarchy were refined in place.

- Kept the original purple-to-white gradient, Plus Jakarta Sans, purple primary
  Phone action, outlined Email/Google actions, rounded corners and welcome copy.
- Reduced mark-to-heading spacing from 32 to 24 dp on taller viewports, and
  heading-to-actions spacing from 40 to 32 dp. Divider gaps are now 20 dp.
  Compact viewports below 720 dp of available height use 16/24/16 dp gaps.
  A 2:3 distribution of spare vertical space raises the welcome/action group
  while keeping the legal footer comfortably separated and within the safe area.
- All three actions share a 56 dp minimum height, 20 dp horizontal and 16 dp
  vertical padding, centered labels, 20 dp icons and 12 dp icon-to-label gaps.
  Added the matching outlined phone icon. Labels wrap and buttons grow with
  larger text instead of truncating with ellipses or clipping at a fixed height.
- Legal body text now uses the darker secondary text color. Terms and Privacy
  links use underlined purple text, with contrast ratios of approximately
  **7.26:1 for body text** and **8.61:1 for links** against the footer background.
- Replaced small inline legal targets with separately focusable controls in a
  centered wrapping footer. Each target is at least **48×48 dp**, supports
  keyboard activation, exposes link semantics and cancels a dragged-away press.
  The existing local legal dialogs can scroll at large text sizes.
- The default mark retains its geometry and purple tile. Orange `#FF6B4A` is
  confined to a decorative 4 dp dot within that mark.

## Branding and motion

`LoginWelcomeScreen` accepts optional `appName` and `brandIcon` values. The name
defaults to the existing `AppConfig.appName` / `APP_NAME` Dart define and labels
the mark for assistive technology. The default icon remains `AppMark`; callers
can supply replacement artwork without rewriting the layout. No final brand
name was introduced.

The existing 100–700 ms staggered entrance delays and shared
`EntranceTransition` implementation are unchanged. The existing button and
legal press animations remain, with reduced-motion paths verified to bypass
custom entrance/press transformations.

## Scope protection

Only these six existing presentation files changed in this task:

```text
lib/features/auth/presentation/screens/login_welcome_screen.dart
lib/features/auth/presentation/widgets/app_mark.dart
lib/features/auth/presentation/widgets/primary_auth_button.dart
lib/features/auth/presentation/widgets/social_auth_button.dart
lib/features/auth/presentation/widgets/legal_text.dart
lib/features/auth/presentation/widgets/animated_text_link.dart
```

Added `test/features/auth/login_welcome_polish_test.dart` and this report.
The original sources/tests were copied before editing to the ignored local
`artifacts/screen01_polish/baseline/`; hashes and the initial Git status are
recorded alongside them.

Hash comparison confirms all three existing test files are unchanged, as are
the router, Screen 02/Email route placeholders, app configuration, theme and
typography, shared entrance transition, authentication providers, repositories,
domain models, and dependencies. No other screen or backend code was changed.
Phone/Email keep their existing local navigation; Google retains its preview
notice. No authentication service, SMS, OAuth or backend connection was added.

## Verification

| Check | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test integration_test` | 27 files, 0 changes |
| `flutter analyze` | No issues found |
| `flutter test` | 36 passed: all 26 existing tests plus 10 additional checks |
| `flutter test integration_test/app_start_test.dart -d emulator-5554` | Existing Android startup test passed |
| `flutter run --debug -d emulator-5554 --no-resident` | Built, installed and launched successfully |
| Pixel 8 normal font setting | Equal action dimensions; full footer visible; both legal dialogs opened and closed through native taps |
| Pixel 8 Android font setting 2.0 | Complete labels and legal controls remain visible/reachable; captured and visually inspected |
| Emulator setting restoration | Original font scale 1.0 restored; app relaunched on Screen 01 |

New checks cover configurable branding, button alignment and footer visibility,
legal contrast and Android tap-target guidelines, keyboard access, cancelled
presses, reduced motion, and usable full labels/legal dialogs on 320×480 and
412×915 viewports at 2× and 3× text scales. Existing compact, landscape,
navigation and preview-action tests are preserved.

The named AVD was confirmed as `WearNow_Pixel_8_API_36` (`emulator-5554`). No
Flutter rendering exception or Android fatal crash was found in the captured
runtime log. The installed Gradle/Java toolchain emits a non-blocking native
access warning; compilation and device tests complete successfully.

## Visual evidence

- [Existing screen baseline](../artifacts/screen01_polish/emulator_source_baseline.png)
- [Polished Pixel 8 screen](../artifacts/screen01_polish/emulator_polished.png)
- [Android font setting 2.0](../artifacts/screen01_polish/emulator_large_text_top.png)

Logs and the hash audit are in `artifacts/screen01_polish/`, including
`analyze.txt`, `tests.txt`, `emulator_test.txt`, `emulator_run.txt`,
`change_audit.json`, `native_interaction_verification.json`, UI hierarchy dumps
and `runtime_logcat.txt`.
