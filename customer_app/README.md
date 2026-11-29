# Customer application — migrated Flutter frontend

The customer app runs the actual Flutter authentication screens copied from
`C:\Users\Tharun\WearNow-Development\frontend`. Their layouts, widgets,
typography, animations and form rules are retained. Both old projects are
read-only; WN_UI/React is not used as the authentication source.

Authentication is frontend-only. No SMS, OAuth, login, account creation, reset
email or password update is performed. Unavailable actions show explicit
preview feedback; the OTP modal never accepts a special verification code or
creates a session.

## Run

```powershell
flutter pub get
flutter emulators --launch WearNow_Pixel_8_API_36
flutter run -d emulator-5554
```

## Navigation

- `/login`: original `LoginScreen` (Welcome / method chooser).
- `/login/phone`: original Phone Login, followed by the original six-cell OTP modal.
- `/login/email`: original Email Login; Create one / Log in switches its registration state.
- `/login/reset-password`: original recovery input and a clearly labeled reset-link preview.
- `/set-new-password`: original new-password UI, accessible through the recovery preview.

The debug-only Home preview button opens `/home` with the original Flutter
bottom navigation. Home's search bar opens `/search` above the shell; Back
preserves Home's scroll position. Search reads the same local Home catalog.
Other bottom tabs remain unavailable. Release/profile builds cannot enter
these preview routes, and no authentication success redirect is fabricated.

Current migration reports: [Home](docs/HOME_SCREEN_MIGRATION.md),
[bottom navigation](docs/BOTTOM_NAVIGATION_MIGRATION.md), and
[Search](docs/SEARCH_SCREEN_MIGRATION.md). There is no full-page OTP route.
The existing Dart package and platform identifiers remain unchanged. The app name
uses `APP_NAME`; legal URLs remain configurable. Original fonts are bundled and
Google Fonts runtime fetching is disabled.

## Verification

```powershell
dart format lib test integration_test test_driver
flutter analyze
flutter test
flutter test integration_test/app_start_test.dart -d emulator-5554
flutter test integration_test/search_migration_test.dart -d emulator-5554
flutter drive --driver=test_driver/auth_migration_driver.dart --target=integration_test/auth_migration_flow_test.dart -d emulator-5554
```

The drive test saves native screenshots under `artifacts/auth_migration/emulator/`.
See [the migration report](docs/AUTH_SCREEN_MIGRATION_REPORT.md) for source paths,
backup verification, exact adaptations, visual comparisons and test results.
Earlier cleanup, recreated-screen and polish reports are historical records.
