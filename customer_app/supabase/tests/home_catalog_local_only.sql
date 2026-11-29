-- LOCAL DISPOSABLE DATABASE ONLY. Exercises 002_home_catalog.sql plus the dev
-- demo seed inside one rolled-back transaction. Never run against hosted.
\set ON_ERROR_STOP on
begin;

create or replace function pg_temp.check(ok boolean, what text) returns void
language plpgsql as $$
begin
  if ok is distinct from true then raise exception 'FAIL: %', what; end if;
  raise notice 'PASS: %', what;
end $$;

-- Extra fixtures that must NOT be visible to customers.
insert into public.categories (id, name, slug, fashion_group, is_active)
  values ('cat-hidden', 'Hidden', 'hidden', 'menswear', false);
insert into public.stores (id, name, status, location, location_verified)
  values ('store-suspended', 'Suspended Store', 'suspended',
    extensions.st_setsrid(extensions.st_makepoint(80.2341, 13.0418), 4326)
      ::extensions.geography, true);
insert into public.products (id, name, fashion_groups, is_featured, is_active)
  values ('prod-inactive', 'Inactive', '{womenswear}', true, false),
         ('prod-out-of-stock', 'Out Of Stock', '{womenswear}', true, true),
         ('prod-suspended-only', 'Suspended Offer', '{womenswear}', true, true);
insert into public.product_offers (id, product_id, store_id, price_paise, in_stock)
  values ('offer-inactive', 'prod-inactive', 'store-tnagar-01', 1000, true),
         ('offer-oos', 'prod-out-of-stock', 'store-tnagar-01', 1000, false),
         ('offer-susp', 'prod-suspended-only', 'store-suspended', 1000, true);
insert into public.banners (id, title, image_url, destination_type,
    destination_value, ends_at)
  values ('banner-expired', 'Expired', 'x', 'home_collection', 'all',
    now() - interval '1 day');
insert into public.banners (id, title, image_url, destination_type,
    destination_value)
  values ('banner-dead-product', 'Dead', 'x', 'product', 'prod-inactive');

-- Reviews: one published, one pending, from two synthetic local users.
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000a1', 'a@example.test'),
  ('00000000-0000-0000-0000-0000000000a2', 'b@example.test');
insert into public.reviews (author_id, store_id, rating, status) values
  ('00000000-0000-0000-0000-0000000000a1', 'store-tnagar-01', 4, 'published'),
  ('00000000-0000-0000-0000-0000000000a2', 'store-tnagar-01', 1, 'pending');

-- Data rules (as owner).
do $$ begin
  begin
    insert into public.product_offers (id, product_id, store_id, price_paise,
      original_price_paise) values ('bad', 'prod-chennai-01',
      'store-tnagar-01', 5000, 4000);
    raise exception 'FAIL: fake discount accepted';
  exception when check_violation then raise notice 'PASS: original < price rejected';
  end;
  begin
    insert into public.banners (id, title, image_url, destination_type,
      destination_value) values ('bad', 'x', 'x', 'url', 'https://x');
    raise exception 'FAIL: unsupported banner destination accepted';
  exception when check_violation then raise notice 'PASS: unsupported destination rejected';
  end;
  begin
    insert into public.stores (id, name, location_verified)
      values ('bad', 'x', true);
    raise exception 'FAIL: verified location without coordinates accepted';
  exception when check_violation then raise notice 'PASS: verified needs coordinates';
  end;
end $$;

-- Opening-hours logic (fixed instants; IST = UTC+5:30).
insert into public.stores (id, name, status) values
  ('store-hours', 'Hours', 'approved'), ('store-nohours', 'No Hours', 'approved');
-- Monday 22:00 -> Tuesday 02:00 overnight; Wednesday 10:00-18:00.
insert into public.store_hours values ('store-hours', 1, '22:00', '02:00'),
  ('store-hours', 3, '10:00', '18:00');
-- 2026-11-11 is a Wednesday: closed for a holiday.
insert into public.store_hour_exceptions (store_id, local_date, is_closed)
  values ('store-hours', '2026-11-11', true);
select pg_temp.check(public.store_open_state('store-hours',
  '2026-11-09 23:00 Asia/Kolkata') = 'open', 'Monday 23:00 overnight open');
select pg_temp.check(public.store_open_state('store-hours',
  '2026-11-10 01:30 Asia/Kolkata') = 'open', 'Tuesday 01:30 tail of Monday open');
select pg_temp.check(public.store_open_state('store-hours',
  '2026-11-10 02:00 Asia/Kolkata') = 'closed', 'Tuesday 02:00 closed (end exclusive)');
select pg_temp.check(public.store_open_state('store-hours',
  '2026-11-04 12:00 Asia/Kolkata') = 'open', 'Wednesday noon open');
select pg_temp.check(public.store_open_state('store-hours',
  '2026-11-11 12:00 Asia/Kolkata') = 'closed', 'Holiday exception closed');
