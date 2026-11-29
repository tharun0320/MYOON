# Nearby Products — See all

Implemented 26 October 2026. Frontend preview only; ready for owner visual review.

## Source inspection and checkpoint

Read `AGENTS.md` and the existing Home, Search, Product Details, catalog models,
Money, repositories, Riverpod state, wishlist, location and GoRouter code.
No WearNow-Development files were used.

Read-only WN_UI references:

- `src/screens/HomeScreen.jsx:245–250`: Trending Nearby's See all calls
  `navigateTo('search')`. There is no separate Nearby Products page behind it.
- `src/screens/SearchScreen.jsx`: sticky white back/search header; product
  discovery with 16 px side padding, two equal columns and 12 px gaps;
  product counts, Filters, draft/committed filters, product skeletons and empty
  states. Products navigate to the existing product screen. Its mock array is
  filtered locally; it has no server pagination contract.
- `src/components/ui/WearNowFilterSheet.jsx`, `ProductCard.jsx`, `StoreCard.jsx`,
  `WearNowSkeleton.jsx`, and `EmptyState.jsx`: existing composition and tokens.

Before this task, Flutter Home's product action showed the unavailable
"Product search" snackbar. The nearby-store action still has its previous
unavailable behavior.

Recoverable checkpoint: `backups/nearby_products_before/working-copy.tar` includes
the working files and existing untracked work, excluding Git/build/cache/backup
and artifact directories. `HEAD.txt`, `status.txt` and `working-tree.patch` record
the Git starting state. Extracted original sources are also in `reference/`.
Nothing was committed or pushed.

## Design mapping

| WN_UI pattern | Flutter implementation |
| --- | --- |
| Home action enters product discovery | Home callback pushes `/nearby-products` |
| White back header, Plus Jakarta Sans, purple controls, pale background | `NearbyProductsScreen`; explicit Nearby Products title and existing selected-location label |
| Two-column products, 16 px page padding, 12 px gaps | Unmodified `SearchResultsView` and its existing lazy row layout |
| Shared approved cards | Existing `ProductCard` rendered directly by `SearchResultsView` |
| Filters and draft/apply behavior | Existing `SearchFilterSheet` |
| Skeleton/empty/error/retry states | Existing Search result states, including Reset filters |
| Product drill-in/back | Existing stable-ID `/product/:id` route |

The new header deliberately identifies this product scope instead of asking for
a query or displaying Search history. The WN_UI product/store switch is omitted
because this task authorizes only Nearby Products. No new bottom tab was added;
the current five-tab bar is unchanged. Search's existing presentation and default
sort choices are unchanged.

## Data architecture and nearby limitations

`nearbyProductsRepositoryProvider` exposes the existing `SearchRepository`
contract using `PreviewSearchRepository.nearby(homeRepository)`. That named
adapter scopes the shared catalog to products whose existing store ID appears
in the repository's `nearbyStores`. It does not use a hardcoded product list,
store IDs, radius, inferred GPS coordinates or presentation fixtures.

All six current shared products belong to those four preview stores and are
eligible. The listing returns all six, independently of Home's selected category
and visible cards. A changed nearby-store scope changes eligibility; tests cover
this separately from ordinary Search. No products or pages were invented.

The source remains `HomeRepository`'s typed catalog, also used by Home, Search
and `PreviewProductRepository`. Product objects, IDs, store associations,
categories, names and image references are reused. Listing prices go through
`ProductCardData` and integer minor-unit `Money`; no new price conversion exists.
Product Details continues resolving the same ID and may show its existing
variant price. Its UI and data were not edited by this task.

The default location is the existing T. Nagar, Chennai preview selection.
Selected/resolved location labels update from the existing provider. Coordinates
are passed through Search's existing validated request specification for a
future repository; the preview adapter does not calculate geographic proximity.
The visible notice says "Nearby preview · sample distances · no live inventory".
Preview distances are existing sample values, not measurements from current GPS.
Existing catalog photograph mismatches and provenance badges remain as documented
in `PRODUCT_DETAILS_CATALOG_COMPLETION.md`.

## Filters, pagination and state

The new auto-disposed provider creates a separate instance of the existing
`SearchController`, with an injected nearby repository provider. Filtering,
facets, exact price comparisons, sorting, cancellation, stale-result handling,
retry and pagination use the same implementation as Search. Opening Nearby
does not overwrite another Search session or add a recent search.

The shared sheet exposes available category, brand, price and store filters.
Sort choices are Recommended (existing catalog order), Price: Low to High and
Price: High to Low. Unsupported Newest, rating, stock, size and delivery filters
are not added to Nearby. Nearest is omitted: WN_UI's product sorting does not
provide it and the preview does not calculate geographic proximity. The optional
`supportedSorts` argument only limits the new route's choices;
`catalogFiltersOnly` hides unsupported size, rating, stock and opening-hour
sections for this route. Their absence is asserted in the host/Android journey.

