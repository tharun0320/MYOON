-- Myoon Product Details: real product-by-id data.
-- APPLIED to wearnow-customer-dev on 6 Nov 2026 (owner approval) as
-- migrations/20261106175528_product_details.sql.
--
-- Extends the existing catalog (002) without duplicating it:
--   products            + description, attributes (supplied facts only)
--   reviews             + body (review text), readable like the other
--                       review columns; reviewer identity stays private
--   product_images      ordered gallery photos, optionally per color
--   product_variants    a product's real size/color options (none => no
--                       selectors; one-size products simply have no rows)
--   offer_variant_stock per store offer: stock and optional variant price
--   product_size_guides measurements only when a source supplies them
-- and two read-only RPCs (SECURITY INVOKER, so RLS decides visibility):
--   get_product_details(p_product_id, p_store_id)  one product or null
--   get_product_reviews(p_product_id, p_offset, p_limit)  published only
-- No changes to existing rows, policies of existing tables, Home or Search
-- functions. Rollback: see the end of this file.

-- ---------------------------------------------------------------------------
-- Product facts and review text.
-- ---------------------------------------------------------------------------
alter table public.products
  add column description text
    check (description is null or char_length(btrim(description)) between 1 and 4000),
  add column attributes jsonb not null default '[]'::jsonb
    check (jsonb_typeof(attributes) = 'array'
           and jsonb_array_length(attributes) <= 20);

alter table public.reviews
  add column body text
    check (body is null or char_length(btrim(body)) between 1 and 2000);
grant select (body) on public.reviews to anon, authenticated;

-- Lets variant stock rows reference an offer together with its product.
alter table public.product_offers
  add constraint product_offers_id_product_key unique (id, product_id);

-- ---------------------------------------------------------------------------
-- Gallery images.
-- ---------------------------------------------------------------------------
create table public.product_images (
  id uuid primary key default gen_random_uuid(),
  product_id text not null references public.products (id) on delete cascade,
  url text not null check (url ~ '^https://' and char_length(url) <= 2048),
  alt_text text check (alt_text is null or char_length(alt_text) <= 200),
  -- Set when the photo shows one specific color option.
  color_name text check (color_name is null
    or char_length(btrim(color_name)) between 1 and 40),
  position smallint not null default 0 check (position between 0 and 49),
  created_at timestamptz not null default now(),
  unique (product_id, position)
);