select pg_temp.check(public.store_open_state('store-hours',
  '2026-11-04 06:30 UTC') = 'open', 'UTC instant evaluated in store time zone');
select pg_temp.check(public.store_open_state('store-nohours') = 'unknown',
  'No hours -> unknown, never open');
select pg_temp.check(public.store_open_state('missing') = 'unknown',
  'Missing store -> unknown');
delete from public.stores where id in ('store-hours', 'store-nohours');

-- Customer view.
set local role anon;

select pg_temp.check((select count(*) from public.categories) = 7,
  'inactive category hidden');
select pg_temp.check(not exists (select 1 from public.stores
  where id = 'store-suspended'), 'suspended store hidden');
select pg_temp.check(not exists (select 1 from public.banners
  where id = 'banner-expired'), 'expired banner hidden');
do $$ begin
  perform author_id from public.reviews;
  raise exception 'FAIL: author_id readable';
exception when insufficient_privilege then raise notice 'PASS: author_id private';
end $$;
do $$ begin
  insert into public.stores (id, name) values ('x', 'x');
  raise exception 'FAIL: anon insert';
exception when insufficient_privilege then raise notice 'PASS: anon cannot write';
end $$;

create temp table home_none as select public.get_home() as j;
create temp table home_near as
  select public.get_home(13.0418, 80.2341) as j;  -- T. Nagar
create temp table home_women as
  select public.get_home(null, null, 'womenswear') as j;

select pg_temp.check(jsonb_array_length((select j from home_none)->'banners') = 3,
  'banners: 3 active, expired and dead-product destinations excluded');
select pg_temp.check(jsonb_array_length((select j from home_none)->'categories') = 7,
  'categories: active only');
select pg_temp.check((select j from home_none)->'categories'->0->>'id' = 'cat-all',
  'categories in display order');
select pg_temp.check(jsonb_array_length((select j from home_none)->'nearbyStores') = 4,
  'stores: approved only');
select pg_temp.check(jsonb_array_length((select j from home_none)->'featuredProducts') = 6,
  'products: active, in stock, approved store only');
select pg_temp.check(not exists (
  select 1 from jsonb_array_elements((select j from home_none)->'nearbyStores') s
  where s ? 'distanceKm' and s->'distanceKm' <> 'null'::jsonb),
  'no location -> no distance');
select pg_temp.check((select j from home_near)->'nearbyStores'->0->>'id' = 'store-tnagar-01'
  and ((select j from home_near)->'nearbyStores'->0->>'distanceKm')::numeric < 0.05,
  'nearest store first with ~0 km');
select pg_temp.check((
  select bool_and((a.v->>'distanceKm')::numeric <= (b.v->>'distanceKm')::numeric)
  from jsonb_array_elements((select j from home_near)->'nearbyStores')
    with ordinality a(v, i)
  join jsonb_array_elements((select j from home_near)->'nearbyStores')
    with ordinality b(v, i) on b.i = a.i + 1), 'stores ordered by distance');
select pg_temp.check((
  select bool_and(s->'fashionGroups' ? 'womenswear')
  from jsonb_array_elements((select j from home_women)->'nearbyStores') s)
  and jsonb_array_length((select j from home_women)->'nearbyStores') > 0,
  'fashion group filter');
select pg_temp.check((
  select s->'ratingSummary'->>'ratingCount' = '1'
    and s->'ratingSummary'->>'averageRating' = '4.0'
  from jsonb_array_elements((select j from home_none)->'nearbyStores') s
  where s->>'id' = 'store-tnagar-01'), 'rating aggregates published reviews only');
select pg_temp.check((
  select bool_and(s->'ratingSummary' = 'null'::jsonb)
  from jsonb_array_elements((select j from home_none)->'nearbyStores') s
  where s->>'id' <> 'store-tnagar-01'), 'no reviews -> no rating summary');
select pg_temp.check((
  select p->>'price' = '3499.00' and p->>'originalPrice' = '4999.00'
  from jsonb_array_elements((select j from home_none)->'featuredProducts') p
  where p->>'id' = 'prod-chennai-01'), 'offer price from paise');
select pg_temp.check((
  select bool_and(s->'openStatus'->>'source' = 'DEMO' and s->>'isDemoData' = 'true')
  from jsonb_array_elements((select j from home_none)->'nearbyStores') s),
  'demo stores labelled DEMO');
do $$ begin
  perform public.get_home(13.0, null);
  raise exception 'FAIL: half coordinate accepted';
exception when invalid_parameter_value then raise notice 'PASS: lat without lng rejected';
end $$;
do $$ begin
  perform public.get_home(95, 80);
  raise exception 'FAIL: out-of-range accepted';
exception when invalid_parameter_value then raise notice 'PASS: out-of-range rejected';
end $$;
do $$ begin
  perform public.get_home(null, null, 'pets');
  raise exception 'FAIL: bad group accepted';
exception when invalid_parameter_value then raise notice 'PASS: bad group rejected';
end $$;

reset role;
rollback;
