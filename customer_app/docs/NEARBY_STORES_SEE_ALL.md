# Nearby Stores — See all

Implemented 26 October 2026. Frontend preview only; stop for owner visual approval.

## Source and checkpoint

Read `AGENTS.md`, Home's store section and callbacks, shared StoreCard and its
wrappers, HomeRepository, StoreModel/metadata, Categories' boutique repository,
Search's store-scoped product queries, current location state and GoRouter.

Read-only WN_UI sources:

- `src/screens/HomeScreen.jsx:178`: See all calls `navigateTo('nearby')`.
- `src/screens/NearbyStoresScreen.jsx`: default list mode, sticky Nearby Stores
  header/back control, location subtitle, store search, Filters, boutique count,
  full-width vertical StoreCard feed, 16 px page insets, 14 px card gaps,
  skeleton/empty states, and draft/committed store filters.
- `src/components/ui/StoreCard.jsx`, `NearbyBoutiquesHeading.jsx`,
  `WearNowFilterSheet.jsx`, `WearNowSkeleton.jsx`, `SortDropdown.jsx`, and
  `src/config/filterConfigs.js`: card composition and store-discovery patterns.

The checkpoint is `backups/nearby_stores_before/working-copy.tar`. It preserves
the pre-task files and untracked work, including Nearby Products, excluding
Git/build/cache/backups/artifacts. `HEAD.txt`, `status.txt` and the binary
`working-tree.patch` record the Git starting state. `reference/` holds extracted
pre-task sources for comparisons. Existing work was neither reverted nor
committed. WN_UI was read only; WearNow-Development was not used.

## Implementation and design mapping

New Flutter files under `lib/features/nearby_stores/`:

| File | Responsibility |
| --- | --- |
| `domain/nearby_stores_repository.dart` | Typed store-fetch contract, independent of fixtures |
| `domain/store_listing_filters.dart` | Immutable filters, provenance-aware fields, stable sorting |
| `data/preview_nearby_stores_repository.dart` | Adapter over HomeRepository's existing nearby store scope |
| `presentation/nearby_stores_controller.dart` | Riverpod loading/retry, location refresh, query, committed filters and selected ID |
| `presentation/nearby_stores_screen.dart` | Header, location, preview notice, shared search bar, result count and StoreCard feed |
| `presentation/store_listing_filter_sheet.dart` | Store-context draft/apply sheet using source-style rounded sections |

Only three existing source files changed: Home's callback wiring, `app/routes.dart`
and `app/navigation/navigation_access.dart`. Home's Nearby Stores action now
pushes `/nearby-stores`; its standalone fallback remains the old unavailable
notice. No new bottom tab or Store Details route was added.

The screen follows WN_UI's list mode with a fixed back/title header, scrollable
location/context, search/filters, count and one-column feed. The location and
preview explanation can scroll away on short displays and at large text sizes;
the title and Back remain available. Cards receive available external width,
capped at 560 logical pixels on larger displays, with the source's 16 px page
padding and 14 px vertical gaps. Card internals do not change.

The source's map/list switch, cart shortcut and location-setup action are omitted:
this stage authorizes only store listing and has no live map, location workflow
or cart integration. No pretend destination was introduced.

## Shared records and card reuse

`PreviewNearbyStoresRepository` returns `HomeRepository.getHomeData().nearbyStores`
with the existing selected coordinates passed through. It has no fixtures or
hardcoded store IDs. The four current stores are the original Home objects.
Categories still reads the first three from that same shared preview source;
tests compare object identity and every serialized field. No name, ID, address,
image, category, rating, distance or status was rewritten.

The listing renders the actual `core/widgets/store_card.dart` with its existing
`StoreCardCover` and `StoreCardContent`. Its 148 px image height, badge positions,
two-section composition, text, colors, borders, corners, shadows and press effect
are unchanged. The existing ProductCard and StoreCard golden was retained and
passes. Hash comparison against the checkpoint also confirms byte-for-byte
preservation of `product_card.dart`, `store_card.dart` and
`home_boutique_store_card.dart`.

All pre-existing auth, Search, Categories, Product Details, Nearby Products,
bottom-navigation, catalog and asset sources remain unchanged. The source diff
and locked-card verification are recorded in ignored
`artifacts/nearby_stores_changed_from_checkpoint.txt` and
`artifacts/nearby_stores_locked_cards_verified.json`.

## Filters, sorting and missing data

Search currently supplies product queries, product facets and store-scoped
**products**, not a store listing/filter contract. Reusing its product controller
would couple independent features. The narrow store controller instead shares
HomeRepository, StoreModel, existing location state and the search-bar widget;
it does not copy Search's product-filter implementation or modify Search.

- Search matches existing store name or category, case-insensitively.
- Categories come from repository store records, with an All categories choice.
- Recommended preserves repository order. Nearest first uses existing valid
  sample kilometre distances; Highest rated and Most reviewed use supported
  rating summaries. Ties preserve source order and missing metrics sort last.
