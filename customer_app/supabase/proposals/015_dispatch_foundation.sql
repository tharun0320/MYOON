-- ============================================================================
-- MYOON Orders Stage 3: Zone + Nearest Driver Dispatch Foundation (Proposal 015)
--
-- Architecture Conformance:
-- - Configurable delivery zones with spatial boundaries and indexes.
-- - Nearest-driver radius dispatch with multi-wave escalation (Wave 1: 3 km, Wave 2: 6 km).
-- - Driver presence tracking: authenticated rider, GPS coordinates, 60s freshness threshold.
-- - Rider availability derived from active assignment status and online state.
-- - Targeted delivery offers: multiple offers allowed, but at most ONE active assignment.
-- - Customer privacy preservation: offers mask recipient phone and address lines.
-- - Idempotent dispatch: duplicate calls for active waves do not duplicate offers.
-- - Strict RLS: riders view only their own offers and presence; location isolated.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Delivery Zones Table
-- ----------------------------------------------------------------------------
create table if not exists public.delivery_zones (
  id uuid primary key default gen_random_uuid(),
  zone_code text not null unique check (zone_code ~ '^[A-Z0-9_-]{2,30}$'),
  name text not null check (char_length(btrim(name)) between 2 and 100),
  city text not null default 'Chennai' check (char_length(btrim(city)) between 2 and 100),
  boundary extensions.geography(polygon, 4326) not null,
  center extensions.geography(point, 4326),
  max_service_radius_meters integer not null default 10000 check (max_service_radius_meters between 500 and 50000),
  is_active boolean not null default true,
  created_at timestamptz not null default clock_timestamp(),
  updated_at timestamptz not null default clock_timestamp()
);

create index if not exists delivery_zones_boundary_gix on public.delivery_zones using gist (boundary) where is_active;
create index if not exists delivery_zones_center_gix on public.delivery_zones using gist (center) where is_active;

-- ----------------------------------------------------------------------------
-- 2. Dispatch Configuration Table
-- ----------------------------------------------------------------------------
create table if not exists public.delivery_dispatch_config (
  id text primary key check (id in ('default', 'pilot')),
  wave_1_radius_meters integer not null default 3000 check (wave_1_radius_meters between 500 and 15000),
  wave_2_radius_meters integer not null default 6000 check (wave_2_radius_meters between 1000 and 30000),
  max_riders_per_wave integer not null default 5 check (max_riders_per_wave between 1 and 20),
  min_riders_per_wave integer not null default 3 check (min_riders_per_wave between 1 and 10),
  offer_ttl_seconds integer not null default 30 check (offer_ttl_seconds between 10 and 300),
  location_freshness_seconds integer not null default 60 check (location_freshness_seconds between 15 and 600),
  created_at timestamptz not null default clock_timestamp(),
  updated_at timestamptz not null default clock_timestamp()
);

insert into public.delivery_dispatch_config (
  id, wave_1_radius_meters, wave_2_radius_meters, max_riders_per_wave, min_riders_per_wave, offer_ttl_seconds, location_freshness_seconds
) values (
  'default', 3000, 6000, 5, 3, 30, 60
) on conflict (id) do nothing;

-- ----------------------------------------------------------------------------
-- 3. Rider Presence Table
-- ----------------------------------------------------------------------------
create table if not exists public.rider_presence (
  user_id uuid primary key references auth.users(id) on delete cascade,
  location extensions.geography(point, 4326) not null,
  heading_degrees numeric(5,2) check (heading_degrees is null or (heading_degrees >= 0 and heading_degrees < 360)),
  speed_mps numeric(6,2) check (speed_mps is null or speed_mps >= 0),
  battery_pct smallint check (battery_pct is null or (battery_pct >= 0 and battery_pct <= 100)),
  is_online boolean not null default true,
  last_seen_at timestamptz not null default clock_timestamp(),
  updated_at timestamptz not null default clock_timestamp()
);

create index if not exists rider_presence_location_gix on public.rider_presence using gist (location) where is_online;
create index if not exists rider_presence_last_seen_idx on public.rider_presence (last_seen_at) where is_online;

