# Original Flutter bottom navigation migration

Date: 25 October 2026. Destination: `C:\Users\Tharun\customer_app`.

## Source selection and checkpoint

Both Flutter projects were inspected. No React or WN_UI code was used.

The selected implementation is:

- `C:\Users\Tharun\WearNow-Development\frontend\lib\features\home\presentation\screens\main_screen.dart`: original `MainScreen`, `_CustomBottomNavBar`, `_TabButton`, `_Badge`, and `HomeBranchTransition`.
- `C:\Users\Tharun\WearNow-Development\frontend\lib\core\routing\app_router.dart`: original `StatefulShellRoute`, tab routes and branch navigators.
- `C:\Users\Tharun\WearNow-Development\frontend\test\features\home\presentation\screens\main_screen_test.dart`: animation, branch retention and reduced-motion behavior reference.
- `C:\Users\Tharun\WearNow-Development\frontend\lib\features\home\presentation\screens\home_screen.dart`: Home source associated with that shell. The previous Home migration report also identifies this source.

Also inspected:

- `C:\Users\Tharun\WearNow-Development\frontend-v2\lib\features\home\presentation\screens\main_screen.dart`
- `C:\Users\Tharun\WearNow-Development\frontend-v2\lib\core\routing\app_router.dart`
- `C:\Users\Tharun\WearNow-Development\frontend-v2\lib\features\home\presentation\screens\home_screen.dart`

The v2 shell retains the original tabs by default and additionally supports an alternate `v2Tabs` set: Home, Search, AI Stylist, Cart, Account. That alternate set was not substituted for the original frontend navigation associated with this Home migration.

Before editing, the current `lib`, tests, integration tests, docs, dependency files and project instructions were copied to `backups/pre_bottom_navigation_20261025/`, with Git status and SHA-256 hashes. The working tree already contained the preceding Home migration; those changes were preserved.

The selected source `main_screen.dart` SHA-256 is `23a59f1777baf2794147dc40bc979aaac1e8d0bebb4944c8dca864224648d437`. All original projects were accessed read-only.

## Destination files

| Destination | Responsibility |
| --- | --- |
| `lib/app/navigation/original_bottom_navigation_bar.dart` | Actual transferred visual widget, tab buttons, active indicator and badge code; renamed for reuse |
| `lib/app/navigation/home_branch_transition.dart` | Directly copied mounted-branch fade/translation transition |
| `lib/app/navigation/customer_tabs.dart` | Typed original tab labels, order, icons, routes and optional implemented branch indices |
| `lib/app/navigation/customer_navigation_shell.dart` | Fixed bar placement, viewport clearance, tab selection and unavailable-feature feedback |
| `lib/app/navigation/navigation_providers.dart` | Riverpod-owned Home scroll controller for the original reselect action |
| `lib/app/navigation/navigation_access.dart` | Build-mode access policy that denies the preview shell outside debug |
| `lib/app/routes.dart` | Existing GoRouter now wraps Home in a stateful shell |
| `test/app/bottom_navigation_test.dart` | Ten added navigation, animation, inset and access-policy tests |
| `test/features/home/presentation/screens/home_screen_test.dart` | Existing debug-entry test retains its assertions; advances a bounded transition instead of waiting for the repeating ring to settle |

No auth feature files, Home feature files, repository implementations, dependency versions or backend configuration were changed. The detailed checkpoint comparison is `artifacts/bottom_navigation/change_audit.json`.

## Original navigation structure

| Order | Label | Original Lucide icon | Route integration point | Current behavior |
| --- | --- | --- | --- | --- |
| 1 | Home | `home` | `/home` | Implemented, selected, scrolls to top on reselect |
| 2 | Categories | `layoutGrid` | `/categories` | Development notice; remains on Home |
| 3 | Stylist AI | `sparkles` | `/stylist` | Development notice; remains on Home |
| 4 | Orders | `shoppingBag` | `/orders` | Development notice; remains on Home |
| 5 | Account | `user` | `/account` | Development notice; remains on Home |

There are no invented Search or Cart tabs. Only the Home branch is currently registered. Unimplemented tab entries have a null branch index and do not create routes, push placeholder pages, change the selected tab, or fabricate content.

When a feature is migrated, register its `StatefulShellBranch` in the existing router and assign its branch index in `customer_tabs.dart`. GoRouter owns each mounted branch navigator; the copied `HomeBranchTransition` keeps branches mounted, ignores inactive input and semantics, and disables inactive tickers. No second router or state-management system was introduced.

## Design fidelity

The bar widget was extracted from the actual source file, rather than recreated from a screenshot. Original visual constants and animation code remain in that reusable widget:

- White capsule, 70 logical pixels high, radius 28, `#F1F5F9` border.
- Side insets 14; bottom position is the Android safe-area inset plus 12.
- Original shadow: slate at 10% opacity, blur 24, offset `(0, 8)`.
- Original inactive Lucide icons at size 20 and `#64748B`.
- Original selected icon at size 20 in `#5B21B6`, using the same icon glyph as the corresponding inactive tab.
- Original 40px white active circle with a purple/violet/orange sweep-gradient ring and purple shadow. Its label fades out, as in the source.
- Original 11px Plus Jakarta Sans labels, weight 400, line height 1.2, tracking -0.11.
- Ring rotates continuously over four seconds; the active indicator moves over 320ms with `easeOutCubic`.
- Icon pop/fade lasts 180ms; press scale is 0.97 over 160ms; reduced-motion behavior is retained.
- Optional Orders badge keeps its original 15px orange circle, white border, count typography and shadows. The source had a fixed zero count; the extracted widget accepts a count with default zero. No production order data or order provider was fabricated.
- Copied branch fade is 220ms with an 8px vertical translation.

