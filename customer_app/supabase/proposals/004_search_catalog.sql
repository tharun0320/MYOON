-- Myoon Search: database-wide catalog search over the existing Home tables.
-- PROPOSAL: verified on a disposable local database only. Apply to the
-- wearnow-customer-dev project only after explicit owner approval.
--
-- Two read-only RPCs, both SECURITY INVOKER so the existing RLS policies
-- decide visibility (active products/categories, approved stores, active
-- offers of approved stores, published reviews only):
--   search_catalog      one results page: products (+ optional stores and
--                       filter facets), bounded offset pagination
--   search_suggestions  small type-ahead lists, no full catalog download
-- No tables, policies, grants on tables, extensions or seed changes.
--
-- Matching: every search term (max 8, max 100 characters overall) must occur,
-- case-insensitively, as a substring of the product's text (name, brand,
-- category, sub-category, category name, offering store names). strpos() is
-- used instead of LIKE, so customer input is never a pattern. At the current
-- catalog size sequential scans are cheapest, so no new indexes are added;
-- trigram indexes are the next step once the catalog grows (see report).

create or replace function public.search_catalog(
  p_query text default null,
  p_lat double precision default null,
  p_lng double precision default null,
  p_store_id text default null,
  p_category_ids text[] default null,
  p_fashion_groups text[] default null,
  p_brands text[] default null,
  p_min_price_paise bigint default null,
  p_max_price_paise bigint default null,
  p_in_stock_only boolean default false,
  p_open_now_only boolean default false,
  p_min_rating numeric default null,
  p_sort text default 'relevance',
  p_offset integer default 0,
  p_limit integer default 20,
  p_include_stores boolean default false,
  p_include_facets boolean default false
)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_point extensions.geography;
  v_query text := lower(btrim(regexp_replace(coalesce(p_query, ''), '\s+', ' ', 'g')));
  v_terms text[];
  v_categories text[] := nullif(p_category_ids, '{}');
  v_groups text[] := nullif(p_fashion_groups, '{}');
  v_brands text[] := nullif(p_brands, '{}');
  v_store text := nullif(btrim(coalesce(p_store_id, '')), '');
  v_sort text := coalesce(nullif(p_sort, 'recommended'), 'relevance');
  v_offset integer := coalesce(p_offset, 0);
  v_limit integer := coalesce(p_limit, 20);
  v_in_stock boolean := coalesce(p_in_stock_only, false);
  v_open boolean := coalesce(p_open_now_only, false);
  v_result jsonb;
