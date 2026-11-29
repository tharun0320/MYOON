-- RUN ON HOSTED wearnow-customer-dev ON 7 NOV 2026 WITH OWNER APPROVAL (data
-- only; not a migration). Do not run again: the pre-checks require no
-- devfx-* rows. Never run against production.
-- Catalog data for verifying Product Details end to end. Run as one transaction via the Supabase
-- SQL editor/MCP after the pre-checks below pass.
--
-- What it adds (all labelled DEV FIXTURE, is_demo = true, not featured):
--   * store  devfx-store            a dedicated fixture store, so no real or
--                                    real-sounding merchant gets invented stock
--   * product devfx-dress-red-blue  Red/Blue x S/M/L, L/Red and M/Blue sold out,
--                                    one licensed photo per color
--   * product devfx-tote-plain       no size/color options
--   * product devfx-kurta-sized      S/M/L/XL (XL sold out) + fixture size chart
-- What it does NOT add: reviews (no fake reviews on hosted; review display is
-- verified on the local database only), real merchant inventory, Storage
-- buckets, schema changes, migration 007 or the optional indexes.
--
-- Photos: the two Pexels photos already bundled as
-- assets/images/products/kurta_{red,blue}.jpg (Pexels License, see
-- assets/images/products/ATTRIBUTION.md), referenced on the Pexels CDN like
-- the existing seed's Unsplash product photos. product_images requires https.
-- The tote/kurta reuse those same files as their single photo.
--
-- PRE-CHECKS (read-only; all must hold before running):
--   1. select count(*) from public.products where id like 'devfx-%';      -- 0
--   2. select count(*) from public.stores where id = 'devfx-store';        -- 0
--   3. select version from supabase_migrations.schema_migrations
--        order by version desc limit 1;                    -- 20261106175528
--   4. Both photo URLs below return HTTP 200 image/jpeg (checked from a
--      browser, not from the database).

begin;

insert into public.stores (id, name, category_label, fashion_groups,
    cover_image_url, address, description, status, is_demo) values
  ('devfx-store', 'MYOON Dev Fixture Store', 'Development fixtures',
    '{womenswear,menswear,accessories}', '', '',
    'Development fixture store for testing Product Details. Not a real shop.',
    'approved', true);

insert into public.products (id, name, brand, category_id, category_label,
    sub_category, fashion_groups, image_url, is_active, is_featured, is_demo,
    description, attributes) values
  ('devfx-dress-red-blue', 'DEV FIXTURE Midi Dress', 'MYOON Dev Fixture',
    'cat-womenswear', 'Womenswear', 'Dresses', '{womenswear}',
    'https://images.pexels.com/photos/13584942/pexels-photo-13584942.jpeg?auto=compress&w=1200',
    true, false, true,
    'Development fixture used to test Product Details. Not a real product; '
    'colors, sizes, prices and stock are test values.',
    '[{"name":"Fabric","value":"Fixture fabric (test value)"},
      {"name":"Care","value":"Fixture care text (test value)"},
      {"name":"Fit","value":"Fixture fit (test value)"}]'),
  ('devfx-tote-plain', 'DEV FIXTURE Canvas Tote', 'MYOON Dev Fixture',
    'cat-accessories', 'Accessories & Bags', 'Bags', '{accessories}',
    'https://images.pexels.com/photos/22064213/pexels-photo-22064213.jpeg?auto=compress&w=1200',
    true, false, true,
    'Development fixture without size or color options. Not a real product.',
    '[]'),
  ('devfx-kurta-sized', 'DEV FIXTURE Cotton Kurta', 'MYOON Dev Fixture',
    'cat-menswear', 'Menswear', 'Kurtas', '{menswear}',
    'https://images.pexels.com/photos/22064213/pexels-photo-22064213.jpeg?auto=compress&w=1200',
    true, false, true,
    'Development fixture with sizes and a size guide. Not a real product.',
    '[{"name":"Fabric","value":"Fixture fabric (test value)"}]');

insert into public.product_offers (id, product_id, store_id, price_paise,
    original_price_paise, in_stock) values
  ('offer-devfx-dress-red-blue', 'devfx-dress-red-blue', 'devfx-store',
    249900, 299900, true),
  ('offer-devfx-tote-plain', 'devfx-tote-plain', 'devfx-store', 89900, null, true),
  ('offer-devfx-kurta-sized', 'devfx-kurta-sized', 'devfx-store',
    159900, 199900, true);

insert into public.product_images (product_id, url, alt_text, color_name,
    position) values
  ('devfx-dress-red-blue',
    'https://images.pexels.com/photos/13584942/pexels-photo-13584942.jpeg?auto=compress&w=1200',
    'Sample garment photo, red (Pexels, Abdullah khan)', 'Red', 0),
  ('devfx-dress-red-blue',
    'https://images.pexels.com/photos/22064213/pexels-photo-22064213.jpeg?auto=compress&w=1200',
    'Sample garment photo, blue (Pexels, MK .)', 'Blue', 1),
  ('devfx-tote-plain',
    'https://images.pexels.com/photos/22064213/pexels-photo-22064213.jpeg?auto=compress&w=1200',
    'Sample photo (Pexels, MK .)', null, 0),
  ('devfx-kurta-sized',
    'https://images.pexels.com/photos/22064213/pexels-photo-22064213.jpeg?auto=compress&w=1200',
    'Sample photo (Pexels, MK .)', null, 0);