## Necessary integration adaptations

1. Split the source file into a reusable visual bar, tab configuration and app shell. Convert its dynamic tab maps into typed immutable entries; preserve their exact values.
2. Connect Home to the existing GoRouter through `StatefulShellRoute`. Keep the existing debug-only Login entry button and all auth route builders unchanged.
3. Reserve a viewport below Home at the shell boundary: safe inset + 12px bottom gap + 70px bar + 12px content gap. The bar stays fixed and Home scrolls in its own viewport above it. This intentionally avoids the original shell's content overlay, without changing Home's widget tree, internal layout or existing 96px trailing spacer.
4. Supply Home's existing vertical scroll view with a `PrimaryScrollController` from Riverpod. Reselecting Home performs the original 300ms `easeOut` scroll to top. Because Home is currently its branch root, reselect preserves the debug Login route underneath it instead of replacing the root stack.
5. Unimplemented taps show `<tab>: Screen not implemented yet` only in debug, above the bar. They preserve Home's state and scroll position.
6. Add nonvisual semantics for tab names, button roles, selected state and accessibility activation. This also keeps the original hidden selected label understandable to assistive technology.
7. Fail closed for every shopping tab path and its descendants outside debug. This build-mode rule is not an authentication session. With no real authentication integration, release/profile cannot enter the shell, including by a direct `/home` link. Unknown unimplemented paths continue returning to Login.

## Tests and validation

- `dart format lib/app test/app/bottom_navigation_test.dart test/features/home/presentation/screens/home_screen_test.dart`.
- `flutter analyze`: **No issues found**.
- `flutter test`: **123 passed, 0 failed**. The previous 113 tests remain; ten navigation tests were added. Only one existing test's animation-settling mechanism changed, without removing assertions.
- Original order and icons; Home selection and accessible activation; optional badge; indicator movement; continuous ring and reduced motion.
- Unimplemented tabs retain route, selected state, Home instance, bar instance and scroll offset.
- Home reselect scrolls to top; returning to Login removes the shell; auth repository still has no current user.
- Exact bar position and stable bounds during scrolling at 412×915, 320×568 and 915×412; text scales 1.0 and 1.5; simulated Android bottom insets 24 and 48.
- Home viewport ends at least 12px above the bar, so visible content cannot be covered by it.
- Release/profile policy tests reject all original tab paths and nested paths while allowing auth paths.

Logs: `artifacts/bottom_navigation/tests.txt`, `navigation_tests.txt`, `analyze.txt`, and `emulator_launch.txt`.

### Known inherited large-text limitation

An exploratory 320px-wide, 2×-text check exposed existing Home section-header overflow and approximately 1px of vertical overflow in the original fixed-height nav labels. These were not redesigned or silently scaled down during this fidelity migration. Verified passing full-shell layouts cover scales 1.0–1.5. A separately approved accessibility/layout task should address larger scaling while reviewing the original design. A release APK was not installed for this task; the non-debug boundary was verified through the shared routing-policy tests and source inspection.

## Android emulator verification

Target: `WearNow_Pixel_8_API_36`, device `emulator-5554`, Android 16/API 36. Build uses the existing `lib/main.dart` in debug mode. No emulator reset or application-data clearing is required.

Live verification completed successfully:

- Login/Welcome opens with its existing design and no navigation shell.
- The unchanged debug preview button enters Home with the original bar and selected Home ring.
- Header, search bar, banner, categories, store cards and product images render. Remote preview images briefly show their existing loading states, then load.
- Home scrolls while the bar stays fixed above Android's gesture area. The last visible content stays inside the reserved Home viewport.
- Categories, Stylist AI, Orders and Account each show the correct development notice, keep Home selected and do not navigate away.
- Reselecting Home returns its scroll position to the top.
- Android system Back returns to Login and removes the shell; re-entering Home restores the bar.
- The application is left running on Home for visual review. Runtime log inspection found no Flutter exception, RenderFlex overflow or fatal-exception markers at the emulator's normal text scale.

Full-screen 1080×2400 captures:

- [Home and original bottom navigation](screenshots/bottom_navigation_home.png)
- [Scrolled product cards and fixed bottom navigation](screenshots/bottom_navigation_products.png)

Additional verification captures are under `artifacts/bottom_navigation/`: `login.png`, `categories_notice.png`, `stylist_notice.png`, `orders_notice.png`, `account_notice.png`, `home_reselected.png`, and `back_to_login.png`. Runtime output is `emulator_runtime.txt`.

The launch succeeded. Gradle emitted Java native-access warnings and an Android SDK XML-version tooling warning; neither blocked the build or app launch. No dependency upgrades, backend integration, auth changes or source-project edits were made to address these warnings.

## Safe next steps

Review the transferred bar before migrating another feature. Add one verified feature branch at a time, use its existing original Flutter screen, retain state through the current shell, and connect real authentication only in its dedicated integration stage. Unavailable tabs intentionally remain unavailable.
