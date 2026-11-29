# WearNow V2 frontend migration report

Date: 25 October 2026. Destination: `C:\Users\Tharun\customer_app`.

## Result and counting method

The app now opens directly into the offline customer shell in debug builds. It retains the developed legacy UI, five tabs, search/filter sheets, variant selection, shared wishlist, separate store carts, single-store delivery/pickup checkout, payment preview, demo orders/tracking, stylist recommendations, visual search and account pages. The newer Login screen and all its original tests remain available.

Actual source inspection found **35 named screen/modal/filter-sheet/shell implementation classes**, deduplicated by source-relative path across the two legacy trees. **34 were migrated and tested**: 33 screen/modal/sheet classes plus the navigation shell. The remaining class is the older, live-auth-only V1 `AccountScreen`, superseded by the complete V2 `DemoAccountScreen`. The preserved current Login is additional destination work, outside that legacy count. Registration is a state of `EmailLoginScreen`; tracking and order details share `DemoOrderDetailsScreen`. These are supported surfaces, not extra invented screen classes.

The earlier inventory's 31 entities used different grouping and included placeholders. This report uses the inspected source classes in `legacy_screen_manifest.json`; shell wrappers and generic old preview-gallery scaffolds are not counted as additional customer features.

## Protection and source selection

- Initial Git status contained uncommitted Login, auth-widget, asset, test and routing work. No reset, checkout, commit or remote operation was performed.
- A recoverable file backup of the existing tracked and non-ignored untracked work was created at `backups/pre_migration_20261025/`, including `git_status.txt`. It is deliberately Git-ignored.
- `WearNow-Development/frontend`, `WearNow-Development/frontend-v2` and `WN_UI` remained read-only. No legacy package-manager or build commands were run, because they would write into those projects.
- `frontend-v2` is a complete Flutter project with platform folders, assets and tests. Its pubspec still depends on Firebase auth, Google sign-in, GPS/geocoding and backend networking. A wholesale project replacement would discard the newer Login and bring in unwanted service dependencies, so its developed feature code was traced and integrated into the destination instead.
- Direct comparison showed the V1/V2 auth screens, location screens, universal product card and validation/formatting utilities are identical. V2 Home, Search, Product Details and shell contain useful navigation additions. See `legacy_source_comparison.json` for the comparison.
- Existing Stage 1 customer-app stubs and repositories were compared and retained in place to protect prior work. They are inactive; the app uses one migrated router and one set of shared migrated commerce state. The full old cart layout is also preserved at `/legacy-cart`, with its checkout action connected to store selection.
- The newer Login keeps its original validation, dialogs, forms, layout and interactions. Only its brand copy and header now read the existing centralized `AppConstants.appName`; no legacy Login overwrote it. The existing auth test files are byte-for-byte unchanged from the backup.

## Screen-level provenance and verification

