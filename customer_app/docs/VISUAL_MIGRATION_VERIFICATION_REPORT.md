# Customer app visual migration verification

Verified: 25 October 2026. Workspace: `C:\Users\Tharun\customer_app`.
Device: **WearNow_Pixel_8_API_36**, `emulator-5554`, 1080×2400 native captures.

## Outcome

All requested shopping screens use the actual transferred Flutter implementations. No screen was replaced or redesigned in this verification pass. Home, Search/Filters, Product Details, Categories, Nearby Stores, Store Catalog, Wishlist, Cart, Checkout, Orders, AI Stylist and Account were opened on Android; screenshots include empty and populated commerce states.

The only application-code change in this pass is `overridePlatformDefaultLocation: kDebugMode` on the existing GoRouter. `main.dart` already calls `WearNowApp` directly, and its debug composition root already selects `/home` with local preview providers. The new setting ensures a platform-supplied `/login` path cannot override that explicit debug launch. Login remains available through **Screens → Login**, and deliberate in-app navigation to Login still works. An already-running activity can legitimately remain on Login after preview inspection; it is not forced away while inspecting that screen.

The non-debug app remains guarded by its development-notice branch, and the migrated router rejects non-debug preview routes. No production authentication is implemented or bypassed. The local demo intent is not an authenticated identity; Android verification confirmed `authSessionSourceProvider.current == null`.

The normal debug application is relaunched after the automated checks and left on Home. The final normal-launch screenshot is recorded separately from test captures.

## Verified implementations