begin
  -- Parameter validation (22023 = invalid_parameter_value).
  if char_length(v_query) > 100 then
    raise exception 'query too long' using errcode = '22023';
  end if;
  if v_query <> '' then
    v_terms := string_to_array(v_query, ' ');
    if cardinality(v_terms) > 8 then
      raise exception 'too many search terms' using errcode = '22023';
    end if;
  end if;
  if (p_lat is null) <> (p_lng is null) then
    raise exception 'lat and lng must be supplied together' using errcode = '22023';
  end if;
  if p_lat is not null then
    if p_lat not between -90 and 90 or p_lng not between -180 and 180 then
      raise exception 'coordinates out of range' using errcode = '22023';
    end if;
    v_point := extensions.st_setsrid(
      extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography;
  end if;
  if coalesce(cardinality(v_categories), 0) > 20
     or coalesce(cardinality(v_groups), 0) > 6
     or coalesce(cardinality(v_brands), 0) > 20 then
    raise exception 'too many filter values' using errcode = '22023';
  end if;
  if v_groups is not null and not v_groups <@ array['womenswear', 'menswear',
      'streetwear', 'footwear', 'luxury', 'accessories'] then
    raise exception 'unsupported fashion group' using errcode = '22023';
  end if;
  if p_min_price_paise < 0 or p_max_price_paise < 0
     or p_min_price_paise > p_max_price_paise then
    raise exception 'invalid price range' using errcode = '22023';
  end if;
  if p_min_rating is not null and p_min_rating not between 1 and 5 then
    raise exception 'invalid minimum rating' using errcode = '22023';
  end if;
  if v_sort not in ('relevance', 'price_asc', 'price_desc', 'newest', 'nearest') then
    raise exception 'unsupported sort' using errcode = '22023';
  end if;
  if v_offset not between 0 and 1000 or v_limit not between 1 and 50 then
    raise exception 'invalid page' using errcode = '22023';
  end if;
  -- Nearest needs a customer location; otherwise fall back honestly.
  if v_sort = 'nearest' and v_point is null then
    v_sort := 'relevance';
  end if;

  with offer as (
    -- Offers customers may see (RLS), narrowed by the offer-level filters.
    select o.product_id, o.store_id, o.price_paise, o.original_price_paise,
      o.currency, o.in_stock, st.name as store_name, st.is_demo as store_demo,
      case when v_point is not null and st.location_verified
        then extensions.st_distance(st.location, v_point) end as distance_m
    from public.product_offers o
    join public.stores st on st.id = o.store_id
    where (v_store is null or o.store_id = v_store)
      and (not v_in_stock or o.in_stock)
      and (p_min_price_paise is null or o.price_paise >= p_min_price_paise)
      and (p_max_price_paise is null or o.price_paise <= p_max_price_paise)
      and (not v_open or public.store_open_state(st.id) = 'open')
  ),
  scoped as (
    -- Query and store scope only: the base for filter facets.
    select p.*
    from public.products p
    where exists (select 1 from public.product_offers o
                  join public.stores st on st.id = o.store_id
                  where o.product_id = p.id
                    and (v_store is null or o.store_id = v_store))
      and (v_terms is null or not exists (
        select 1 from unnest(v_terms) t
        where strpos(lower(concat_ws(' ', p.name, p.brand, p.category_label,
          p.sub_category,
          (select c.name from public.categories c where c.id = p.category_id),
          (select string_agg(st.name, ' ') from public.product_offers o
             join public.stores st on st.id = o.store_id
             where o.product_id = p.id))), t) = 0))
  ),
  matched as (
    select p.id, p.name, p.brand, p.image_url, p.category_label, p.sub_category,
      p.category_id, p.fashion_groups, p.is_demo, p.is_featured, p.created_at,
      best.store_id, best.store_name, best.store_demo, best.price_paise,
      best.original_price_paise, best.currency, best.in_stock, best.distance_m,
      rv.avg_rating, rv.rating_count,
      case when v_terms is null then 0 else
        (case when lower(p.name) = v_query then 100 else 0 end)
        + (case when left(lower(p.name), char_length(v_query)) = v_query then 50 else 0 end)
        + (case when strpos(lower(p.name), v_query) > 0 then 25 else 0 end)
        + (case when strpos(lower(p.brand), v_query) > 0 then 10 else 0 end)
        + 5 * (select count(*) from unnest(v_terms) t
               where strpos(lower(p.name), t) > 0)
      end as score
    from scoped p
    join lateral (
      -- One offer per product: in stock first, then nearest, then cheapest.
      select * from offer e where e.product_id = p.id
      order by e.in_stock desc, e.distance_m nulls last, e.price_paise, e.store_id
      limit 1
    ) best on true
    left join lateral (
      select round(avg(r.rating)::numeric, 1) as avg_rating,
        count(*) as rating_count
      from public.reviews r where r.product_id = p.id
    ) rv on true
    where (v_categories is null
           or p.category_id = any (v_categories)
           or p.fashion_groups && coalesce((
             select array_agg(c.fashion_group) from public.categories c
             where c.id = any (v_categories) and c.fashion_group <> 'all'),
             '{}'))
      and (v_groups is null or p.fashion_groups && v_groups)
      and (v_brands is null or p.brand = any (v_brands))
      and (p_min_rating is null
           or (rv.rating_count > 0 and rv.avg_rating >= p_min_rating))
  ),
  page as (
    select m.*, row_number() over (order by
        case when v_sort = 'relevance' then m.score end desc nulls last,
        case when v_sort = 'relevance' and v_terms is null
          then m.is_featured end desc nulls last,
        case when v_sort = 'price_asc' then m.price_paise end asc nulls last,
        case when v_sort = 'price_desc' then m.price_paise end desc nulls last,
        case when v_sort = 'newest' then m.created_at end desc nulls last,
        case when v_sort in ('nearest', 'relevance') then m.distance_m end
          asc nulls last,
        m.name, m.id) as position
    from matched m
  )
  select jsonb_build_object(
    'products', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', x.id,
        'name', x.name,
        'imageUrl', x.image_url,
        'brand', x.brand,
        'price', round(x.price_paise / 100.0, 2),
        'originalPrice', round(x.original_price_paise / 100.0, 2),
        'currency', x.currency,
        'money', jsonb_build_object('currency', x.currency,
          'unitMinor', x.price_paise,
          'originalUnitMinor', x.original_price_paise),
        'availabilitySummary', case when x.in_stock
          then jsonb_build_object('status', 'AVAILABLE', 'canAdd', true)
          else jsonb_build_object('status', 'OUT_OF_STOCK', 'canAdd', false) end,
        'isWishlisted', false,
        'category', x.category_label,
        'subCategory', x.sub_category,
        'categoryId', x.category_id,
        'fashionGroups', to_jsonb(x.fashion_groups),
        'styleTags', '[]'::jsonb,
        'isSeedData', false,
        'isDemoData', x.is_demo or x.store_demo,
        'distanceKm', case when x.distance_m is not null
          then round((x.distance_m / 1000.0)::numeric, 2) end,
        'store', jsonb_build_object('id', x.store_id, 'name', x.store_name),
        'ratingSummary', case when x.rating_count > 0 then jsonb_build_object(
          'averageRating', x.avg_rating, 'ratingCount', x.rating_count,
          'source', 'VERIFIED') end
      ) order by x.position)
      from page x
      where x.position > v_offset and x.position <= v_offset + v_limit
    ), '[]'::jsonb),
    'hasMore', exists (select 1 from page x where x.position > v_offset + v_limit),
    'nextOffset', case when exists (select 1 from page x
      where x.position > v_offset + v_limit) then v_offset + v_limit end,
    'effectiveSort', v_sort,
    'stores', case when p_include_stores and v_terms is not null and v_store is null
      then coalesce((
        select jsonb_agg(s.payload order by s.prefix desc, s.distance_m nulls last,
          s.name, s.id)
        from (
          select st.id, st.name,
            left(lower(st.name), char_length(v_query)) = v_query as prefix,
            case when v_point is not null and st.location_verified
              then extensions.st_distance(st.location, v_point) end as distance_m,
            jsonb_build_object(
              'id', st.id,
              'name', st.name,
              'imageUrl', st.cover_image_url,
              'logoUrl', st.logo_url,
              'category', st.category_label,
              'fashionGroups', to_jsonb(st.fashion_groups),
              'address', st.address,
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
          where not exists (
              select 1 from unnest(v_terms) t
              where strpos(lower(concat_ws(' ', st.name, st.category_label,
                st.address)), t) = 0)
            and (v_groups is null or st.fashion_groups && v_groups)
            and (not v_open or public.store_open_state(st.id) = 'open')
          order by prefix desc, distance_m nulls last, st.name, st.id
          limit 10
        ) s
      ), '[]'::jsonb)
      else '[]'::jsonb end,
    'facets', case when p_include_facets then jsonb_build_object(
      'categories', coalesce((
        select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name,
          'fashionGroup', c.fashion_group) order by c.display_order, c.id)
        from public.categories c
        where c.fashion_group <> 'all' and exists (
          select 1 from scoped p where c.fashion_group = any (p.fashion_groups))
      ), '[]'::jsonb),
      'fashionGroups', coalesce((
        select jsonb_agg(g order by g)
        from (select distinct unnest(p.fashion_groups) as g from scoped p) gs
      ), '[]'::jsonb),
      'brands', coalesce((
        select jsonb_agg(jsonb_build_object('value', b, 'label', b) order by b)
        from (select distinct p.brand as b from scoped p
              where btrim(p.brand) <> '' order by 1 limit 50) bs
      ), '[]'::jsonb),
      'stores', coalesce((
        select jsonb_agg(jsonb_build_object('value', st.id, 'label', st.name)
          order by st.name)
        from public.stores st
        where exists (select 1 from public.product_offers o
          join scoped p on p.id = o.product_id where o.store_id = st.id)
      ), '[]'::jsonb),
      'priceRange', (
        select case when count(*) = 0 then null else jsonb_build_object(
          'currency', 'INR', 'minUnitMinor', min(o.price_paise),
          'maxUnitMinor', max(o.price_paise)) end
        from public.product_offers o join scoped p on p.id = o.product_id
        join public.stores st on st.id = o.store_id
        where v_store is null or o.store_id = v_store),
      'capabilities', jsonb_build_object(
        'verifiedRatings', exists (select 1 from public.reviews r
          join scoped p on p.id = r.product_id),
        'verifiedStoreHours', exists (select 1 from public.store_hours h
          join public.product_offers o on o.store_id = h.store_id
          join scoped p on p.id = o.product_id),
        'verifiedInventory', true),
      'truncated', jsonb_build_object('brands',
        (select count(distinct p.brand) from scoped p
         where btrim(p.brand) <> '') > 50)
    ) end
  ) into v_result;

  return v_result;
