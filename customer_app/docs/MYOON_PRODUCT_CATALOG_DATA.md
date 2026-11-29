# MYOON — Stage 3: Product catalog data and variant verification (6 Nov 2026)

Status: **fixture data populated on hosted dev (owner approval, 7 Nov 2026).**
No production change. 007, the optional indexes and the `prod-chennai-03`
category fix were not applied.

## Hosted population (7 Nov 2026)
- Pre-checks: 0 `devfx-*` products/stores; latest migration `20261106175528`;
  both Pexels photo URLs returned 200 `image/jpeg` (181 KB, 356 KB).
- Ran [`data_hosted_dev_product_fixtures.sql`](../supabase/proposals/data_hosted_dev_product_fixtures.sql)
  as one transaction via `execute_sql` (data only, not recorded as a
  migration); its in-transaction anon post-checks passed and it committed.
- Row counts after: stores 4→5, products 6→9, offers 6→9, product_images 0→4,
  variants 0→10, stock rows 0→10, size guides 0→1, **reviews still 0**;
  migrations unchanged.
- Independent anon check (rolled back): dress S/Red 3, M/Red 2, L/Red sold out,
  S/Blue 4 at ₹2,599, M/Blue sold out, L/Blue 1; photos Red then Blue; store
  "MYOON Dev Fixture Store"; tote has no variants; kurta XL sold out, chart
  source shown, 0 reviews; Home still 6 featured with no fixtures; Search
  finds the 3 fixtures and Stores search the fixture store (expected);
  `prod-chennai-03` unchanged.
- Security advisors: only the existing Auth leaked-password warning.
- Cleanup when no longer needed: the CLEANUP block at the end of the data
  proposal (deletes the 3 products, cascading, and the store).
- **Later image correction (7 Nov, owner-approved, separate session):** the
  dress photos now reference edited development-fixture images in the
  `dev-fixture-images` Storage bucket instead of the Pexels URLs above (one
  per color). Provenance and rollback:
  [execution report](MYOON_PRODUCT_FIXTURE_IMAGES_LIVE.md),
  [correction proposal](MYOON_PRODUCT_FIXTURE_IMAGE_CORRECTION.md).

## 1. Catalog audit — hosted `wearnow-customer-dev` (read-only)
| ID | Name | Store / offer | Price (orig) | Image |
|---|---|---|---|---|
| prod-chennai-01 | Pure Raw Silk Kanjivaram Kurta | store-nungam-02 Moksha Designer Studio / offer-prod-chennai-01 | ₹3,499 (₹4,999) | bundled asset `kurta_red.jpg` |
| prod-chennai-02 | Handloom Linen Nehru Jacket | store-alwarpet-03 Amethyst Design House | ₹2,899 (₹3,899) | Unsplash |
| prod-chennai-03 | Zari Border Tissue Banarasi Dupatta | store-tnagar-01 Nalli Silks & Contemporary | ₹1,850 (₹2,400) | Unsplash |
| prod-chennai-04 | Classic Embroidered Silk Saree | store-annanagar-04 Kalanikethan Studio | ₹6,200 (₹7,500) | Unsplash |
| prod-chennai-05 | Handcrafted Kolhapuri Leather Sliders | store-alwarpet-03 Amethyst Design House | ₹1,450 (none) | Unsplash |
| prod-chennai-06 | Relaxed Indigo Cotton Shacket | store-nungam-02 Moksha Designer Studio | ₹2,199 (₹2,999) | Unsplash |

All six: `is_demo`, active, featured, one approved in-stock offer each.
**Missing for every product:** description, attributes, gallery rows
(`product_images`), sizes, colors, variants, variant stock, variant images,
size guide, reviews (0 rows).

**Data issue:** `prod-chennai-03` has `category_label` "Accessories & Bags" but
`category_id` `cat-womenswear`; its category tag therefore opens the
Womenswear filter. Fix options are in the data proposal (owner decision).

**Why not enrich these six:** their stores carry real Chennai business names;
adding sizes/stock to them would invent merchant inventory. Representative
data uses separate, labelled fixtures instead.

## 2–3. Development fixtures prepared
- [`supabase/seed/product_details_dev_fixtures_local_only.sql`](../supabase/seed/product_details_dev_fixtures_local_only.sql):
  local disposable DB only (refuses any database with Supabase migration
  history — verified). Products, all "DEV FIXTURE", `is_demo`, not featured:
  - `devfx-dress-red-blue`: Red/Blue × S/M/L; L/Red and M/Blue sold out;
    S/Blue priced ₹2,599 (others ₹2,499); two photos per color.
  - `devfx-tote-plain`: no options, in stock, no reviews.
  - `devfx-kurta-sized`: S/M/L/XL (XL sold out); size chart sourced
    "MYOON development fixture (not a brand chart)"; 3 published reviews
    (2 written, 1 rating-only) + 1 pending, bodies marked `[DEV FIXTURE]`.
- Photo URLs use the reserved `.invalid` domain; Flutter tests map them to the
  bundled licensed red/blue photos.
- Payloads captured from the local RPC:
  `test/features/products/fixtures/get_product_details_devfx-*.json`.

