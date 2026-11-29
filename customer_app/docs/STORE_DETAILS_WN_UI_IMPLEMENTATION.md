# Store Details / Store Catalog — WN_UI implementation

Follow-up: [location/description and filter-trigger polish](STORE_DETAILS_INFORMATION_POLISH.md)
adds optional, labelled sample descriptions and updates only the requested Store
Details presentation. The sections below record the initial implementation.

26 October 2026. Frontend preview only. Stop for owner visual approval.

## Actual starting state and recovery

The actual pre-change `flutter test` baseline was **252 passing tests**, including
the newer Nearby Stores and filter work. It was measured, not inferred from the
earlier 233-test report. See `artifacts/store_details_baseline.log`.

Before editing, read `AGENTS.md`, current routing/shell, HomeRepository, StoreModel,
shared StoreCard/ProductCard, Nearby Stores, Categories' boutiques, Product
Details' boutique/variant flow, ProductRepository, SearchRepository/controller,
store-scoped search, wishlist, CartButton, theme and approved filter components.

Recoverable checkpoint: `backups/store_details_before/working-copy.tar` contains
the pre-task working files and untracked work, excluding Git/build/cache/backups/
verification artifacts. `HEAD.txt`, `status.txt` and `working-tree.patch` preserve
the Git starting state; `reference/` contains extracted original sources for
comparison. Nothing was reverted, committed or pushed.

Only customer_app was modified. WN_UI was read only; WearNow-Development was not
used. Existing uncommitted work was retained.

## What actually exists in WN_UI

Inspected:

- `src/screens/StoreCatalogScreen.jsx`: combined boutique information and product
  browsing. It supplies a 208 px cover, floating Back/share/bag actions, status,
  purple uppercase category, store title, ratings, orange location icon,
  address/description, store search/filter controls, Store Catalog heading,
  two-column product grid with 14 px gaps and 16 px page insets, and empty state.
- `src/components/shell/AppShell.jsx` and `src/context/AppContext.jsx`: the
  `catalog` screen resolves to StoreCatalogScreen. No independent Store Profile
  or Store Details screen was found in this routing flow.
- `src/screens/HomeScreen.jsx`, `NearbyStoresScreen.jsx`, `CategoriesScreen.jsx`,
  `ProductDetailsScreen.jsx`: boutique discovery and product/store entry points.
- `src/components/ui/ProductCard.jsx`, `StoreCard.jsx`, `CartButton.jsx`,
  `WearNowImage.jsx`, `WearNowSearchBar.jsx`, `WearNowFilterSheet.jsx`,
  `WearNowSkeleton.jsx`, `WearNowSectionHeading.jsx`, and
  `hooks/useScrollBackVisibility.js`: relevant visuals/interactions.
- `src/data/mockData.js`: WN_UI's unrelated `store-1`…`store-4` and
  `prod-1`…`prod-6` examples. Their names, descriptions, images, hours, ratings and
  product relationships were not transplanted into the Chennai catalog.

WN_UI falls back to its first store for a missing selection, uses fallback
Manhattan address/distance/description/review counts, and tolerates missing
product store IDs in its filter. Flutter deliberately uses strict ID lookup,
supported fields only, a proper not-found screen and an immutable store boundary.

## Source-to-Flutter mapping and mobile improvements

| Source pattern | Native implementation |
| --- | --- |
| Combined boutique profile + catalog | `StoreDetailsScreen` at `/store/:id` |
| 208 px boutique cover | Existing `HomeNetworkMedia`, canonical store image, loading/error fallback |
| Back / bag actions | Persistent AppBar with store name, Back and existing shared CartButton |
| Purple category / prominent name | New store-information composition using current theme/font |
| Rating, distance, address, status | Existing HomeRating, DistanceFormatter and StoreOpenStatusBadge; orange location icon |
| Catalog search and filter | Existing AppSearchBar, SearchController, SearchRepository and approved SearchFilterSheet |
| Two-column products | Native sliver rows, 16 px page insets / 14 px gaps, actual shared ProductCard |
| No matching items | Store-scoped empty state with query/filter reset |

The Back button remains accessible while scrolling instead of disappearing with
WN_UI's scroll-aware overlay. One sliver scroll area contains photo, information,
controls and products. Long addresses and store names can wrap in the information
section; the AppBar truncates its title safely. No fixed product-row height is
imposed, so existing cards can grow with text scale. Existing press effects and
shared filter animation/reduced-motion behavior are retained.

No store descriptions, cover-banner URLs, detailed opening hours, policies,
offers, follower counts or verified badges exist in the canonical StoreModel.
They were omitted instead of borrowing WN_UI's unrelated examples. The share
action was omitted rather than claiming a link was copied. CartButton shows
honest preview-unavailable feedback and performs no commerce action.

## New files and data architecture

New files under `lib/features/stores/`:

