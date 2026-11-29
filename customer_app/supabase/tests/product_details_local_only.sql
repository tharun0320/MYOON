-- LOCAL DISPOSABLE DATABASE ONLY. Exercises 006_product_details.sql on top
-- of applied migrations 001-005 and the dev demo seed, in one rolled-back
-- transaction. Never run against hosted.
\set ON_ERROR_STOP on
begin;

create or replace function pg_temp.check(ok boolean, what text) returns void
language plpgsql as $$
begin
  if ok is distinct from true then raise exception 'FAIL: %', what; end if;
  raise notice 'PASS: %', what;
end $$;

create or replace function pg_temp.rejects(stmt text,
  code text default '22023') returns boolean
language plpgsql as $$
begin
  execute stmt;
  return false;
exception when others then
  return sqlstate = code;
end $$;

-- Fixtures: a full product outside Home's featured list, sold by two
-- approved stores; hidden, offer-less and suspended-only products.
insert into public.stores (id, name, category_label, status, logo_url) values
  ('store-pd-a', 'PD Atelier A', 'Silk Sarees', 'approved', null),
  ('store-pd-b', 'PD Boutique B', 'Handloom', 'approved',
    'https://cdn.invalid/logo-b.png'),
  ('store-pd-x', 'PD Suspended', 'Silk Sarees', 'suspended', null);
insert into public.products (id, name, brand, category_id, category_label,
    sub_category, fashion_groups, image_url, is_featured, is_active,
    description, attributes) values
  ('prod-pd-full', 'PD Linen Kurta', 'PD Brand', 'cat-womenswear',
    'Womenswear', 'Kurtas', '{womenswear}', 'https://cdn.invalid/main.jpg',
    false, true, 'A breathable linen kurta.',
    '[{"name":"Fabric","value":"Linen"},{"name":"Fit","value":"Regular"}]'),
  ('prod-pd-hidden', 'PD Hidden', 'PD Brand', null, '', '', '{}', '', false,
    false, null, '[]'),
  ('prod-pd-nooffer', 'PD No Offer', 'PD Brand', null, '', '', '{}', '',
    false, true, null, '[]'),
  ('prod-pd-suspended', 'PD Suspended Only', 'PD Brand', null, '', '', '{}',
    '', false, true, null, '[]');
insert into public.product_offers (id, product_id, store_id, price_paise,
    original_price_paise, in_stock) values
  ('offer-pd-a', 'prod-pd-full', 'store-pd-a', 199900, 249900, false),
  ('offer-pd-b', 'prod-pd-full', 'store-pd-b', 219900, 249900, true),
  ('offer-pd-hidden', 'prod-pd-hidden', 'store-pd-a', 100000, null, true),
  ('offer-pd-x', 'prod-pd-suspended', 'store-pd-x', 100000, null, true);
insert into public.product_images (product_id, url, color_name, position) values
  ('prod-pd-full', 'https://cdn.invalid/red-1.jpg', 'Red', 0),
  ('prod-pd-full', 'https://cdn.invalid/blue-1.jpg', 'Blue', 1),
  ('prod-pd-full', 'https://cdn.invalid/detail.jpg', null, 2),
  ('prod-pd-hidden', 'https://cdn.invalid/hidden.jpg', null, 0);
insert into public.product_variants (id, product_id, size_label, color_name,
    color_hex, sort_order, is_active) values
  ('var-pd-s-red', 'prod-pd-full', 'S', 'Red', '#C62828', 1, true),
  ('var-pd-m-red', 'prod-pd-full', 'M', 'Red', '#C62828', 2, true),
  ('var-pd-l-red', 'prod-pd-full', 'L', 'Red', '#C62828', 3, true),
  ('var-pd-s-blue', 'prod-pd-full', 'S', 'Blue', '#1565C0', 4, true),
  ('var-pd-m-blue', 'prod-pd-full', 'M', 'Blue', '#1565C0', 5, true),
  ('var-pd-xl-blue', 'prod-pd-full', 'XL', 'Blue', '#1565C0', 6, false),
  ('var-pd-hidden', 'prod-pd-hidden', 'S', null, null, 1, true);
