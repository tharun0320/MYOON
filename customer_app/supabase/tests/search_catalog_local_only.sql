-- LOCAL DISPOSABLE DATABASE ONLY. Exercises 004_search_catalog.sql on top of
-- the Home catalog migrations and the dev demo seed, inside one rolled-back
-- transaction. Never run against hosted.
\set ON_ERROR_STOP on
begin;

create or replace function pg_temp.check(ok boolean, what text) returns void
language plpgsql as $$
begin
  if ok is distinct from true then raise exception 'FAIL: %', what; end if;
  raise notice 'PASS: %', what;
end $$;

create or replace function pg_temp.ids(payload jsonb, field text default 'products')
returns text[] language sql as $$
  select coalesce(array_agg(e->>'id' order by ord), '{}')
  from jsonb_array_elements(payload->field) with ordinality as x(e, ord)
$$;

create or replace function pg_temp.rejects(stmt text) returns boolean
language plpgsql as $$
begin
  execute stmt;
  return false;
exception when invalid_parameter_value then return true;
end $$;

-- Fixtures that must stay invisible, plus a catalog larger than Home's limit.
insert into public.stores (id, name, status, location, location_verified)
  values ('store-suspended', 'Hidden Silk House', 'suspended',
    extensions.st_setsrid(extensions.st_makepoint(80.2341, 13.0418), 4326)
      ::extensions.geography, true);
insert into public.products (id, name, brand, fashion_groups, is_featured,
    is_active, category_id, created_at) values
  ('prod-inactive-silk', 'Inactive Silk Stole', 'Ghost', '{womenswear}', true,
    false, 'cat-womenswear', now()),
  ('prod-suspended-silk', 'Suspended Silk Scarf', 'Ghost', '{womenswear}', true,
    true, 'cat-womenswear', now()),
  ('prod-oos-silk', 'Out Of Stock Silk Shawl', 'Weavers Co', '{womenswear}',
    false, true, 'cat-womenswear', now() - interval '30 days');
insert into public.product_offers (id, product_id, store_id, price_paise, in_stock)
  values ('offer-inactive-silk', 'prod-inactive-silk', 'store-tnagar-01', 1000, true),
         ('offer-suspended-silk', 'prod-suspended-silk', 'store-suspended', 1000, true),
         ('offer-oos-silk', 'prod-oos-silk', 'store-tnagar-01', 99000, false),
         ('offer-inactive-offer', 'prod-chennai-06', 'store-tnagar-01', 100, true);
update public.product_offers set is_active = false where id = 'offer-inactive-offer';
-- 25 non-featured cotton tops: Home (featured, max 20) can never show these.
insert into public.products (id, name, brand, category_id, category_label,
    fashion_groups, is_featured, created_at)
  select format('prod-cotton-%s', lpad(i::text, 2, '0')),
    format('Cotton Top %s', lpad(i::text, 2, '0')), 'Chennai Cotton Mills',
    'cat-womenswear', 'Womenswear', '{womenswear}', false,
    now() - make_interval(days => i)
  from generate_series(1, 25) i;
insert into public.product_offers (id, product_id, store_id, price_paise, in_stock)
  select format('offer-cotton-%s', lpad(i::text, 2, '0')),
    format('prod-cotton-%s', lpad(i::text, 2, '0')), 'store-nungam-02',
    100000 + i * 1000, true
  from generate_series(1, 25) i;
-- Published and pending reviews from synthetic local users.
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000b1', 'r1@example.test'),
  ('00000000-0000-0000-0000-0000000000b2', 'r2@example.test');
insert into public.reviews (author_id, product_id, rating, status) values
  ('00000000-0000-0000-0000-0000000000b1', 'prod-chennai-04', 5, 'published'),
  ('00000000-0000-0000-0000-0000000000b2', 'prod-chennai-04', 4, 'published'),
  ('00000000-0000-0000-0000-0000000000b1', 'prod-chennai-01', 2, 'published'),
  ('00000000-0000-0000-0000-0000000000b2', 'prod-chennai-03', 5, 'pending');
-- Close one store today with an exception so "open now" is deterministic.
insert into public.store_hour_exceptions (store_id, local_date, is_closed)
  values ('store-annanagar-04', (now() at time zone 'Asia/Kolkata')::date, true);