Every destination below is under `C:\Users\Tharun\customer_app\lib\legacy\`. Each relative source file corresponds to the original `WearNow-Development/frontend-v2/lib/` file; the older `frontend` tree was also compared where the same screen exists. Inactive Stage 1 scaffold files remain preserved outside this migrated module but are not selected by the active router.

| Surface | Route / entry | Actual class | Migrated source file | Screenshot | Fidelity finding |
|---|---|---|---|---|---|
| Home | `/home` | `HomeScreen` | `features/home/presentation/screens/home_screen.dart` | [01_home.png](../artifacts/visual_verification/screenshots/01_home.png) | Header/hero layout retained; flexible title/CTA and demo imagery differ. |
| Search | `/search` | `SearchScreen` | `features/search/presentation/screens/search_screen.dart` | [03_search_results.png](../artifacts/visual_verification/screenshots/03_search_results.png) | Screen code matches V2 after formatting; local results and preview shell differ from older screenshots. |
| Filters | `Search → Filters` | `SearchFilterSheet` | `features/search/presentation/widgets/search_filter_sheet.dart` | [04_search_filters.png](../artifacts/visual_verification/screenshots/04_search_filters.png) | Code matches V2; includes V2 color filter and local price range. |
| Product Details | `/product/:id` | `ProductDetailsScreen` | `features/products/presentation/screens/product_details_screen.dart` | [14_product_options.png](../artifacts/visual_verification/screenshots/14_product_options.png) | Screen/options/purchase bar retained. Image provider changed to local artwork; loading placeholder observed in initial PDP capture. |
| Categories | `/categories` | `DemoCategoriesScreen` | `core/preview/v2/browse_screens.dart` | [10_categories.png](../artifacts/visual_verification/screenshots/10_categories.png) | Existing V2 category panels retained. |
| Nearby Stores | `/nearby-stores` | `DemoNearbyScreen` | `core/preview/v2/browse_screens.dart` | [11_nearby_stores.png](../artifacts/visual_verification/screenshots/11_nearby_stores.png) | Existing V2 list/map-preview controls and StoreCard retained; fictional store data/artwork. |
| Store Catalog | `/store/:id` | `DemoStoreScreen` | `core/preview/v2/browse_screens.dart` | [12_store_catalog.png](../artifacts/visual_verification/screenshots/12_store_catalog.png) | V2 layout retained; sort dropdown expanded during migration for narrow widths. |
| Wishlist | `/wishlist` | `DemoWishlistScreen` | `core/preview/v2/browse_screens.dart` | [15_wishlist.png](../artifacts/visual_verification/screenshots/15_wishlist.png) | Existing V2 view and shared original ProductCard retained. |
| Cart | `/cart` | `StoreCartsScreen` | `core/preview/v2/commerce_screens.dart` | [16_cart_tab_populated.png](../artifacts/visual_verification/screenshots/16_cart_tab_populated.png) | Existing V2 store-separated layout retained; older detailed CartScreen remains at /legacy-cart. |
| Checkout | `/checkout/:storeId` | `DemoCheckoutScreen` | `core/preview/v2/commerce_screens.dart` | [17_checkout.png](../artifacts/visual_verification/screenshots/17_checkout.png) | Existing delivery/pickup, summary and payment UI retained; COD eligibility wiring added during migration. |
| Orders | `/orders` | `DemoOrdersScreen` | `core/preview/v2/commerce_screens.dart` | [19_orders.png](../artifacts/visual_verification/screenshots/19_orders.png) | Existing V2 order panels retained; local sample orders. |
| AI Stylist | `/stylist` | `DemoStylistScreen` | `core/preview/v2/stylist_screen.dart` | [05_stylist_tab.png](../artifacts/visual_verification/screenshots/05_stylist_tab.png) | Same V2 code after formatting; local conversation behavior retained. |
| Account | `/account` | `DemoAccountScreen` | `core/preview/v2/account_screens.dart` | [07_account_tab.png](../artifacts/visual_verification/screenshots/07_account_tab.png) | Existing V2 hub retained; centralized brand wording only, no real identity. |

Additional captured implementations: payment preview, order tracking, preserved newer Login and standalone legacy V2 OTP preview. The existing six-cell OTP dialog remains in the phone-login journey and its original interaction tests pass. `/preview/otp` is the pre-existing single-field V2 preview, not the six-cell dialog; neither design was changed in this pass.

## Source and screenshot comparison

Read-only inspection compared **25 representative Dart files**: **16 match after ignoring comments, whitespace and formatting commas**; nine contain known migration adaptations. All selected files exist. Every bundled source font/icon/hero asset compared byte-for-byte with its legacy counterpart matches. Captured hashes for all 131 transferred source files still match the original read-only source files.

Evidence:

- `artifacts/visual_verification/source_comparison.json`: absolute original/destination paths, hashes, V1 comparisons and asset byte equality.
- `artifacts/visual_verification/source_differences.md`: token-level changes for the representative files.
- `scripts/verify_visual_sources.py`: repeatable comparison that only writes into customer_app.

| Compared file, relative to each lib root | Source result |
|---|---|
| `features/home/presentation/screens/home_screen.dart` | Differences documented below |
| `features/home/presentation/screens/main_screen.dart` | Same code after formatting |
| `features/home/presentation/widgets/home_hero.dart` | Differences documented below |
| `features/home/presentation/widgets/home_categories.dart` | Same code after formatting |
| `features/home/presentation/widgets/home_header.dart` | Same code after formatting |
| `features/search/presentation/screens/search_screen.dart` | Same code after formatting |
| `features/search/presentation/widgets/search_filter_sheet.dart` | Same code after formatting |
| `features/products/presentation/screens/product_details_screen.dart` | Same code after formatting |
| `features/products/presentation/widgets/product_gallery.dart` | Differences documented below |
| `features/products/presentation/widgets/product_purchase_bar.dart` | Same code after formatting |
| `features/products/presentation/widgets/product_configuration.dart` | Same code after formatting |
| `core/preview/v2/browse_screens.dart` | Differences documented below |
| `core/preview/v2/commerce_screens.dart` | Differences documented below |
| `core/preview/v2/stylist_screen.dart` | Same code after formatting |
| `core/preview/v2/account_screens.dart` | Differences documented below |
| `core/preview/v2/preview_widgets.dart` | Same code after formatting |
| `core/preview/v2/otp_preview_screen.dart` | Same code after formatting |
| `core/widgets/product_card.dart` | Same code after formatting |
| `core/widgets/store_card.dart` | Same code after formatting |
| `core/widgets/home_network_media.dart` | Differences documented below |
| `core/widgets/entrance_transition.dart` | Same code after formatting |
| `core/widgets/press_effect.dart` | Same code after formatting |
| `core/theme/app_colors.dart` | Same code after formatting |
| `core/theme/app_theme.dart` | Differences documented below |
| `features/auth/presentation/widgets/otp_modal.dart` | Differences documented below |

Historical screenshots visually inspected:

1. `WearNow-Development/frontend/screen_run_home.png` — Home layout, purple wave banner, category chips, store card and floating navigation.
2. `WearNow-Development/docs/screenshots/filter-sheet-corrections-2026-10-16/01-header.png` — filter-sheet structure, purple selections, orange price slider and action buttons.
3. `WearNow-Development/docs/visualizations/variant-selectors/test_a_black_m.png` — product title/price, size/color controls, quantity, store panel and purchase bar.

Read-only copies are under `artifacts/visual_verification/references/`. The [HTML gallery](../artifacts/visual_verification/gallery.html) shows these three references beside the current captures and lists all 21 screenshots. An older image called `screen_pdp_opened.png` actually shows search results; it was inspected but not used as the PDP comparison baseline. Some other available old screenshots show backend errors and are not a successful-render baseline.

No historical screenshots for the V2 stylist, account and commerce suite were located in the inspected set. Their fidelity conclusion is based on the actual source comparison and current rendered screenshots, not an invented pixel-perfect screenshot baseline.

## What matches and what differs

### Retained design and behavior

- Plus Jakarta Sans font assets, existing AppColors values, purple/orange accents, rounded cards/buttons, original product/store cards and shadows remain.
- Search and filter sheet code, product page structure, configuration controls, purchase bar, Home category chips, main navigation implementation, pressed/entrance transitions and branch-fade animations match the V2 source after formatting.
- V2 categories, nearby stores, wishlist, stylist, orders and account layouts remain the developed V2 views. The simpler visual style of the V2 commerce/account preview is in the original source; it was not newly generated during migration.
- Navigation ring, tab transitions, Home banner carousel and interactive filters/options remain active. Static screenshots cannot establish animation timing or frame-for-frame equivalence; retained source and interaction tests support this finding.

### Differences introduced during migration, retained for this review

| Area | Difference | Visible consequence |
|---|---|---|
| Imagery | `HomeNetworkMedia` was changed from remote raster/SVG loading with retries to bundled `Image.asset`; PDP `NetworkImage` became `AssetImage`. | Fictional products/stores reuse the same hero illustration rather than older catalog photography. Image loading/retry presentation also differs. This is the largest visual gap. |
| Preview shell | Persistent local-preview banner and Screens action; debug corner banner hidden. | More vertical space is consumed above every screen than in historical V1 screenshots. Device/status-bar chrome also differs. |
| Home responsiveness | Section title wrapped in Expanded; hero CTA text in Flexible. | Same design at normal width, improved fitting on narrow/high-scale layouts. |
| Store sort | Dropdown `isExpanded: true`. | Existing dropdown fits narrow widths. |
| Commerce | COD eligibility enables/disables the existing option and can show an availability subtitle. | Preserves local eligibility behavior; no payment service. |
| Account branding | Brand strings reference `AppConstants.appName`. | Small wording differences from WearNow V2 sample copy. |
| Material theme | Material 3 explicitly enabled. | Explicitly retains current Flutter's Material styling; this alone is not proof of pixel equality with older Flutter versions. |
| OTP | Earlier migration changed SMS-sent wording to preview wording and made the six cells flexible. | Original dialog layout retained with honest local-preview copy and responsive cell widths. No OTP code changed in this verification pass. |
| Older V1 navigation | V1 screenshot tabs were Home/Categories/Stylist AI/Orders/Account; V2 uses Home/Search/AI Stylist/Cart/Account. | Current five-tab behavior matches the original V2 implementation and current project requirements. |
| Content/state | Local six-product/two-store fixtures, sample prices/options, no saved location initially, unknown live hours/distances/ratings. | Banner text, counts, chip values, prices and metadata differ from older data-backed screenshots. These are data differences, not replacement screen layouts. |

The newer Login was intentionally preserved instead of using the old welcome hub for `/login`; the original welcome hub is still accessible as **Legacy Welcome**. Its developer action footer reduces the body viewport, so the form may require scrolling compared with the standalone Login screenshot. This is existing preview composition, unchanged in this pass.

## Navigation and layout findings

- Debug fresh entry opens Home even when the platform default route is `/login`; the new regression test passes.
- All five bottom tabs were tapped on Android. Search accepted a query, rendered six local results and opened/closed the actual filter sheet.
- Screens menu opened Login, OTP preview, Home, Categories, Nearby Stores, Wishlist, store carts, Orders and tracking. Nearby Store → Catalog → Product Details was exercised through visible UI.
- Size M / Violet selected on the actual product screen; Add to Cart populated the store cart. Its checkout button opened a non-empty checkout summary; payment preview opened and Android back returned to Checkout.
- Android-style back from Account returned Home. Existing regression verification also rendered all 33 unique registry routes, checked tabs/back and simulated a single-store order while retaining another saved cart.
- No broken or missing route was found for the requested surfaces. Checkout requires an item in the chosen store cart; selecting Checkout from Screens on a fresh empty session correctly shows the existing empty-cart state. Add a product first to inspect the full layout.
- No RenderFlex overflow or uncaught layout exception occurred in the successful native sweeps. The 81-test suite also includes all-route checks at 320×568/1.0 text scale and 360×740/1.5 scale, plus the existing Login keyboard/landscape/2.0-scale tests.
- Presentation observations left unchanged: floating navigation overlaps the bottom viewport by design, so content is scrollable; the developer Login footer shortens its form viewport; the device top inset appears as a black band.
- **PDP image observation:** `13_product_details.png` captured the gallery's loading-image icon rather than the illustration, although product content/options, selection and Add to Cart worked and the same asset loaded in cards/cart. Gallery image completion is not claimed from that capture. This is recorded for later image-pipeline investigation; no gallery rewrite was made under the navigation-only scope.

## Screenshots

All 21 captures: `C:\Users\Tharun\customer_app\artifacts\visual_verification\screenshots\`.

| Requested main view | Screenshot |
|---|---|
| Home | `01_home.png` |
| Search tab | `02_search_tab.png` (empty query); `03_search_results.png` (local results) |
| AI Stylist tab | `05_stylist_tab.png` |
| Cart tab | `06_cart_tab_empty.png`; `16_cart_tab_populated.png` |
| Account tab | `07_account_tab.png` |

Other captures: `04_search_filters`, `08_preserved_login`, `09_otp_preview`, `10_categories`, `11_nearby_stores`, `12_store_catalog`, `13_product_details`, `14_product_options`, `15_wishlist`, `17_checkout`, `18_payment_preview`, `19_orders`, `20_order_tracking`, `21_home_final` (all `.png`).

`initial_emulator.png` records the initial Login state. `normal_home.png` records the normal lib/main.dart debug launch after verification. Test captures were taken by Flutter's Android integration screenshot API; they are not generated mockups.

## Validation and scope

- `flutter analyze`: no issues.
- `flutter test`: **81 passed**, including the new stale-platform-login launch test. Existing auth and migrated feature tests are preserved.
- `flutter drive --driver=test_driver/visual_preview_driver.dart --target=integration_test/visual_preview_test.dart -d emulator-5554`: passed; 21 screenshots exported.
- `flutter test integration_test/migration_test.dart -d emulator-5554`: passed; complete registry/navigation/commerce regression.
- Dart formatting verified for lib, test, integration_test and test_driver.
- Logs: `artifacts/visual_verification/analyze.txt`, `tests.txt`, `emulator_visual_run.txt`, `navigation_regression.txt`, `format.txt`, `normal_launch.txt`, and `screenshot_capture.json`.

No backend/Firebase/Supabase/payment configuration was added. No legacy project was modified. No fake production authentication session was created. Login, OTP and all shopping widget designs remain unchanged in this pass. A local pre-change copy of the router and existing root test is saved under `backups/pre_visual_verification_20261025/`.
