# Myoon Search — status 5 November 2026 (Claude)

Owner-approved scope: Search UI corrections, then real database-wide search on
the existing Supabase catalog. Home, Login, shared ProductCard/StoreCard
layouts and navigation are unchanged.

## Stage 1 — UI corrections (done, automated tests only so far)
1. "Local preview · no live inventory" shows only with the on-device preview
   adapter; live results keep their DEMO labels.
2. Store rows use the StoreCard status colours (turquoise dot/AA turquoise
   text when open, `statusClosedDot`/`statusClosed` when closed), never crimson.
3. Submitted results show a compact **Stores** section above Products.
4. `SearchStoreRow` (shared by suggestions and results): logo, full name,
   category, address/distance, rating and status.
5. Store names wrap with no line limit.
6. Size filter hidden while the catalog has no size data.
7. Rating, In Stock Only and Open Stores Only stay disabled until the backend
   reports the capability (`verifiedRatings`, `verifiedInventory`,
   `verifiedStoreHours`); they can no longer empty a result.
8. Distance appears only when the backend computed it from verified store
   coordinates and a customer location; Search passes the location through.
9. Filter sheet barrier, thumb shadow and thumb fill use `AppColors.scrim`,
   `shadowXl` and `surface`.
10. Recent searches persist on the device (`shared_preferences` 2.5.6, already
    resolved through supabase_flutter; now declared directly), per user/guest,
    max ten, clearable, never logged or sent. Saving happens in the background
    so searching never waits on storage.

## Stage 2/3 — backend (`supabase/proposals/004_search_catalog.sql`, sha256 cca58214…)
Two read-only SECURITY INVOKER RPCs (existing RLS decides visibility):
- `search_catalog`: products (+ first-page stores and facets), case-insensitive
  partial multi-term matching over product name/brand/category/sub-category,
  category name and offering store names (`strpos`, so input is never a
  pattern); filters: store, categories, fashion groups, brands, price (paise),
  in stock, open now (`store_open_state`), minimum rating (published reviews);
  sorts: relevance, price asc/desc, newest (`created_at`), nearest (only with
  coordinates, otherwise falls back and reports `effectiveSort`); bounded
  offset paging (limit ≤ 50, offset ≤ 1000) with stable tie-breakers.
  Out-of-stock offers are included but labelled `OUT_OF_STOCK`.
- `search_suggestions`: products/brands/categories/stores for ≥ 2 characters.
- Validation: query ≤ 100 chars and ≤ 8 terms, paired/bounded coordinates,
  known fashion groups/sorts, price order, rating 1–5 (errcode 22023).
- No tables, policies, extensions or indexes. At the current catalog size
  sequential scans are cheapest; trigram GIN indexes are the planned next step
  once the catalog reaches thousands of products.

Local disposable Postgres 17.11 (Supabase image, 127.0.0.1, container removed):
all migrations + demo seed + 004; `supabase/tests/search_catalog_local_only.sql`
**57/57 PASS** as anon/authenticated in a rolled-back transaction (partial,
case-insensitive, store-name terms, wildcard literal, 25 products beyond Home's
limit with non-overlapping pages, filters, sorts, distance only with location,
stores, facets/capabilities, suggestions, 11 invalid-parameter rejections,
no anon writes, reviewer identity hidden, invoker/search_path/grants).
Mutation check: making `search_catalog` SECURITY DEFINER fails the suite
(hidden products leak). Home SQL tests still 32/32 and hours 8/8 with 004.

## Stage 4 — Flutter
`SupabaseSearchRepository` implements the existing `SearchRepository`, gated by
`SearchBackendConfig` (`MYOON_SEARCH_BACKEND=true` + the approved dev config),
so it works in release builds; otherwise the debug-only preview adapter is
used. Typed `AppError` for timeout/PostgREST/malformed responses; cancellation
and the 275 ms debounce/stale guards unchanged.

## Hosted apply — 6 November 2026 (owner approved)
- Pre-check: dev had `create_profiles`, `home_catalog`, `store_hours_exception_fix`;
  no search functions.
- Applied `004_search_catalog.sql` unchanged (sha256 cca58214…) as migration
  `search_catalog`, version **20261105183422**; mirrored as
  `supabase/migrations/20261105183422_search_catalog.sql`. Production untouched.
- Hosted checks (rolled back): invoker rights, empty `search_path`, execute for
  anon/authenticated only; anon "silk" → 3 products + 1 store, nearest sort
  from T. Nagar, empty query lists all 6, no-match 0, limit 51 rejected, anon
  insert denied, authenticated sees the same public catalog.
- Advisors after apply: security — only the existing leaked-password Auth
  warning; performance — "unused index" INFO only.
- Phone (vivo V2117, build with `MYOON_SEARCH_BACKEND=true`, session kept):
  suggestions with store row, results with Stores above Products and distances,
  backend-driven filters (no Size; In Stock/Open Stores enabled; price range
  ₹1,850–₹6,200), Open Stores Only → clean empty state at 00:07 IST, store and
  product navigation with Back, "KANJI" → Kanjivaram kurta, no-match "xyzq",
  recent searches kept after a force-stop. Captures
  `docs/screenshots/myoon_search_live_phone/`.
- Not run on the phone: offline/airplane mode (phone-wide setting, needs
  approval), larger text, and results beyond Home's limit (the dev catalog has
  only 6 products; covered by the 25-product local SQL test).

## Fixed after review (6 Nov 2026, owner approved)
- ProductCard's one-line "Store … away": very short distances read
  "Store <100 m away" (`DistanceFormatter.formatInline`), which fits wherever
  "Store 2.1 km away" does; StoreCard/Store Details keep "Under 100 m away".
  ProductCard layout untouched.
