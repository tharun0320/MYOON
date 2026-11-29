# Myoon Categories — live catalog and structured navigation (6 Nov 2026)

Status: owner approved and frozen. UI/UX and live catalog integration are complete on the development project.

## Audit
- `public.categories` (migration 002): `id`, `name`, `slug`, `fashion_group`
  (`all`/womenswear/menswear/streetwear/footwear/luxury/accessories),
  `image_url` (null in dev), `display_order`, `is_active`; RLS
  `categories_public_read` = active rows for anon/authenticated.
- Products carry `category_id` (FK) and `fashion_groups[]` (several allowed).
- `search_catalog(p_category_ids)` (004) matches `category_id = any(ids)` or
  overlapping fashion groups of those categories — the same membership Home's
  `get_home` uses. No new taxonomy, RPC or index needed.
- Hosted dev migrations: 001-004 and `20261106053715_search_stores` (005),
  applied outside this session; definition identical to the proposal, now
  mirrored in `supabase/migrations/`.

## Six-card mapping (validated on hosted dev, anon role)
| Card | Catalog id | fashion_group | Products (dev) |
|---|---|---|---|
| Women | cat-womenswear | womenswear | 3 |
| Men | cat-menswear | menswear | 2 |
| Streetwear | cat-streetwear | streetwear | 1 |
| Footwear | cat-footwear | footwear | 1 (Kolhapuri sliders: by category, not name) |
| Luxury | cat-luxury | luxury | 3 |
| Accessories | cat-accessories | accessories | 2 |
Mixed products appear in each of their groups (e.g. the shacket in Men and
Streetwear). "All Items" (`cat-all`) is not a card.

## Flutter
- `SupabaseCategoriesRepository`: bounded select of `categories` (no `all`,
  ordered by `display_order`, ties by id, max 50), typed rows, AppError mapping,
  10 s timeout. Live with the Home backend flag; preview stays separate and a
  live failure never falls back to preview.
- `CategoryCardModel.fromCatalogRow` (+ `fashionGroup`); no counts.
- `CategoryArtwork`: backend `image_url` first, else the approved bundled photo.
- Tap → `/search?categoryId=<id>&categoryName=<card title>`; Search applies the
  existing category filter (`onSuggestionTapped`), shows the removable
  "Category: <name>" chip, Products tab, no keyboard; malformed ids ignored.
- Preview fixture ids aligned with the catalog (`cat-womenswear`...).

## Verification
- `flutter analyze --no-pub` clean; `flutter test --no-pub` 792 passed.
- Emulator (Pixel 8 API 36): `integration_test/ux_failure_recovery_test.dart`
  1/1 passed (dev failure controls, preview data). Not run on the owner phone:
  `flutter test` uninstalls the app afterwards.
- Owner phone (live dev): six cards in catalog order; each tap shows its chip
  and 3/2/1/1/3/2 products; chip removal → 6; Product Details and Back work.
- Bug found and fixed on device: postgrest-dart `order()` defaults to
  descending; now explicit ascending plus a client-side sort and a test.

## Open
- Zero-result categories: none in dev data (covered by widget tests only).
- Stores tab stays empty for a category (stores follow text queries).
