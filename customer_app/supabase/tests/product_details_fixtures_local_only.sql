-- LOCAL DISPOSABLE DATABASE ONLY. Verifies get_product_details and RLS on the
-- representative development fixtures (seed/product_details_dev_fixtures_
-- local_only.sql, loaded beforehand). Read-only checks plus rejected writes,
-- all inside one rolled-back transaction.
\set ON_ERROR_STOP on
begin;

create or replace function pg_temp.check(ok boolean, what text) returns void
language plpgsql as $$
begin
  if ok is distinct from true then raise exception 'FAIL: %', what; end if;
  raise notice 'PASS: %', what;
end $$;

create or replace function pg_temp.rejects(stmt text, code text)
returns boolean language plpgsql as $$
begin
  execute stmt;
  return false;
exception when others then
  return sqlstate = code;
end $$;

create or replace function pg_temp.variant(d jsonb, vid text) returns jsonb
language sql as $$
  select x from jsonb_array_elements(d->'variants') x where x->>'id' = vid
$$;

set local role anon;
do $$
declare
  dress jsonb := public.get_product_details('devfx-dress-red-blue');
  tote jsonb := public.get_product_details('devfx-tote-plain');
  kurta jsonb := public.get_product_details('devfx-kurta-sized');
begin
  -- Dress: options, combination stock, per-variant price, per-color photos.
  perform pg_temp.check(jsonb_array_length(dress->'variants') = 6,
    'dress has six size/color variants');
  perform pg_temp.check((select array_agg(distinct x->>'size' order by x->>'size')
      from jsonb_array_elements(dress->'variants') x) = array['L','M','S']
    and (select array_agg(distinct x->>'colorName' order by x->>'colorName')
      from jsonb_array_elements(dress->'variants') x) = array['Blue','Red'],
    'dress offers S/M/L in Red and Blue');
  perform pg_temp.check(
    pg_temp.variant(dress, 'devfx-dress-l-red')->>'availability' = 'OUT_OF_STOCK'
    and pg_temp.variant(dress, 'devfx-dress-m-blue')->>'availability' = 'OUT_OF_STOCK'
    and pg_temp.variant(dress, 'devfx-dress-s-red')->>'availability' = 'AVAILABLE'
    and pg_temp.variant(dress, 'devfx-dress-l-blue')->>'availability' = 'AVAILABLE',
    'sold-out combinations are reported per size and color');
  perform pg_temp.check(
    (pg_temp.variant(dress, 'devfx-dress-s-red')->>'stockQuantity')::int = 3
    and (pg_temp.variant(dress, 'devfx-dress-l-blue')->>'stockQuantity')::int = 1
    and (pg_temp.variant(dress, 'devfx-dress-l-red')->>'stockQuantity')::int = 0,
    'stock quantities follow the variant');
  perform pg_temp.check(
    (pg_temp.variant(dress, 'devfx-dress-s-blue')->>'pricePaise')::bigint = 259900
    and (pg_temp.variant(dress, 'devfx-dress-s-blue')->>'originalPricePaise')::bigint = 309900
    and (pg_temp.variant(dress, 'devfx-dress-s-red')->>'pricePaise')::bigint = 249900
    and (pg_temp.variant(dress, 'devfx-dress-s-red')->>'originalPricePaise')::bigint = 299900,
    'price follows the variant, else the offer');
  perform pg_temp.check((select array_agg(x->>'colorName' order by o)
      from jsonb_array_elements(dress->'images') with ordinality t(x, o))
    = array['Red','Red','Blue','Blue'], 'each photo names its color, in order');
  perform pg_temp.check(dress->>'description' like 'Development fixture%'
    and jsonb_array_length(dress->'attributes') = 3, 'dress text from database');
  perform pg_temp.check(dress->'sizeGuide' = 'null'::jsonb
    and (dress->'reviews'->>'total')::int = 0
    and dress #> '{product,ratingSummary}' = 'null'::jsonb,
    'dress has no chart, no reviews and no rating');
  perform pg_temp.check(dress->'product'->>'isDemoData' = 'true',
    'fixtures are flagged as demo data');

  -- Product without options.
  perform pg_temp.check(tote is not null and tote->'variants' = '[]'::jsonb
    and jsonb_array_length(tote->'images') = 1 and tote->'sizeGuide' = 'null'::jsonb
    and (tote->'reviews'->>'total')::int = 0
    and tote->'product'->'availabilitySummary'->>'status' = 'AVAILABLE',
    'tote: no options, in stock, empty reviews');

  -- Sized product with a sourced size guide and mixed reviews.
  perform pg_temp.check(kurta->'sizeGuide'->>'source'
      = 'MYOON development fixture (not a brand chart)'
    and jsonb_array_length(kurta->'sizeGuide'->'rows') = 4,
    'size guide names its source');
  perform pg_temp.check(
    pg_temp.variant(kurta, 'devfx-kurta-xl')->>'availability' = 'OUT_OF_STOCK'
    and pg_temp.variant(kurta, 'devfx-kurta-s')->>'colorName' is null,
    'size-only variants; XL sold out');
  perform pg_temp.check(kurta #> '{product,ratingSummary}' = jsonb_build_object(
      'averageRating', 4.0, 'ratingCount', 3, 'source', 'VERIFIED'),
    'rating counts the three published reviews, including rating-only');
  perform pg_temp.check((kurta->'reviews'->>'total')::int = 3
    and (select array_agg(x->>'body' order by o)
      from jsonb_array_elements(kurta->'reviews'->'items') with ordinality t(x, o))
      = array['[DEV FIXTURE] Written test review, newest.', null,
        '[DEV FIXTURE] Written test review, older.'],
    'reviews newest first; the pending one is absent');
  perform pg_temp.check(not exists (
      select 1 from jsonb_array_elements(kurta->'reviews'->'items') x
      where x ? 'authorId' or x ? 'author_id' or x ? 'email'),
    'no reviewer identity in the payload');

  -- Fixtures stay out of Home's featured list.
  perform pg_temp.check(not exists (
      select 1 from jsonb_array_elements(public.get_home()->'featuredProducts') x
      where x->>'id' like 'devfx-%'), 'fixtures are not featured on Home');

  -- No customer-role writes to catalog data.
  perform pg_temp.check(pg_temp.rejects($q$update public.offer_variant_stock
    set in_stock = true where variant_id = 'devfx-dress-l-red'$q$, '42501'),
    'anon cannot restock a sold-out variant');
  perform pg_temp.check(pg_temp.rejects($q$insert into public.product_images
    (product_id, url) values ('devfx-tote-plain', 'https://x.invalid/a.jpg')$q$,
    '42501'), 'anon cannot add photos');
  perform pg_temp.check(pg_temp.rejects($q$update public.products
    set description = 'x' where id = 'devfx-tote-plain'$q$, '42501'),
    'anon cannot edit descriptions');
end $$;
reset role;

set local role authenticated;
do $$ begin
  perform pg_temp.check(pg_temp.rejects($q$delete from public.product_variants
    where id = 'devfx-dress-s-red'$q$, '42501'),
    'authenticated cannot delete variants');
  perform pg_temp.check(pg_temp.rejects($q$update public.product_size_guides
    set source = 'x'$q$, '42501'), 'authenticated cannot edit size guides');
end $$;
reset role;

-- Deactivating the product hides it and all its children (RLS cascade).
update public.products set is_active = false where id = 'devfx-dress-red-blue';
set local role anon;
do $$ begin
  perform pg_temp.check(public.get_product_details('devfx-dress-red-blue') is null,
    'inactive product is not returned');
  perform pg_temp.check(not exists (select 1 from public.product_variants
      where product_id = 'devfx-dress-red-blue')
    and not exists (select 1 from public.product_images
      where product_id = 'devfx-dress-red-blue'),
    'its variants and photos are hidden too');
end $$;
reset role;

rollback;