-- Keep the other demo stores open all day today for the open-now test.
delete from public.store_hours where store_id in
  ('store-tnagar-01', 'store-nungam-02', 'store-alwarpet-03');
insert into public.store_hours (store_id, iso_weekday, opens_at, closes_at)
  select s, d, '00:00', '00:00'
  from unnest(array['store-tnagar-01', 'store-nungam-02', 'store-alwarpet-03']) s,
       generate_series(1, 7) d;

-- Everything below runs as customer roles, under RLS.
set local role anon;

do $$
declare r jsonb; ids text[]; total int;
begin
  -- Partial, case-insensitive, multi-term.
  r := public.search_catalog(p_query => 'SiLk');
  ids := pg_temp.ids(r);
  perform pg_temp.check(ids @> array['prod-chennai-01', 'prod-chennai-03',
    'prod-chennai-04', 'prod-oos-silk'], 'partial case-insensitive product match');
  perform pg_temp.check(not ids && array['prod-inactive-silk',
    'prod-suspended-silk'], 'inactive product and suspended-store offer hidden');
  r := public.search_catalog(p_query => 'kanji kurta');
  perform pg_temp.check(pg_temp.ids(r) = array['prod-chennai-01'],
    'every term must match');
  r := public.search_catalog(p_query => 'nalli dupatta');
  perform pg_temp.check(pg_temp.ids(r) = array['prod-chennai-03'],
    'terms may match the offering store name');
  r := public.search_catalog(p_query => '%');
  perform pg_temp.check(jsonb_array_length(r->'products') = 0,
    'wildcard characters are literal, not patterns');
  r := public.search_catalog(p_query => 'zzzz-no-match');
  perform pg_temp.check(jsonb_array_length(r->'products') = 0
    and (r->>'hasMore')::boolean = false, 'empty result is well formed');

  -- Beyond Home: 25 non-featured products, bounded pages, stable order.
  r := public.search_catalog(p_query => 'cotton top', p_limit => 20);
  perform pg_temp.check(jsonb_array_length(r->'products') = 20
    and (r->>'hasMore')::boolean and (r->>'nextOffset')::int = 20,
    'first page of 25 non-featured products');
  ids := pg_temp.ids(r);
  r := public.search_catalog(p_query => 'cotton top', p_offset => 20, p_limit => 20);
  perform pg_temp.check(jsonb_array_length(r->'products') = 5
    and not (r->>'hasMore')::boolean and r->'nextOffset' = 'null'::jsonb,
    'second page completes the set');
  perform pg_temp.check(not ids && pg_temp.ids(r), 'pages do not overlap');
  perform pg_temp.check(pg_temp.ids(public.search_catalog(p_query => 'cotton top'))
    = pg_temp.ids(public.search_catalog(p_query => 'cotton top')),
    'ordering is deterministic');

  -- Relevance: name prefix first.
  r := public.search_catalog(p_query => 'classic');
  perform pg_temp.check(pg_temp.ids(r) = array['prod-chennai-04'],
    'relevance ranks the product name match');

  -- Filters.
  r := public.search_catalog(p_query => 'silk', p_brands => array['Nalli Silks']);
  perform pg_temp.check(pg_temp.ids(r) = array['prod-chennai-03'], 'brand filter');
  r := public.search_catalog(p_fashion_groups => array['footwear']);
  perform pg_temp.check(pg_temp.ids(r) = array['prod-chennai-05'],
    'fashion-group filter without a query');
  r := public.search_catalog(p_category_ids => array['cat-menswear']);
  perform pg_temp.check(pg_temp.ids(r) @> array['prod-chennai-02',
    'prod-chennai-06'], 'category filter includes its fashion group');
  r := public.search_catalog(p_query => 'silk', p_min_price_paise => 300000,
    p_max_price_paise => 700000);
  perform pg_temp.check(pg_temp.ids(r) <@ array['prod-chennai-01',
    'prod-chennai-04'] and cardinality(pg_temp.ids(r)) = 2, 'price range filter');
  r := public.search_catalog(p_query => 'silk', p_in_stock_only => true);
  perform pg_temp.check(not pg_temp.ids(r) @> array['prod-oos-silk'],
    'in-stock filter removes out-of-stock offers');
  r := public.search_catalog(p_query => 'shawl');
  perform pg_temp.check(r->'products'->0->'availabilitySummary'->>'status'
    = 'OUT_OF_STOCK', 'out-of-stock offers are labelled, never shown as available');
  r := public.search_catalog(p_query => 'silk', p_open_now_only => true);
  perform pg_temp.check(not pg_temp.ids(r) @> array['prod-chennai-04'],
    'open-now filter drops the store closed today');
  r := public.search_catalog(p_query => 'silk', p_min_rating => 4);
  perform pg_temp.check(pg_temp.ids(r) = array['prod-chennai-04'],
    'minimum rating uses published reviews only');
  perform pg_temp.check((r->'products'->0->'ratingSummary'->>'ratingCount')::int = 2,
    'pending review excluded from the rating count');
  r := public.search_catalog(p_query => 'silk', p_store_id => 'store-tnagar-01');
  perform pg_temp.check(pg_temp.ids(r) @> array['prod-chennai-03']
    and not pg_temp.ids(r) && array['prod-chennai-01', 'prod-chennai-04'],
    'store scope');

  -- Sorting.
  r := public.search_catalog(p_query => 'silk', p_sort => 'price_asc');
  perform pg_temp.check(pg_temp.ids(r) = array['prod-oos-silk',
    'prod-chennai-03', 'prod-chennai-01', 'prod-chennai-04'], 'price ascending');
  r := public.search_catalog(p_query => 'silk', p_sort => 'price_desc');
  perform pg_temp.check((pg_temp.ids(r))[1] = 'prod-chennai-04', 'price descending');
  r := public.search_catalog(p_query => 'cotton top', p_sort => 'newest');
  perform pg_temp.check((pg_temp.ids(r))[1] = 'prod-cotton-01', 'newest uses created_at');
  r := public.search_catalog(p_query => 'silk', p_sort => 'nearest');
  perform pg_temp.check(r->>'effectiveSort' = 'relevance',
    'nearest without a location falls back to relevance');
  r := public.search_catalog(p_query => 'silk', p_sort => 'nearest',
    p_lat => 13.0418, p_lng => 80.2341);
  perform pg_temp.check(r->>'effectiveSort' = 'nearest'
    and (pg_temp.ids(r))[1] in ('prod-chennai-03', 'prod-oos-silk')
    and (r->'products'->0->>'distanceKm')::numeric = 0, 'nearest from T. Nagar');
  r := public.search_catalog(p_query => 'silk');
  perform pg_temp.check(not exists (select 1
    from jsonb_array_elements(r->'products') e where e ? 'distanceKm'
      and e->'distanceKm' <> 'null'::jsonb), 'no distance without a location');

  -- Stores and facets.
  r := public.search_catalog(p_query => 'silk', p_include_stores => true);
  perform pg_temp.check(pg_temp.ids(r, 'stores') = array['store-tnagar-01'],
    'store match, suspended store hidden');
  perform pg_temp.check(r->'stores'->0->'openStatus'->>'status' = 'OPEN',
    'store payload carries open status');
  r := public.search_catalog(p_query => 'nagar', p_include_stores => true);
  perform pg_temp.check(pg_temp.ids(r, 'stores') @> array['store-tnagar-01',
    'store-annanagar-04'], 'stores match by area/address');
  r := public.search_catalog(p_query => 'silk', p_include_facets => true);
  perform pg_temp.check(r->'facets'->'brands' @> '[{"value": "Nalli Silks"}]'
    and not r->'facets'->'brands' @> '[{"value": "Ghost"}]', 'brand facets visible only');
  perform pg_temp.check((r->'facets'->'capabilities'->>'verifiedRatings')::boolean
    and (r->'facets'->'capabilities'->>'verifiedStoreHours')::boolean,
    'capabilities reflect real data');
  perform pg_temp.check((r->'facets'->'priceRange'->>'minUnitMinor')::int = 99000,
    'price facet in paise');
  r := public.search_catalog(p_query => 'cotton', p_include_facets => true);
  perform pg_temp.check(not (r->'facets'->'capabilities'->>'verifiedRatings')::boolean,
    'ratings capability false when no published reviews');

  -- Suggestions.
  r := public.search_suggestions('SIL');
  perform pg_temp.check(jsonb_array_length(r->'products') between 1 and 8
    and r->'brands' ? 'Nalli Silks'
    and pg_temp.ids(r, 'stores') = array['store-tnagar-01'], 'suggestions lists');
  r := public.search_suggestions('s');
  perform pg_temp.check(jsonb_array_length(r->'products') = 0
    and jsonb_array_length(r->'stores') = 0, 'one character suggests nothing');
  r := public.search_suggestions('cotton', p_limit => 3);
  perform pg_temp.check(jsonb_array_length(r->'products') = 3, 'suggestion limit');
  r := public.search_suggestions('wear');
  perform pg_temp.check(r->'categories' @> '[{"id": "cat-womenswear"}]'
    and not r->'categories' @> '[{"id": "cat-all"}]', 'category suggestions');

  -- Invalid parameters.
  perform pg_temp.check(pg_temp.rejects(
    $q$select public.search_catalog(p_query => repeat('a', 101))$q$), 'long query rejected');
  perform pg_temp.check(pg_temp.rejects(
    $q$select public.search_catalog(p_query => 'a b c d e f g h i')$q$), 'nine terms rejected');
  perform pg_temp.check(pg_temp.rejects(
    $q$select public.search_catalog(p_lat => 13.0)$q$), 'half a coordinate rejected');
  perform pg_temp.check(pg_temp.rejects(
    $q$select public.search_catalog(p_lat => 91, p_lng => 80)$q$), 'bad latitude rejected');
  perform pg_temp.check(pg_temp.rejects(
    $q$select public.search_catalog(p_limit => 51)$q$), 'page size bounded');
  perform pg_temp.check(pg_temp.rejects(
    $q$select public.search_catalog(p_offset => 1001)$q$), 'offset bounded');
  perform pg_temp.check(pg_temp.rejects(
    $q$select public.search_catalog(p_sort => 'rating_desc')$q$), 'unknown sort rejected');
  perform pg_temp.check(pg_temp.rejects(
    $q$select public.search_catalog(p_min_price_paise => 5, p_max_price_paise => 1)$q$),
    'inverted price rejected');
  perform pg_temp.check(pg_temp.rejects(
    $q$select public.search_catalog(p_fashion_groups => array['all'])$q$),
    'unknown fashion group rejected');
  perform pg_temp.check(pg_temp.rejects(
    $q$select public.search_catalog(p_min_rating => 6)$q$), 'rating range checked');
  perform pg_temp.check(pg_temp.rejects(
    $q$select public.search_suggestions('silk', p_limit => 0)$q$), 'suggestion limit bounded');

  -- Customer roles cannot write the catalog.
  begin
    insert into public.products (id, name) values ('anon-write', 'x');
    raise exception 'FAIL: anon inserted a product';
  exception when insufficient_privilege then
    raise notice 'PASS: anon cannot write products';
  end;