## 4. Color-to-image switching (Flutter, real screen + captured payloads)
- Default S/Red: gallery = Red photos only, 1/2, Red price.
- Blue: gallery = Blue photos only, index reset to the first photo, S/Blue price.
- Back to Red: Red photos and price again.
- Mapper: `imagesForColor('Red')` = the two Red URLs, `('Blue')` = the two Blue.

## 5. Size and stock
- Default prefers an available S (dress S/Red; kurta S).
- Choosing L while Red is selected moves to L/Blue (L/Red sold out); Red is
  marked "sold out in size L" and cannot be tapped; choosing M while Blue is
  selected moves to M/Red. A 7-step tap sequence only ever lands on in-stock
  variants and the bottom-bar price always equals that variant's price.
- Kurta XL is disabled ("Size XL, sold out") and tapping it changes nothing.
- Tote: no selectors, 1/1 photo, empty-review state.
- Cart: sold-out (L/Red, M/Blue), incomplete and nonexistent (XL/Red)
  combinations are rejected by `CartPreviewPolicy`; valid live combinations are
  still not saved (the cart is the local demo preview; no cart backend).
- Descriptions, attributes (Fabric/Care text; Fit line), the sourced size
  chart and the two written reviews render from SQL; rating = 4.0 from 3
  published reviews; the rating-only review creates no card; pending absent.

## 6. Security verification (local)
RLS: anon cannot restock, add photos or edit descriptions; authenticated cannot
delete variants or edit size guides; deactivating a product hides it and its
variants/photos; no reviewer identity in payloads; fixtures absent from Home.

## 7. Test counts
| Check | Result |
|---|---|
| `flutter analyze --no-pub` | No issues |
| Full `flutter test --no-pub` | 865 passed (13 new: `live_variant_fixtures_test.dart`) |
| — Home / Search / Categories / Products folders | 67 / 104 / 40 / 103 passed |
| SQL (fresh Postgres 17.11, migrations 001–006 + seed) | profiles ok; home_catalog 32; hours_exceptions 8; hours_migration_safety 18; search_catalog 57; search_stores 55; product_details 55; rollback 5 |
| SQL after loading fixtures | product_details_fixtures 23 (new); product_details 55 |
| Fixture seed guard on a DB with migration history | refused (exit 3) |

Notes: the profiles suite counts all auth users, so it must run before the
fixture seed (which adds 4 local fixture reviewers). The rollback rehearsal now
skips 007 when it is not applied (hosted state).

## 8. Proposed hosted-dev data changes — [`supabase/proposals/data_hosted_dev_product_fixtures.sql`](../supabase/proposals/data_hosted_dev_product_fixtures.sql)
- **Rows:** 1 store `devfx-store` (approved, demo, no location so it is not in
  nearby lists), 3 products, 3 offers, 4 photos, 10 variants, 10 stock rows,
  1 size guide. **No reviews.** Same IDs/values as local, except the store.
- **Assets:** the two Pexels photos already bundled (Pexels License; see
  `assets/images/products/ATTRIBUTION.md`), referenced on the Pexels CDN like
  the existing seed's Unsplash photos — one photo per dress color. More photos
  per color need owner-supplied, licensed images. Alternative: upload to a new
  public Storage bucket (remote resource creation, separate approval).
- **Expected inventory:** S/Red 3, M/Red 2, L/Red 0 (sold out), S/Blue 4 at
  ₹2,599, M/Blue 0 (sold out), L/Blue 1; kurta S 5, M 5, L 2, XL 0.
- **Procedure:** read-only pre-checks (no `devfx-*` rows, latest migration
  `20261106175528`, photo URLs return 200) → one transaction with in-transaction
  anon post-checks that abort on failure.
- **Cleanup:** delete the 3 products (cascades) and the store; verify 0 rows.
- **Dry run (local, fresh DB with 001–006 + seed):** the script committed with
  its post-checks passing (2 sold-out dress variants, 2 photos, fixture store);
  the cleanup left 0 fixture rows and the original 6 products.
- **Visible effect on hosted dev:** fixtures appear in Search results, category
  filters and Stores search, clearly named "DEV FIXTURE"; Home is unchanged
  (not featured). Frozen screens' code is untouched.
- **After population:** run `myoon_product_details_live_test` with the fixture
  IDs on the emulator — Red/Blue switching, sold-out L/Red and M/Blue, S/Blue
  price, tote without options, kurta chart source and empty reviews.

## 9. Approval required
1. Run the hosted-dev data proposal (and accept fixtures showing in dev
   Search/Stores), or keep fixtures local only.
2. Photo source: Pexels CDN (recommended) or a new Storage bucket.
3. `prod-chennai-03` category fix: `cat-accessories` or label "Womenswear".

## 10. Hosted emulator recheck — 7 November 2026

The minimal live Product Details smoke and the complete fixture journey each
passed on Pixel 8. Final focused host regression: 224 passed. Analysis clean.
Diagnostic logs and six screenshots are in artifacts/product_fixtures_emulator.
The test now mounts UI before optional screenshot conversion, waits for the
default-selection frame and scrolls before checking lazy description content.
All blocking steps have explicit limits. No database or fixture changes.

Photos load from Pexels and match Red and aqua-blue. Both are kurta outfits,
so the existing Midi Dress fixture title is illustrative and not accurate
merchant photography. Home/Search/Categories live repository checks passed,
along with their existing host widget/navigation tests.