insert into public.product_variants (id, product_id, size_label, color_name,
    color_hex, sort_order) values
  ('devfx-dress-s-red', 'devfx-dress-red-blue', 'S', 'Red', '#B71C1C', 1),
  ('devfx-dress-m-red', 'devfx-dress-red-blue', 'M', 'Red', '#B71C1C', 2),
  ('devfx-dress-l-red', 'devfx-dress-red-blue', 'L', 'Red', '#B71C1C', 3),
  ('devfx-dress-s-blue', 'devfx-dress-red-blue', 'S', 'Blue', '#1565C0', 4),
  ('devfx-dress-m-blue', 'devfx-dress-red-blue', 'M', 'Blue', '#1565C0', 5),
  ('devfx-dress-l-blue', 'devfx-dress-red-blue', 'L', 'Blue', '#1565C0', 6),
  ('devfx-kurta-s', 'devfx-kurta-sized', 'S', null, null, 1),
  ('devfx-kurta-m', 'devfx-kurta-sized', 'M', null, null, 2),
  ('devfx-kurta-l', 'devfx-kurta-sized', 'L', null, null, 3),
  ('devfx-kurta-xl', 'devfx-kurta-sized', 'XL', null, null, 4);

insert into public.offer_variant_stock (offer_id, product_id, variant_id,
    in_stock, stock_quantity, price_paise, original_price_paise) values
  ('offer-devfx-dress-red-blue', 'devfx-dress-red-blue', 'devfx-dress-s-red', true, 3, null, null),
  ('offer-devfx-dress-red-blue', 'devfx-dress-red-blue', 'devfx-dress-m-red', true, 2, null, null),
  ('offer-devfx-dress-red-blue', 'devfx-dress-red-blue', 'devfx-dress-l-red', false, 0, null, null),
  ('offer-devfx-dress-red-blue', 'devfx-dress-red-blue', 'devfx-dress-s-blue', true, 4, 259900, 309900),
  ('offer-devfx-dress-red-blue', 'devfx-dress-red-blue', 'devfx-dress-m-blue', false, 0, null, null),
  ('offer-devfx-dress-red-blue', 'devfx-dress-red-blue', 'devfx-dress-l-blue', true, 1, null, null),
  ('offer-devfx-kurta-sized', 'devfx-kurta-sized', 'devfx-kurta-s', true, 5, null, null),
  ('offer-devfx-kurta-sized', 'devfx-kurta-sized', 'devfx-kurta-m', true, 5, null, null),
  ('offer-devfx-kurta-sized', 'devfx-kurta-sized', 'devfx-kurta-l', true, 2, null, null),
  ('offer-devfx-kurta-sized', 'devfx-kurta-sized', 'devfx-kurta-xl', false, 0, null, null);

insert into public.product_size_guides (product_id, title, columns, rows,
    note, source) values
  ('devfx-kurta-sized', 'Kurta size chart (fixture)',
    '{Size,"Chest (in)","Length (in)"}',
    '[["S","38","40"],["M","40","41"],["L","42","42"],["XL","44","43"]]',
    'Test measurements for development only.',
    'MYOON development fixture (not a brand chart)');

-- POST-CHECKS inside the same transaction; any failure aborts everything.
do $$
declare d jsonb;
begin
  set local role anon;
  d := public.get_product_details('devfx-dress-red-blue');
  if d is null or jsonb_array_length(d->'variants') <> 6
     or jsonb_array_length(d->'images') <> 2
     or (select x->>'availability' from jsonb_array_elements(d->'variants') x
         where x->>'id' = 'devfx-dress-l-red') <> 'OUT_OF_STOCK' then
    raise exception 'post-check failed: dress';
  end if;
  if public.get_product_details('devfx-tote-plain')->'variants' <> '[]'::jsonb
     or public.get_product_details('devfx-kurta-sized')->'sizeGuide'->>'source'
        is null then
    raise exception 'post-check failed: tote/kurta';
  end if;
  if exists (select 1 from jsonb_array_elements(public.get_home()->'featuredProducts') x
             where x->>'id' like 'devfx-%') then
    raise exception 'post-check failed: fixtures on Home';
  end if;
  reset role;
end $$;

commit;

-- AFTER CART MIGRATION 008: first run, as the owner,
--   delete from public.cart_lines where product_id like 'devfx-%';
--   delete from public.customer_carts where store_id = 'devfx-store';
-- (cart foreign keys intentionally block deleting catalog rows in a cart).
-- CLEANUP / ROLLBACK (removes exactly these rows; cascades to offers, photos,
-- variants, stock and the size guide; touches no other data):
--   begin;
--   delete from public.products where id in
--     ('devfx-dress-red-blue', 'devfx-tote-plain', 'devfx-kurta-sized');
--   delete from public.stores where id = 'devfx-store';
--   select count(*) from public.products where id like 'devfx-%';  -- 0
--   commit;
--
-- OPTIONAL, separate decision: prod-chennai-03 is labelled
-- 'Accessories & Bags' but stored under category cat-womenswear, so its
-- category tag opens the Womenswear filter. One of:
--   update public.products set category_id = 'cat-accessories'
--     where id = 'prod-chennai-03';
--   update public.products set category_label = 'Womenswear'
--     where id = 'prod-chennai-03';