-- ----------------------------------------------------------------------------
-- 4. Delivery Offers Table
-- ----------------------------------------------------------------------------
create table if not exists public.delivery_offers (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  partner_id uuid not null references auth.users(id) on delete cascade,
  wave_number integer not null check (wave_number between 1 and 10),
  distance_meters numeric(10,2) not null check (distance_meters >= 0),
  status text not null default 'offered' check (
    status in ('offered', 'claimed', 'expired', 'declined', 'cancelled')
  ),
  expires_at timestamptz not null,
  responded_at timestamptz,
  created_at timestamptz not null default clock_timestamp(),
  unique (order_id, partner_id, wave_number)
);

create index if not exists delivery_offers_partner_active_idx
  on public.delivery_offers(partner_id, status, expires_at)
  where status = 'offered';

create index if not exists delivery_offers_order_wave_idx
  on public.delivery_offers(order_id, wave_number, status);

-- ----------------------------------------------------------------------------
-- 5. Row Level Security & Access Policies
-- ----------------------------------------------------------------------------
alter table public.delivery_zones enable row level security;
alter table public.delivery_dispatch_config enable row level security;
alter table public.rider_presence enable row level security;
alter table public.delivery_offers enable row level security;

-- Revoke all client DML from all roles
revoke all on public.delivery_zones, public.delivery_dispatch_config,
  public.rider_presence, public.delivery_offers
  from public, anon, authenticated;

-- Grant selective SELECT to authenticated
grant select on public.delivery_zones, public.delivery_dispatch_config,
  public.rider_presence, public.delivery_offers
  to authenticated;

-- Delivery Zones Policies
drop policy if exists delivery_zones_read_all on public.delivery_zones;
create policy delivery_zones_read_all on public.delivery_zones
  for select to authenticated using (true);

-- Dispatch Config Policies
drop policy if exists delivery_dispatch_config_read on public.delivery_dispatch_config;
create policy delivery_dispatch_config_read on public.delivery_dispatch_config
  for select to authenticated using (true);

-- Rider Presence Policies (Riders only see their own GPS; admins see all)
drop policy if exists rider_presence_read_own on public.rider_presence;
create policy rider_presence_read_own on public.rider_presence
  for select to authenticated using (
    user_id = auth.uid() or orders_private.is_admin()
  );

-- Delivery Offers Policies (Rider sees own offers; store staff sees store order offers; admins see all)
drop policy if exists delivery_offers_read_policy on public.delivery_offers;
create policy delivery_offers_read_policy on public.delivery_offers
  for select to authenticated using (
    partner_id = auth.uid()
    or orders_private.is_admin()
    or exists (
      select 1 from public.orders o
      where o.id = delivery_offers.order_id
        and orders_private.is_store_staff(o.store_id)
    )
  );