- Sample rating thresholds and Open stores only operate on explicit demo or
  verified metadata. Unknown/untrusted ratings and status are not promoted to
  facts. Legacy `isOpen` alone is not used as authoritative opening status.
- Distance/rating sort choices, rating filters and opening-status controls are
  omitted when no supporting data exists. No arbitrary radius or GPS distance
  calculation was added. WN_UI's miles are not parsed or mislabeled as kilometres.
- Missing optional metadata is left to the approved card's existing fallback
  behavior. Records without a nonempty stable store ID are excluded from the
  selectable listing; missing IDs cannot open or select a store.

Filter changes remain draft until Show results. Dismiss discards changes;
Clear all edits the draft until applied. Query/filter changes return the feed to
the top. Opening/dismissing the sheet and tapping a store preserve committed
filters and scroll. Empty results offer Reset all filters, including the query.

Store taps record the selected stable ID in listing state and show
"Store Details is not available in this frontend preview." The notice belongs
to this route's local ScaffoldMessenger, so it disappears on Back and does not
cover Home. No Store Details, catalog, checkout or other feature is opened.

## Preview limitations and future integration

The current scope is HomeRepository's four nearby-preview stores, not a live
geographic query. The existing default is T. Nagar, Chennai; selected/resolved
labels are reused and valid existing coordinates are forwarded. Missing or
invalid coordinates stay null. There is no permission request or live GPS call.

The visible notice says "Preview catalog · sample distances, ratings and hours";
cards retain their DEMO badges and original status representation. All four
fixtures currently have sample open status, so Open stores only does not reduce
this particular catalog. No operating hours, customer reviews, distances or
availability were fabricated or verified by this task.

There is no pagination contract or additional preview page: the repository's
complete current scope is loaded once. A future backend repository can replace
the provider while retaining the typed store model, controller and card UI.
Production work will require authenticated access, authoritative nearby scope,
verified distance/rating/status provenance, hours freshness and genuine server
filter/pagination/total contracts if needed.

## Verification and review

- Formatting: `dart format` on changed/new sources; repository format check:
  **177 Dart files, 0 changes needed**.
- `flutter analyze`: **no issues**.
- `flutter test`: **250 passed**, retaining the 233-test baseline and approved
  card golden; 17 new tests cover source identity, filtering/sorting, missing
  metadata, stale asynchronous results, location refresh, selection safety,
  loading/error/retry/empty/reset, draft/apply/discard, release guards and layout.
- Layout cases: 320×568, 412×915 and 768×1024, at 1× and 2× text. The parent
  feed adapts; StoreCard's image remains 148 px. No card layout was modified.
- Shared host/Android journey uses normal `main.dart`: Login → actual Debug Home
  control → scroll → actual Nearby Stores See all → listing → scroll → store
  filter sheet/Most reviewed → actual store tap → safe notice → Back to identical
  Home widget and offset. It checks the selected ID, sort order, retained listing
  offset, no leaked notice on Home and no authenticated user.
- Android command: `flutter drive --driver=test_driver/nearby_stores_driver.dart
  --target=integration_test/nearby_stores_test.dart -d emulator-5554`.
  **Passed on WearNow_Pixel_8_API_36 / Android 16 API 36**. The +2 driver count
  includes teardown; this is one normal-entry journey with six captures.

Logs are in ignored `artifacts/nearby_stores_*`. All six captures were opened
for visual inspection and compared with the existing cards.

| Screenshot | Evidence |
| --- | --- |
| [01 Home](screenshots/nearby_stores/01_home_nearby_stores.png) | Existing Nearby Stores section and See all |
| [02 listing](screenshots/nearby_stores/02_initial_listing.png) | Header, location, preview label, search, count and approved full-width StoreCard |
| [03 scrolling](screenshots/nearby_stores/03_scrolled_listing.png) | Remaining shared stores |
| [04 filters](screenshots/nearby_stores/04_filter_sort.png) | Store-context sheet, sample-data notice and selected sort |
| [05 selection](screenshots/nearby_stores/05_store_selection_feedback.png) | Safe Store Details development notice |
| [06 Home return](screenshots/nearby_stores/06_returned_home.png) | Original Home position after Back |
| [07 normal debug app](screenshots/nearby_stores/07_native_review.png) | Native Android capture after restoring `main.dart` and tapping Login → Debug Home → actual Nearby Stores See all |

The normal debug app is restored and left running on Nearby Stores for review.
Captures 01–06 are unedited Flutter-surface screenshots without system bars;
07 is an unedited native Android screenshot including system bars. Launch
evidence is `artifacts/nearby_stores_review_launch_final.log`.
No backend, live GPS, payment, authentication bypass, Store Details or unrelated
feature was added. Stop here for visual approval; Stylist AI remains last.
