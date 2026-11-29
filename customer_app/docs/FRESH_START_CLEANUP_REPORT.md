# Fresh frontend start — cleanup report

Date: 25 October 2026. Working project: `C:\Users\Tharun\customer_app`.

## Result

The previous customer UI has been removed from the active application. The
application has six Dart source files and one GoRouter route, `/`, displaying
only **Customer App** and **Frontend ready for new UI development**. This is a
technical placeholder; no product screen or final visual identity is approved.

## 1. Backup and recovery

Verified backup location:

```text
C:\Users\Tharun\customer_app_fresh_start_backup_20261025_162856_075
```

- `project/` is a recoverable copy of the complete pre-cleanup working project,
  including `.git`, tracked files, untracked work, relevant ignored source and
  configuration, IDE configuration, Android wrapper/local configuration,
  assets, tests, documentation and all three previous in-project backups.
- **1,583 files / 55,957,268 bytes** were copied. Every copied file was checked
  against its source using SHA-256 before cleanup. `file_manifest.json` records
  the paths, sizes and hashes; `verification.json` records successful verification.
- Only regenerable cache directories were excluded: `.dart_tool/`,
  `android/.gradle/`, `build/`, and `ios/Flutter/ephemeral/`. Their exact paths are
  recorded in `excluded_caches.txt`.
- The copied repository passed `git fsck --full` (exit 0). Existing dangling
  objects were reported, with no repository corruption. The backup and active
  repository retain HEAD `37111adceac21ae3d3a12ed68ce6d797b20f36d2`.
- The backup includes `git_status_before.txt`, a binary-capable working-tree
  diff, and the original Git index. No reset, checkout, commit, push, history
  rewrite or remote repository creation was performed.
- Before removing each original file from the active tree, its backup hash was
  checked again. Original subtrees were moved to `removed_from_active/` inside
  the external backup, preserving a second copy rather than destroying them.
  The destination was new and did not overwrite an existing backup.
- For recovery, copy `project/` to a separate empty directory, inspect its Git
  status, and run `flutter pub get` there. All original sources and history are
  available without resetting the cleaned working copy.

Neither `C:\Users\Tharun\WN_UI` nor
`C:\Users\Tharun\WearNow-Development` was modified. The only writes outside the
working project were the explicitly requested backup and normal SDK/emulator
operations.

## 2. Files removed and replaced

[FRESH_START_REMOVAL_MANIFEST.json](FRESH_START_REMOVAL_MANIFEST.json) is the
exhaustive list: **825 original file paths are absent**, including two license
files relocated within the project. Four original Dart paths were rewritten
(`main.dart`, app root, routes and theme); the original contents are backed up.

Removed implementations include all authentication/splash/login/OTP/password
screens, discovery/home/search/categories/nearby/store/product/wishlist/location
screens, cart/checkout/payment/orders/tracking screens, stylist/visual-search
screens, account/profile/addresses/notifications/settings/support screens,
placeholder feature pages, and their sheets, modals and navigation shells.
Both migrated authentication and the newer Login implementation were removed.

Also removed:

- Screen-specific models, generated model parts, controllers, providers,
  validation/formatting helpers, demo sessions, mock repositories, fake catalogs,
  customer records, simulated commerce and obsolete network adapters.
- Old route registries, aliases, authentication guards, five-tab shell,
  screen-picker toolbar and preview entry infrastructure.
- All 16 previous test files, three integration tests, two test drivers and
  three migration scripts. New tests exercise only the current foundation.
- Old screenshots and migration/login verification outputs from `artifacts/`
  and the five former preview screenshots in `docs/`.
- Google branding images, SVG icons, hero illustration, Google Sans font and
  unused Plus Jakarta Sans weights. Only the regular font used by the current
  application remains bundled.

## 3. Directories removed

The manifest lists **431 original directories no longer present**, including
their nested directories. Principal removals are `lib/legacy/`, `lib/features/`,
`lib/shared/`, old app config/router/widget subtrees, `lib/core/constants/`,
obsolete feature/migration tests, `test_driver/`, `scripts/`, former asset
branding/images/icons directories and the earlier `backups/` tree.

`lib/app/`, `lib/core/config/`, `lib/core/theme/`, `test/`, `integration_test/`
and `artifacts/fresh_start/` now contain only their new, purposeful contents.
No old source backup remains inside the active application.

## 4. Dependencies

Removed direct dependencies: `cupertino_icons`, `google_fonts`, `intl`, `dio`,
`flutter_svg`, `lucide_icons_flutter`, `freezed_annotation`, `json_annotation`.
Dependency resolution eliminated **37 lockfile packages**. `intl` remains only
as a required transitive dependency. No dependency was added or upgraded.

Retained: Flutter SDK, `go_router`, `flutter_riverpod`; development dependencies
`flutter_test`, `integration_test` and `flutter_lints`.

Font rendering uses the already bundled Plus Jakarta Sans file directly, with
system fallbacks. No runtime font download is needed. The generated native
plugin registry now contains only the Flutter integration-test plugin.

## 5. Files and configuration retained