-- ----------------------------------------------------------------------------
-- 6. Private Logic: Rider Presence Update
-- ----------------------------------------------------------------------------
create or replace function orders_private.update_rider_presence(
  p_lat double precision,
  p_lng double precision,
  p_is_online boolean default true,
  p_heading numeric default null,
  p_speed numeric default null,
  p_battery smallint default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
  v_loc extensions.geography;
  v_now timestamptz := clock_timestamp();
begin
  -- 1. Authenticate caller
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  -- 2. Verify caller is an active, verified delivery partner
  if not orders_private.is_delivery_partner() then
    raise exception 'Unauthorized: caller is not an active verified delivery partner'
      using errcode = '42501';
  end if;

  -- 3. Validate coordinates
  if p_lat is null or p_lng is null or p_lat < -90 or p_lat > 90 or p_lng < -180 or p_lng > 180 then
    raise exception 'Invalid GPS coordinates (lat: %, lng: %)', p_lat, p_lng
      using errcode = '22023';
  end if;

  -- 4. Build PostGIS geography point
  v_loc := extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography;

  -- 5. Upsert into rider_presence
  insert into public.rider_presence (
    user_id,
    location,
    heading_degrees,
    speed_mps,
    battery_pct,
    is_online,
    last_seen_at,
    updated_at
  ) values (
    v_user_id,
    v_loc,
    p_heading,
    p_speed,
    p_battery,
    coalesce(p_is_online, true),
    v_now,
    v_now
  ) on conflict (user_id) do update set
    location = excluded.location,
    heading_degrees = excluded.heading_degrees,
    speed_mps = excluded.speed_mps,
    battery_pct = excluded.battery_pct,
    is_online = excluded.is_online,
    last_seen_at = excluded.last_seen_at,
    updated_at = excluded.updated_at;

  return jsonb_build_object(
    'status', 'SUCCESS',
    'user_id', v_user_id,
    'is_online', coalesce(p_is_online, true),
    'last_seen_at', v_now
  );
end;
$$;

revoke all on function orders_private.update_rider_presence(double precision, double precision, boolean, numeric, numeric, smallint) from public, anon, authenticated;
grant execute on function orders_private.update_rider_presence(double precision, double precision, boolean, numeric, numeric, smallint) to authenticated;

-- ----------------------------------------------------------------------------
-- 7. Private Logic: Dispatch Wave Generation
-- ----------------------------------------------------------------------------
create or replace function orders_private.create_dispatch_wave(
  p_order_id uuid,
  p_wave_number integer default 1
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
  v_order public.orders%rowtype;
  v_store_loc extensions.geography;
  v_store_verified boolean;
  v_cfg public.delivery_dispatch_config%rowtype;
  v_radius integer;
  v_expires_at timestamptz;
  v_candidate record;
  v_offers_created integer := 0;
  v_rider_ids jsonb := '[]'::jsonb;
  v_now timestamptz := clock_timestamp();
  v_existing_unexpired integer;
begin
  -- 1. Authentication
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if p_order_id is null then
    raise exception 'Order ID is required' using errcode = '22023';
  end if;

  if p_wave_number is null or p_wave_number < 1 or p_wave_number > 10 then
    raise exception 'Invalid wave number %', p_wave_number using errcode = '22023';
  end if;

  -- 2. Lock order row
  select * into v_order
  from public.orders
  where id = p_order_id
  for update;

  if not found then
    raise exception 'Order not found' using errcode = '22023';
  end if;

  -- 3. Authorization: caller must be store staff of the boutique or platform admin
  if not (orders_private.is_store_staff(v_order.store_id) or orders_private.is_admin()) then
    raise exception 'Unauthorized to create dispatch for this store' using errcode = '42501';
  end if;

  -- 4. Order stage validation
  if v_order.order_status = 'cancelled' then
    raise exception 'Cannot dispatch cancelled order %', v_order.order_reference
      using errcode = '40001';
  end if;

  if v_order.order_status = 'delivered' then
    raise exception 'Cannot dispatch delivered order %', v_order.order_reference
      using errcode = '40001';
  end if;

  if v_order.order_status <> 'ready_for_delivery' then
    raise exception 'Order % is not ready for delivery (current status: %)', v_order.order_reference, v_order.order_status
      using errcode = '40001';
  end if;

  -- 5. Assignment uniqueness: verify no partner has already been assigned to this order
  if exists (
    select 1 from public.delivery_assignments
    where order_id = p_order_id and status = 'assigned'
  ) then
    raise exception 'Order % already has an assigned delivery partner', v_order.order_reference
      using errcode = '40001';
  end if;

  -- 6. Load configuration
  select * into v_cfg from public.delivery_dispatch_config where id = 'default';
  if not found then
    v_cfg.wave_1_radius_meters := 3000;
    v_cfg.wave_2_radius_meters := 6000;
    v_cfg.max_riders_per_wave := 5;
    v_cfg.min_riders_per_wave := 3;
    v_cfg.offer_ttl_seconds := 30;
    v_cfg.location_freshness_seconds := 60;
  end if;

  -- 7. Wave Escalation Rules
  if p_wave_number = 1 then
    v_radius := v_cfg.wave_1_radius_meters;
  elsif p_wave_number = 2 then
    v_radius := v_cfg.wave_2_radius_meters;
  else
    -- Beyond Wave 2: Admin escalation required
    return jsonb_build_object(
      'status', 'ADMIN_ESCALATION_REQUIRED',
      'order_id', v_order.id,
      'order_reference', v_order.order_reference,
      'wave_number', p_wave_number,
      'message', 'Maximum automated dispatch waves exceeded. Order escalated to platform admin for manual assignment.'
    );
  end if;

  -- 8. Idempotency Check: Verify if active, unexpired offers already exist for this wave
  select count(*) into v_existing_unexpired
  from public.delivery_offers
  where order_id = p_order_id
    and wave_number = p_wave_number
    and status = 'offered'
    and expires_at > v_now;

  if v_existing_unexpired > 0 then
    select jsonb_agg(partner_id), max(expires_at)
    into v_rider_ids, v_expires_at
    from public.delivery_offers
    where order_id = p_order_id
      and wave_number = p_wave_number
      and status = 'offered'
      and expires_at > v_now;

    return jsonb_build_object(
      'status', 'WAVE_ALREADY_ACTIVE',
      'order_id', v_order.id,
      'order_reference', v_order.order_reference,
      'wave_number', p_wave_number,
      'offers_count', v_existing_unexpired,
      'radius_meters', v_radius,
      'expires_at', v_expires_at,
      'riders', v_rider_ids
    );
  end if;

  -- If Wave 2 is requested, verify Wave 1 is not still actively unexpired
  if p_wave_number = 2 then
    if exists (
      select 1 from public.delivery_offers
      where order_id = p_order_id
        and wave_number = 1
        and status = 'offered'
        and expires_at > v_now
    ) then
      raise exception 'Wave 1 offers are still active and unexpired for order %', v_order.order_reference
        using errcode = '40001';
    end if;

    -- Expire lingering Wave 1 offers if any
    update public.delivery_offers
    set status = 'expired'
    where order_id = p_order_id
      and wave_number = 1
      and status = 'offered'
      and expires_at <= v_now;
  end if;

  -- 9. Fetch Store Pickup Location
  select location, location_verified into v_store_loc, v_store_verified
  from public.stores
  where id = v_order.store_id;

  if v_store_loc is null or not v_store_verified then
    raise exception 'Store % does not have verified pickup coordinates', v_order.store_id
      using errcode = '22023';
  end if;

  -- 10. Query Nearest Eligible Candidates
  -- Conditions:
  --   a. Active & verified delivery partner
  --   b. Rider presence online
  --   c. Fresh GPS timestamp (<= location_freshness_seconds)
  --   d. Rider is NOT currently assigned to an active delivery (status = 'assigned')
  --   e. Rider is within an active delivery zone boundary
  --   f. Distance <= v_radius
  --   g. Ordered by distance ASC, limited to max_riders_per_wave (5)
  v_expires_at := v_now + (v_cfg.offer_ttl_seconds || ' seconds')::interval;

  for v_candidate in
    select
      dp.user_id as partner_id,
      extensions.st_distance(rp.location, v_store_loc) as dist_meters
    from public.delivery_partners dp
    join public.rider_presence rp on rp.user_id = dp.user_id
    where dp.is_active = true
      and dp.is_verified = true
      and rp.is_online = true
      and (v_now - rp.last_seen_at) <= (v_cfg.location_freshness_seconds || ' seconds')::interval
      and not exists (
        select 1 from public.delivery_assignments da
        where da.partner_id = dp.user_id
          and da.status = 'assigned'
      )
      and not exists (
        select 1 from public.delivery_offers prev_o
        where prev_o.order_id = v_order.id
          and prev_o.partner_id = dp.user_id
          and prev_o.wave_number < p_wave_number
      )
      and exists (
        select 1 from public.delivery_zones dz
        where dz.is_active = true
          and extensions.st_contains(dz.boundary::extensions.geometry, rp.location::extensions.geometry)
      )
      and extensions.st_dwithin(rp.location, v_store_loc, v_radius)
    order by extensions.st_distance(rp.location, v_store_loc) asc
    limit v_cfg.max_riders_per_wave
  loop
    insert into public.delivery_offers (
      order_id,
      partner_id,
      wave_number,
      distance_meters,
      status,
      expires_at,
      created_at
    ) values (
      v_order.id,
      v_candidate.partner_id,
      p_wave_number,
      round(v_candidate.dist_meters::numeric, 2),
      'offered',
      v_expires_at,
      v_now
    ) on conflict (order_id, partner_id, wave_number) do nothing;

    v_offers_created := v_offers_created + 1;
    v_rider_ids := v_rider_ids || to_jsonb(v_candidate.partner_id);
  end loop;

  -- 11. Handle No Candidates Found
  if v_offers_created = 0 then
    return jsonb_build_object(
      'status', 'NO_ELIGIBLE_RIDERS',
      'order_id', v_order.id,
      'order_reference', v_order.order_reference,
      'wave_number', p_wave_number,
      'radius_meters', v_radius,
      'offers_count', 0,
      'message', 'No eligible riders available within radius and active zones'
    );
  end if;

  return jsonb_build_object(
    'status', 'OFFERS_DISPATCHED',
    'order_id', v_order.id,
    'order_reference', v_order.order_reference,
    'wave_number', p_wave_number,
    'radius_meters', v_radius,
    'offers_count', v_offers_created,
    'expires_at', v_expires_at,
    'riders', v_rider_ids
  );
end;
$$;

revoke all on function orders_private.create_dispatch_wave(uuid, integer) from public, anon, authenticated;
grant execute on function orders_private.create_dispatch_wave(uuid, integer) to authenticated;

-- ----------------------------------------------------------------------------
-- 8. Private Logic: Rider Get Active Offers (Masked Customer Info)
-- ----------------------------------------------------------------------------
create or replace function orders_private.rider_get_active_offers_owned()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
  v_offers jsonb;
  v_now timestamptz := clock_timestamp();
begin
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if not orders_private.is_delivery_partner() then
    raise exception 'Unauthorized: caller is not an active verified delivery partner'
      using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'offer_id', ofr.id,
      'order_id', o.id,
      'order_reference', o.order_reference,
      'wave_number', ofr.wave_number,
      'distance_meters', ofr.distance_meters,
      'distance_km', round((ofr.distance_meters / 1000.0)::numeric, 2),
      'store_name', o.store_name,
      'store_address', o.store_address,
      'destination_city', o.city,
      'destination_postal_code', o.postal_code,
      'expires_at', ofr.expires_at,
      'expires_in_seconds', greatest(0, round(extract(epoch from (ofr.expires_at - v_now))))::integer
    ) order by ofr.created_at desc
  ), '[]'::jsonb) into v_offers
  from public.delivery_offers ofr
  join public.orders o on o.id = ofr.order_id
  where ofr.partner_id = v_user_id
    and ofr.status = 'offered'
    and ofr.expires_at > v_now
    and o.order_status = 'ready_for_delivery';

  return jsonb_build_object('offers', v_offers);
