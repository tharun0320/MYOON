# MYOON — Product Details backend (6 November 2026)

Status: **Backend foundation implemented and hosted-dev verified. Final catalog population, variant/image tests, purchase-flow dependencies and physical-phone acceptance pending.**
`wearnow-customer-dev` (`lwjkngivfhgkliqiucwv`) now has migrations 001–005 plus
`20261106175528_product_details`, mirrored in
[`supabase/migrations/`](../supabase/migrations/20261106175528_product_details.sql).
Proposal 007 (helpful votes) is **not** applied. No production changes; no
catalog rows were added or edited.

## Hosted verification (6 Nov 2026)
- Pre-check (read-only): hosted had only 001–005; every column/function 006
  uses existed (`store_open_state(p_store_id, p_at default now())`); none of
  the new objects existed; 6 products, 0 reviews.
- After apply: both RPCs SECURITY INVOKER, stable, `search_path=""`; execute
  for anon/authenticated only, not PUBLIC. The 4 new tables have RLS on, anon/
  authenticated select only, 0 rows. `reviews.body` readable, `author_id` not.
- As `anon` (rolled-back transaction): all 6 products return their real store,
  offer and price in paise; variants/images/reviews/size guide empty (nothing
  authored yet); unknown id → null; `get_home`, `search_catalog`,
  `search_stores` unaffected.
- Advisors: security — only the existing Auth "leaked password protection"
  warning (Auth setting, unchanged). Performance (INFO) — the two composite FKs
  on empty `offer_variant_stock` lack a covering index; new indexes unused (no
  traffic). Suggested follow-up, not applied: index
  `(offer_id, product_id)` and `(variant_id, product_id)` before stock data
  grows.
- Pixel 8 emulator (`integration_test/myoon_product_details_live_test.dart`,
  live config + `MYOON_PRODUCT_BACKEND=true`): repository loaded all 6 hosted
  products, unknown/malformed ids → null, real screen rendered with no preview
  note and honest empty sections. Captures:
  `docs/screenshots/myoon_product_details_live/` (local evidence).

## Gap analysis (hosted dev, before this work)
| Need | Hosted today | Resolution |
|---|---|---|
| Product by ID outside Home's featured list | None: app used the debug-only preview repository over `get_home` | `get_product_details` RPC (006) + `SupabaseProductRepository` |
| Description / attributes | Not stored | `products.description`, `products.attributes` (006) |
| Gallery | One `image_url` | `product_images` (006) |
| Variants and stock | None; offer-level `in_stock` only | `product_variants`, `offer_variant_stock` per store offer (006) |
| Size guide | None | `product_size_guides`, `source` required (006) |
| Reviews | Rating + status, no text, 0 rows | `reviews.body` (006); identity never returned |
| Helpful votes | None | Separate proposal 007 (`review_helpful_votes`), optional |
| Cart / wishlist / orders | No tables | Unchanged, out of scope |

## Proposal files
- [`supabase/proposals/006_product_details.sql`](../supabase/proposals/006_product_details.sql):
  schema additions, RLS (public read follows the parent product/offer/store
  visibility; select-only grants), `get_product_details(p_product_id, p_store_id)`
  and `get_product_reviews(p_product_id, p_offset, p_limit)`. SECURITY INVOKER,
  `search_path=''`, execute for `anon`/`authenticated` only, `22023` on bad input.
  Rollback block at the end of the file.
- Uncommitted proposal 007:
  one vote per signed-in customer per published review; voters private; counts
  via a narrow SECURITY DEFINER aggregate. Not wired in the app.

006 was applied as version `20261106175528`. Do not reapply 001–006.

## Local verification (disposable Docker `supabase/postgres:17.11.0.006`)
Migrations 001–005 + `seed/home_demo_dev_only.sql` + 006 + 007 applied cleanly.
- `tests/product_details_local_only.sql`: 55 checks — non-featured lookup,
  in-stock-first offer choice, per-store stock, variant price override, inactive
  variants hidden, hidden/offer-less/suspended-only products return null,
  child rows of hidden products hidden at table level, published-only rating and
  reviews without reviewer identity, paging, invalid input, no anon/authenticated
  writes, invoker/search_path/grants, RLS on, `search_catalog`/`search_stores`
  unaffected. Seed product: no invented images, variants, text or reviews.
- `tests/review_helpful_votes_local_only.sql`: 10 checks.
- `tests/product_details_rollback_local_only.sql`: 5 checks — documented rollback
  of 007 then 006 leaves `get_home`, `search_catalog`, `search_stores` working.
- Regression with 006/007 applied: home_catalog 32, home_hours_exceptions 8,
  home_hours_migration_safety 18, search_catalog 57, search_stores 55,
  profiles (rc 0) — all passed.

## Flutter integration
- `lib/features/products/data/repositories/supabase_product_repository.dart`:
  typed mapping of the RPC payload to the existing `ProductDetails`; malformed
  IDs never sent; null = not found/not published; failures are typed `AppError`s
  with no preview fallback; reviews without text count in the rating only;
  reviewer shown as "MYOON customer"; size guide only with a stated source.
- Gate: `ProductBackendConfig.enabled` = `MYOON_PRODUCT_BACKEND` &&
  `WEARNOW_NEW_DEV_AUTH_APPROVED`. Default builds keep the preview repository.
  **Do not pass `MYOON_PRODUCT_BACKEND=true` until 006 is applied**, or every
  product will show the error state.
- "Explore Similar Styles": the category tag now opens Search with the
  structured `categoryId` filter; the sub-category tag still searches text.
- No visual change; Home, Search, Categories, ProductCard and StoreCard untouched.

## Cart, wishlist, Buy Now audit
- Cart: local preview only. `CartPreviewPolicy` accepts only explicitly demo,
  debug-build items with known quantity, so live products are refused with
  "nothing was added". Correct until a cart backend is approved.
- Wishlist: in-memory `Set<String>` of product IDs; works for live IDs; not
  persisted. Buy Now: disabled "Coming soon" outside the demo. No Checkout/Orders.

## Flutter checks run
`flutter analyze --no-pub` clean; `flutter test --no-pub` 852 passed (14 new:
`supabase_product_repository_test.dart`, `live_product_details_screen_test.dart`,
contract fixture captured from the local database). Release APK built with
Home/Search/Product backend flags. Initial pre-deployment run excluded the device/emulator journey against
live data (the subsequent hosted emulator journey is recorded above).

## Remaining (each needs owner approval)
1. Real descriptions, variants, stock, photos and size guides from verified
   store data (none invented); then re-verify a product with options live.
2. Optional: the two `offer_variant_stock` FK indexes; proposal 007.
3. Turn `MYOON_PRODUCT_BACKEND=true` on in the owner's dev builds (phone
   verification not done; emulator only).
