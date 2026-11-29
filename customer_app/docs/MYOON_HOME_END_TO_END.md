# Myoon Home end to end — status 4 November 2026 (Claude)

Latest independent verification: [Codex Home sign-off](MYOON_HOME_SIGNOFF.md).
The [latest phone continuation](MYOON_HOME_BLOCKERS.md) verifies signed-in Home,
explicit SDK refresh, logout and fresh human login. Overnight/date-exception defects
retain a locally verified **unapplied** correction proposal awaiting approval. The historical results
below are retained as the earlier milestone record.

**Status: development backend live; Home NOT production-ready.** The Home
catalog migration and demo seed are applied to `wearnow-customer-dev` (owner
approval, 4 November 2026) and the app reads them when built with the dev config
and `MYOON_HOME_BACKEND=true`. All content is demo data; see Remaining.

## Audit (what exists)
| Layer | Found |
|---|---|
| Frontend | Flutter + Riverpod + GoRouter; `HomeRepository` → `PreviewHomeRepository` (fixtures) and a debug failure simulator; section-level loading/error/retry, stale-request guards and typed `AppError` already present |
| Backend | No NestJS or other API server. Approved architecture (decision 28 Oct): Supabase Auth + PostgreSQL, server logic only when needed |
| Database | Hosted `wearnow-customer-dev`: one migration (`create_profiles`), table `profiles` only; no catalog tables; PostGIS available but not installed |
| Auth | Supabase SDK, configuration-gated; untouched |
| Prisma | Not used |
| Local tooling | Docker with cached `supabase/postgres:17.11` image; Supabase CLI binary not cached (not downloaded) |

## Backend: one read-only RPC instead of a new API server
`public.get_home(p_lat, p_lng, p_fashion_group, p_store_limit ≤30, p_product_limit ≤50)`
returns the app's existing `HomeData` JSON (banners, categories, nearbyStores,
featuredProducts) in one call. `security invoker` + row-level security, fixed
`search_path`, validated inputs (paired and in-range coordinates, known fashion
groups), clamped limits. Called with the publishable key; no secrets in Flutter.

## Database (proposal, `supabase/proposals/002_home_catalog.sql`, sha256 4fc463b4…)
New tables (none existed): `categories`, `stores`, `store_hours`,
`store_hour_exceptions`, `products`, `product_offers` (price in paise, real
discounts only), `reviews` (one per customer per target), `banners` (only
`home_collection`/`product` destinations, active window, priority). PostGIS
geography for verified store coordinates; distance is never stored.
- RLS: customers read only active categories/products/offers, approved stores and
  their hours, published reviews (without author), banners inside their window.
  No client writes.
- `store_open_state`: open/closed/unknown in the store's time zone, date
  exceptions first, overnight spans, unknown when no hours.
- Ratings only from published reviews; otherwise none ("No reviews yet").
- Indexes: partial GiST on approved+verified locations, GIN on fashion groups,
  partial indexes for active/featured/published lookups, all FK columns.
- Dev seed `supabase/seed/home_demo_dev_only.sql` (sha256 f1de0aa0…): generated
  from the preview fixtures, every row `is_demo`, demo hours 10:00–21:00 IST, no
  reviews. Development project only.

## Flutter
- `SupabaseHomeRepository`: one RPC, 10 s timeout, PostgREST/timeout/malformed →
  typed `AppError` (never raw database text); only complete finite coordinates
  are sent.
- `homeRepositoryProvider` uses it only when the build has both the approved
  Supabase config and `--dart-define=MYOON_HOME_BACKEND=true`; otherwise preview.
- StoreCard shows "No reviews yet" instead of an empty rating slot.

## Verification
- Local disposable Postgres 17.11 (Supabase image, 127.0.0.1 only): migration +
  seed applied; `supabase/tests/home_catalog_local_only.sql` 32/32 PASS in a
  rolled-back transaction as `anon`; mutation checks (RLS let suspended stores
  through; no-hours treated as open) both detected. Container removed.
- Flutter: analyze clean; 685 tests pass (new repository tests: payload mapping,
  coordinate/param rules, timeout/PostgREST/malformed mapping, no raw text).
- Pixel 8 `myoon_home_journey_test` (preview data): Login → Home → Categories →
  Store Details → back → Product Details passed, plus Home at 1.3× text with no
  framework exceptions; captures `docs/screenshots/myoon_home_journey/`.
  The live backend path has not run on a device (not applied yet).

## Skills
Used: `supabase-postgres-best-practices`. Not available in this environment:
postgresql-expert, postgres (read-only), database bundle,
postgres-migration-author, neon (Neon not used). Nothing third-party installed.

## Hosted apply — 4 November 2026 (owner approved)
- Pre-check: project ACTIVE_HEALTHY, Postgres 17.11, only `create_profiles`;
  security advisors: one pre-existing Auth warning (leaked password protection).
- Applied `002_home_catalog.sql` unchanged (sha256 4fc463b4…) as migration
  `home_catalog`, version **20261104060738**; mirrored as
  `supabase/migrations/20261104060738_home_catalog.sql`.
- Loaded `supabase/seed/home_demo_dev_only.sql` (all rows demo, no reviews).
- Hosted read-only check as `anon` (rolled back): 3 banners, 7 categories,
  4 stores, 6 products; nearest store first at 0 km; no distance without a
  location; ₹3,499.00 from paise; no ratings; `author_id` not readable; anon
  cannot insert.
- Advisors after apply: security — no new findings (the Auth warning remains);
  performance — "unused index" INFO only (expected with 4 demo rows).
- Pixel 8 `myoon_home_live_test` (dev config + `MYOON_HOME_BACKEND=true`, no
  session): live RPC returned banners 3 / categories 7 / stores 4 / products 6,
  nearest T. Nagar 0.0 km, womenswear filter correct, no ratings, and the real
  HomeScreen rendered live stores ("No reviews yet", Open now from demo hours) and
  offers. Capture `docs/screenshots/myoon_home_live/`.
- The full configured app requires a real signed-in session to reach Home (route
  guard working as designed); I did not sign in with account credentials, so the
  configured Login → Home journey is not yet run live.

## Remaining / blocked
1. Live configured journey after the owner signs in on the emulator or phone.
2. ProductCard (locked) shows "Rating unavailable" rather than "No reviews yet".
3. Store Details and Product Details still read the preview catalog; seed ids
   match the fixtures so Home navigation works in dev. Their backend is a later phase.
4. Manual shopping-location choices carry no verified coordinates, so live
   distance stays hidden until areas have coordinates or GPS is added.
5. Real stores, logos, hours, products, offers and reviews: none exist; only
   demo seed data. Banner/product images are placeholder URLs.
6. Delivery serviceability/eligibility: not modelled (no approved rules or data).
7. Caching: client relies on the controller's in-memory state; no HTTP cache.
8. Production readiness: not claimed.
