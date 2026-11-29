# MYOON Final Completion — Stage 1: Store & Nearby Catalog Release Hardening

12 November 2026 · Claude · frontend only. No hosted Supabase changes, no SQL
deployment, no Orders/Cashfree/AI work, no new dependencies, nothing committed.
Builds on the uncommitted 11 November partial fix (live repositories) found in
the working tree, which this task verified, completed and tested.

## Root causes

| # | Finding | Exact cause |
|---|---|---|
| 1 | Store Details `UnsupportedError` in release | `storeRepositoryProvider` always returned `PreviewStoreRepository`, whose `getById` throws `UnsupportedError('Store preview is debug-only')` when `!kDebugMode`. Its product catalog used `searchRepositoryProvider`, which in a build without the Search backend returned `PreviewSearchRepository` (throws `'Local Search is debug-only'`). |
| 2 | Nearby Stores fails in release | `nearbyStoresRepositoryProvider` always returned `PreviewNearbyStoresRepository` → `UnsupportedError('Nearby Stores is debug-only')`. |
| 3 | Nearby Products fails in release | `nearbyProductsRepositoryProvider` always returned `PreviewSearchRepository.nearby(...)` → `UnsupportedError('Local Search is debug-only')`. |
| 4 | Store Details depends on the Home carousel | `PreviewStoreRepository.getById` searched only `getHomeData().nearbyStores`; any store not in that list was "not found". |
| 5 | (found during verification) ~40 s spinner on a store failure | Riverpod 3 automatically retries any `Exception` (incl. `AppError`) up to 10× with back-off, keeping `storeDetailsProvider` in *loading*; unit tests hid it because fake time skipped the retries. |
| 6 | (found during verification) false "preview" copy | "Preview catalog" pill (Nearby Stores) and "Nearby preview · sample distances · no live inventory" (Nearby Products) showed over live data and over the release unavailable state; Store Details "not found" copy said "preview catalog". |

All three routes are also denied outside debug by `navigationPreviewRedirect`
when auth is **not** configured, so in practice the crash path was a configured
(signed-in) release build reaching the preview repositories.

## Implementation

Repository selection (same rule for all catalog providers):
live Search backend (`MYOON_SEARCH_BACKEND` + `WEARNOW_NEW_DEV_AUTH_APPROVED`)
→ server-backed adapter; otherwise debug → existing preview adapter; otherwise
→ `Unavailable*Repository` that fails with typed
`AppError(serviceUnavailable)`. Release never constructs a preview adapter.
`catalogPreviewAllowedProvider` (default `kDebugMode`) makes the release branch
testable; `catalogUsesPreviewProvider` gates every "preview" label.

**Store by ID** — `SearchStoreRepository` resolves any store id through the
deployed `search_stores` RPC (paged 50 at a time, bounded by the server's
offset cap 1000 and reported total), forwarding verified customer coordinates
for distance. Logo, rating, open/closed/unknown status, distance and verified
flags come from the server's `StoreModel` JSON; nothing is invented. A blank,
invalid or deleted id → "Store not found · This store is unavailable or no
longer listed." with Back to Home. Failures → "Unable to load this store." +
kind-based message (offline / timeout / unavailable) + Try again, no hidden
retries. Both full-screen states now centre the message and keep the existing
`FloatingBackButton`. Store → Product Details navigation unchanged
(`/product/:id`).

