# Direct Flutter authentication migration

Date: 25 October 2026. Destination: `C:\Users\Tharun\customer_app`.

## Result

The actual five Flutter authentication screen files, eleven required auth
widgets, shared entrance transition, original SVG Google icon and original
bundled fonts were copied from `C:\Users\Tharun\WearNow-Development\frontend`.
They now run under the destination's existing Riverpod and GoRouter architecture.
No WN_UI/React implementation was used. There is no `lib/legacy` implementation.

The original welcome, phone, email/registration, recovery and new-password
layouts are active. OTP is the original six-cell **modal**, not a route or page.
All service operations remain unavailable and clearly identified as frontend
previews. No successful authentication, account creation, SMS/email delivery,
OTP verification or password update is simulated.

## Protection and provenance

Before replacement, a new verified snapshot was created at:

```text
C:\Users\Tharun\customer_app\artifacts\auth_migration\before_20261025_175207_368
```

Its `project/` directory contains **141 files**, including current source,
assets, tests, instructions, documentation and relevant platform/configuration
files. Each file was checked with SHA-256 after copying. `file_manifest.json`,
`verification.json`, `git_status.txt` and `working_tree.patch` record the original
state. Regenerable caches, `.git` and previous artifact archives were excluded;
the existing Git repository/history remains untouched. Earlier artifacts were
left intact outside the active source tree.

Git HEAD remains `837d4a40bc1ba913ab90c516d77e6edb6a29f236`. No reset, checkout,
commit, push or remote-repository creation was performed. Existing uncommitted
Phone Login work and all existing tests were preserved before replacement.

[AUTH_SCREEN_SOURCE_MANIFEST.json](AUTH_SCREEN_SOURCE_MANIFEST.json) records the
24 transferred source/asset files, absolute source/destination paths and both
hashes. Rechecking confirmed all 24 source files remain unchanged. Both old
projects were treated as read-only; no build, package installation or formatting
command ran inside them. Raw source snapshots and integration scripts are kept
under `artifacts/auth_migration/`.

## Source-to-destination screen inventory

