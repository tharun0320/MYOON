# Direct Flutter Search migration

Date: 25 October 2026. Only `C:\Users\Tharun\customer_app` is modified.

## 1. Exact original sources

Selected root: `C:\Users\Tharun\WearNow-Development\frontend\lib\features\search\`.

Copied actual Flutter source files:

- `presentation/screens/search_screen.dart`
- `presentation/widgets/recent_searches_view.dart`
- `presentation/widgets/search_suggestions_view.dart`
- `presentation/widgets/search_results_view.dart`
- `presentation/widgets/search_filter_sheet.dart`
- `presentation/providers/search_controller.dart`
- `presentation/providers/search_state.dart`
- `presentation/providers/search_price.dart`
- `data/models/search_product_model.dart`
- `data/models/search_page_model.dart`
- `data/models/search_suggestion_model.dart`

Inspected service boundaries: `data/repositories/search_repository.dart` and `data/repositories/recent_searches_repository.dart` under that root. Inspected original Home navigation in `frontend/lib/features/home/presentation/screens/home_screen.dart` and `frontend/lib/core/routing/app_router.dart`.

Also inspected all equivalent Search files under `C:\Users\Tharun\WearNow-Development\frontend-v2\lib\features\search\`. Original filter tests were copied from `frontend/test/features/search/presentation/widgets/search_filter_sheet_test.dart` with package/model import adaptations.

`artifacts/search_migration/source_manifest.json` records exact source/destination paths and source SHA-256 hashes. Source files were only read. No WN_UI, React or web implementation was used.

## 2. Selection and checkpoint

`frontend` is associated with the already migrated Home. Its Home search bar calls `context.push('/search')`, and its router opens Search outside the bottom-navigation shell. That presentation is retained.

The v2 models, recents and suggestions widgets are identical. Its differences mainly add optional preview-color controls, a color-filter capability flag, corresponding request handling, root-modal placement and bottom clearance for its alternate shell. These preview extensions were not mixed into the selected frontend UI. Color and the retired rating sort remain excluded by the original `forCustomerSearch()` normalization.

Before editing, `lib`, `test`, `integration_test`, available driver files, docs, dependency files and project instructions were copied into `backups/pre_search_migration_20261025/`. The checkpoint includes Git status and hashes and preserves all preceding uncommitted work.

## 3. Destination and architecture

```text
lib/features/search/
  domain/
    models/         # Three original typed models and transport-neutral cancellation
    repositories/   # Search and recent-history interfaces
  data/
    repositories/   # Local Home-catalog adapter and in-memory history
  presentation/
    screens/        # Actual copied SearchScreen
    providers/      # Copied controller, spec/state and price validator; DI
    widgets/        # Four copied views plus preview notice and viewport helper
