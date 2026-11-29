-- LOCAL DISPOSABLE DATABASE ONLY. Exercises 005_search_stores.sql on top of
-- all applied migrations (001-004) and the dev demo seed, inside one
-- rolled-back transaction. Never run against hosted.
\set ON_ERROR_STOP on
begin;

create or replace function pg_temp.check(ok boolean, what text) returns void
language plpgsql as $$
begin
  if ok is distinct from true then raise exception 'FAIL: %', what; end if;
  raise notice 'PASS: %', what;
end $$;

create or replace function pg_temp.ids(payload jsonb)
returns text[] language sql as $$
  select coalesce(array_agg(e->>'id' order by ord), '{}')
  from jsonb_array_elements(payload->'stores') with ordinality as x(e, ord)
$$;

create or replace function pg_temp.rejects(stmt text) returns boolean
language plpgsql as $$
begin
  execute stmt;
  return false;
exception when invalid_parameter_value then return true;
end $$;

-- Twelve approved stores (more than the old 10-store cap), 200 m apart
-- going north from T. Nagar, verified coordinates, no published hours.
insert into public.stores (id, name, category_label, fashion_groups, address,
    location, location_verified, status)
select 'store-pg-' || lpad(i::text, 2, '0'), 'Paging Silk House ' || lpad(i::text, 2, '0'),
  'Silk Sarees', '{womenswear}', 'Usman Road, T. Nagar, Chennai',
  extensions.st_setsrid(extensions.st_makepoint(80.2341, 13.0418 + i * 0.0018),
    4326)::extensions.geography, true, 'approved'
from generate_series(1, 12) i;

-- Open / closed / unknown fixtures with deterministic status.
insert into public.stores (id, name, category_label, fashion_groups, address,
    location, location_verified, status) values
  ('store-state-open', 'State Test Open', 'Handloom', '{menswear}',
    'Mylapore, Chennai', extensions.st_setsrid(extensions.st_makepoint(
    80.2700, 13.0330), 4326)::extensions.geography, true, 'approved'),
  ('store-state-closed', 'State Test Closed', 'Handloom', '{menswear}',
    'Adyar, Chennai', null, false, 'approved'),
  ('store-state-unknown', 'State Test Unknown', 'Handloom', '{menswear}',
    'Velachery, Chennai', null, false, 'approved'),
  ('store-hidden-silk', 'Hidden Paging Silk', 'Silk Sarees', '{womenswear}',
    'T. Nagar, Chennai', extensions.st_setsrid(extensions.st_makepoint(
    80.2341, 13.0418), 4326)::extensions.geography, true, 'suspended'),
  ('store-pct', 'Hundred % Cotton', 'Cotton', '{womenswear}',
    'T. Nagar, Chennai', null, false, 'approved');
-- Open around the clock (00:00 -> 00:00 crosses midnight every day).
insert into public.store_hours (store_id, iso_weekday, opens_at, closes_at)
select 'store-state-open', d, '00:00', '00:00' from generate_series(1, 7) d;
-- Weekly hours, but closed all of today by an explicit exception.
insert into public.store_hours (store_id, iso_weekday, opens_at, closes_at)
select 'store-state-closed', d, '00:00', '00:00' from generate_series(1, 7) d;
insert into public.store_hour_exceptions (store_id, local_date, is_closed)
values ('store-state-closed', (now() at time zone 'Asia/Kolkata')::date, true),
  ('store-state-closed', (now() at time zone 'Asia/Kolkata')::date - 1, true);

-- Published and pending reviews from synthetic local users.
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000a1', 'r1@local.invalid'),
  ('00000000-0000-0000-0000-0000000000a2', 'r2@local.invalid'),
  ('00000000-0000-0000-0000-0000000000a3', 'r3@local.invalid');
insert into public.reviews (author_id, store_id, rating, status) values
  ('00000000-0000-0000-0000-0000000000a1', 'store-state-open', 5, 'published'),
  ('00000000-0000-0000-0000-0000000000a2', 'store-state-open', 4, 'published'),
  ('00000000-0000-0000-0000-0000000000a3', 'store-state-open', 1, 'pending'),
  ('00000000-0000-0000-0000-0000000000a1', 'store-state-closed', 3, 'published');