- Git repository/history/index, `.gitignore`, `.metadata`, `pubspec.yaml` and
  regenerated `pubspec.lock`.
- All Android application/build configuration, application ID, namespace,
  manifest, activity, resources, Gradle wrapper and relevant local build files.
- iOS project configuration and platform sources/resources.
- Existing `analysis_options.yaml`, byte-for-byte unchanged from the backup;
  no analyzer rules were disabled or weakened.
- `AGENTS.md`, with a current-stage override documenting the owner's new scope;
  previous instructions remain as historical context.
- Existing architecture/design-system/reference-audit/migration documentation
  and source manifests, identified as historical in `README.md` and
  `docs/README.md`. Their old UI is not an active requirement.
- `assets/fonts/OFL.txt` and the regular Plus Jakarta Sans font.
  Original Google Sans and Lucide notices were relocated to `docs/licenses/`.

Platform hash comparison found only Flutter's automatically regenerated,
Git-ignored Android `GeneratedPluginRegistrant.java` changed. Hand-authored
Android/iOS configuration was preserved. The old Dart package and platform
identifiers remain for compatibility. The new UI uses a configurable neutral
name (`APP_NAME` Dart define; default `Customer App`).

## 6. Current structure

```text
lib/
  main.dart
  app/
    app.dart
    routes.dart
    development_start_screen.dart
  core/
    config/app_config.dart
    theme/app_theme.dart
assets/fonts/
  PlusJakartaSans-Regular.ttf
  OFL.txt
test/app_test.dart
integration_test/app_start_test.dart
android/                       preserved platform project
ios/                           preserved platform project
docs/                          reports, historical records, licenses
artifacts/fresh_start/          ignored local verification evidence
```

Feature modules, shared widgets and utilities will be added when the owner's
next screen requirements give them a purpose. There are no empty placeholder
modules, speculative repository interfaces or unused design-system classes.
Riverpod owns and disposes the GoRouter instance. There is no shell route,
authentication redirect or legacy alias. Unknown paths return to `/` through
one generic error handler.

## 7. Formatting and static analysis

- `dart format lib test integration_test`: passed.
- `dart format --output=none --set-exit-if-changed lib test integration_test`:
  **8 files, 0 changes**.
- `flutter pub get`: passed.
- `flutter analyze`: **No issues found**, exit 0.
- `git diff --check`: passed.

Logs: `artifacts/fresh_start/format.txt`, `format_check.txt`, `pub_get.txt`,
`analyze.txt`. `source_audit.json` confirms six app source files, no legacy
directory/references, preserved Git HEAD and unchanged analysis options.

## 8. Tests

`flutter test`: **14 passed**, exit 0.

Coverage includes the real `main()` entrypoint, main app widget, required text,
single initial route, absence of forms/buttons/bottom navigation, old and
unknown route rejection, and rendering without exceptions across four viewport
sizes (412×915, 320×480, 640×240, 240×160) at 1×, 2× and 3× text scale. The tests
assert that the requested text scale actually reaches the screen.

`flutter test integration_test/app_start_test.dart -d emulator-5554`:
**1 Android startup test passed**, exit 0. It checks the real application startup,
both required texts, a single scaffold, no forms/bottom navigation and no
rendering exception. Logs: `tests.txt` and `emulator_test.txt` in the evidence
directory.

## 9. Android build

`flutter build apk --debug`: **passed**, exit 0.

Output: `build/app/outputs/flutter-apk/app-debug.apk`.
Build log: `artifacts/fresh_start/build_apk.txt`.

## 10. Emulator verification

The named AVD `WearNow_Pixel_8_API_36` was launched and identified through ADB as
`emulator-5554`, Android API 36. The on-device integration test passed.

`flutter run --debug -d emulator-5554 --no-resident` completed successfully after
the integration test, rebuilding and installing the normal `lib/main.dart`
application. ADB confirmed `com.wearnow.wearnow_customer/.MainActivity` is the
foreground resumed activity. The app is left running on the emulator.

Visual inspection of [the captured screen](../artifacts/fresh_start/emulator_start.png)
and the UI hierarchy confirmed a neutral white screen containing only the two
required text labels, with no product UI, forms, buttons or bottom navigation.
The captured runtime log contains no Flutter errors, rendering exceptions or
Android fatal crashes. Source/dependency inspection confirms no Firebase,
database, payment, authentication, network or AI services initialize.

Evidence in `artifacts/fresh_start/`: `emulator_run.txt`, `emulator_start.png`,
`emulator_ui.xml`, `emulator_activity.txt`, `runtime_logcat.txt` and the passed
on-device test log. Unit routing tests confirm removed paths cannot open old
screens; the source audit confirms no legacy implementation is referenced.

## 11. Unresolved issues

No outstanding source, analyzer, test or Android build failures.

The installed toolchain emits non-blocking Gradle/Java native-access warnings;
the first build also reported an Android SDK XML-version tooling warning.
These did not prevent successful builds/tests. Dependency resolution reports
four newer incompatible transitive versions; dependency upgrades are outside
this cleanup and were not performed. iOS execution is not validated on this
Windows host; Android is the requested verification target.
