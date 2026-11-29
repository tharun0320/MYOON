# Myoon store logos and store identity — 4 November 2026 (Claude)

Frontend only. The approved two-layer StoreCard, its badges, rating row, category
and DEMO label are unchanged; the only visual addition is a store logo.

## Data (StoreModel, no duplicate model)
Added optional `logoUrl` (network URL or bundled asset) and `isVerified`, with
JSON `logoUrl`/`isVerified`. Existing optional `distanceKm`, `openStatus`
(trusted source required), `ratingSummary` (trusted source and count > 0
required), `address` are reused. Preview fixtures carry **no** logos and no
verification: no approved store/brand logos or verification data were supplied,
so nothing was invented. Future backend: per store `logoUrl` (store- or
client-approved, ideally a small thumbnail), `isVerified` from a trusted
process, plus the existing distance, open-status and rating fields.

## Components
- [StoreLogo](../lib/core/widgets/store_logo.dart): round ivory frame, contained
  (never cropped/stretched) image decoded at display size; missing, loading and
  failed logos show the terracotta storefront mark. `StoreVerifiedBadge` renders
  only for `isVerified == true`, with an accessible label.
- StoreCard: logo 34 dp left of name + address (no added height; long names
  ellipsize). Distance badge stays bottom-left and Open/Closed top-right (10 dp
  inside the 1 dp border); both still hide when data is missing/untrusted.
- Store Details: same logo at 52 dp beside the name, verified badge when true,
  and "Hours unavailable" when no trusted status exists.
- Search: store suggestions show logo, name, address · distance, rating and
  Open/Closed when trusted, and open Store Details (`SearchScreen.onOpenStore`,
  wired in routes). Without the callback they keep store-scoped search.

## Verification
Analyze clean; 671 tests, including new store logo/card and Search identity
tests (missing/asset/failed logo, verified true/false, 800 m / 2.1 km / missing
distance, open/closed/unknown, rating vs no reviews, long name at 1.5×, unchanged
card height, Store Details callback). Approved-card golden regenerated after
inspection (logo added; card height unchanged). Pixel 8 `myoon_store_identity_test`
passed: Home card, horizontal store scroll, Search "Moksha" store row, Store
Details logo; captures in `docs/screenshots/myoon_store_logos/`. A real logo was
verified in widget tests only, as no approved logo asset exists.

## Badge refinement — 4 November 2026
Positions, pill shape, dot, pin and spacing unchanged; style only, in the shared
`StoreOpenStatusBadge` / `StoreDistanceBadge` (Home, Nearby Stores, Store Details).
- Distance: cocoa #3E2C23 at 92% (white text 13.2:1), peach #F8DDD0 pin, 500 text.
- Open: opaque ivory #FFF9F4, #237A52 dot and 600 text (5.1:1), lighter shadow.
- Closed: same pill, #69473D text (7.8:1), #8C655A dot. Unknown/untrusted status
  is still hidden, never "Open now".
- Both pills 21 dp high (5 dp vertical padding); screen-reader labels
  "Store status: …" and "Distance: … away". Tokens `AppColors.statusOpen`,
  `statusClosed`, `statusClosedDot`.
Verified: analyze clean, 672 tests (new badge style/height/label test), golden
regenerated after inspection, Pixel 8 store journey passed; captures
`docs/screenshots/myoon_store_badges/`.