end $$;

reset role;
set local role authenticated;
do $$ begin
  perform pg_temp.check(pg_temp.ids(public.search_catalog(p_query => 'SiLk'))
    = pg_temp.ids((select public.search_catalog(p_query => 'SiLk'))),
    'authenticated role can search');
  perform pg_temp.check(not pg_temp.ids(public.search_catalog(p_query => 'silk'))
    && array['prod-inactive-silk', 'prod-suspended-silk'],
    'authenticated sees the same public catalog only');
  begin
    perform 1 from public.reviews where author_id is not null;
    raise exception 'FAIL: reviewer identity readable';
  exception when insufficient_privilege then
    raise notice 'PASS: reviewer identity not readable';
  end;
end $$;
reset role;

-- Function definitions: invoker rights, fixed search path, execute grants.
select pg_temp.check(not p.prosecdef and p.proconfig = array['search_path=""'],
  'invoker rights and empty search_path: ' || p.proname)
from pg_proc p where p.oid in ('public.search_catalog'::regproc,
  'public.search_suggestions'::regproc);
select pg_temp.check(not has_function_privilege('public', p.oid, 'execute')
  and has_function_privilege('anon', p.oid, 'execute')
  and has_function_privilege('authenticated', p.oid, 'execute'),
  'execute granted to anon/authenticated only: ' || p.proname)
from pg_proc p where p.oid in ('public.search_catalog'::regproc,
  'public.search_suggestions'::regproc);

rollback;