```

Original data models now live in `domain/models`; their parsing, suggestion actions, money and availability contracts are preserved. They reuse the existing Home `ProductModel`, shared `ProductCardData` and commerce `Money`. The original immutable `SearchSpec` and `SearchState` remain together in the copied provider file to avoid an unnecessary broad refactor.

The search repository interface retains the original method parameters for suggestions and product pages, including cursor, filters and facets. A future service adapter can implement that interface without replacing the screen. `SearchCancellation` replaces the original Dio-only cancellation token; it carries no transport or credentials.

## 4. Dependencies and shared components

No packages, dependency upgrades or font/assets changes were needed. Existing Flutter, Riverpod, GoRouter and Google Fonts dependencies are reused.

Search reuses `lib/core/widgets/app_search_bar.dart`, `lib/core/widgets/product_card.dart`, `lib/core/models/product_card_data.dart`, commerce models, location state and the existing wishlist provider. Those files are unchanged. No duplicate product/store card implementation was introduced.

Dio/network configuration and SharedPreferences were not copied. The old repositories remain unchanged in the read-only source project.

## 5. Necessary adaptations

- Update package and model imports, and adapt the old authenticated-state type/user identifier to the current auth contract. Preview still has no authenticated user.
- Keep the copied Riverpod controller's 275ms debounce, minimum-two-meaningful-character suggestions, 30-second cache, bounded cache size, cancellation, pagination deduplication and filter commits. Scope it to the Search route with auto-dispose and guard asynchronous recent-history writes after disposal.
- Replace HTTP search calls with `PreviewSearchRepository`, which reads `homeRepositoryProvider`. Preserve service interfaces instead of creating fabricated HTTP responses.
- Preserve original recent-history trimming, case-insensitive deduplication, newest-first order, ten-item limit, individual removal and Clear all. Store it in memory for the current app process instead of using persistent preferences.
- Add a small, explicit `Local preview · no live inventory` notice beneath the original header. Demo flags on the shared cards remain intact.
- Replace product-details pushes with a debug-only `Product Details: Screen not implemented yet` notice. Do not create detail screens or broken routes. Original store suggestions scope product search; they do not open an unimplemented store page.
- Add a viewport wrapper for the original recent, empty and product-error layouts so they scroll when the keyboard or large text leaves too little height. Recent-search headings can wrap and long chips are constrained with ellipsis while retaining their full semantic label. Normal-size colors, fonts and component styling remain original.
- Make the local adapter's unavailable newest order explicit: notify the developer, retain catalog order and report the effective order as recommended. No product timestamps or ranking weights are invented.

## 6. Original behavior preserved

The full-screen sticky header, 48px back target, 44px search field, placeholder, original search/clear icons, purple focus border/glow, field and clear-button transitions are reused.

The actual copied UI includes:

- Recent-search empty state, chips, selection, remove and Clear all.
- Phrase, brand, category and nearby-store suggestion sections with their original icons and distance labels.
- Query submission, clearing and the original keyboard Search action; Search autofocuses on entry and submission dismisses focus.
- Two-column shared product cards, applied-filter chips, result count, skeletons, empty/error/retry states and pagination UI.
- The current original Filters sheet: original rounded surfaces, four-card grouping, expanding accordions, draft discard, Clear All, Show Results, exact INR inputs and slider, dynamic facet options and original animations.
- Recommended, price ascending/descending, newest and conditional nearest options in the original Sort accordion. There is no newly invented separate sort screen or menu.
- Wishlist actions remain local through the existing shared provider.

The original implementation has product results plus store suggestions/store-scoped product results. A separate store-results grid, additional discovery screen or sixth bottom tab was not invented.

## 7. Backend-dependent functionality

Backend relevance/ranking, live suggestions, live inventory, verified ratings/hours, size availability, production catalog breadth and server cursors remain unconnected.

The shared Home fixtures have no trustworthy creation dates, sizes or stock quantities. Local newest selection falls back explicitly to fixture order. Size facets remain empty. The original verified-rating and verified-hours controls remain disabled through false capabilities. Requests requiring unknown stock, sizes, verified ratings or hours do not fabricate matching inventory.

Nearby distances are the same existing preview distances shown by Home, not live GPS or new distance calculations. No auth, location, payment or backend service was initialized.

## 8. Data handling

The adapter obtains the same `HomeData` and existing product instances used by Home. It does not copy product names, prices, store records or quantities into widgets or a second dataset. A repository test changes a shared product and confirms Search receives the same object and exact updated minor-unit price.

Local matching uses case-insensitive term containment over existing product, brand, category, style and store fields; it is deliberately a local catalog filter, not a claim to reproduce backend ranking. Store/category/brand/price filters use existing typed fields. Price sorting uses exact minor units; nearest sorting uses the existing preview distance. Recommended order is fixture order. Facets derive from the same scoped catalog; cursor paging uses local offsets behind the retained cursor contract.

Recent queries are transient, process-local history. No account, token, password, customer details or search-history persistence is introduced. The local catalog adapter rejects use outside debug.

## 9. Navigation and existing-feature preservation

- Add `/search` to the existing root GoRouter, accepting the original `q` and `storeId` parameters.
- Add `onOpenSearch` to Home and inject `context.push('/search')` from the router. This changes the callback, not the Home layout. Its standalone fallback remains available for existing component tests.
- Search is presented above the shell. The existing Home route, its state and scroll controller remain mounted underneath; Back returns to that same scroll position.
- Home, Categories, Stylist AI, Orders and Account remain the original five tabs, in the same order with the same bar code. Categories is not replaced by Search.
- Extend the non-debug preview guard to `/search` and descendants. No fake session is created; auth screen source remains unchanged.

Checkpoint audit: only `lib/app/routes.dart`, `lib/app/navigation/navigation_access.dart` and Home's search-callback wiring changed among existing source files. All existing test files, auth code, bottom bar implementation, shared cards, Home data/repositories and dependency files are unchanged. See `artifacts/search_migration/change_audit.json`.

## 10. Tests

- Formatting applied to new Search files, tests and the existing navigation integration points.
- `flutter analyze`: **No issues found**.
- `flutter test`: **152 passed**, including all previous 123 unchanged tests, 15 transferred original filter tests, five repository tests and nine Search widget/navigation tests.
- Covers autofocus, suggestions, entering/submitting/clearing, matching products and store scope, recents, filtering and exact prices, sorting, pagination, empty results, loading/error retry, unavailable product navigation, route return, Home scroll preservation, original tab integrity and no signed-in user.
- Responsive Search tests cover 320×568 at 1.5× with a 240px keyboard, 412×915 at 2× with a 340px keyboard and 915×412 at 1.5× with a 180px keyboard. Original filter tests additionally exercise 320px width, 2× scaling, keyboard price fields, dismissal and reduced motion.

Commands/logs:

```powershell
dart format lib/features/search test/features/search integration_test/search_migration_test.dart
flutter analyze
flutter test
flutter test integration_test/search_migration_test.dart -d emulator-5554
```

Logs are in `artifacts/search_migration/`: `tests.txt`, `filter_tests.txt`, `screen_tests.txt`, `analyze.txt` and `android_test.txt`.

## 11. Android integration result

Target: WearNow_Pixel_8_API_36, emulator-5554, Android 16/API 36, existing `lib/main.dart`. The native integration test passed: **1 passed, 0 failed**. It verifies the actual Home search-bar tap, original autofocus, suggestions, product results, price sorting through the copied filter sheet, empty results, clear-to-recents, Back, Home state/scroll preservation, original bottom bar and no authenticated user.

An initial test attempt failed because its second text injection did not reactivate the real Android field after closing the filter modal. The final test explicitly taps the field first, checks the entered query and waits for the relevant result state. No product behavior was changed to accommodate the test.

The final normal debug build was also inspected with native Android input. It completed the query/filter/sort/clear/Back journey, and the app is left open on the local `silk` results for review. Final runtime logs contain no Flutter exception, fatal-exception or RenderFlex-overflow markers. The final recent-header alignment refinement was checked in the rebuilt emulator and by the nine Search widget tests; the full 152-test suite also passed during final validation.

Build tooling emitted the existing Java native-access warnings. The build and launch succeeded without dependency upgrades or emulator/data resets. Normal-run logs are `normal_launch.txt` and `emulator_runtime.txt` in the verification artifact folder.

## 12. Screenshots and visual comparison

Existing source screenshots were read without running or rebuilding the read-only old project:

- `frontend/screen_search_opened_proper.png` → `docs/screenshots/search/source_reference_1.png`.
- `frontend/screen_search_results_distance.png` → `docs/screenshots/search/source_reference_2.png`.
- `WearNow-Development/search_step10_filtermodal.png` → `docs/screenshots/search/source_reference_3.png`.

Exact reference paths and hashes are in `artifacts/search_migration/reference_screenshots.json`. These are historical captures: the old filter image has an earlier, simpler sheet and the old results image has a separate sort control. The current Flutter source and its transferred tests are authoritative for this migration; those earlier screenshots were not used to recreate or revert the current code.

Normal debug-build captures, all full-screen 1080×2400 PNGs:

| State | Capture |
| --- | --- |
| Initial Search | [01_initial.png](screenshots/search/01_initial.png) |
| Query, suggestions and keyboard | [02_input_keyboard.png](screenshots/search/02_input_keyboard.png) |
| Matching local product results | [03_results.png](screenshots/search/03_results.png) |
| Price-sorted results | [03b_sorted_results.png](screenshots/search/03b_sorted_results.png) |
| Original filter sheet | [04_filters.png](screenshots/search/04_filters.png) |
| Original Sort accordion | [04b_sort.png](screenshots/search/04b_sort.png) |
| Empty results | [05_empty_results.png](screenshots/search/05_empty_results.png) |
| Cleared query and recents | [05b_recents.png](screenshots/search/05b_recents.png) |
| Home and original bar after Back | [06_home_return.png](screenshots/search/06_home_return.png) |

[Open the source/destination comparison gallery](screenshots/search/comparison.html). It places copied historical reference images beside current destination captures and explains the source-version differences.

The emulator uses Gboard's floating/handwriting toolbar configuration. Its existing “Show on-screen keyboard” control was used for the keyboard capture; no keyboard settings, emulator reset or application-data clearing was performed. Simulated docked-keyboard insets are also covered by the widget tests.

## 13. Visual differences

Necessary differences are the explicit local-preview notice, local Home catalog content instead of the old service dataset, transient recents, unavailable-detail feedback and viewport/long-text overflow fixes. The root route has no persistent bottom bar, matching the original navigation presentation.

Device status bars, gesture insets and keyboard appearance differ from the historical source handset. No pixel-identical claim is made across different devices, data and source revisions. Widget structure, field dimensions, colors, fonts, cards and filter animations follow the selected current Flutter source.

## 14. Remaining issues and next boundary

Search remains frontend-only with the service-dependent limits above. A production repository, persistence choice and real authentication must be supplied during their own integration stages. The pre-existing Home/bottom-bar 320px/2× scaling limit remains documented in `BOTTOM_NAVIGATION_MIGRATION.md`; it was not redesigned during Search migration.

No Categories, Product Details, Store Details or other feature screen was implemented. Stop at Search for visual review before continuing.