set local role anon;
do $$
declare
  p1 jsonb; p2 jsonb; p3 jsonb; r jsonb; all_ids text[];
  t_lat constant double precision := 13.0418;
  t_lng constant double precision := 80.2341;
begin
  -- Full catalog beyond the old cap, with stable non-overlapping pages.
  p1 := public.search_stores(p_query => 'paging', p_limit => 5);
  p2 := public.search_stores(p_query => 'paging', p_offset => 5, p_limit => 5);
  p3 := public.search_stores(p_query => 'paging', p_offset => 10, p_limit => 5);
  perform pg_temp.check((p1->>'total')::int = 12, 'total counts all 12 matches');
  perform pg_temp.check(jsonb_array_length(p1->'stores') = 5
    and (p1->>'hasMore')::boolean and (p1->>'nextOffset')::int = 5,
    'first page of 5 with more and next offset');
  perform pg_temp.check(jsonb_array_length(p3->'stores') = 2
    and not (p3->>'hasMore')::boolean and p3->'nextOffset' = 'null'::jsonb,
    'last page has 2 and no more');
  all_ids := pg_temp.ids(p1) || pg_temp.ids(p2) || pg_temp.ids(p3);
  perform pg_temp.check(cardinality(all_ids) = 12
    and (select count(distinct x) from unnest(all_ids) x) = 12,
    'pages do not overlap and cover every store');
  perform pg_temp.check(pg_temp.ids(p1) = pg_temp.ids(
    public.search_stores(p_query => 'paging', p_limit => 5)),
    'paging order is stable');
  perform pg_temp.check(not ('store-hidden-silk' = any (all_ids)),
    'suspended store never appears');

  -- Matching.
  perform pg_temp.check((public.search_stores(p_query => '  PaGiNg   sIL ')
    ->>'total')::int = 12, 'case-insensitive partial multi-term match');
  perform pg_temp.check((public.search_stores(p_query => 'usman')
    ->>'total')::int = 12, 'address matches');
  perform pg_temp.check((public.search_stores(p_query => 'handloom')
    ->>'total')::int >= 3, 'category label matches');
  perform pg_temp.check(public.search_stores(p_query => 'zzqx')
    = jsonb_build_object('stores', '[]'::jsonb, 'total', 0, 'hasMore', false,
      'nextOffset', null, 'effectiveSort', 'recommended', 'facets', null),
    'non-matching query returns an empty page');
  perform pg_temp.check(pg_temp.ids(public.search_stores(p_query => '%'))
    = array['store-pct'], 'percent sign is literal, not a wildcard');
  perform pg_temp.check((pg_temp.ids(public.search_stores(
    p_query => 'paging silk house 07')))[1] = 'store-pg-07',
    'exact name ranks first');
  perform pg_temp.check((public.search_stores(p_query => null)->>'total')::int
    = (select count(*) from public.stores), 'empty query lists all visible stores');

  -- Category and fashion group.
  perform pg_temp.check((public.search_stores(p_query => 'chennai',
    p_category => ' Silk Sarees ')->>'total')::int = 12,
    'category filter (trimmed exact label)');
  perform pg_temp.check((public.search_stores(p_query => 'paging',
    p_category => 'Handloom')->>'total')::int = 0, 'other category excludes');
  perform pg_temp.check((public.search_stores(p_query => 'state test',
    p_fashion_groups => array['womenswear'])->>'total')::int = 0
    and (public.search_stores(p_query => 'state test',
    p_fashion_groups => array['menswear'])->>'total')::int = 3,
    'fashion group filter');

  -- Distance: only verified coordinates and a supplied point.
  r := public.search_stores(p_query => 'paging', p_max_distance_km => 50);
  perform pg_temp.check((r->>'total')::int = 0,
    'distance filter without a location never passes a store');
  r := public.search_stores(p_query => 'paging', p_lat => t_lat, p_lng => t_lng,
    p_max_distance_km => 1);
  perform pg_temp.check((r->>'total')::int = 5, 'within 1 km keeps the 5 nearest');
  perform pg_temp.check(not exists (select 1 from jsonb_array_elements(r->'stores') e
    where (e->>'distanceKm')::numeric > 1), 'every kept store is within 1 km');
  r := public.search_stores(p_query => 'state test', p_lat => t_lat,
    p_lng => t_lng);
  perform pg_temp.check((select count(*) from jsonb_array_elements(r->'stores') e
    where e->'distanceKm' <> 'null'::jsonb) = 1,
    'distance only for verified coordinates');
  perform pg_temp.check(public.search_stores(p_query => 'paging')
    #>> '{stores,0,distanceKm}' is null, 'no distance without a location');

  -- Sorting.
  r := public.search_stores(p_query => 'paging', p_lat => t_lat, p_lng => t_lng,
    p_sort => 'nearest', p_limit => 12);
  perform pg_temp.check(r->>'effectiveSort' = 'nearest'
    and pg_temp.ids(r) = (select array_agg('store-pg-' || lpad(i::text, 2, '0')
      order by i) from generate_series(1, 12) i), 'nearest sorts by distance');
  perform pg_temp.check(public.search_stores(p_query => 'paging',
    p_sort => 'nearest')->>'effectiveSort' = 'recommended',
    'nearest without location falls back to recommended');
  perform pg_temp.check(public.search_stores(p_query => 'paging',
    p_sort => 'relevance')->>'effectiveSort' = 'recommended',
    'relevance is an alias of recommended');

  -- Open / closed / unknown.
  r := public.search_stores(p_query => 'state test', p_limit => 10);
  perform pg_temp.check((select jsonb_object_agg(e->>'id', e#>>'{openStatus,status}')
    from jsonb_array_elements(r->'stores') e) = jsonb_build_object(
      'store-state-open', 'OPEN', 'store-state-closed', 'CLOSED',
      'store-state-unknown', 'UNKNOWN'), 'open, closed and unknown states');
  perform pg_temp.check(pg_temp.ids(public.search_stores(p_query => 'state test',
    p_open_now_only => true)) = array['store-state-open'],
    'open stores only excludes closed and unknown');

  -- Ratings: published reviews only.
  r := public.search_stores(p_query => 'state test open');
  perform pg_temp.check(r #> '{stores,0,ratingSummary}' = jsonb_build_object(
    'averageRating', 4.5, 'ratingCount', 2, 'source', 'VERIFIED'),
    'rating summary from published reviews only');
  perform pg_temp.check(pg_temp.ids(public.search_stores(p_query => 'state test',
    p_min_rating => 4)) = array['store-state-open'], 'minimum rating 4');
  perform pg_temp.check((public.search_stores(p_query => 'state test',
    p_min_rating => 4.6)->>'total')::int = 0, 'minimum rating above average');
  perform pg_temp.check(public.search_stores(p_query => 'state test unknown')
    #> '{stores,0,ratingSummary}' = 'null'::jsonb, 'no reviews: no rating');
  perform pg_temp.check((public.search_stores(p_query => 'state test unknown',
    p_min_rating => 1)->>'total')::int = 0, 'unrated store never passes a rating filter');

  -- Facets describe the query scope, before the store filters.
  r := public.search_stores(p_query => 'paging', p_category => 'Handloom',
    p_include_facets => true);
  perform pg_temp.check(r->'facets' = jsonb_build_object(
    'categories', jsonb_build_array('Silk Sarees'), 'distances', false,
    'ratings', false, 'openStatus', false, 'total', 12),
    'facets ignore the store filters; no location means no distances');
  r := public.search_stores(p_query => 'state test', p_lat => t_lat,
    p_lng => t_lng, p_include_facets => true);
  perform pg_temp.check(r #> '{facets,distances}' = 'true'::jsonb
    and r #> '{facets,ratings}' = 'true'::jsonb
    and r #> '{facets,openStatus}' = 'true'::jsonb, 'facet capabilities');

  -- Invalid input.
  perform pg_temp.check(pg_temp.rejects($q$select public.search_stores(p_query => repeat('a', 101))$q$), 'rejects long query');
  perform pg_temp.check(pg_temp.rejects($q$select public.search_stores(p_query => 'a b c d e f g h i')$q$), 'rejects 9 terms');
  perform pg_temp.check(pg_temp.rejects($q$select public.search_stores(p_lat => 13)$q$), 'rejects lat without lng');
  perform pg_temp.check(pg_temp.rejects($q$select public.search_stores(p_lat => 91, p_lng => 80)$q$), 'rejects latitude out of range');
  perform pg_temp.check(pg_temp.rejects($q$select public.search_stores(p_category => repeat('c', 81))$q$), 'rejects long category');
  perform pg_temp.check(pg_temp.rejects($q$select public.search_stores(p_fashion_groups => array['kids'])$q$), 'rejects unknown fashion group');
  perform pg_temp.check(pg_temp.rejects($q$select public.search_stores(p_max_distance_km => 0)$q$), 'rejects zero distance');
  perform pg_temp.check(pg_temp.rejects($q$select public.search_stores(p_max_distance_km => 101)$q$), 'rejects distance over 100 km');
  perform pg_temp.check(pg_temp.rejects($q$select public.search_stores(p_min_rating => 6)$q$), 'rejects rating above 5');
  perform pg_temp.check(pg_temp.rejects($q$select public.search_stores(p_sort => 'highest_rated')$q$), 'rejects Highest Rated sort');
  perform pg_temp.check(pg_temp.rejects($q$select public.search_stores(p_sort => 'rating')$q$), 'rejects rating sort');
  perform pg_temp.check(pg_temp.rejects($q$select public.search_stores(p_offset => -1)$q$), 'rejects negative offset');
  perform pg_temp.check(pg_temp.rejects($q$select public.search_stores(p_offset => 1001)$q$), 'rejects deep offset');
  perform pg_temp.check(pg_temp.rejects($q$select public.search_stores(p_limit => 0)$q$), 'rejects zero limit');
  perform pg_temp.check(pg_temp.rejects($q$select public.search_stores(p_limit => 51)$q$), 'rejects limit over 50');

  -- Customer roles cannot write.
  begin
    insert into public.stores (id, name, status) values ('anon-write', 'x', 'approved');
    raise exception 'FAIL: anon inserted a store';
  exception when insufficient_privilege then
    raise notice 'PASS: anon cannot write stores';
  end;

  -- Existing Search functions still work beside the new one.
  perform pg_temp.check(jsonb_array_length(public.search_catalog(p_query => 'silk')
    ->'products') > 0, 'search_catalog unaffected');
  perform pg_temp.check(jsonb_array_length(public.search_suggestions(p_query => 'paging')
    ->'stores') between 1 and 5, 'search_suggestions unaffected');
end $$;

reset role;
set local role authenticated;
do $$ begin
  perform pg_temp.check(pg_temp.ids(public.search_stores(p_query => 'paging',
    p_limit => 50)) = (select pg_temp.ids(public.search_stores(p_query => 'paging',
    p_limit => 50))) and (public.search_stores(p_query => 'hidden')->>'total')::int = 0,
    'authenticated sees the same approved stores only');
  begin
    update public.stores set name = 'x' where id = 'store-pg-01';
    if found then raise exception 'FAIL: authenticated updated a store'; end if;
    raise notice 'PASS: authenticated cannot update stores';
  exception when insufficient_privilege then
    raise notice 'PASS: authenticated cannot update stores';
  end;
end $$;
reset role;

-- Function definition: invoker rights, fixed search path, execute grants.
select pg_temp.check(not p.prosecdef and p.proconfig = array['search_path=""']
  and p.provolatile = 's', 'stable invoker with empty search_path')
from pg_proc p where p.oid = 'public.search_stores'::regproc;
select pg_temp.check(not has_function_privilege('public', p.oid, 'execute')
  and has_function_privilege('anon', p.oid, 'execute')
  and has_function_privilege('authenticated', p.oid, 'execute'),
  'execute granted to anon/authenticated only')
from pg_proc p where p.oid = 'public.search_stores'::regproc;

rollback;