insert into public.offer_variant_stock (offer_id, product_id, variant_id,
    in_stock, stock_quantity, price_paise, original_price_paise) values
  ('offer-pd-b', 'prod-pd-full', 'var-pd-s-red', true, 4, null, null),
  ('offer-pd-b', 'prod-pd-full', 'var-pd-m-red', false, 0, null, null),
  ('offer-pd-b', 'prod-pd-full', 'var-pd-s-blue', true, null, 229900, 259900),
  -- var-pd-l-red and var-pd-m-blue: no row at store B (not offered there)
  ('offer-pd-a', 'prod-pd-full', 'var-pd-s-red', false, 0, null, null);
insert into public.product_size_guides (product_id, title, columns, rows,
    source) values
  ('prod-pd-full', 'Kurta sizes', '{Size,"Chest (in)"}',
    '[["S","36"],["M","38"],["L","40"]]', 'PD Brand size chart');
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000d1', 'd1@local.invalid'),
  ('00000000-0000-0000-0000-0000000000d2', 'd2@local.invalid'),
  ('00000000-0000-0000-0000-0000000000d3', 'd3@local.invalid');
insert into public.reviews (author_id, product_id, rating, status, body,
    created_at) values
  ('00000000-0000-0000-0000-0000000000d1', 'prod-pd-full', 5, 'published',
    'Lovely fabric.', now() - interval '2 days'),
  ('00000000-0000-0000-0000-0000000000d2', 'prod-pd-full', 4, 'published',
    null, now() - interval '1 day'),
  ('00000000-0000-0000-0000-0000000000d3', 'prod-pd-full', 1, 'pending',
    'Should not show.', now());

-- Schema guards (as the catalog owner).
select pg_temp.check(pg_temp.rejects($q$insert into public.offer_variant_stock
  (offer_id, product_id, variant_id, in_stock) values
  ('offer-pd-b', 'prod-pd-full', 'var-pd-hidden', true)$q$, '23503'),
  'stock row cannot pair an offer with another product''s variant');
select pg_temp.check(pg_temp.rejects($q$insert into public.product_variants
  (id, product_id, size_label, color_name) values
  ('var-pd-dup', 'prod-pd-full', 'S', 'red')$q$, '23505'),
  'duplicate size/color option rejected');
select pg_temp.check(pg_temp.rejects($q$insert into public.product_variants
  (id, product_id, size_label) values ('var-pd-none', 'prod-pd-full', null)$q$,
  '23514'), 'a variant needs a size or a color');
select pg_temp.check(pg_temp.rejects($q$insert into public.product_variants
  (id, product_id, color_name, color_hex) values
  ('var-pd-hex', 'prod-pd-full', 'Odd', 'red')$q$, '23514'),
  'color hex must be #RRGGBB');
select pg_temp.check(pg_temp.rejects($q$insert into public.offer_variant_stock
  (offer_id, product_id, variant_id, in_stock, price_paise,
   original_price_paise) values ('offer-pd-a', 'prod-pd-full',
   'var-pd-m-red', true, 300000, 100000)$q$, '23514'),
  'original price cannot be below the variant price');
select pg_temp.check(pg_temp.rejects($q$insert into public.product_images
  (product_id, url) values ('prod-pd-full', 'http://insecure.invalid/x.jpg')$q$,
  '23514'), 'images must be https');

set local role anon;
do $$
declare
  d jsonb;
  v jsonb;