Source prefix **V2**: `C:\Users\Tharun\WearNow-Development\frontend-v2\lib\`.
Destination prefix: `C:\Users\Tharun\customer_app\lib\legacy\`.
The legacy cart source was copied from the identical V1 file under `WearNow-Development/frontend/lib/`. Full absolute source/destination paths and hashes for every transferred Dart file are in `legacy_source_manifest.json`.

| Implementation | Original path relative to V2 lib | New path relative to destination | Route / entry | Status |
|---|---|---|---|---|
| DemoAccountScreen | `core/preview/v2/account_screens.dart` | `lib/legacy/core/preview/v2/account_screens.dart` | /account | Migrated and tested |
| DemoProfileScreen | `core/preview/v2/account_screens.dart` | `lib/legacy/core/preview/v2/account_screens.dart` | /account/profile | Migrated and tested |
| DemoAddressesScreen | `core/preview/v2/account_screens.dart` | `lib/legacy/core/preview/v2/account_screens.dart` | /account/addresses | Migrated and tested |
| DemoNotificationsScreen | `core/preview/v2/account_screens.dart` | `lib/legacy/core/preview/v2/account_screens.dart` | /account/notifications | Migrated and tested |
| DemoSettingsScreen | `core/preview/v2/account_screens.dart` | `lib/legacy/core/preview/v2/account_screens.dart` | /account/settings | Migrated and tested |
| DemoSupportScreen | `core/preview/v2/account_screens.dart` | `lib/legacy/core/preview/v2/account_screens.dart` | /account/support | Migrated and tested |
| DemoCategoriesScreen | `core/preview/v2/browse_screens.dart` | `lib/legacy/core/preview/v2/browse_screens.dart` | /categories | Migrated and tested |
| DemoNearbyScreen | `core/preview/v2/browse_screens.dart` | `lib/legacy/core/preview/v2/browse_screens.dart` | /nearby-stores | Migrated and tested |
| DemoStoreScreen | `core/preview/v2/browse_screens.dart` | `lib/legacy/core/preview/v2/browse_screens.dart` | /store/:id | Migrated and tested |
| DemoWishlistScreen | `core/preview/v2/browse_screens.dart` | `lib/legacy/core/preview/v2/browse_screens.dart` | /wishlist | Migrated and tested |
| StoreCartsScreen | `core/preview/v2/commerce_screens.dart` | `lib/legacy/core/preview/v2/commerce_screens.dart` | /cart | Migrated and tested |
| DemoCheckoutScreen | `core/preview/v2/commerce_screens.dart` | `lib/legacy/core/preview/v2/commerce_screens.dart` | /checkout/:storeId | Migrated and tested |
| DemoPaymentScreen | `core/preview/v2/commerce_screens.dart` | `lib/legacy/core/preview/v2/commerce_screens.dart` | /payment/:storeId | Migrated and tested |
| DemoOrderSuccessScreen | `core/preview/v2/commerce_screens.dart` | `lib/legacy/core/preview/v2/commerce_screens.dart` | /order-success/:id | Migrated and tested |
| DemoOrdersScreen | `core/preview/v2/commerce_screens.dart` | `lib/legacy/core/preview/v2/commerce_screens.dart` | /orders | Migrated and tested |
| DemoOrderDetailsScreen | `core/preview/v2/commerce_screens.dart` | `lib/legacy/core/preview/v2/commerce_screens.dart` | /orders/:id; /order-tracking/:id | Migrated and tested |
| DemoOtpScreen | `core/preview/v2/otp_preview_screen.dart` | `lib/legacy/core/preview/v2/otp_preview_screen.dart` | /preview/otp; /otp | Migrated and tested |
| DemoStylistScreen | `core/preview/v2/stylist_screen.dart` | `lib/legacy/core/preview/v2/stylist_screen.dart` | /stylist | Migrated and tested |
| DemoVisualSearchScreen | `core/preview/v2/stylist_screen.dart` | `lib/legacy/core/preview/v2/stylist_screen.dart` | /visual-search | Migrated and tested |
| AccountScreen | `features/account/presentation/screens/account_screen.dart` | `Superseded by V2 account_screens.dart` | V2 Account hub replaces this live-only implementation | Not migrated; superseded (see below) |
| EmailLoginScreen | `features/auth/presentation/screens/email_login_screen.dart` | `lib/legacy/features/auth/presentation/screens/email_login_screen.dart` | /login/email (login and registration states) | Migrated and tested |
| LoginScreen | `features/auth/presentation/screens/login_screen.dart` | `lib/legacy/features/auth/presentation/screens/login_screen.dart` | /legacy-welcome | Migrated and tested |
| PhoneLoginScreen | `features/auth/presentation/screens/phone_login_screen.dart` | `lib/legacy/features/auth/presentation/screens/phone_login_screen.dart` | /login/phone | Migrated and tested |
| ResetPasswordScreen | `features/auth/presentation/screens/reset_password_screen.dart` | `lib/legacy/features/auth/presentation/screens/reset_password_screen.dart` | /login/reset-password | Migrated and tested |
| SetNewPasswordScreen | `features/auth/presentation/screens/set_new_password_screen.dart` | `lib/legacy/features/auth/presentation/screens/set_new_password_screen.dart` | /set-new-password | Migrated and tested |
| SplashScreen | `features/auth/presentation/screens/splash_screen.dart` | `lib/legacy/features/auth/presentation/screens/splash_screen.dart` | /preview/splash; /splash | Migrated and tested |
| OtpModal | `features/auth/presentation/widgets/otp_modal.dart` | `lib/legacy/features/auth/presentation/widgets/otp_modal.dart` | /login/phone -> Send OTP | Migrated and tested |
| CartScreen | `features/cart/presentation/screens/cart_screen.dart` | `lib/legacy/features/cart/presentation/screens/cart_screen.dart` | /legacy-cart | Migrated and tested |
| HomeScreen | `features/home/presentation/screens/home_screen.dart` | `lib/legacy/features/home/presentation/screens/home_screen.dart` | /home | Migrated and tested |
| MainScreen | `features/home/presentation/screens/main_screen.dart` | `lib/legacy/features/home/presentation/screens/main_screen.dart` | Persistent five-tab stateful shell | Migrated and tested |
| LocationSetupScreen | `features/location/presentation/screens/location_setup_screen.dart` | `lib/legacy/features/location/presentation/screens/location_setup_screen.dart` | /location-setup; /location | Migrated and tested |
| ManualLocationScreen | `features/location/presentation/screens/manual_location_screen.dart` | `lib/legacy/features/location/presentation/screens/manual_location_screen.dart` | /location-setup/manual | Migrated and tested |
| ProductDetailsScreen | `features/products/presentation/screens/product_details_screen.dart` | `lib/legacy/features/products/presentation/screens/product_details_screen.dart` | /product/:id | Migrated and tested |
| SearchScreen | `features/search/presentation/screens/search_screen.dart` | `lib/legacy/features/search/presentation/screens/search_screen.dart` | /search; /browse | Migrated and tested |
| SearchFilterSheet | `features/search/presentation/widgets/search_filter_sheet.dart` | `lib/legacy/features/search/presentation/widgets/search_filter_sheet.dart` | /search -> Filters | Migrated and tested |

All migrated route screens were rendered by automated widget tests and the Android route sweep. The modal OTP and filter sheet have direct interaction tests; registration is tested by switching form state. The shell has tab-selection, repeated-tab and back-navigation tests. Render verification is distinct from real service capability: auth, GPS, AI and transactions remain simulated or disabled.

## Supporting code and assets

**131 Dart source files** were transferred with their relative dependency graph into the isolated `lib/legacy` module, retaining feature-first structure. This avoids collisions with current Login and Stage 1 types while preserving future extraction into top-level feature folders.

Reused foundations include:

- Universal product/store cards, price and stock badges, search bars, home hero/category widgets, product gallery, size/color options, purchase bar, quantity/recovery controls, pressed/entrance/content/tab transitions and the purple/orange design tokens.
- `Money` and availability/commerce contracts; cart groups, item snapshots and variant identity; product/details/search/home/store/location/customer models; form validation and currency, discount and distance utilities.
- Riverpod Home/Search/Product Details controllers, shared wishlist and cart state, location/search controllers, `PreviewSession` and async generation/disposal checks.
- Abstract customer catalog/account/orders/stylist interfaces, local implementations, and the legacy parser-facing repository contracts. `LocalLocationRepository` and the auth form seam replace live platform/auth services.
- Existing required Freezed/JSON model parts. No code generation or backend configuration is needed to run the frontend.
- Bundled Plus Jakarta Sans weights, hero illustration, Google/heart SVGs and retained OFL/Lucide license files. Asset provenance and missing separate source-license metadata are recorded in `ASSET_PROVENANCE.md`.

## Packages

Added direct runtime dependencies: `dio ^5.11.1`, `flutter_svg ^2.3.0`, `lucide_icons_flutter ^3.1.21`, `freezed_annotation ^3.1.0`, `json_annotation ^4.12.0`. Added SDK `integration_test` as a development dependency. Existing Riverpod, GoRouter, Google Fonts, intl and Cupertino Icons remain.

Dio is used only to retain legacy response parsers through a local in-memory adapter. Its default provider fails closed; the selected demo adapter does not open a socket. Firebase, Google sign-in, geolocation, geocoding, payment gateways, dotenv, shared-preference persistence and AI client packages were not added. The resolved versions are in `pubspec.lock`.

## Navigation

One `GoRouter` owned/disposed by the migrated application mounts a `StatefulShellRoute` for `/home`, `/search`, `/stylist`, `/cart`, `/account`, preserving each branch and the legacy animated bottom navigation. The composition root is `lib/app/app.dart`; `lib/app/routes.dart` exports its screen registry. The router implementation remains with the migrated source in `lib/legacy/core/preview/v2/v2_preview_app.dart`.

The development registry contains **34 entries across 33 unique standalone routes** (Home appears twice for discovery). Supporting route patterns:

- Auth: `/legacy-welcome`, `/login`, `/login/phone`, `/login/email`, `/login/reset-password`, `/set-new-password`, `/preview/otp`, `/preview/splash`, `/splash`.
- Browse: `/browse`, `/categories`, `/nearby-stores`, `/store/:id`, `/product/:id`, `/wishlist`, `/location-setup`, `/location-setup/manual`.
- Commerce: `/legacy-cart`, `/checkout/:storeId`, `/payment/:storeId`, `/order-success/:id`, `/orders`, `/orders/:id`, `/order-tracking/:id`.
- Account: `/account/profile`, `/account/addresses`, `/account/notifications`, `/account/settings`, `/account/support`.
- Existing path aliases redirect `/otp`, `/location`, `/stores`, `/products`, `/order-history`, `/order/:id`, `/tracking/:id`, `/addresses`, `/notifications`, `/settings`, `/help` to canonical destinations. `/checkout` opens saved store carts so a store must be chosen; `/order-confirmation` goes to local orders when no order ID exists.

The development-only Screens menu provides access to every implemented standalone layout. Login has explicit OTP-layout, email/registration, reset and demo-entry actions. Exit resets cart, wishlist, chat, profile/address, search and order providers. A non-debug composition root shows a development notice with no demo-entry controls; the migrated router also rejects non-debug preview navigation. No preview operation creates an authenticated identity or token.

## Local behavior and commerce rules

- Six fictional catalog products and two fictional stores retain the legacy data shapes and selectable variants. All illustrations load from bundled assets; runtime font fetching is disabled.
- Search suggestions, query history, fashion groups, colors, size/store/price filters and sorting operate locally. Manual location search covers Chennai pilot neighborhoods; the location button resolves a clearly labeled sample location without requesting device permission.
- Shared hearts update the wishlist across Home, Search, store/product views. Multiple store carts are retained independently; quantity/variant/price validation uses the existing commerce contracts.
- Checkout accepts one store, uses integer minor-unit money, supports delivery/pickup and online-method/COD previews. Eligibility is supplied by the local order adapter (`codEligibleStoreIds`); both sample stores are eligible by default. Ineligible COD is disabled and rejected by the adapter without clearing the cart.
- Cart-version checks and an in-flight checkout lock prevent duplicate simulations. Failed saves preserve carts; successful placement clears only the chosen store. Pickup has no sample delivery fee. Sample delivery fees are estimates, not operational promises.
- Payment methods change local choice only. Orders can be viewed, advanced and cancelled locally. Tracking is a simulated status/timeline view, with separate pickup/delivery presentation; no rider coordinates or live maps are requested.
- Account edits, address changes, notification preferences and support requests stay in memory. No message is sent externally. Stylist replies and sample-image visual matches come from local repositories; recommended products open the same product details UI.
- Legacy auth forms preserve their validators and visual behavior. OTP feedback, email/registration, Google actions and password reset never verify, sign in, send SMS/email, create an account or change a password. The six-cell OTP dialog and its timer/resend behavior are retained.

## Validation and evidence

Commands executed in the destination:

```text
flutter pub get
dart format lib test integration_test
flutter analyze
flutter test
flutter test integration_test/migration_test.dart -d emulator-5554
flutter build apk --debug
```

- Static analysis: **No issues found**.
- Widget/domain tests: **80 passed**, including all original auth tests and migrated commerce/model/repository/filter/navigation tests.
- Layout matrix: every standalone registry route at **320x568, scale 1.0** and **360x740, scale 1.5**. Existing Login tests additionally cover landscape, keyboard insets and scale 2.0. Stylist keyboard and narrow checkout/profile cases are exercised.
- Android integration: **WearNow_Pixel_8_API_36**, device `emulator-5554`. The actual `main()` entry point launched, including the `WearNowApp` composition root; Home catalog contents were asserted. The test tapped all five tabs, checked Android-style back to Home, rendered all unique registry routes, created two store carts, placed one simulated order and verified the other cart remained, then opened tracking.
- Debug Android APK built successfully. The normal application was relaunched from lib/main.dart after integration verification and visually checked on Home; the emulator remains running for review. Screenshot: artifacts/migration/emulator_home.png.
- Evidence: `artifacts/migration_analyze.txt`, `artifacts/migration_tests.txt`, `artifacts/migration_emulator_tests.txt`, `artifacts/migration_format.txt`, `artifacts/migration_build.txt`, `artifacts/migration_run.txt`, `artifacts/migration/emulator_home.png` and `artifacts/migration/audit.json`.
- `scripts/audit_migration.py` checks captured legacy-source hashes and refreshes the machine-readable provenance. It writes only into the destination. No legacy source hash changed after copying.

The first reused widget-test harness stalled under the Android live binding before mounting a frame; it was replaced by a dedicated integration test using the real application root and device metrics. The final screenshot also exposed a redundant outer ProviderScope in main.dart that selected the fail-closed default repository. That scope was removed, and both launch regression tests now invoke main() itself and assert Home catalog content. The successful Android results above are from the corrected entry-point test, not inferred from a build.

## Status, limitations and remaining corrections

| Status | Count / scope |
|---|---|
| Migrated and tested | 34 named legacy UI implementations, including shell |
| Migrated but unverified | 0 within the named implementation inventory |
| Partially migrated | 0 required customer UI surfaces; live integrations are intentionally absent |
| Blocked required screens | 0 |
| Not migrated | 1 superseded V1 AccountScreen implementation |

The excluded V1 AccountScreen requires a real authenticated user and its main actions are live sign-out/account deletion. Creating a fake authenticated identity to render it would conflict with the frontend-only boundary. Its complete V2 replacement supplies the requested account hub and all account sub-screens; no requested customer surface is blocked by this exclusion.

Remaining product/UI work is separate from migration: replace fictional catalog/store records and the shared illustration when approved product assets exist; decide final branding; review copy/design one screen at a time; confirm publishing rights for legacy artwork; define operational COD/service-area/tax policies when a backend is designed. Existing Stage 1 duplicate stubs remain preserved but inactive and can be retired in a future cleanup after review. Light appearance is retained; no new dark-theme implementation is claimed.

Small robustness fixes preserve the layouts: flexible Home headers and hero CTA labels, expanded store-sort dropdown, scrollable location setup, responsive six-cell OTP spacing, and safe Riverpod repository reinitialization. No broad recoloring or replacement with generic screens was performed.

This verification establishes a navigable local frontend. It does not claim real authentication, SMS, inventory, payment settlement, order fulfillment, live rider tracking, GPS, image recognition or AI inference. No backend account, database, provider or remote Git repository was changed.
