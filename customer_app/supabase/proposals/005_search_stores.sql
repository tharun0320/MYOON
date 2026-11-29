-- Myoon Search: full store search for the Stores tab.
-- PROPOSAL: verified on a disposable local database only. Apply to the
-- wearnow-customer-dev project only after explicit owner approval.
--
-- One read-only RPC, SECURITY INVOKER, so the existing RLS policies decide
-- visibility (approved stores, their hours/exceptions, published reviews):
--   search_stores   one page of stores matching the query, with the
--                   Stores-tab filters applied in the database, a total
--                   count and optional filter facets.
-- Replaces the 10-store cap of search_catalog(p_include_stores) for the
-- Stores tab; search_catalog and search_suggestions are unchanged.
-- No tables, policies, table grants, extensions, indexes or seed changes.
--
-- Matching: every term (max 8, max 100 characters overall) must occur,
-- case-insensitively, in the store's name, category, address or fashion
-- groups. strpos() is used instead of LIKE, so input is never a pattern.
-- Open/closed comes from public.store_open_state (migration 003 applied):
-- a store without published hours is 'unknown' and never counts as open.
-- Distance exists only for verified store coordinates and a supplied point.

create or replace function public.search_stores(
  p_query text default null,
  p_lat double precision default null,
  p_lng double precision default null,
  p_category text default null,
  p_fashion_groups text[] default null,
  p_max_distance_km numeric default null,
  p_min_rating numeric default null,
  p_open_now_only boolean default false,
  p_sort text default 'recommended',
  p_offset integer default 0,
  p_limit integer default 20,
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
  v_category text := nullif(btrim(coalesce(p_category, '')), '');
  v_groups text[] := nullif(p_fashion_groups, '{}');
  v_sort text := coalesce(nullif(p_sort, 'relevance'), 'recommended');
  v_offset integer := coalesce(p_offset, 0);
  v_limit integer := coalesce(p_limit, 20);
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
  if char_length(v_category) > 80 then
    raise exception 'category too long' using errcode = '22023';
  end if;
  if coalesce(cardinality(v_groups), 0) > 6 or (v_groups is not null and
      not v_groups <@ array['womenswear', 'menswear', 'streetwear',
        'footwear', 'luxury', 'accessories']) then
    raise exception 'unsupported fashion group' using errcode = '22023';
  end if;
  if p_max_distance_km is not null
     and (p_max_distance_km <= 0 or p_max_distance_km > 100) then
    raise exception 'invalid distance' using errcode = '22023';
  end if;
  if p_min_rating is not null and p_min_rating not between 1 and 5 then
    raise exception 'invalid minimum rating' using errcode = '22023';
  end if;
  -- Highest Rated is intentionally not a store sort.
  if v_sort not in ('recommended', 'nearest') then
    raise exception 'unsupported sort' using errcode = '22023';
  end if;
  if v_offset not between 0 and 1000 or v_limit not between 1 and 50 then
    raise exception 'invalid page' using errcode = '22023';
  end if;
  -- Nearest needs a customer location; otherwise fall back honestly.
  if v_sort = 'nearest' and v_point is null then
    v_sort := 'recommended';
  end if;

  with matched as materialized (
    -- Query and fashion-group scope: the base for filter facets.
    select st.id, st.name, st.category_label, st.fashion_groups,
      st.cover_image_url, st.logo_url, st.address, st.time_zone, st.is_demo,
      st.is_verified,
      case when v_point is not null and st.location_verified
        then extensions.st_distance(st.location, v_point) end as distance_m,
      rv.avg_rating, rv.rating_count,
      case when v_terms is null then 0 else
        (case when lower(st.name) = v_query then 100 else 0 end)
        + (case when left(lower(st.name), char_length(v_query)) = v_query then 50 else 0 end)
        + (case when strpos(lower(st.name), v_query) > 0 then 25 else 0 end)
        + 5 * (select count(*) from unnest(v_terms) t
               where strpos(lower(st.name), t) > 0)
      end as score
    from public.stores st
    left join lateral (
      select round(avg(r.rating)::numeric, 1) as avg_rating,
        count(*) as rating_count
      from public.reviews r where r.store_id = st.id
    ) rv on true
    where (v_terms is null or not exists (
        select 1 from unnest(v_terms) t
        where strpos(lower(concat_ws(' ', st.name, st.category_label,
          st.address, array_to_string(st.fashion_groups, ' '))), t) = 0))
      and (v_groups is null or st.fashion_groups && v_groups)
  ),
  filtered as (
    select m.* from matched m
    where (v_category is null or btrim(m.category_label) = v_category)
      and (p_max_distance_km is null
           or (m.distance_m is not null
               and m.distance_m <= p_max_distance_km * 1000))
      and (p_min_rating is null
           or (m.rating_count > 0 and m.avg_rating >= p_min_rating))
      -- Hours are evaluated per store only when this filter needs them.
      and (not v_open or public.store_open_state(m.id) = 'open')
  ),
  page as (
    select f.*, row_number() over (order by
        case when v_sort = 'recommended' then f.score end desc nulls last,
        case when v_sort = 'recommended' and v_terms is null
          then f.is_verified end desc nulls last,
        f.distance_m asc nulls last,
        f.name, f.id) as position
    from filtered f
  ),
  shown as (
    -- Open status for the returned page only.
    select x.*, public.store_open_state(x.id) as open_state
    from page x
    where x.position > v_offset and x.position <= v_offset + v_limit
  )
  select jsonb_build_object(
    'stores', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', x.id,
        'name', x.name,
        'imageUrl', x.cover_image_url,
        'logoUrl', x.logo_url,
        'category', x.category_label,
        'fashionGroups', to_jsonb(x.fashion_groups),
        'address', x.address,
        'isDemoData', x.is_demo,
        'isVerified', x.is_verified,
        'distanceKm', case when x.distance_m is not null
          then round((x.distance_m / 1000.0)::numeric, 2) end,
        'openStatus', jsonb_build_object(
          'status', upper(x.open_state),
          'evaluatedAt', now(),
          'timeZone', x.time_zone,
          'source', case when x.is_demo then 'DEMO' else 'VERIFIED' end,
          'refreshAfterSeconds', 60),
        'ratingSummary', case when x.rating_count > 0 then jsonb_build_object(
          'averageRating', x.avg_rating, 'ratingCount', x.rating_count,
          'source', 'VERIFIED') end
      ) order by x.position)
      from shown x
    ), '[]'::jsonb),
    'total', (select count(*) from filtered),
    'hasMore', exists (select 1 from page x where x.position > v_offset + v_limit),
    'nextOffset', case when exists (select 1 from page x
      where x.position > v_offset + v_limit) then v_offset + v_limit end,
    'effectiveSort', v_sort,
    'facets', case when p_include_facets then jsonb_build_object(
      'categories', coalesce((
        select jsonb_agg(c order by c)
        from (select distinct btrim(m.category_label) as c from matched m
              where btrim(m.category_label) <> '') cs
      ), '[]'::jsonb),
      'distances', exists (select 1 from matched m where m.distance_m is not null),
      'ratings', exists (select 1 from matched m where m.rating_count > 0),
      -- Hours data exists for some store in scope (enables the toggle; the
      -- filter itself still evaluates each store's actual state).
      'openStatus', exists (select 1 from matched m where
        exists (select 1 from public.store_hours h where h.store_id = m.id)
        or exists (select 1 from public.store_hour_exceptions e
                   where e.store_id = m.id)),
      'total', (select count(*) from matched)
    ) end
  ) into v_result;

  return v_result;
end;
$$;

revoke all on function public.search_stores(text, double precision,
  double precision, text, text[], numeric, numeric, boolean, text, integer,
  integer, boolean) from public;
grant execute on function public.search_stores(text, double precision,
  double precision, text, text[], numeric, numeric, boolean, text, integer,
  integer, boolean) to anon, authenticated;
