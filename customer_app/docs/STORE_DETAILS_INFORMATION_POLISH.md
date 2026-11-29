# Store Details — location, description and filter trigger

26 October 2026. Focused follow-up to `STORE_DETAILS_WN_UI_IMPLEMENTATION.md`.

## Changes

- The location line follows `WN_UI/src/screens/StoreCatalogScreen.jsx`: brand
  orange pin, 12 px Plus Jakarta Sans, darker semibold metric distance, light
  separator dot and muted slate-blue address. The full address wraps naturally.
  Missing/invalid distance and blank address are omitted without an orphan dot.
- A plain, left-aligned description appears 10 dp below location, using 12 px
  Plus Jakarta Sans, slate-blue text and 1.375 line height. It has no card,
  decoration, ellipsis or fixed line count. Missing/blank descriptions disappear.
- StoreModel now accepts optional `description` and `descriptionSource`, including
  JSON round-trip. StoreRepository still returns the canonical Home record.
  Descriptions were previously absent. The four distinct development paragraphs
  live in `home/data/fixtures/store_description_preview_fixtures.dart` and only
  reference products/categories already present in the sample catalog. They are
  marked `HomeDataSource.demo` and visibly prefixed **Sample description**.
  No generic paragraph is supplied for stores lacking a description, and no
  WN_UI Manhattan descriptions or real-business claims were copied.
- Only the Store Catalog filter trigger changed. It reuses Nearby Stores'
  existing styling: `AppColors.primaryLight` (#F3E8FF), `AppColors.primary`
  (#5B21B6), 16 dp corners, purple/lavender border, centered 20 dp tune icon,
  orange count badge and standard Material press feedback. The requested catalog
  target is 48×48 dp, centered beside the 44 dp search field. Press transition
  duration is 100 ms and respects reduced motion.
- The active badge excludes the immutable store constraint and counts only
  applied product filters. Tapping still opens the unchanged approved
  SearchFilterSheet; fixed-store enforcement is unchanged.

## Boundaries and verification

No other screen's UI was edited. Checkpoint byte comparisons confirm unchanged
ProductCard, StoreCard, shared filter components, both filter sheets and Nearby
Stores. The only shared additions are optional description data and a theme
border token; existing widgets ignore those optional description fields.
Checkpoint: `backups/store_location_description_before/working-copy.tar`.

`flutter analyze`: **no issues**. `flutter test`: **277 passed** (272 previous
tests plus five focused description/location/filter checks). The focused tests
cover repository copy/provenance, round-trip, field omissions, distinct inline
styles, full wrapping at 320 px / 2× text, button geometry/alignment, real shared
sheet application, active counts and store-scoped product results. Existing
approved card goldens pass without regeneration. Format check passed.

The normal debug app was verified on **WearNow_Pixel_8_API_36 / emulator-5554**.
Opened Store Details, inspected the location/description and trigger, opened the
actual shared filter sheet, selected Womenswear, applied it and confirmed an
active badge with the original Nalli store scope/product retained. The app is
left on Store Details with that active filter for visual review.

Native, unedited screenshots with Android system bars:

- [Location, description and inactive trigger](screenshots/store_details/12_location_description_filter.png)
- [Applied filter and active trigger](screenshots/store_details/13_active_catalog_filter.png)
- [Existing shared sheet](screenshots/store_details/14_approved_shared_filter_sheet.png)

Logs and byte comparisons: ignored `artifacts/store_details_polish_*` and
`artifacts/store_polish_*.xml`. No backend, live inventory/GPS or authentication
changes were introduced. WN_UI remains read only. Stop for visual review.