end;
$$;

revoke all on function orders_private.rider_get_active_offers_owned() from public, anon, authenticated;
grant execute on function orders_private.rider_get_active_offers_owned() to authenticated;

-- ----------------------------------------------------------------------------
-- 9. Public Security Invoker Entrypoints
-- ----------------------------------------------------------------------------
create or replace function public.rider_update_presence(
  p_lat double precision,
  p_lng double precision,
  p_is_online boolean default true,
  p_heading numeric default null,
  p_speed numeric default null,
  p_battery smallint default null
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
begin
  return orders_private.update_rider_presence(
    p_lat => p_lat,
    p_lng => p_lng,
    p_is_online => p_is_online,
    p_heading => p_heading,
    p_speed => p_speed,
    p_battery => p_battery
  );
end;
$$;

create or replace function public.order_dispatch_create_wave(
  p_order_id uuid,
  p_wave_number integer default 1
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
begin
  return orders_private.create_dispatch_wave(
    p_order_id => p_order_id,
    p_wave_number => p_wave_number
  );
end;
$$;

create or replace function public.rider_get_active_offers()
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
begin
  return orders_private.rider_get_active_offers_owned();
end;
$$;

-- Revoke all from anon/public; grant strictly to authenticated
revoke all on function public.rider_update_presence(double precision, double precision, boolean, numeric, numeric, smallint) from public, anon;
grant execute on function public.rider_update_presence(double precision, double precision, boolean, numeric, numeric, smallint) to authenticated;

revoke all on function public.order_dispatch_create_wave(uuid, integer) from public, anon;
grant execute on function public.order_dispatch_create_wave(uuid, integer) to authenticated;

revoke all on function public.rider_get_active_offers() from public, anon;
grant execute on function public.rider_get_active_offers() to authenticated;