For this table, **S** is
`C:\Users\Tharun\WearNow-Development\frontend\lib\features\auth\presentation\`
and **D** is `C:\Users\Tharun\customer_app\lib\features\auth\presentation\`.
The complete absolute paths also appear in the source manifest.

| Surface | Actual original source | Destination | Navigation |
|---|---|---|---|
| Welcome / method chooser | S `screens/login_screen.dart` | D `screens/login_screen.dart` | `/login` |
| Phone Login | S `screens/phone_login_screen.dart` | D `screens/phone_login_screen.dart` | `/login/phone` |
| OTP verification UI | S `widgets/otp_modal.dart` | D `widgets/otp_modal.dart` | Dialog above Phone Login |
| Email Login | S `screens/email_login_screen.dart` | D `screens/email_login_screen.dart` | `/login/email` |
| Registration | State in the same original `EmailLoginScreen` | State in the same migrated file | Create one / Log in |
| Recovery input / link layout | S `screens/reset_password_screen.dart` | D `screens/reset_password_screen.dart` | `/login/reset-password` |
| New-password UI | S `screens/set_new_password_screen.dart` | D `screens/set_new_password_screen.dart` | `/set-new-password` |

The actual source inventory was inspected. `splash_screen.dart` and the unused
`auth_method_switcher.dart` were not needed for the requested auth journey and
were not added. No shopping screen was created.

## Shared dependencies transferred and reconciled

Copied directly into `lib/features/auth/presentation/widgets/`:

```text
app_mark.dart                 auth_header.dart
primary_auth_button.dart      social_auth_button.dart
auth_divider.dart             legal_text.dart
animated_text_link.dart       phone_field.dart
auth_text_field.dart          password_field.dart
otp_modal.dart
```

The source's `lib/core/widgets/entrance_transition.dart` was integrated at the
existing `lib/shared/widgets/entrance_transition.dart` location. Imports were
updated rather than retaining duplicate shared widget trees.

- Added `google_fonts: 8.2.1` and `flutter_svg: 2.3.0`, the exact resolved versions
  in the old Flutter project's lockfile. Flutter, Riverpod and GoRouter remain
  the destination's existing versions. Only required UI dependencies were added.
- Copied `assets/icons/google_logo.svg` and all five Plus Jakarta Sans weights
  (400/500/600/700/800), with the original `OFL.txt`. Registered them in pubspec.
- Google Fonts runtime fetching is disabled in the app and test bootstrap.
  Typography loads from the copied assets; no font download is needed at runtime.
- Reused the centralized `AppColors`: authentication color values match the
  original source. Restored the source's Material theme configuration and fonts.
- Kept configurable app name/legal URLs. `LoginScreen` also retains optional
  `appName` and `brandIcon` parameters without changing its default appearance.
- Removed the superseded `login_welcome_screen.dart`, custom-painted Google
  logo and unused recreated typography class after preserving them in the
  snapshot. The original source class is now `LoginScreen`.
- Applied Dart formatting and eleven brace-only lint fixes to copied/adapted
  code. These do not change layouts or behavior.

## Per-screen integration and verification

### Login / Welcome

Copied `login_screen.dart` and its original AppMark, header, primary/social
buttons, divider, legal paragraph and animation dependencies. The original
32/40/24 dp spacing, gradient, text styles, **Continue with Mobile** copy,
unadorned primary action, SVG Google icon and 100–800 ms entrance delays are
preserved. The previous orange mark dot, phone icon and polish-specific layout
changes are superseded by the original Flutter design.

Only shared imports, pure auth-state names, current-route preview notices and
optional nonvisual branding configuration were adapted. Google calls the
existing repository contract and displays the preview-only notice. Mobile and
Email retain the original local navigation and redirect query forwarding.

Validation: 18 targeted welcome tests passed; controlled source comparison has
zero differing pixels. Pixel 8 captures: `01_login.png`, `15_google_unavailable.png`.

### Phone Login

Copied the original screen, `PhoneField` wrapper and `AuthTextField`. Original
autofocus, India prefix, digit-only input, labels, focus/error borders, spacing,
blur validation and disabled Send OTP behavior remain. The exact original
10-digit / leading 6–9 rule was extracted to the pure `AuthValidators` utility.
The earlier country-code normalization, length-capping and inline clear affordance
were intentionally replaced by the original field behavior.

The original service invocation now reaches the existing disconnected repository.
Its unsupported result opens `AuthOtpPreview`, a **local view state** containing
the entered phone number, with no verification identifier or delivery claim.
Added a nonvisual Back to welcome tooltip. The original modal/current-route guard
prevents a resend from opening duplicate dialogs.

Validation: 21 targeted Phone tests passed, including validation, back navigation,
keyboard insets and compact/landscape layouts. Controlled source pixels match.
Pixel 8 captures: `02_phone_keyboard.png`, `03_phone_valid.png`.

### OTP modal

Copied the actual `otp_modal.dart`: original dialog/card shape, 330 dp maximum
width, masking, six animated cells, hidden numeric input, 30-second resend
countdown, edit link, inline error area and Verify OTP action are retained.

Firebase challenge storage, verified-session dismissal and backend-bootstrap
retry logic were removed from presentation. There is no fabricated verification
ID or accepted special OTP. Any six entered digits can invoke the disconnected
contract, which always reports verification unavailable. Edit closes only the
dialog; resend keeps one modal and resets the local countdown.

Necessary UI differences:

- Replaced “We sent…” with **“Frontend preview: no SMS was sent to…”**.
- Verify can show the unavailable-service message without requiring a fabricated
  challenge identifier. It never dismisses as an authentication success.
- Added a width fallback for the six cells on narrow devices. The source
  overflowed by 16 px at 320 dp; normal Pixel 8 cell dimensions/positions remain
  identical. The dialog remains scrollable with keyboard/short viewports.

Validation: flow tests cover arbitrary digits, unavailable verification, resend,
single-dialog behavior and editing; 320×480 and 412×915 layouts pass at 1×/2×.
The controlled comparison confirms all six original 40×50 dp cell rectangles
at Pixel 8 size. Pixel 8 captures: `04_otp_modal.png`, `05_otp_unavailable.png`.

### Email Login and registration

Copied the full original `email_login_screen.dart`, `AuthTextField`,
`PasswordField`, header, links, legal footer and button dependencies. Kept the
original login/registration state switch, full-name insertion, title transitions,
password visibility toggle, errors, disabled actions, spacing and timing.
There is no newly invented registration screen or route.

The original email regex, required password and required signup name checks are
now pure functions in `domain/validators/auth_validators.dart`. No new password
strength policy was introduced. Sign-in/signup use the current contract and
show explicit unavailable messages; they cannot create a user/session. Existing
service-error presentation remains separate from preview notices.

Navigation through Create one, Log in, Forgot password and Back works. Both
initial email and registration layouts have zero differing pixels in the
controlled source render. Tests cover invalid email, visibility, signup toggle,
disabled/valid forms and unavailable actions. Pixel 8 captures:
`06_email_login.png` through `10_registration_unavailable.png`.

### Reset Password

Copied the original reset input and email-link layout, with its field, icon,
masking, buttons and transitions. The original email validator was extracted
without changing its rule or messages. Forgot password / Back navigation remains.

The service-dependent sent layout is entered only as `AuthPasswordResetPreview`.
Its title/copy explicitly state that **no email was sent**. The original Open
email button now reads **Preview new password**, opening the original new-password
form locally. Resend remains unavailable. This is necessary to inspect the
complete UI without claiming email delivery or inventing a reset token.

Validation: recovery flow and responsive tests pass; the initial recovery layout
has zero differing pixels against the source. Pixel 8 captures:
`11_reset_password.png`, `12_reset_link_preview.png`.

### Set New Password

Copied the original screen, both PasswordFields, matching validation, visibility
toggles, Update action, Back link and original success-layout implementation.
Only pure state names/imports, extracted validation and preview notices changed.
The code parameter is optional at routing level; no reset token is invented.

Submitting matching passwords shows **password updates are unavailable**. The
preview controller never emits the reserved completion state, so the source's
Password updated layout cannot falsely appear. Back returns to Email Login.

Validation: matching/disabled form checks, unavailable-update and back-navigation
tests pass; the initial form has zero differing pixels in the controlled render.
Pixel 8 captures: `13_new_password.png`, `14_password_update_unavailable.png`.

## Service isolation and necessary shared differences

The existing `AuthRepository`, `AuthUser`, pure auth state and
`PreviewAuthRepository` remain the boundary. All controller operations go through
that interface and handle unsupported operations. Tests confirm that no
`AuthAuthenticated` or password-reset completion state is emitted, and the
repository's current user remains null. No source Firebase repository, backend
bootstrap, HTTP adapter, API configuration, database, secret or production
session was transferred. No Firebase/Supabase/auth SDK is a dependency.

Legal link layout/styles are the original inline spans. Their external browser
actions use the existing local preview dialogs because legal navigation is not
connected; no URL-launcher dependency was added. Keyboard/link semantics and
cancelled-press handling are retained without changing the inline geometry.
The normal source entrance/press timings are unchanged; reduced-motion display
is immediate and pending entrance timers are cancelled/disposed safely.

The earlier 48 dp legal-button row, underlines, expanded-button behavior and
other recreated/polished visual choices were not retained where they differ
from the explicitly requested source UI. Original useful tests remain, with
expectations updated for these intentional replacements. Their untouched
pre-migration versions are recoverable in the snapshot.

## Visual comparison evidence and limits

A temporary renderer under `.dart_tool/auth_source_reference/` uses copied
original Flutter presentation files and original theme, with render-only pure
service/type adapters. It does not initialize the old app or emit successful
auth/delivery states. The original project was never run or modified.

At **412×915, 1× text scale**, with identical safe-area padding, loaded original
font weights/Material icons and settled motion:

| View | Different pixels / 376,980 |
|---|---:|
| Welcome | 0 |
| Phone Login | 0 |
| Email Login | 0 |
| Registration | 0 |
| Reset input | 0 |
| New-password input | 0 |
| OTP dialog | 1,788 — expected preview-copy change; six cell rectangles identical |

Reference and destination PNGs plus geometry/metrics are stored in
`artifacts/auth_migration/fidelity/`. The comparison harness is
`artifacts/auth_migration/reference_fidelity_test.dart`. Seven comparison checks
passed. This measures these controlled frames; it is not a blanket pixel-identity
claim across all OS versions, text scales, keyboards or service-dependent states.
The native Pixel 8 screenshots were separately inspected across the full flow.

Review examples: [source Welcome](../artifacts/auth_migration/fidelity/login_source.png),
[migrated Welcome](../artifacts/auth_migration/fidelity/login_destination.png),
[native Pixel 8 Welcome](../artifacts/auth_migration/emulator/01_login.png),
[native OTP modal](../artifacts/auth_migration/emulator/04_otp_modal.png),
[native registration](../artifacts/auth_migration/emulator/09_registration.png),
[native new-password form](../artifacts/auth_migration/emulator/13_new_password.png).

## Tests and emulator results

- Formatting passed for all active Dart source, unit/widget tests, integration
  tests and the screenshot driver.
- `flutter analyze`: **No issues found**, exit 0. No active lint rule was disabled.
  `artifacts/**` is excluded because it contains recoverable old-source snapshots
  and generated verification evidence, not active application code; `lib/`,
  `test/`, `integration_test/` and `test_driver/` remain analyzed.
- `flutter test`: **90 tests passed**, exit 0. Existing validator tests were
  preserved; screen/navigation tests were adapted to the actual source naming,
  copy, field behavior and modal flow. Added 21 migration/service/layout checks.
- Existing native startup/Phone tests: **2 passed** on `emulator-5554`.
- Full on-device authentication journey: **passed** via the screenshot driver.
  It checks welcome → phone → OTP, edit/back, email validation/login, registration,
  recovery preview → new-password form, and Google preview. Captured **16 native
  Flutter screenshots** and asserted no authenticated user/session.
- Both integration runs and the normal debug launch built/installed the Android
  APK successfully on **WearNow_Pixel_8_API_36**, Android API 36.
- Native screenshots were visually reviewed. No Flutter rendering exception or
  Android fatal crash was found. The emulator logs include non-blocking
  Gradle/Java native-access and debug/emulator frame-timing warnings; no release
  performance claim is made.

Commands and complete logs are under `artifacts/auth_migration/`:

```powershell
dart format lib test integration_test test_driver
flutter analyze
flutter test
flutter test artifacts/auth_migration/reference_fidelity_test.dart
flutter test integration_test/app_start_test.dart -d emulator-5554
flutter drive --driver=test_driver/auth_migration_driver.dart --target=integration_test/auth_migration_flow_test.dart -d emulator-5554
flutter run --debug -d emulator-5554 --no-resident
```

The normal `lib/main.dart` app is left on the migrated Welcome screen. No known
unresolved migration failures remain. Backend authentication remains deliberately
unavailable. Existing package/platform identifiers and Git history are retained.