-- ---------------------------------------------------------------------------
-- Variants: the options a product genuinely has.
-- ---------------------------------------------------------------------------
create table public.product_variants (
  id text primary key check (id ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  product_id text not null references public.products (id) on delete cascade,
  size_label text check (size_label is null
    or char_length(btrim(size_label)) between 1 and 20),
  color_name text check (color_name is null
    or char_length(btrim(color_name)) between 1 and 40),
  color_hex text check (color_hex is null or color_hex ~ '^#[0-9A-Fa-f]{6}$'),
  sort_order smallint not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  check (size_label is not null or color_name is not null),
  check (color_hex is null or color_name is not null),
  unique (id, product_id)
);
create unique index product_variants_option_key on public.product_variants
  (product_id, coalesce(size_label, ''), lower(coalesce(color_name, '')));

-- Per store offer: whether a variant is in stock there, and its price when
-- it differs from the offer price. No row = this store does not offer it.
create table public.offer_variant_stock (
  offer_id text not null,
  product_id text not null,
  variant_id text not null,
  in_stock boolean not null,
  stock_quantity integer check (stock_quantity is null or stock_quantity >= 0),
  price_paise bigint check (price_paise is null or price_paise > 0),
  original_price_paise bigint check (original_price_paise is null
    or (price_paise is not null and original_price_paise >= price_paise)),
  updated_at timestamptz not null default now(),
  primary key (offer_id, variant_id),
  foreign key (offer_id, product_id)
    references public.product_offers (id, product_id) on delete cascade,
  foreign key (variant_id, product_id)
    references public.product_variants (id, product_id) on delete cascade,
  check (not in_stock or stock_quantity is null or stock_quantity > 0)
);
create index offer_variant_stock_variant_idx
  on public.offer_variant_stock (variant_id);

-- ---------------------------------------------------------------------------
-- Size guides: only measurements a named source supplied.
-- ---------------------------------------------------------------------------
create table public.product_size_guides (
  product_id text primary key references public.products (id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 80),
  columns text[] not null check (cardinality(columns) between 2 and 8),
  rows jsonb not null check (jsonb_typeof(rows) = 'array'
    and jsonb_array_length(rows) between 1 and 30),
  note text check (note is null or char_length(note) <= 400),
  source text not null check (char_length(btrim(source)) between 1 and 120),
  updated_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- RLS: public read follows the parent product/offer visibility; no writes
-- for customer roles (catalog writes stay with the service role).
-- ---------------------------------------------------------------------------
alter table public.product_images enable row level security;
alter table public.product_variants enable row level security;
alter table public.offer_variant_stock enable row level security;
alter table public.product_size_guides enable row level security;

revoke all on public.product_images, public.product_variants,
  public.offer_variant_stock, public.product_size_guides
  from anon, authenticated;
grant select on public.product_images, public.product_variants,
  public.offer_variant_stock, public.product_size_guides
  to anon, authenticated;

create policy product_images_public_read on public.product_images
  for select to anon, authenticated using (exists (
    select 1 from public.products p where p.id = product_id));
create policy product_variants_public_read on public.product_variants
  for select to anon, authenticated using (is_active and exists (
    select 1 from public.products p where p.id = product_id));
create policy offer_variant_stock_public_read on public.offer_variant_stock
  for select to anon, authenticated using (exists (
    select 1 from public.product_offers o where o.id = offer_id));
create policy product_size_guides_public_read on public.product_size_guides
  for select to anon, authenticated using (exists (
    select 1 from public.products p where p.id = product_id));
-- (The subqueries run under the caller's RLS: inactive products and offers
-- of non-approved stores stay hidden, and so do their children.)

-- ---------------------------------------------------------------------------
-- get_product_details: one visible product with its store offer, gallery,
-- variants (with that offer's stock), size guide, rating and first reviews.
-- Returns null for an unknown, inactive or offer-less product.
-- ---------------------------------------------------------------------------
create or replace function public.get_product_details(
  p_product_id text,
  p_store_id text default null
)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_id text := btrim(coalesce(p_product_id, ''));
  v_store text := nullif(btrim(coalesce(p_store_id, '')), '');
  v_offer record;
  v_product record;
  v_result jsonb;
begin
  if v_id !~ '^[a-z0-9]+(-[a-z0-9]+)*$' or char_length(v_id) > 64 then
    raise exception 'invalid product id' using errcode = '22023';
  end if;
  if v_store is not null and (v_store !~ '^[a-z0-9]+(-[a-z0-9]+)*$'
      or char_length(v_store) > 64) then
    raise exception 'invalid store id' using errcode = '22023';
  end if;

  select p.* into v_product from public.products p where p.id = v_id;
  if not found then return null; end if;

  -- The requested store's offer, else the best visible one: in stock
  -- first, then lowest price, then a stable id order.
  select o.*, st.name as store_name, st.is_demo as store_demo
    into v_offer
  from public.product_offers o
  join public.stores st on st.id = o.store_id
  where o.product_id = v_id and (v_store is null or o.store_id = v_store)
  order by o.in_stock desc, o.price_paise, o.id
  limit 1;
  if not found then return null; end if;

  select jsonb_build_object(
    'product', jsonb_build_object(
      'id', v_product.id,
      'name', v_product.name,
      'imageUrl', v_product.image_url,
      'brand', v_product.brand,
      'price', round(v_offer.price_paise / 100.0, 2),
      'originalPrice', round(v_offer.original_price_paise / 100.0, 2),
      'currency', v_offer.currency,
      'money', jsonb_build_object('currency', v_offer.currency,
        'unitMinor', v_offer.price_paise,
        'originalUnitMinor', v_offer.original_price_paise),
      'availabilitySummary', case when v_offer.in_stock
        then jsonb_build_object('status', 'AVAILABLE', 'canAdd', true)
        else jsonb_build_object('status', 'OUT_OF_STOCK', 'canAdd', false) end,
      'isWishlisted', false,
      'category', v_product.category_label,
      'subCategory', v_product.sub_category,
      'categoryId', v_product.category_id,
      'fashionGroups', to_jsonb(v_product.fashion_groups),
      'styleTags', '[]'::jsonb,
      'isSeedData', false,
      'isDemoData', v_product.is_demo or v_offer.store_demo,
      'store', jsonb_build_object('id', v_offer.store_id,
        'name', v_offer.store_name),
      'ratingSummary', (
        select case when count(*) = 0 then null else jsonb_build_object(
          'averageRating', round(avg(r.rating)::numeric, 1),
          'ratingCount', count(*), 'source', 'VERIFIED') end
        from public.reviews r where r.product_id = v_id)
    ),
    'description', v_product.description,
    'attributes', v_product.attributes,
    'offer', jsonb_build_object('id', v_offer.id, 'storeId', v_offer.store_id,
      'inStock', v_offer.in_stock),
    'offerCount', (select count(*) from public.product_offers o
      where o.product_id = v_id),
    'store', (
      select jsonb_build_object(
        'id', st.id, 'name', st.name, 'imageUrl', st.cover_image_url,
        'logoUrl', st.logo_url, 'category', st.category_label,
        'fashionGroups', to_jsonb(st.fashion_groups), 'address', st.address,
        'isDemoData', st.is_demo, 'isVerified', st.is_verified,
        'openStatus', jsonb_build_object(
          'status', upper(public.store_open_state(st.id)),
          'evaluatedAt', now(), 'timeZone', st.time_zone,
          'source', case when st.is_demo then 'DEMO' else 'VERIFIED' end,
          'refreshAfterSeconds', 60))
      from public.stores st where st.id = v_offer.store_id),
    'images', coalesce((
      select jsonb_agg(jsonb_build_object('url', i.url, 'altText', i.alt_text,
        'colorName', i.color_name) order by i.position)
      from public.product_images i where i.product_id = v_id), '[]'::jsonb),
    -- Every active option of the product; stock/price come from this offer.
    -- An option this store has no stock row for is reported unavailable.
    'variants', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', v.id, 'size', v.size_label, 'colorName', v.color_name,
        'colorHex', v.color_hex,
        'availability', case
          when s.offer_id is null then 'UNAVAILABLE'
          when s.in_stock then 'AVAILABLE' else 'OUT_OF_STOCK' end,
        'stockQuantity', s.stock_quantity,
        'pricePaise', coalesce(s.price_paise, v_offer.price_paise),
        'originalPricePaise', case when s.price_paise is not null
          then s.original_price_paise else v_offer.original_price_paise end,
        'currency', v_offer.currency) order by v.sort_order, v.id)
      from public.product_variants v
      left join public.offer_variant_stock s
        on s.variant_id = v.id and s.offer_id = v_offer.id
      where v.product_id = v_id), '[]'::jsonb),
    'sizeGuide', (
      select jsonb_build_object('title', g.title, 'columns', to_jsonb(g.columns),
        'rows', g.rows, 'note', g.note, 'source', g.source)
      from public.product_size_guides g where g.product_id = v_id),
    'reviews', public.get_product_reviews(v_id, 0, 10)
  ) into v_result;
  return v_result;