- `domain/repositories/store_repository.dart`: abstract ID lookup contract.
- `data/repositories/preview_store_repository.dart`: debug-only adapter over the
  existing HomeRepository catalog. Missing IDs return null; there is no fallback.
- `presentation/providers/store_providers.dart`: store-detail FutureProvider and
  separate per-page catalog sessions using the existing SearchController.
- `presentation/screens/store_details_screen.dart`: loading/error/retry/not-found,
  profile and store-product feed, shared search/filter UI, wishlist and navigation.
- `presentation/widgets/store_information.dart`: the new profile composition;
  it is not a second StoreCard.

No second store or product catalog, new package, price model, router, authentication
adapter or state-management system was added. Future store lookup can replace
`storeRepositoryProvider`; future catalog queries can replace the existing
`searchRepositoryProvider` without a card/UI rewrite.

## Canonical store identity and product ownership

HomeRepository's nearby store records are authoritative for this preview.
Categories' three boutiques reference the first three of those same records;
Nearby Stores reads all four. Search suggestions and Product Details resolve
against the same catalog. Tests verify that all six normal products resolve to
the exact canonical StoreModel object and matching store snippet name.

| Stable store ID | Canonical store | Existing products |
| --- | --- | --- |
| `store-tnagar-01` | Nalli Silks & Contemporary | `prod-chennai-03` |
| `store-nungam-02` | Moksha Designer Studio | `prod-chennai-01`, `prod-chennai-06` |
| `store-alwarpet-03` | Amethyst Design House | `prod-chennai-02`, `prod-chennai-05` |
| `store-annanagar-04` | Kalanikethan Studio | `prod-chennai-04` |

No records were merged by similar names. Existing identities, image references,
addresses, categories, ratings/status provenance and sample distances remain
unchanged. ProductCardData and integer minor-unit Money remain the price source;
there is no new price calculation. Existing Product Details can still display a
variant-specific price after selection without changing the catalog base price.

Isolated Product Details scenario fixtures can contain store IDs absent from the
normal catalog. Those IDs now lead to an honest not-found screen, not a guessed
boutique. A repository returning a store with a different ID is also rejected.

## Immutable store search/filter boundary

SearchController now accepts an optional `fixedStoreId`. Existing general Search
and Nearby Products omit it and retain their current behavior. Store catalogs
always supply it. It is enforced in query normalization, reset and every page/
facet request, and cannot be removed by an applied store chip/filter. A response
containing a product with a different store ID is rejected rather than rendered.

The unchanged shared filter sheet receives the current store's real facets,
`catalogFiltersOnly: true` and Recommended / Price low-to-high / Price high-to-low.
Category, brand and exact price filters use the existing pipeline. Unsupported
stock, size, delivery, newest and rating controls are not added to this page.
The sheet's store control remains part of its locked design; even a cleared or
edited draft cannot broaden the page beyond the route's fixed store.

Search runs within the current store. For example, searching Moksha's catalog for
Amethyst's jacket yields no results. Clearing filters keeps Moksha's ID. Draft/
apply/discard, facets, cancellation, retry and real pagination contracts are reused.
The preview has one or two products per store and no extra pages. Tests also
exercise genuine one-product pages drawn from the existing two-product scope.
The heading counts loaded products; no fabricated server total is claimed.

## Navigation and preserved state

Stable-ID root routes `/store/:id` and `/store` use the existing GoRouter.
The latter renders a missing-store state. Release/profile guards deny both
routes and their subpaths, retaining debug-only frontend access.

Minimal integration changes:

1. Home's existing `onOpenStore` is supplied by the router.
2. Nearby Stores accepts an optional open-store callback; its controller still
   records the selected ID and retains filters/scroll. Its standalone fallback
   remains safe when no navigation callback is supplied.
3. Categories' existing boutique callback pushes only `store.id`.
4. Product Details' existing boutique card pushes `details.product.store.id`;
   a missing association shows unavailable feedback. Its visual code is unchanged.
5. Store ProductCard opens the existing stable-ID Product Details route.

No whole store object or store name is serialized into the URL. No navigator or
bottom-navigation tab was added. Pushed pages keep the previous Home, Nearby
Stores, Categories or Product Details page mounted, including scroll/filters.
Wishlist remains the same shared provider.

Each Store Details page owns its own catalog session, even if a product opens a
second page for the same store. Returning restores the first page's query, sort
and offset instead of resetting it. Store lookup data can be shared safely while
interactive catalog state is isolated per pushed page. Notices are route-local.

## Locked components and regression handling

Hash comparison against the checkpoint confirms these are byte-for-byte unchanged:

- `core/widgets/product_card.dart` and `store_card.dart`.
- `core/widgets/filter_sheet_components.dart`.
- Search's `search_filter_sheet.dart` and Nearby Stores' `store_listing_filter_sheet.dart`.