end;
$$;

create or replace function public.search_suggestions(
  p_query text,
  p_lat double precision default null,
  p_lng double precision default null,
  p_store_id text default null,
  p_limit integer default 8
)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_point extensions.geography;
  v_query text := lower(btrim(regexp_replace(coalesce(p_query, ''), '\s+', ' ', 'g')));
  v_terms text[];
  v_store text := nullif(btrim(coalesce(p_store_id, '')), '');
  v_limit integer := coalesce(p_limit, 8);
begin
  if char_length(v_query) > 100 then
    raise exception 'query too long' using errcode = '22023';
  end if;
  if v_limit not between 1 and 20 then
    raise exception 'invalid limit' using errcode = '22023';
  end if;
  if (p_lat is null) <> (p_lng is null) then
    raise exception 'lat and lng must be supplied together' using errcode = '22023';
  end if;
  if p_lat is not null then
    if p_lat not between -90 and 90 or p_lng not between -180 and 180 then
      raise exception 'coordinates out of range' using errcode = '22023';
    end if;
    v_point := extensions.st_setsrid(
      extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography;
  end if;
  -- Fewer than two letters/digits: nothing to suggest yet.
  if char_length(regexp_replace(v_query, '[^[:alnum:]]', '', 'g')) < 2 then
    return jsonb_build_object('products', '[]'::jsonb, 'brands', '[]'::jsonb,
      'categories', '[]'::jsonb, 'stores', '[]'::jsonb);
  end if;
  v_terms := string_to_array(v_query, ' ');
  if cardinality(v_terms) > 8 then
    raise exception 'too many search terms' using errcode = '22023';
  end if;

  return jsonb_build_object(
    'products', coalesce((
      select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name,
        'isDemoData', x.is_demo) order by x.prefix desc, x.name, x.id)
      from (
        select p.id, p.name, p.is_demo,
          left(lower(p.name), char_length(v_query)) = v_query as prefix
        from public.products p
        where exists (select 1 from public.product_offers o
                      join public.stores st on st.id = o.store_id
                      where o.product_id = p.id
                        and (v_store is null or o.store_id = v_store))
          and not exists (select 1 from unnest(v_terms) t
            where strpos(lower(concat_ws(' ', p.name, p.brand, p.category_label,
              p.sub_category)), t) = 0)
        order by prefix desc, p.name, p.id
        limit v_limit
      ) x
    ), '[]'::jsonb),
    'brands', coalesce((
      select jsonb_agg(b.brand order by b.brand)
      from (
        select distinct p.brand
        from public.products p
        where btrim(p.brand) <> ''
          and exists (select 1 from public.product_offers o
                      join public.stores st on st.id = o.store_id
                      where o.product_id = p.id
                        and (v_store is null or o.store_id = v_store))
          and not exists (select 1 from unnest(v_terms) t
            where strpos(lower(p.brand), t) = 0)
        order by p.brand
        limit v_limit
      ) b
    ), '[]'::jsonb),
    'categories', coalesce((
      select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name)
        order by c.display_order, c.id)
      from (
        select c.id, c.name, c.display_order
        from public.categories c
        where c.fashion_group <> 'all'
          and not exists (select 1 from unnest(v_terms) t
            where strpos(lower(c.name), t) = 0)
        order by c.display_order, c.id
        limit v_limit
      ) c
    ), '[]'::jsonb),
    'stores', case when v_store is not null then '[]'::jsonb else coalesce((
      select jsonb_agg(s.payload order by s.prefix desc, s.distance_m nulls last,
        s.name, s.id)
      from (
        select st.id, st.name,
          left(lower(st.name), char_length(v_query)) = v_query as prefix,
          case when v_point is not null and st.location_verified
            then extensions.st_distance(st.location, v_point) end as distance_m,
          jsonb_build_object(
            'id', st.id,
            'name', st.name,
            'imageUrl', st.cover_image_url,
            'logoUrl', st.logo_url,
            'category', st.category_label,
            'fashionGroups', to_jsonb(st.fashion_groups),
            'address', st.address,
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
        where not exists (select 1 from unnest(v_terms) t
          where strpos(lower(concat_ws(' ', st.name, st.category_label,
            st.address)), t) = 0)
        order by prefix desc, distance_m nulls last, st.name, st.id
        limit least(v_limit, 5)
      ) s
    ), '[]'::jsonb) end
  );
end;
$$;

revoke all on function public.search_catalog(text, double precision,
  double precision, text, text[], text[], text[], bigint, bigint, boolean,
  boolean, numeric, text, integer, integer, boolean, boolean) from public;
grant execute on function public.search_catalog(text, double precision,
  double precision, text, text[], text[], text[], bigint, bigint, boolean,
  boolean, numeric, text, integer, integer, boolean, boolean)
  to anon, authenticated;
revoke all on function public.search_suggestions(text, double precision,
  double precision, text, integer) from public;
grant execute on function public.search_suggestions(text, double precision,
  double precision, text, integer) to anon, authenticated;