**Nearby Stores** — `SearchNearbyStoresRepository` over `search_stores`:
`nearest` with verified coordinates, otherwise `recommended` without sending or
inventing a location; no radius. Existing client-side search, filter sheet,
sort, store-card navigation, loading skeleton, empty and error/retry states
reused; error text now uses typed copy (e.g. "You’re offline. Check your
connection and try again."). One page of up to 50 stores (server maximum).

**Nearby Products** — the live `search_catalog` repository through the existing
Search controller (location attached by the controller; `recommended` maps to
the server's distance-aware `relevance`). Filters, sort, pagination, wishlist
hearts and Product Details navigation unchanged.

**Search fallback** — `searchRepositoryProvider` now returns
`UnavailableSearchRepository` in a non-debug build without the Search backend
(was the throwing preview), which also covers Store Details' catalog.

### Files modified in this task (on top of the 11 Nov partial work)
- `lib/features/search/presentation/providers/search_providers.dart` — release fallback, `catalogPreviewAllowedProvider`, `catalogUsesPreviewProvider`.
- `lib/features/stores/presentation/providers/store_providers.dart` — preview gate via provider; `storeDetailsProvider` `retry: null`.
- `lib/features/stores/presentation/screens/store_details_screen.dart` — typed error description, mode-aware not-found copy, centred states with back control, state keys.
- `lib/features/nearby_stores/presentation/nearby_stores_controller.dart` — preview gate via provider; typed error copy.
- `lib/features/nearby_stores/presentation/nearby_stores_screen.dart` — "Preview catalog" pill and invalid-store snackbar only over the preview adapter.
- `lib/features/nearby_products/presentation/nearby_products_providers.dart` — preview gate via provider.
- `lib/features/nearby_products/presentation/nearby_products_screen.dart` — preview disclaimer only over the preview adapter.
- New: `test/features/stores/store_nearby_release_safety_test.dart` (17 tests), `integration_test/myoon_store_nearby_release_test.dart`, `test_driver/store_nearby_release_driver.dart`.
- From the 11 Nov partial work (kept, verified): `lib/features/stores/data/repositories/{search,unavailable}_store_repository.dart`, `lib/features/nearby_stores/data/{search,unavailable}_nearby_stores_repository.dart`, `lib/features/search/data/repositories/unavailable_search_repository.dart`, `test/features/stores/store_lookup_release_test.dart`.
- Recovery copies of the pre-task versions: `backups/stage1_store_nearby_before/` (git-ignored).

No UI redesign: Login, Home, Search, Categories, Stylist, Profile, Cart,
Checkout, bottom navigation and the locked StoreCard/StoreInformation are untouched.

## Verification (executed)

Logs in `artifacts/stage1_store_nearby/`.

| Check | Result |
|---|---|
| `flutter analyze` | No issues (exit 0) |
| Focused: `test/features/stores/store_nearby_release_safety_test.dart` | 17/17 — release fallback for all providers (no Home/preview reads), Store Details/Nearby Stores/Nearby Products controlled unavailable states, no hidden retries, store absent from Home found on page 2, product tap → `/product/:id` for that store, blank/deleted ids, network failure + retry, empty store catalog, not-found back control, Nearby Stores live list/empty/offline+retry/open-by-id, account switch (root scope keyed by user → fresh load, no reused query), Nearby Products live/empty/open product |
| Related suites (stores, nearby_stores, nearby_products, search) | 195 passed before the last screen tweak; stores+nearby 92 after |
| Full suite `flutter test` | **1258/1258 passed** (baseline 1241 + 17) |
| Debug APK (dev config + Search/Home/Product flags) | Built |
| Release APK (same flags) | Built, `app-release.apk` 75.7 MB |
| Pixel 8 emulator, **profile mode** (`kDebugMode == false`, real providers, live dev catalog, publishable key, no session) `integration_test/myoon_store_nearby_release_test.dart` | **Passed**. 6 stores, 6 nearby products, store-by-id 3 products, product tap opened Product Details, invalid id → not found; forced no-catalog → all three screens show controlled errors, no exception |
| Release APK installed on emulator and launched | Process alive, 0 `FATAL EXCEPTION` / `UnsupportedError` / unhandled exceptions in logcat; lands on Login (signed out) |

Release mode itself has no VM service for a test driver, so the screen journeys
ran in profile mode, which compiles the same non-debug branches. The
signed-in release APK walkthrough was not performed (no agent sign-in).

Screenshots (`docs/screenshots/myoon_store_nearby_release/`, inspected):
01 Nearby Stores live · 02 Store Details from Nearby · 03 Store Details by id ·
04 Product Details from store · 05 invalid id · 06 Nearby Products live ·
07/08/09 no-catalog states · 10 release APK launch. Owner visual review pending
(only the Store Details error/not-found layout changed visually).

## Remaining backend blockers / follow-ups
1. **Store-by-ID RPC (recommended, not deployed).** `search_stores` has no id
   filter, so lookup pages up to 21 calls for a large catalog (dev has 6
   stores → 1 call). Requirement: `public.get_store(p_store_id text, p_lat
   double precision default null, p_lng double precision default null) returns
   jsonb` — `security invoker`, `stable`, `search_path = ''`, granted to `anon`
   and `authenticated`, returning one object in the exact `search_stores` store
   JSON shape (id, name, category, address, imageUrl/logoUrl, isDemo,
   isVerified, ratingSummary, open/closed/unknown status, distanceKm only when
   `location_verified`), `null` for unknown/hidden stores, 22023 on bad
   coordinates. The client contract (`StoreRepository.getById`) is already in
   place; only the adapter changes. Needs owner approval for hosted change.
2. **Nearby Stores pagination** beyond 50 stores is not implemented (server
   max page 50); fine for the current catalog.
3. **Off-carousel live check:** all 6 dev stores are in the Home carousel, so
   the live emulator run resolved a store by id through `search_stores` but
   could not pick a non-carousel one; non-carousel lookup is covered by unit
   and widget tests (store on page 2 of a 61-store catalog, empty carousel).
4. **Dev catalog hygiene:** hosted dev exposes `store-stage2-tn` "Stage 2 TN
   Boutique (Synthetic Test Only)" (Gate C fixture) to customers. Not changed.
5. **Store Information copy:** the locked `StoreInformation` widget always
   shows "Frontend preview · … no live inventory" (demo-flag driven). Truthful
   for DEMO dev data; needs an owner decision before production.
6. **Product Details** in a release build without `MYOON_PRODUCT_BACKEND` still
   uses the debug-only preview (error state, not a crash); release builds must
   include that flag. Out of Stage 1 scope.
7. Authenticated, signed-in release-APK walkthrough on a device remains
   owner-run (no sign-in performed by the agent).