begin
  d := public.get_product_details('prod-pd-full');
  perform pg_temp.check(d is not null,
    'a product outside Home''s featured list loads');
  perform pg_temp.check(not exists (
    select 1 from jsonb_array_elements(public.get_home()->'featuredProducts') x
    where x->>'id' = 'prod-pd-full'), 'and it is not in get_home');
  perform pg_temp.check(d->'product'->>'name' = 'PD Linen Kurta'
    and d->'product'->>'brand' = 'PD Brand'
    and d->'product'->>'categoryId' = 'cat-womenswear', 'identity fields');
  perform pg_temp.check(d->>'description' = 'A breathable linen kurta.'
    and jsonb_array_length(d->'attributes') = 2, 'description and attributes');

  -- Offer: in-stock store B beats cheaper sold-out store A.
  perform pg_temp.check(d->'offer'->>'storeId' = 'store-pd-b'
    and (d->'product'->'money'->>'unitMinor')::bigint = 219900
    and (d->'product'->'money'->>'originalUnitMinor')::bigint = 249900
    and d->'product'->'availabilitySummary'->>'status' = 'AVAILABLE',
    'best offer: in stock first, price from the offer in paise');
  perform pg_temp.check((d->>'offerCount')::int = 2, 'two visible offers');
  perform pg_temp.check(d->'store'->>'name' = 'PD Boutique B'
    and d->'store'->>'logoUrl' = 'https://cdn.invalid/logo-b.png'
    and d->'store'->>'category' = 'Handloom', 'store of that offer');
  perform pg_temp.check(public.get_product_details('prod-pd-full', 'store-pd-a')
    #>> '{product,availabilitySummary,status}' = 'OUT_OF_STOCK',
    'a requested store returns its own offer');

  -- Gallery.
  perform pg_temp.check((select array_agg(x->>'url' order by o)
      from jsonb_array_elements(d->'images') with ordinality as t(x, o))
    = array['https://cdn.invalid/red-1.jpg', 'https://cdn.invalid/blue-1.jpg',
      'https://cdn.invalid/detail.jpg'], 'images in position order');

  -- Variants: active only, stock from the chosen offer.
  perform pg_temp.check(jsonb_array_length(d->'variants') = 5,
    'inactive variant excluded');
  select jsonb_object_agg(x->>'id', x->>'availability') into v
    from jsonb_array_elements(d->'variants') x;
  perform pg_temp.check(v = jsonb_build_object(
    'var-pd-s-red', 'AVAILABLE', 'var-pd-m-red', 'OUT_OF_STOCK',
    'var-pd-l-red', 'UNAVAILABLE', 'var-pd-s-blue', 'AVAILABLE',
    'var-pd-m-blue', 'UNAVAILABLE'), 'combination-level availability');
  perform pg_temp.check((select (x->>'pricePaise')::bigint from
      jsonb_array_elements(d->'variants') x where x->>'id' = 'var-pd-s-blue')
    = 229900 and (select (x->>'pricePaise')::bigint from
      jsonb_array_elements(d->'variants') x where x->>'id' = 'var-pd-s-red')
    = 219900, 'variant price overrides, otherwise the offer price');
  perform pg_temp.check(public.get_product_details('prod-pd-full', 'store-pd-a')
    -> 'variants' -> 0 ->> 'availability' = 'OUT_OF_STOCK',
    'stock is per store offer');

  -- Size guide and reviews.
  perform pg_temp.check(d->'sizeGuide'->>'source' = 'PD Brand size chart'
    and jsonb_array_length(d->'sizeGuide'->'rows') = 3, 'size guide');
  perform pg_temp.check(d #> '{product,ratingSummary}' = jsonb_build_object(
    'averageRating', 4.5, 'ratingCount', 2, 'source', 'VERIFIED'),
    'rating from published reviews only');
  perform pg_temp.check((d->'reviews'->>'total')::int = 2
    and d->'reviews'->'items'->0->>'body' is null
    and d->'reviews'->'items'->1->>'body' = 'Lovely fabric.'
    and not (d->'reviews'->'items'->0 ? 'authorId'),
    'newest first, text, no reviewer identity');
  perform pg_temp.check(
    (public.get_product_reviews('prod-pd-full', 0, 1)->>'nextOffset')::int = 1
    and public.get_product_reviews('prod-pd-full', 1, 1)->'nextOffset'
      = 'null'::jsonb, 'review paging');

  -- Seed product without options: honest empty sections.
  d := public.get_product_details('prod-chennai-01');
  perform pg_temp.check(d is not null
    and d->'variants' = '[]'::jsonb and d->'images' = '[]'::jsonb
    and d->'description' = 'null'::jsonb and d->'sizeGuide' = 'null'::jsonb
    and (d->'reviews'->>'total')::int = 0
    and d #> '{product,ratingSummary}' = 'null'::jsonb,
    'existing product: no invented variants, images, text or reviews');

  -- Not visible / not found.
  perform pg_temp.check(public.get_product_details('prod-pd-hidden') is null,
    'inactive product hidden');
  perform pg_temp.check(public.get_product_details('prod-pd-nooffer') is null,
    'product without a visible offer hidden');
  perform pg_temp.check(public.get_product_details('prod-pd-suspended') is null,
    'product sold only by a suspended store hidden');
  perform pg_temp.check(public.get_product_details('prod-does-not-exist') is null,
    'unknown id is null');
  perform pg_temp.check(
    public.get_product_details('prod-pd-full', 'store-pd-x') is null,
    'a suspended store''s offer cannot be requested');

  -- Children of hidden rows stay hidden at table level too.
  perform pg_temp.check(not exists (select 1 from public.product_images
    where product_id = 'prod-pd-hidden'), 'images of hidden product hidden');
  perform pg_temp.check(not exists (select 1 from public.product_variants
    where product_id = 'prod-pd-hidden' or id = 'var-pd-xl-blue'),
    'variants of hidden product and inactive variants hidden');
  perform pg_temp.check(not exists (select 1 from public.offer_variant_stock
    where offer_id in ('offer-pd-x', 'offer-pd-hidden')),
    'stock of hidden offers hidden');
  perform pg_temp.check((select count(*) from public.reviews
    where product_id = 'prod-pd-full') = 2, 'pending reviews hidden');

  -- Invalid input.
  perform pg_temp.check(pg_temp.rejects(
    $q$select public.get_product_details('Bad Id')$q$), 'rejects malformed id');
  perform pg_temp.check(pg_temp.rejects(
    format('select public.get_product_details(%L)', repeat('a', 65))),
    'rejects over-long id');
  perform pg_temp.check(pg_temp.rejects(
    $q$select public.get_product_details('prod-pd-full', 'Store X')$q$),
    'rejects malformed store id');
  perform pg_temp.check(pg_temp.rejects(
    $q$select public.get_product_details(null)$q$), 'rejects missing id');
  perform pg_temp.check(pg_temp.rejects(
    $q$select public.get_product_reviews('prod-pd-full', -1, 10)$q$),
    'rejects negative offset');
  perform pg_temp.check(pg_temp.rejects(
    $q$select public.get_product_reviews('prod-pd-full', 0, 51)$q$),
    'rejects page over 50');

  -- Privacy and writes.
  perform pg_temp.check(pg_temp.rejects(
    $q$select author_id from public.reviews limit 1$q$, '42501'),
    'reviewer identity not readable');
  perform pg_temp.check(pg_temp.rejects($q$insert into public.product_variants
    (id, product_id, size_label) values ('var-anon', 'prod-pd-full', 'XS')$q$,
    '42501'), 'anon cannot write variants');
  perform pg_temp.check(pg_temp.rejects($q$update public.offer_variant_stock
    set in_stock = true$q$, '42501'), 'anon cannot change stock');
  perform pg_temp.check(pg_temp.rejects($q$delete from public.product_images$q$,
    '42501'), 'anon cannot delete images');

  -- Existing functions unaffected.
  perform pg_temp.check(jsonb_array_length(
    public.search_catalog(p_query => 'linen')->'products') >= 1,
    'search_catalog finds the new product');
  perform pg_temp.check(public.search_stores(p_query => 'pd')->>'total' is not null,
    'search_stores unaffected');
