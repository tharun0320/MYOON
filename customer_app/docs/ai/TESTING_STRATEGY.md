# Testing strategy
[pubspec](../../pubspec.yaml) supplies flutter_test and integration_test; flutter_lints drives analysis. Tests use repository/provider overrides for loading, error, missing records and preview boundaries.

| Type | Current examples |
|---|---|
| Navigation/shell | [bottom navigation](../../test/app/bottom_navigation_test.dart), auth route/access checks |
| Shared Money/catalog | [catalog tests](../../test/features/products/catalog_product_details_test.dart), Cart/Checkout domain suites |
| State/repositories | test/features/search, products, nearby_products, nearby_stores, wishlist, cart, orders |
| Commerce | test/features/cart and checkout validate per-store selections, charges, unknown values and integer totals |
| Screen/layout | account, orders, product/store screens test narrow layouts, text scaling and empty/error states |
| Android | [Account journey](../../integration_test/account_test.dart) plus matching [driver](../../test_driver/account_driver.dart); other feature pairs in those directories |
| Visual | Saved screenshots and manual source comparison; no automated golden-image suite found |

## Commands (PowerShell at project root)
```powershell
& C:/src/flutter/bin/dart.bat format lib test integration_test test_driver
& C:/src/flutter/bin/flutter.bat analyze
& C:/src/flutter/bin/flutter.bat test
& C:/Users/Tharun/AppData/Local/Android/Sdk/platform-tools/adb.exe devices
& C:/src/flutter/bin/flutter.bat drive --driver=test_driver/account_driver.dart --target=integration_test/account_test.dart -d emulator-5554
```
For read-only formatting validation use `dart format --output=none --set-exit-if-changed lib test integration_test test_driver`. Use the relevant driver/target pair, not Account for every feature. Avoid concurrent Flutter builds/device journeys.

AVD: WearNow_Pixel_8_API_36; emulator-5554 is the expected identifier only when actually connected. Inspect devices before launching. If needed use the existing start_emulator.bat or Android tooling, with background helpers hidden on Windows. A stale snapshot previously needed a cold boot; do not wipe AVD user data as a routine fix.

## Evidence and limits
Record command, date, working tree/scope, result and log path. A prior agent report is not a fresh execution. Current full-suite baseline was 463 after Account; check [handoff](HANDOFF.md) for this task's executed results.

Do not hide failing tests or silently lower text scaling. Diagnose whether a failure belongs to the change or baseline. Isolate feature content if a locked shell limitation prevents its larger-scale test; disclose both scopes. Existing full-shell tests cover up to 1.5×; Account content independently covers up to 3×.

Handle unavailable SDK/device explicitly. Do not claim Android verification from widget tests. Integration screenshots are under docs/screenshots; verify files exist. A long-running nav animation may require bounded pump calls instead of pumpAndSettle. Catalog operations with real delay in widget fake time may require tester.runAsync, as in the existing Orders/Account tests.

Docs-only checks: `./scripts/ai/Test-AiSystem.ps1`. Application tests are not a substitute for skill/frontmatter/link validation.