The approved ProductCard/StoreCard golden passes without regeneration. No existing
catalog fixtures, assets, pubspec/dependencies, auth, Home UI, Categories UI,
Nearby Products, bottom navigation or filter-sheet visuals were edited.
The five changed existing implementation files are routing, route guards,
Nearby Stores' navigation hook, Product Details' boutique callback and the
optional SearchController boundary. See
`artifacts/store_details_changed_from_checkpoint.txt` and
`artifacts/store_details_locked_components.json`.

Two existing test flows were updated for newly implemented behavior: the router
test now checks `/store/example` as store-not-found while retaining unsupported-
route redirect checks; Nearby Stores' journey now opens the selected store and
backs into the same listing before checking Home restoration. Existing coverage
was retained and the new navigation expectations are stronger than the old notice.

## Verification and screenshots

- Measured initial suite: **252 passed**.
- Final suite: **272 passed**, including all prior cases and 20 new store tests.
- `flutter analyze`: **no issues**.
- Repository format check: **188 Dart files, 0 changes needed**.
- New tests cover canonical lookup, wrong/missing IDs, shared product/store
  associations and Money, all four entry points, fixed scope under filter edits/
  reset/facets, rejection of cross-store responses, genuine scoped pagination,
  wishlist sharing, nested same-store sessions, scroll restoration, store/catalog
  loading/error/retry, empty results and release guards.
- Layouts: 320×568, 412×915 and 768×1024, at 1× and 2× text with reduced motion.
  The shared ProductCard image remains 185 logical px.
- Android: `flutter drive --driver=test_driver/store_details_driver.dart
  --target=integration_test/store_details_test.dart -d emulator-5554` on
  **WearNow_Pixel_8_API_36 / Android 16 API 36**. The real normal-entry journey
  passes and captures the profile/catalog, search/filter, existing product screen,
  second boutique, scoped empty state and Categories/Product Details entries.
  It asserts authenticated user remains null and cart quantity remains zero.

Host and Android share `test/support/store_details_journey.dart`; test-only
failure adapters exercise error handling without adding production data or
services. Logs are in ignored `artifacts/store_details_*`.

| Capture | Evidence |
| --- | --- |
| [01 profile top](screenshots/store_details/01_store_profile_top.png) | Home → Nalli; correct canonical photograph, name and information |
| [02 information](screenshots/store_details/02_store_information.png) | Supported category, rating, address, sample distance/status and orange pin |
| [03 catalog](screenshots/store_details/03_store_product_catalog.png) | Store-specific query, exact shared price and saved wishlist heart |
| [04 Product Details](screenshots/store_details/04_product_from_store.png) | Actual catalog product opens existing Product Details |
| [05 boutique entry](screenshots/store_details/05_product_boutique_entry.png) | Product Details → same store; independent new catalog session |
| [06 second store](screenshots/store_details/06_second_boutique.png) | Nearby Stores → Moksha with its own products |
| [07 scoped empty](screenshots/store_details/07_scoped_search_empty.png) | A different store's jacket cannot leak into Moksha's search |
| [08 filters](screenshots/store_details/08_shared_catalog_filters.png) | Approved shared filter UI with supported price sort |
| [09 sorted catalog](screenshots/store_details/09_sorted_store_catalog.png) | Moksha's two actual products in exact price order |
| [10 Categories entry](screenshots/store_details/10_categories_store_entry.png) | Categories boutique opens the canonical Store Details page |
| [11 normal app review](screenshots/store_details/11_normal_debug_review.png) | Restored normal debug app, opened through Login → Debug Home → Moksha's actual Home store card |

The normal debug app is restored to `lib/main.dart` and left on Store Details for
visual review. Integration captures are unedited Flutter surfaces without Android
system bars. No error screenshots were manufactured in the normal catalog;
repository failures are exercised by host tests, and the real scoped empty state
is captured on Android.
Capture 11 is an unedited native Android screenshot including system bars.
Normal launch evidence is `artifacts/store_details_normal_launch.log`.
All captures were opened and visually reviewed against the source composition
and approved card/filter presentation.

## Known limits and future contracts

All store data is the existing explicitly identified Chennai preview catalog.
The new page displays DEMO provenance and a frontend-preview notice. Status and
distances are supplied sample fields, not live hours/GPS. No extra products,
description, inventory, verified reviews or policies were invented. Existing
illustrative photo limitations in Product Details remain unchanged.

Future authorized services must supply canonical ID lookup, authoritative
store-scoped product queries and facets, Money, real cursors/totals when available,
verified provenance and hours/distance freshness. Product/store IDs remain intact
for future separate boutique carts and one-store checkout; those operational
features are not implemented here. No Firebase, Supabase, HTTP API, live GPS,
payment, delivery, order or fake-authentication integration was introduced.

Stop for visual approval. No next feature or Stylist AI work is authorized here.