end $$;

reset role;
set local role authenticated;
do $$ begin
  perform pg_temp.check(public.get_product_details('prod-pd-full')
    ->'offer'->>'storeId' = 'store-pd-b', 'authenticated sees the same data');
  perform pg_temp.check(pg_temp.rejects($q$insert into public.product_size_guides
    (product_id, title, columns, rows, source) values ('prod-chennai-01', 't',
    '{a,b}', '[["1","2"]]', 's')$q$, '42501'),
    'authenticated cannot write size guides');
end $$;
reset role;

select pg_temp.check(not p.prosecdef and p.proconfig = array['search_path=""']
  and p.provolatile = 's', 'stable invoker, empty search_path: ' || p.proname)
from pg_proc p where p.oid in ('public.get_product_details'::regproc,
  'public.get_product_reviews'::regproc);
select pg_temp.check(not has_function_privilege('public', p.oid, 'execute')
  and has_function_privilege('anon', p.oid, 'execute')
  and has_function_privilege('authenticated', p.oid, 'execute'),
  'execute for anon/authenticated only: ' || p.proname)
from pg_proc p where p.oid in ('public.get_product_details'::regproc,
  'public.get_product_reviews'::regproc);
select pg_temp.check(c.relrowsecurity, 'RLS enabled: ' || c.relname)
from pg_class c where c.oid in ('public.product_images'::regclass,
  'public.product_variants'::regclass, 'public.offer_variant_stock'::regclass,
  'public.product_size_guides'::regclass);

rollback;