The existing cursor contract is retained. Preview cursors represent actual local
array offsets; all six products fit the initial page and `hasMore` is false.
The result header is the loaded product count, not a fabricated server total.
The scroll listener can request subsequent real pages from a future repository.

The route is pushed on the root navigator. Home stays mounted with its original
scroll controller. Product Details is pushed above the listing, retaining the
listing widget, local scroll controller, filters and sort specification. Returning
to Home disposes the temporary listing state; a later new visit starts fresh.
Wishlist rendering and mutations use the existing shared wishlist provider.
Existing safe missing-ID Product Details behavior is retained.

## Verification

- `dart format` on the changed/new Dart sources.
- `flutter analyze`: no issues.
- `flutter test`: **233 passed**, including the prior Product Details baseline,
  newer StoreCard cases, Home, Search, Categories, navigation and new Nearby tests.
- New repository tests cover exact shared identities/Money, catalog edits,
  repository store scope, facets, price/category/store filtering, sorting and
  genuine local pagination. Widget tests cover loading, error/retry, empty/reset
  and canonical cards at 320×568, 412×915 and 768×1024, at 1× and 2× text.
- `approved_cards_golden_test.dart` protects the approved ProductCard and StoreCard
  together using bundled fonts and deterministic offline store-image fallback.
  It is a Windows Flutter-host baseline, not a cross-platform screenshot promise.
- The shared normal-entry journey taps Login's existing debug Home control,
  scrolls to and taps the actual product See all, verifies the route and six
  products, applies price sorting through the real sheet, scrolls, toggles a heart,
  opens the actual product card, returns to the identical offset and sorting,
  then returns to Home's identical state/offset. It verifies no authenticated user
  and that Search state was not overwritten.
- Android: `flutter drive --driver=test_driver/nearby_products_driver.dart
  --target=integration_test/nearby_products_test.dart -d emulator-5554` on
  **WearNow_Pixel_8_API_36 / Android 16 API 36**. The journey passed. Capture-only
  reassembly ensures full Android ImageView repaints after modal/list changes.

Logs are in ignored `artifacts/nearby_*`. Screenshot files are unedited Flutter
surface captures; Android system bars are outside this capture mechanism.
After verification, normal `lib/main.dart` was restored with `flutter run
--no-resident`. Login's existing debug Home control and the actual Home See all
were tapped again on the device. The normal app is left on Nearby Products for
review; `artifacts/nearby_review_final.png` is the native Android capture, with
system bars, confirming the heading, six products and the unchanged cards.

| Screenshot | Evidence |
| --- | --- |
| [01 Home action](screenshots/nearby_products/01_home_see_all.png) | Original Nearby Products cards and working See all |
| [02 listing](screenshots/nearby_products/02_initial_listing.png) | Heading, location, notice, count and canonical two-column cards |
| [03 sorting](screenshots/nearby_products/03_filter_sort_selection.png) | Existing filter sheet with selected supported sort |
| [04 scrolled](screenshots/nearby_products/04_scrolled_listing.png) | Remaining catalog products |
| [05 details](screenshots/nearby_products/05_product_details.png) | Existing Product Details reached from listing |
| [06 return](screenshots/nearby_products/06_returned_listing.png) | Same listing offset and selected wishlist heart |
| [07 Home return](screenshots/nearby_products/07_returned_home.png) | Home position and shared wishlist retained |

## Preserved styling and boundaries

A byte-hash comparison against the pre-task checkpoint confirms that
`product_card.dart`, `store_card.dart`, `home_boutique_store_card.dart`, catalog
fixtures, Product Details, auth, Categories, bottom navigation and assets are
unchanged by this task. StoreCard already had uncommitted owner changes before
the checkpoint; those were preserved. `artifacts/nearby_changed_from_checkpoint.txt`
lists the six existing Dart files changed by this task, in addition to new files.
Home's change is only the product-action callback. There is no second card widget
or second catalog.

The release/profile navigation guard now also rejects `/nearby-products` and its
subpaths. No authentication bypass, backend, live location, inventory service,
payment, Store Details, Nearby Stores listing or unrelated feature was added.

Future work: replace `nearbyProductsRepositoryProvider` with an authorized backend
repository that supplies geographic eligibility, verified distances, real facets,
authoritative Money and genuine pagination. Add a typed total only if supplied.
The current controller/view require no card redesign or catalog duplication.
Stop here for owner visual review.
