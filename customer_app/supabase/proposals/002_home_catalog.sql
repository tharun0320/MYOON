-- Myoon Home catalog: categories, stores, hours, products, store offers,
-- reviews and banners, plus one read-only Home RPC.
-- PROPOSAL: verified on a disposable local database only. Apply to the
-- wearnow-customer-dev project only after owner approval.
--
-- Public data is read-only for anon/authenticated through RLS. Nothing here
-- writes from the client; store/catalog administration is out of scope.

create extension if not exists postgis with schema extensions;

-- ---------------------------------------------------------------------------
-- Shared helpers
-- ---------------------------------------------------------------------------
create or replace function public.touch_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Categories: stable text ids/slugs, display order, active flag.
-- ---------------------------------------------------------------------------
create table public.categories (
  id text primary key check (id ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  name text not null check (char_length(btrim(name)) between 1 and 80),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  fashion_group text not null check (fashion_group in
    ('all', 'womenswear', 'menswear', 'streetwear', 'footwear', 'luxury',
     'accessories')),
  image_url text,
  display_order integer not null default 0,
  is_active boolean not null default true,
  is_demo boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index categories_active_order_idx
  on public.categories (display_order) where is_active;

-- ---------------------------------------------------------------------------
-- Stores: public identity, verified coordinates, timezone, moderation status.
-- Distance is never stored; it depends on the customer's chosen location.
-- ---------------------------------------------------------------------------
create table public.stores (
  id text primary key check (id ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  name text not null check (char_length(btrim(name)) between 1 and 120),
  category_label text not null default ''
    check (char_length(category_label) <= 80),
  fashion_groups text[] not null default '{}',
  logo_url text,
  cover_image_url text not null default '',
  address text not null default '' check (char_length(address) <= 240),
  description text check (char_length(description) <= 2000),
  location extensions.geography(point, 4326),
  location_verified boolean not null default false,
  time_zone text not null default 'Asia/Kolkata',
  status text not null default 'draft'
    check (status in ('draft', 'pending', 'approved', 'suspended')),
  is_verified boolean not null default false,
  is_demo boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- Coordinates may only be trusted for distance when someone verified them.
  check (not location_verified or location is not null)
);
create index stores_approved_location_gix
  on public.stores using gist (location)
  where status = 'approved' and location_verified;
create index stores_fashion_groups_gin on public.stores using gin (fashion_groups);

-- Weekly hours in the store's local time; closes_at <= opens_at means the
-- span crosses midnight. ISO weekday: 1 = Monday ... 7 = Sunday.
create table public.store_hours (
  store_id text not null references public.stores (id) on delete cascade,
  iso_weekday smallint not null check (iso_weekday between 1 and 7),
  opens_at time not null,
  closes_at time not null,
  primary key (store_id, iso_weekday, opens_at)
);

-- Date-specific overrides: closed all day, or special hours.
create table public.store_hour_exceptions (
  store_id text not null references public.stores (id) on delete cascade,
  local_date date not null,
  is_closed boolean not null default true,
  opens_at time,
  closes_at time,
  primary key (store_id, local_date),
  check (is_closed or (opens_at is not null and closes_at is not null))
);

-- ---------------------------------------------------------------------------
-- Products and store-scoped offers (price in paise; no float money).
-- ---------------------------------------------------------------------------
create table public.products (
  id text primary key check (id ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  name text not null check (char_length(btrim(name)) between 1 and 160),
  brand text not null default '' check (char_length(brand) <= 80),
  category_id text references public.categories (id),
  category_label text not null default '',
  sub_category text not null default '',
  fashion_groups text[] not null default '{}',
  image_url text not null default '',
  is_active boolean not null default true,
  is_featured boolean not null default false,
  is_demo boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index products_category_idx on public.products (category_id);
create index products_featured_idx on public.products (created_at desc)
  where is_active and is_featured;

create table public.product_offers (
  id text primary key check (id ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  product_id text not null references public.products (id) on delete cascade,
  store_id text not null references public.stores (id) on delete cascade,
  price_paise bigint not null check (price_paise > 0),
  original_price_paise bigint,
  currency text not null default 'INR' check (currency = 'INR'),
  in_stock boolean not null default false,
  is_active boolean not null default true,
  updated_at timestamptz not null default now(),
  unique (product_id, store_id),
  -- A "discount" is only valid when the original price is higher.
  check (original_price_paise is null or original_price_paise > price_paise)
);
create index product_offers_store_idx on public.product_offers (store_id);

-- ---------------------------------------------------------------------------
-- Reviews: one per customer per target; aggregates come only from here.
-- Writing reviews is a later feature (no insert policy yet).
-- ---------------------------------------------------------------------------
create table public.reviews (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references auth.users (id) on delete cascade,
  store_id text references public.stores (id) on delete cascade,
  product_id text references public.products (id) on delete cascade,
  rating smallint not null check (rating between 1 and 5),
  status text not null default 'pending'
    check (status in ('pending', 'published', 'rejected')),
  created_at timestamptz not null default now(),
  check (num_nonnulls(store_id, product_id) = 1)
);
create unique index reviews_one_store_per_author
  on public.reviews (author_id, store_id) where store_id is not null;
create unique index reviews_one_product_per_author
  on public.reviews (author_id, product_id) where product_id is not null;
create index reviews_store_published_idx
  on public.reviews (store_id) where status = 'published';
create index reviews_product_published_idx
  on public.reviews (product_id) where status = 'published';

-- ---------------------------------------------------------------------------
-- Banners: only supported destinations; active window and priority.
-- ---------------------------------------------------------------------------
create table public.banners (
  id text primary key check (id ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  title text not null check (char_length(btrim(title)) between 1 and 120),
  image_url text not null,
  destination_type text not null
    check (destination_type in ('home_collection', 'product')),
  destination_value text not null,
  priority integer not null default 0,
  starts_at timestamptz,
  ends_at timestamptz,
  is_active boolean not null default true,
  is_demo boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_at is null or starts_at is null or ends_at > starts_at),
  check (destination_type <> 'home_collection' or destination_value in
    ('all', 'womenswear', 'menswear', 'streetwear', 'footwear', 'luxury',
     'accessories'))
);
create index banners_active_priority_idx
  on public.banners (priority) where is_active;

create trigger categories_touch before update on public.categories
  for each row execute function public.touch_updated_at();
create trigger stores_touch before update on public.stores
  for each row execute function public.touch_updated_at();
create trigger products_touch before update on public.products
  for each row execute function public.touch_updated_at();
create trigger product_offers_touch before update on public.product_offers
  for each row execute function public.touch_updated_at();
create trigger banners_touch before update on public.banners
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------------
-- RLS: customers may read only public, active, approved content.
-- ---------------------------------------------------------------------------
alter table public.categories enable row level security;
alter table public.stores enable row level security;
alter table public.store_hours enable row level security;
alter table public.store_hour_exceptions enable row level security;
alter table public.products enable row level security;
alter table public.product_offers enable row level security;
alter table public.reviews enable row level security;
alter table public.banners enable row level security;

revoke all on public.categories, public.stores, public.store_hours,
  public.store_hour_exceptions, public.products, public.product_offers,
  public.reviews, public.banners from anon, authenticated;
grant select on public.categories, public.stores, public.store_hours,
  public.store_hour_exceptions, public.products, public.product_offers,
  public.banners to anon, authenticated;
-- Reviewer identity is not public: only aggregate-safe review columns.
grant select (id, store_id, product_id, rating, status, created_at)
  on public.reviews to anon, authenticated;

create policy categories_public_read on public.categories
  for select to anon, authenticated using (is_active);
create policy stores_public_read on public.stores
  for select to anon, authenticated using (status = 'approved');
create policy store_hours_public_read on public.store_hours
  for select to anon, authenticated using (exists (
    select 1 from public.stores s
    where s.id = store_id and s.status = 'approved'));
create policy store_hour_exceptions_public_read on public.store_hour_exceptions
  for select to anon, authenticated using (exists (
    select 1 from public.stores s
    where s.id = store_id and s.status = 'approved'));
create policy products_public_read on public.products
  for select to anon, authenticated using (is_active);
create policy product_offers_public_read on public.product_offers
  for select to anon, authenticated using (is_active and exists (
    select 1 from public.stores s
    where s.id = store_id and s.status = 'approved'));
create policy reviews_public_read on public.reviews
  for select to anon, authenticated using (status = 'published');
create policy banners_public_read on public.banners
  for select to anon, authenticated using (
    is_active
    and (starts_at is null or starts_at <= now())
    and (ends_at is null or ends_at > now()));

-- ---------------------------------------------------------------------------
-- Business logic
-- ---------------------------------------------------------------------------

-- 'open' | 'closed' | 'unknown' at instant p_at, in the store's time zone.
-- Unknown when the store has no hours at all; date exceptions win; spans that
-- cross midnight are honoured from the previous local day.
create or replace function public.store_open_state(
  p_store_id text,
  p_at timestamptz default now()
)
returns text
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_tz text;
  v_local timestamp;
  v_date date;
  v_time time;
  v_dow smallint;
  v_exc public.store_hour_exceptions%rowtype;
begin
  select time_zone into v_tz from public.stores where id = p_store_id;
  if v_tz is null then
    return 'unknown';
  end if;
  v_local := p_at at time zone v_tz;
  v_date := v_local::date;
  v_time := v_local::time;
  v_dow := extract(isodow from v_local)::smallint;

  select * into v_exc from public.store_hour_exceptions
    where store_id = p_store_id and local_date = v_date;
  if found then
    if v_exc.is_closed then
      return 'closed';
    end if;
    return case
      when v_exc.closes_at > v_exc.opens_at
        then case when v_time >= v_exc.opens_at and v_time < v_exc.closes_at
                  then 'open' else 'closed' end
      else case when v_time >= v_exc.opens_at or v_time < v_exc.closes_at
                then 'open' else 'closed' end
    end;
  end if;

  if not exists (select 1 from public.store_hours where store_id = p_store_id)
  then
    return 'unknown';
  end if;

  if exists (
    select 1 from public.store_hours h
    where h.store_id = p_store_id
      and (
        -- Same-day span, or the evening part of an overnight span.
        (h.iso_weekday = v_dow and (
          (h.closes_at > h.opens_at and v_time >= h.opens_at
             and v_time < h.closes_at)
          or (h.closes_at <= h.opens_at and v_time >= h.opens_at)))
        -- Early-morning tail of yesterday's overnight span.
        or (h.iso_weekday = (case when v_dow = 1 then 7 else v_dow - 1 end)
            and h.closes_at <= h.opens_at and v_time < h.closes_at)
      )
  ) then
    return 'open';
  end if;
  return 'closed';
end;
$$;

-- Read-only Home payload in the app's HomeData JSON shape. Distance is
-- straight-line (geographic) from the given point to verified coordinates,
-- in km; it is omitted when either side is missing.
create or replace function public.get_home(
  p_lat double precision default null,
  p_lng double precision default null,
  p_fashion_group text default null,
  p_store_limit integer default 10,
  p_product_limit integer default 20
)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_point extensions.geography;
  v_group text := nullif(p_fashion_group, 'all');
  v_store_limit integer := least(greatest(coalesce(p_store_limit, 10), 1), 30);
  v_product_limit integer :=
    least(greatest(coalesce(p_product_limit, 20), 1), 50);
begin
  if (p_lat is null) <> (p_lng is null) then
    raise exception 'lat and lng must be supplied together'
      using errcode = '22023';
  end if;
  if p_lat is not null then
    if p_lat not between -90 and 90 or p_lng not between -180 and 180 then
      raise exception 'coordinates out of range' using errcode = '22023';
    end if;
    v_point := extensions.st_setsrid(
      extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography;
  end if;
  if v_group is not null and v_group not in
    ('womenswear', 'menswear', 'streetwear', 'footwear', 'luxury',
     'accessories') then
    raise exception 'unsupported fashion group' using errcode = '22023';
  end if;

  return jsonb_build_object(
    'banners', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', b.id,
        'title', b.title,
        'imageUrl', b.image_url,
        'position', b.priority,
        'isDemoData', b.is_demo,
        'action', case b.destination_type
          when 'home_collection' then jsonb_build_object(
            'type', 'HOME_COLLECTION', 'fashionGroup', b.destination_value)
          else jsonb_build_object(
            'type', 'PRODUCT', 'productId', b.destination_value)
        end) order by b.priority, b.id)
      from public.banners b
      -- Product banners must point at a product customers can see.
      where b.destination_type <> 'product' or exists (
        select 1 from public.products p
        where p.id = b.destination_value)
    ), '[]'::jsonb),

    'categories', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', c.id,
        'name', c.name,
        'slug', c.slug,
        'fashionGroup', c.fashion_group,
        'imageUrl', c.image_url,
        'productCount', (
          select count(*) from public.products p
          where c.fashion_group = 'all'
             or c.fashion_group = any (p.fashion_groups))
      ) order by c.display_order, c.id)
      from public.categories c
    ), '[]'::jsonb),

    'nearbyStores', coalesce((
      select jsonb_agg(s.payload order by s.distance_m nulls last, s.name)
      from (
        select st.name,
          case when v_point is not null and st.location_verified
            then extensions.st_distance(st.location, v_point) end
            as distance_m,
          jsonb_build_object(
            'id', st.id,
            'name', st.name,
            'imageUrl', st.cover_image_url,
            'logoUrl', st.logo_url,
            'category', st.category_label,
            'fashionGroups', to_jsonb(st.fashion_groups),
            'address', st.address,
            'description', st.description,
            'descriptionSource', case when st.description is null then null
              when st.is_demo then 'DEMO' else 'VERIFIED' end,
            'isDemoData', st.is_demo,
            'isVerified', st.is_verified,
            'distanceKm', case when v_point is not null and st.location_verified
              then round((extensions.st_distance(st.location, v_point)
                / 1000.0)::numeric, 2) end,
            'openStatus', jsonb_build_object(
              'status', upper(public.store_open_state(st.id)),
              'evaluatedAt', now(),
              'timeZone', st.time_zone,
              'source', case when st.is_demo then 'DEMO' else 'VERIFIED' end,
              'refreshAfterSeconds', 60),
            'ratingSummary', (
              select case when count(*) = 0 then null else jsonb_build_object(
                'averageRating', round(avg(r.rating)::numeric, 1),
                'ratingCount', count(*),
                'source', 'VERIFIED') end
              from public.reviews r where r.store_id = st.id)
          ) as payload
        from public.stores st
        where v_group is null or v_group = any (st.fashion_groups)
        order by distance_m nulls last, st.name
        limit v_store_limit
      ) s
    ), '[]'::jsonb),

    'featuredProducts', coalesce((
      select jsonb_agg(x.payload order by x.distance_m nulls last, x.name)
      from (
        select p.name,
          case when v_point is not null and st.location_verified
            then extensions.st_distance(st.location, v_point) end
            as distance_m,
          jsonb_build_object(
            'id', p.id,
            'name', p.name,
            'imageUrl', p.image_url,
            'brand', p.brand,
            'price', round(o.price_paise / 100.0, 2),
            'originalPrice', round(o.original_price_paise / 100.0, 2),
            'currency', o.currency,
            'isWishlisted', false,
            'category', p.category_label,
            'subCategory', p.sub_category,
            'categoryId', p.category_id,
            'fashionGroups', to_jsonb(p.fashion_groups),
            'styleTags', '[]'::jsonb,
            'isSeedData', false,
            'isDemoData', p.is_demo or st.is_demo,
            'distanceKm', case when v_point is not null and st.location_verified
              then round((extensions.st_distance(st.location, v_point)
                / 1000.0)::numeric, 2) end,
            'store', jsonb_build_object('id', st.id, 'name', st.name),
            'ratingSummary', (
              select case when count(*) = 0 then null else jsonb_build_object(
                'averageRating', round(avg(r.rating)::numeric, 1),
                'ratingCount', count(*),
                'source', 'VERIFIED') end
              from public.reviews r where r.product_id = p.id)
          ) as payload
        from public.products p
        -- One current offer per product: the nearest store's, else cheapest.
        join lateral (
          select o2.* from public.product_offers o2
          join public.stores s2 on s2.id = o2.store_id
          where o2.product_id = p.id and o2.in_stock
          order by
            case when v_point is not null and s2.location_verified
              then extensions.st_distance(s2.location, v_point) end nulls last,
            o2.price_paise
          limit 1
        ) o on true
        join public.stores st on st.id = o.store_id
        where p.is_featured
          and (v_group is null or v_group = any (p.fashion_groups))
        order by distance_m nulls last, p.name
        limit v_product_limit
      ) x
    ), '[]'::jsonb)
  );
end;
$$;

revoke all on function public.get_home(double precision, double precision,
  text, integer, integer) from public;
grant execute on function public.get_home(double precision, double precision,
  text, integer, integer) to anon, authenticated;
revoke all on function public.store_open_state(text, timestamptz) from public;
grant execute on function public.store_open_state(text, timestamptz)
  to anon, authenticated;
revoke all on function public.touch_updated_at() from public, anon,
  authenticated;