- Result count is singular for one result ("1 product"). Captures
  `docs/screenshots/myoon_search_header_phone/03_*`, `04_*`.

## Store filters (Stores tab, frontend only, 6 Nov 2026)
Separate "Store Filters" sheet: Sort (Recommended / Nearest; Highest Rated removed),
Category (categories present in the results, or All), Distance (Any, 1, 3, 5,
10 km), Rating (Any, 4.0+, 4.5+), Open Stores Only; Clear All and
"Show Results (n)" counted from the actual filtered list. They narrow and sort
the stores the search returned on the device; a store without a distance,
rating or verified open status never passes a filter that needs it. Options
the data cannot support (no location, no published reviews, no known hours) are
disabled with a reason. Product filters are unchanged and independent.
Kept while the sheet reopens; reset when a different query is searched.

Needs future backend support (documented, not built):
- Store results are the first page only (max 10 stores per search); store
  pagination and server-side store filtering/sorting would extend this.
- The rating filter becomes useful once store reviews are
  published (none exist in the dev data today).

## Final UX audit (6 Nov 2026, frontend only)
Fixed: Products grid now closes the keyboard on drag (as Stores did); a
filtered-empty or failed Products page keeps the removable filter chips (as
Stores did); chip remove buttons announce "Remove <filter> filter". New
`test/features/search/search_ux_audit_test.dart` (debounce, recents,
offline/timeout/unknown failure + retry on both tabs, page retry, per-tab
scroll memory without new requests, product open). Phone captures in
`docs/screenshots/myoon_search_ux_audit_phone/`. Open for owner: chip and
recent-search remove targets are 18 dp (below 48 dp); single-letter terms
are saved as recents; the no-results hint mentions filters even when none
are applied; store suggestion logo is centred against a taller text block.
Not run on phone: offline (needs airplane mode approval), wishlist taps
(would change the signed-in account).

Owner approved Search UI/UX as complete on 6 November 2026 (chat).

## Stage 2 — full store search (6 Nov 2026)
Gap found: product search and suggestions were already database-wide
(004, applied to dev), but the Stores tab only had `search_catalog`'s first
10 stores, filtered on the phone. Proposal
[`005_search_stores.sql`](../supabase/proposals/005_search_stores.sql) adds one
read-only RPC, `public.search_stores` (SECURITY INVOKER, `search_path=''`,
execute for anon/authenticated only; no tables, policies, indexes or seed).
It matches name/category/address/fashion groups (strpos, case-insensitive,
max 8 terms / 100 chars) and applies Category, Distance (verified coordinates
+ a supplied point only), Rating (published reviews only), Open Stores Only
(`store_open_state`; unknown hours never open) and Recommended/Nearest (no
Highest Rated; nearest without location falls back) with offset paging (limit
1-50, offset <= 1000), a filtered `total` and optional facets.

Flutter: `SearchRepository.searchStores` (Supabase + preview), domain
`StoreFilters`/`StoreSearchPage`, and `StoreSearchController` (own filters,
paging, retry, stale-response guard). Products no longer request stores
(`p_include_stores=false`). Store filters, count and the sheet's live
"Show Results (n)" come from the store search. UI unchanged.

Local disposable Postgres 17.11 (Supabase image, container removed):
001-004 + demo seed + 005; `supabase/tests/search_stores_local_only.sql`
**55/55 PASS**; search_catalog 57/57, Home 32/32, hours 8/8 with 005 loaded.
Mutations (SECURITY DEFINER; execute to PUBLIC) both fail the suite.
2,000 synthetic stores: broad search 43 ms; Open Stores Only 0.9 s (hours are
evaluated per store; fine at today's ~20 stores, revisit at scale).
No trigram index: catalog is small; add pg_trgm GIN when it grows.
Recovery: `drop function if exists public.search_stores(text, double precision,
double precision, text, text[], numeric, numeric, boolean, text, integer,
integer, boolean);` and revert the app change (the Stores tab needs 005).

Owner approved the unchanged proposal for `wearnow-customer-dev` only. The
Supabase migration tool applied it as `20261106053715_search_stores`, with
001–004 still present. The versioned SQL matches proposal SHA-256
`68b143985339b84979eb60e23f36a63ad50536b3eb299a391151c7c84bd7c51b`.

Hosted read-only checks verified Product Search, suggestions, Home, Store Search
filters and sorting, two non-overlapping Store Search pages of two records, and
role permissions. The dev catalog has four visible demo stores. A reduced Home
cap of one verified the RPC is independent of that cap. The disposable SQL
fixtures covered the former ten-store limit. The security advisor reported the
existing leaked-password protection warning.

The live build was installed in place on the vivo V2117. Phone checks covered
both tabs, counts, suggestions, product price sort, store category chips and
Clear all, both Details routes, tab header scrolling and the empty Stores state.
The catalog is smaller than the app's page size. Hosted and widget tests covered
pagination. Hosted checks covered location coordinates and Nearest fallback.
The phone also verified distances and Nearest with a temporary T. Nagar preview
location, then returned to browsing without a location. Loading and error
states were covered by widget tests. The phone showed the empty Stores state.

## Known issues
- None open.

## Verification so far
- After 005: Flutter analyze clean, full Flutter suite **786 passed**, and the
  Pixel 8 preview Search integration journey **1 passed**.
- Local SQL rerun: Store Search **55 passed**, Product Search **57 passed**,
  Home **32 passed**, hours exceptions **8 passed**, hours migration safety
  **18 passed**. Hosted invalid limit, coordinates, and sort were rejected.