end;
$$;

-- Published reviews only (RLS), newest first; no reviewer identity.
create or replace function public.get_product_reviews(
  p_product_id text,
  p_offset integer default 0,
  p_limit integer default 10
)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_id text := btrim(coalesce(p_product_id, ''));
  v_offset integer := coalesce(p_offset, 0);
  v_limit integer := coalesce(p_limit, 10);
begin
  if v_id !~ '^[a-z0-9]+(-[a-z0-9]+)*$' or char_length(v_id) > 64 then
    raise exception 'invalid product id' using errcode = '22023';
  end if;
  if v_offset not between 0 and 1000 or v_limit not between 1 and 50 then
    raise exception 'invalid page' using errcode = '22023';
  end if;
  return (
    with page as (
      select r.id, r.rating, r.body, r.created_at,
        row_number() over (order by r.created_at desc, r.id) as position
      from public.reviews r where r.product_id = v_id
    )
    select jsonb_build_object(
      'items', coalesce((select jsonb_agg(jsonb_build_object(
          'id', x.id, 'rating', x.rating, 'body', x.body,
          'createdAt', x.created_at) order by x.position)
        from page x where x.position > v_offset
          and x.position <= v_offset + v_limit), '[]'::jsonb),
      'total', (select count(*) from page),
      'nextOffset', case when exists (select 1 from page x
        where x.position > v_offset + v_limit) then v_offset + v_limit end)
  );
end;
$$;

revoke all on function public.get_product_details(text, text) from public;
grant execute on function public.get_product_details(text, text)
  to anon, authenticated;
revoke all on function public.get_product_reviews(text, integer, integer)
  from public;
grant execute on function public.get_product_reviews(text, integer, integer)
  to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Rollback (manual, in this order):
--   drop function public.get_product_details(text, text);
--   drop function public.get_product_reviews(text, integer, integer);
--   drop table public.product_size_guides, public.offer_variant_stock,
--     public.product_variants, public.product_images;
--   alter table public.product_offers
--     drop constraint product_offers_id_product_key;
--   revoke select (body) on public.reviews from anon, authenticated;
--   alter table public.reviews drop column body;
--   alter table public.products drop column attributes,
--     drop column description;
-- ---------------------------------------------------------------------------
