-- LOCAL DISPOSABLE DATABASE ONLY. DEVELOPMENT FIXTURES, NOT CATALOG DATA.
--
-- Representative Product Details data for exercising migration 006 and the
-- Flutter screen: a Red/Blue dress in S/M/L with sold-out combinations and
-- per-color photos, a product without options, and a sized product with a
-- size guide and reviews. Every name, brand, description, attribute, price,
-- quantity, chart and review below is an explicitly labelled fixture: none
-- describes a real merchant's inventory or a real customer's opinion.
-- Image URLs use the reserved `.invalid` domain so they can never resolve.
--
-- Requires migrations 001-006 and seed/home_demo_dev_only.sql (stores and
-- categories). Never run against hosted Supabase: the guard below refuses any
-- database with Supabase CLI/MCP migration history.
\set ON_ERROR_STOP on

do $$
begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    raise exception 'product details fixtures: local disposable database only';
  end if;
end $$;

begin;

insert into public.products (id, name, brand, category_id, category_label,
    sub_category, fashion_groups, image_url, is_active, is_featured, is_demo,
    description, attributes) values
  ('devfx-dress-red-blue', 'DEV FIXTURE Midi Dress', 'MYOON Dev Fixture',
    'cat-womenswear', 'Womenswear', 'Dresses', '{womenswear}',
    'https://fixtures.myoon.invalid/devfx-dress/red-1.jpg', true, false, true,
    'Development fixture used to test Product Details. Not a real product; '
    'colors, sizes, prices and stock are test values.',
    '[{"name":"Fabric","value":"Fixture fabric (test value)"},
      {"name":"Care","value":"Fixture care text (test value)"},
      {"name":"Fit","value":"Fixture fit (test value)"}]'),
  ('devfx-tote-plain', 'DEV FIXTURE Canvas Tote', 'MYOON Dev Fixture',
    'cat-accessories', 'Accessories & Bags', 'Bags', '{accessories}',
    'https://fixtures.myoon.invalid/devfx-tote/main.jpg', true, false, true,
    'Development fixture without size or color options. Not a real product.',
    '[]'),
  ('devfx-kurta-sized', 'DEV FIXTURE Cotton Kurta', 'MYOON Dev Fixture',
    'cat-menswear', 'Menswear', 'Kurtas', '{menswear}',
    'https://fixtures.myoon.invalid/devfx-kurta/main.jpg', true, false, true,
    'Development fixture with sizes and a size guide. Not a real product.',
    '[{"name":"Fabric","value":"Fixture fabric (test value)"}]');

insert into public.product_offers (id, product_id, store_id, price_paise,
    original_price_paise, in_stock) values
  ('offer-devfx-dress-red-blue', 'devfx-dress-red-blue', 'store-nungam-02',
    249900, 299900, true),
  ('offer-devfx-tote-plain', 'devfx-tote-plain', 'store-tnagar-01',
    89900, null, true),
  ('offer-devfx-kurta-sized', 'devfx-kurta-sized', 'store-alwarpet-03',
    159900, 199900, true);

-- Two photos per color, in gallery order; the main image is Red.
insert into public.product_images (product_id, url, alt_text, color_name,
    position) values
  ('devfx-dress-red-blue', 'https://fixtures.myoon.invalid/devfx-dress/red-1.jpg',
    'Fixture photo, Red, front', 'Red', 0),
  ('devfx-dress-red-blue', 'https://fixtures.myoon.invalid/devfx-dress/red-2.jpg',
    'Fixture photo, Red, back', 'Red', 1),
  ('devfx-dress-red-blue', 'https://fixtures.myoon.invalid/devfx-dress/blue-1.jpg',
    'Fixture photo, Blue, front', 'Blue', 2),
  ('devfx-dress-red-blue', 'https://fixtures.myoon.invalid/devfx-dress/blue-2.jpg',
    'Fixture photo, Blue, back', 'Blue', 3),
  ('devfx-tote-plain', 'https://fixtures.myoon.invalid/devfx-tote/main.jpg',
    'Fixture photo, tote', null, 0),
  ('devfx-kurta-sized', 'https://fixtures.myoon.invalid/devfx-kurta/main.jpg',
    'Fixture photo, kurta', null, 0);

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

-- Test stock: L/Red and M/Blue sold out; S/Blue has its own price.
insert into public.offer_variant_stock (offer_id, product_id, variant_id,
    in_stock, stock_quantity, price_paise, original_price_paise) values
  ('offer-devfx-dress-red-blue', 'devfx-dress-red-blue', 'devfx-dress-s-red',
    true, 3, null, null),
  ('offer-devfx-dress-red-blue', 'devfx-dress-red-blue', 'devfx-dress-m-red',
    true, 2, null, null),
  ('offer-devfx-dress-red-blue', 'devfx-dress-red-blue', 'devfx-dress-l-red',
    false, 0, null, null),
  ('offer-devfx-dress-red-blue', 'devfx-dress-red-blue', 'devfx-dress-s-blue',
    true, 4, 259900, 309900),
  ('offer-devfx-dress-red-blue', 'devfx-dress-red-blue', 'devfx-dress-m-blue',
    false, 0, null, null),
  ('offer-devfx-dress-red-blue', 'devfx-dress-red-blue', 'devfx-dress-l-blue',
    true, 1, null, null),
  ('offer-devfx-kurta-sized', 'devfx-kurta-sized', 'devfx-kurta-s',
    true, 5, null, null),
  ('offer-devfx-kurta-sized', 'devfx-kurta-sized', 'devfx-kurta-m',
    true, 5, null, null),
  ('offer-devfx-kurta-sized', 'devfx-kurta-sized', 'devfx-kurta-l',
    true, 2, null, null),
  ('offer-devfx-kurta-sized', 'devfx-kurta-sized', 'devfx-kurta-xl',
    false, 0, null, null);

insert into public.product_size_guides (product_id, title, columns, rows,
    note, source) values
  ('devfx-kurta-sized', 'Kurta size chart (fixture)',
    '{Size,"Chest (in)","Length (in)"}',
    '[["S","38","40"],["M","40","41"],["L","42","42"],["XL","44","43"]]',
    'Test measurements for development only.',
    'MYOON development fixture (not a brand chart)');

-- Fixture reviewers exist only in this local database.
insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-00000000f001', 'fixture-1@local.invalid'),
  ('00000000-0000-4000-8000-00000000f002', 'fixture-2@local.invalid'),
  ('00000000-0000-4000-8000-00000000f003', 'fixture-3@local.invalid'),
  ('00000000-0000-4000-8000-00000000f004', 'fixture-4@local.invalid');
insert into public.reviews (author_id, product_id, rating, status, body,
    created_at) values
  ('00000000-0000-4000-8000-00000000f001', 'devfx-kurta-sized', 5, 'published',
    '[DEV FIXTURE] Written test review, newest.', '2026-11-05 10:00+05:30'),
  ('00000000-0000-4000-8000-00000000f002', 'devfx-kurta-sized', 4, 'published',
    null, '2026-11-04 10:00+05:30'),
  ('00000000-0000-4000-8000-00000000f003', 'devfx-kurta-sized', 3, 'published',
    '[DEV FIXTURE] Written test review, older.', '2026-11-03 10:00+05:30'),
  ('00000000-0000-4000-8000-00000000f004', 'devfx-kurta-sized', 1, 'pending',
    '[DEV FIXTURE] Pending review that must never be shown.',
    '2026-11-06 10:00+05:30');

commit;
