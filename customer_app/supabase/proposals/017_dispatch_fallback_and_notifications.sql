-- MYOON Step 7C. LOCAL PROPOSAL ONLY. Requires 011 (both), 012-016.
-- Automatic Dispatch Fallback and Notifications Foundation.
-- No hosted Cron, real push notifications, live Realtime broadcasts, or Flutter activation.

-- ----------------------------------------------------------------------------
-- 1. Delivery Admin Escalations Table
-- ----------------------------------------------------------------------------
create table if not exists public.delivery_admin_escalations (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  dispatch_generation integer not null check (dispatch_generation > 0),
  failure_reason text not null check (
    failure_reason in ('NO_ELIGIBLE_RIDERS', 'ALL_OFFERS_EXPIRED', 'MAX_WAVES_EXCEEDED', 'UNCONFIGURED_ZONE', 'STORE_UNVERIFIED')
  ),
  last_wave_attempted integer not null check (last_wave_attempted between 1 and 10),
  escalated_at timestamptz not null default clock_timestamp(),
  resolution_state text not null default 'pending' check (
    resolution_state in ('pending', 'manual_reassigned', 'dismissed', 'order_cancelled')
  ),
  resolved_at timestamptz,
  resolved_by uuid references auth.users(id),
  resolution_notes text check (resolution_notes is null or length(btrim(resolution_notes)) <= 1000),
  created_at timestamptz not null default clock_timestamp(),
  updated_at timestamptz not null default clock_timestamp(),
  constraint uq_delivery_admin_escalations_order_gen unique (order_id, dispatch_generation)
);

create index if not exists idx_delivery_admin_escalations_pending
  on public.delivery_admin_escalations(resolution_state, escalated_at)
  where resolution_state = 'pending';

create index if not exists idx_delivery_admin_escalations_order
  on public.delivery_admin_escalations(order_id);

alter table public.delivery_admin_escalations enable row level security;
revoke all on public.delivery_admin_escalations from public, anon, authenticated;
grant select on public.delivery_admin_escalations to authenticated;

drop policy if exists delivery_admin_escalations_admin_only on public.delivery_admin_escalations;
create policy delivery_admin_escalations_admin_only on public.delivery_admin_escalations
  for select to authenticated using (orders_private.is_admin());

-- ----------------------------------------------------------------------------
-- 2. FCM Device Tokens Registry Table
-- ----------------------------------------------------------------------------
create table if not exists public.fcm_device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  device_token text not null unique,
  platform text not null check (platform in ('android', 'ios', 'web')),
  is_active boolean not null default true,
  last_seen_at timestamptz not null default clock_timestamp(),
  created_at timestamptz not null default clock_timestamp(),
  updated_at timestamptz not null default clock_timestamp()
);

create index if not exists idx_fcm_device_tokens_user
  on public.fcm_device_tokens(user_id, is_active)
  where is_active = true;

alter table public.fcm_device_tokens enable row level security;
revoke all on public.fcm_device_tokens from public, anon, authenticated;
grant select, insert, update, delete on public.fcm_device_tokens to authenticated;

drop policy if exists fcm_device_tokens_own on public.fcm_device_tokens;
create policy fcm_device_tokens_own on public.fcm_device_tokens
  for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- ----------------------------------------------------------------------------
-- 3. Durable Notification Outbox Table (Private Schema)
-- ----------------------------------------------------------------------------
create table if not exists orders_private.notification_outbox (
  id uuid primary key default gen_random_uuid(),
  idempotency_key text not null unique,
  order_id uuid not null references public.orders(id) on delete cascade,
  recipient_user_id uuid references auth.users(id),
  recipient_role text not null check (recipient_role in ('rider', 'store_staff', 'admin', 'customer')),
  channel text not null default 'push_and_realtime' check (channel in ('push_and_realtime', 'realtime_only', 'push_only')),
  realtime_topic text not null,
  event_type text not null check (
    event_type in (
      'rider_new_offer',
      'rider_offer_expired',
      'rider_offer_claimed_by_other',
      'rider_assignment_confirmed',
      'rider_assignment_withdrawn',
      'rider_assignment_revoked',
      'dispatch_new_wave',
      'dispatch_admin_escalation'
    )
  ),
  payload jsonb not null default '{}'::jsonb,
  status text not null default 'pending' check (status in ('pending', 'delivered', 'failed', 'abandoned')),
  attempts integer not null default 0,
  max_attempts integer not null default 3,
  last_error text,
  next_attempt_at timestamptz not null default clock_timestamp(),
  created_at timestamptz not null default clock_timestamp(),
  delivered_at timestamptz
);

create index if not exists idx_notification_outbox_queue
  on orders_private.notification_outbox(next_attempt_at, attempts)
  where status in ('pending', 'failed');

create index if not exists idx_notification_outbox_order
  on orders_private.notification_outbox(order_id);

create index if not exists idx_notification_outbox_recipient
  on orders_private.notification_outbox(recipient_user_id, created_at desc);

alter table orders_private.notification_outbox enable row level security;
revoke all on orders_private.notification_outbox from public, anon, authenticated;

-- Authorization helper overload for UUID store IDs
create or replace function orders_private.is_store_staff(p_store_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select orders_private.is_store_staff(p_store_id::text);
$$;

-- ----------------------------------------------------------------------------
-- 4. Enqueue Notification Helper
-- ----------------------------------------------------------------------------
create or replace function orders_private.enqueue_notification(
  p_idempotency_key text,
  p_order_id uuid,
  p_recipient_user_id uuid,
  p_recipient_role text,
  p_channel text,
  p_realtime_topic text,
  p_event_type text,
  p_payload jsonb
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid;
begin
  if p_idempotency_key is null or p_order_id is null or p_realtime_topic is null or p_event_type is null then
    raise exception 'Missing required notification fields' using errcode = '22023';
  end if;

  insert into orders_private.notification_outbox (
    idempotency_key,
    order_id,
    recipient_user_id,
    recipient_role,
    channel,
    realtime_topic,
    event_type,
    payload
  ) values (
    p_idempotency_key,
    p_order_id,
    p_recipient_user_id,
    coalesce(p_recipient_role, 'rider'),
    coalesce(p_channel, 'push_and_realtime'),
    p_realtime_topic,
    p_event_type,
    coalesce(p_payload, '{}'::jsonb)
  ) on conflict (idempotency_key) do nothing
  returning id into v_id;

  return v_id;
end $$;

revoke all on function orders_private.enqueue_notification(text, uuid, uuid, text, text, text, text, jsonb) from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 5. Outbox Event Triggers
-- ----------------------------------------------------------------------------

-- Trigger 5A: On Delivery Offer Insert -> rider_new_offer
create or replace function orders_private.trg_delivery_offer_created() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_order public.orders%rowtype;
  v_store public.stores%rowtype;
  v_payload jsonb;
begin
  if new.status = 'offered' then
    select * into v_order from public.orders where id = new.order_id;
    select * into v_store from public.stores where id = v_order.store_id;

    -- Strict customer privacy: only boutique details and destination city/pin, NO customer name/phone/street
    v_payload := jsonb_build_object(
      'offer_id', new.id,
      'order_id', new.order_id,
      'order_reference', v_order.order_reference,
      'wave_number', new.wave_number,
      'dispatch_generation', new.dispatch_generation,
      'distance_meters', new.distance_meters,
      'distance_km', round((new.distance_meters / 1000.0)::numeric, 2),
      'store_name', coalesce(v_order.store_name, v_store.name),
      'store_address', coalesce(v_order.store_address, v_store.address),
      'destination_city', v_order.city,
      'destination_postal_code', v_order.postal_code,
      'expires_at', new.expires_at
    );

    perform orders_private.enqueue_notification(
      'offer_created:' || new.id::text,
      new.order_id,
      new.partner_id,
      'rider',
      'push_and_realtime',
      'riders:' || new.partner_id::text || ':offers',
      'rider_new_offer',
      v_payload
    );
  end if;
  return new;
end $$;

drop trigger if exists trg_delivery_offer_created on public.delivery_offers;
create trigger trg_delivery_offer_created
  after insert on public.delivery_offers
  for each row execute function orders_private.trg_delivery_offer_created();

-- Trigger 5B: On Delivery Offer Status Changed -> rider_offer_expired / rider_offer_claimed_by_other
create or replace function orders_private.trg_delivery_offer_status_changed() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if old.status is distinct from new.status then
    if new.status = 'expired' and old.status = 'offered' then
      perform orders_private.enqueue_notification(
        'offer_expired:' || new.id::text,
        new.order_id,
        new.partner_id,
        'rider',
        'push_and_realtime',
        'riders:' || new.partner_id::text || ':offers',
        'rider_offer_expired',
        jsonb_build_object(
          'offer_id', new.id,
          'order_id', new.order_id,
          'status', 'expired',
          'responded_at', new.responded_at
        )
      );
    elsif new.status = 'cancelled' and old.status = 'offered' then
      perform orders_private.enqueue_notification(
        'offer_claimed_other:' || new.id::text,
        new.order_id,
        new.partner_id,
        'rider',
        'push_and_realtime',
        'riders:' || new.partner_id::text || ':offers',
        'rider_offer_claimed_by_other',
        jsonb_build_object(
          'offer_id', new.id,
          'order_id', new.order_id,
          'status', 'claimed_by_other',
          'responded_at', new.responded_at
        )
      );
    end if;
  end if;
  return new;
end $$;

drop trigger if exists trg_delivery_offer_status_changed on public.delivery_offers;
create trigger trg_delivery_offer_status_changed
  after update of status on public.delivery_offers
  for each row execute function orders_private.trg_delivery_offer_status_changed();

-- Trigger 5C: On Delivery Assignment Events -> rider_assignment_confirmed / rider_assignment_revoked
create or replace function orders_private.trg_assignment_event_created() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_order public.orders%rowtype;
begin
  select * into v_order from public.orders where id = new.order_id;

  if new.event_type = 'accepted' and new.partner_id is not null then
    perform orders_private.enqueue_notification(
      'assignment_confirmed:' || new.assignment_id::text,
      new.order_id,
      new.partner_id,
      'rider',
      'push_and_realtime',
      'riders:' || new.partner_id::text || ':assignments',
      'rider_assignment_confirmed',
      jsonb_build_object(
        'assignment_id', new.assignment_id,
        'order_id', new.order_id,
        'order_reference', v_order.order_reference,
        'status', 'assigned',
        'created_at', new.created_at
      )
    );
  elsif new.event_type = 'revoked' and new.partner_id is not null then
    perform orders_private.enqueue_notification(
      'assignment_revoked:' || new.assignment_id::text,
      new.order_id,
      new.partner_id,
      'rider',
      'push_and_realtime',
      'riders:' || new.partner_id::text || ':assignments',
      'rider_assignment_revoked',
      jsonb_build_object(
        'assignment_id', new.assignment_id,
        'order_id', new.order_id,
        'order_reference', v_order.order_reference,
        'status', 'revoked',
        'reason', new.reason,
        'created_at', new.created_at
      )
    );
  end if;
  return new;
end $$;

drop trigger if exists trg_assignment_event_created on orders_private.delivery_assignment_events;
create trigger trg_assignment_event_created
  after insert on orders_private.delivery_assignment_events
  for each row execute function orders_private.trg_assignment_event_created();

-- Trigger 5D: On Admin Escalation Created -> dispatch_admin_escalation
create or replace function orders_private.trg_admin_escalation_created() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_order public.orders%rowtype;
begin
  select * into v_order from public.orders where id = new.order_id;

  perform orders_private.enqueue_notification(
    'admin_escalation:' || new.id::text,
    new.order_id,
    null,
    'admin',
    'realtime_only',
    'admin:dispatch_escalations',
    'dispatch_admin_escalation',
    jsonb_build_object(
      'escalation_id', new.id,
      'order_id', new.order_id,
      'order_reference', v_order.order_reference,
      'store_id', v_order.store_id,
      'store_name', v_order.store_name,
      'dispatch_generation', new.dispatch_generation,
      'failure_reason', new.failure_reason,
      'last_wave_attempted', new.last_wave_attempted,
      'escalated_at', new.escalated_at
    )
  );
  return new;
end $$;

drop trigger if exists trg_admin_escalation_created on public.delivery_admin_escalations;
create trigger trg_admin_escalation_created
  after insert on public.delivery_admin_escalations
  for each row execute function orders_private.trg_admin_escalation_created();

-- ----------------------------------------------------------------------------
-- 6. Expiration Processor: orders_private.expire_stale_offers
-- ----------------------------------------------------------------------------
create or replace function orders_private.expire_stale_offers(
  p_order_id uuid default null,
  p_batch_size integer default 50
) returns integer
language plpgsql security definer set search_path = '' as $$
declare
  v_now timestamptz := clock_timestamp();
  v_count integer := 0;
begin
  with stale as (
    select o.id
    from public.delivery_offers o
    where o.status = 'offered'
      and o.expires_at <= v_now
      and (p_order_id is null or o.order_id = p_order_id)
    order by o.expires_at asc
    limit coalesce(p_batch_size, 50)
    for update skip locked
  )
  update public.delivery_offers doff
  set status = 'expired',
      responded_at = v_now
  from stale
  where doff.id = stale.id;

  get diagnostics v_count = row_count;
  return v_count;
end $$;

revoke all on function orders_private.expire_stale_offers(uuid, integer) from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 7. Update orders_private.create_dispatch_wave to support internal/cron invocation
-- ----------------------------------------------------------------------------
create or replace function orders_private.create_dispatch_wave(
  p_order_id uuid,
  p_wave_number integer default 1
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_user_id uuid;
  v_order public.orders%rowtype;
  v_store_loc extensions.geography(point, 4326);
  v_store_verified boolean;
  v_cfg public.delivery_dispatch_config%rowtype;
  v_radius integer;
  v_expires_at timestamptz;
  v_candidate record;
  v_offers_created integer := 0;
  v_rider_ids jsonb := '[]'::jsonb;
  v_now timestamptz;
  v_existing_unexpired integer;
begin
  v_user_id := auth.uid();

  if p_order_id is null then
    raise exception 'Order ID is required' using errcode = '22023';
  end if;

  if p_wave_number is null or p_wave_number < 1 or p_wave_number > 10 then
    raise exception 'Invalid wave number %', p_wave_number using errcode = '22023';
  end if;

  -- Lock order row
  select * into v_order
  from public.orders
  where id = p_order_id
  for update;

  if not found then
    raise exception 'Order not found' using errcode = '22023';
  end if;

  v_now := clock_timestamp(); -- Refresh after order lock wait.

  -- Authorization: internal engine caller flag (set by internal engine/cron workers) or store staff/admin
  if nullif(current_setting('orders.internal_caller', true), '') = 'true'
     and current_user in ('postgres', 'supabase_admin') then
    -- Internal engine invocation authorized
    null;
  elsif not (orders_private.is_store_staff(v_order.store_id::text) or orders_private.is_admin()) then
    raise exception 'Unauthorized to create dispatch for this store' using errcode = '42501';
  end if;

  -- Order stage validation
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

  -- Assignment uniqueness: verify no partner has already been assigned to this order
  if exists (
    select 1 from public.delivery_assignments
    where order_id = p_order_id and status = 'assigned'
  ) then
    raise exception 'Order % already has an assigned delivery partner', v_order.order_reference
      using errcode = '40001';
  end if;

  -- Load configuration
  select * into v_cfg from public.delivery_dispatch_config where id = 'default';
  if not found then
    v_cfg.wave_1_radius_meters := 3000;
    v_cfg.wave_2_radius_meters := 6000;
    v_cfg.max_riders_per_wave := 5;
    v_cfg.min_riders_per_wave := 3;
    v_cfg.offer_ttl_seconds := 30;
    v_cfg.location_freshness_seconds := 60;
  end if;

  -- Wave Escalation Rules
  if p_wave_number = 1 then
    v_radius := v_cfg.wave_1_radius_meters;
  elsif p_wave_number = 2 then
    v_radius := v_cfg.wave_2_radius_meters;
  else
    return jsonb_build_object(
      'status', 'ADMIN_ESCALATION_REQUIRED',
      'order_id', v_order.id,
      'order_reference', v_order.order_reference,
      'wave_number', p_wave_number,
      'message', 'Maximum automated dispatch waves exceeded. Order escalated to platform admin for manual assignment.'
    );
  end if;

  -- Idempotency Check: Verify if active, unexpired offers already exist for this wave
  select count(*) into v_existing_unexpired
  from public.delivery_offers
  where order_id = p_order_id
    and dispatch_generation = v_order.dispatch_generation
    and wave_number = p_wave_number
    and status = 'offered'
    and expires_at > v_now;

  if v_existing_unexpired > 0 then
    select jsonb_agg(partner_id), max(expires_at)
    into v_rider_ids, v_expires_at
    from public.delivery_offers
    where order_id = p_order_id
      and dispatch_generation = v_order.dispatch_generation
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
        and dispatch_generation = v_order.dispatch_generation
        and wave_number = 1
        and status = 'offered'
        and expires_at > v_now
    ) then
      raise exception 'Wave 1 offers are still active and unexpired for order %', v_order.order_reference
        using errcode = '40001';
    end if;

    -- Expire lingering Wave 1 offers if any
    update public.delivery_offers
    set status = 'expired',
        responded_at = v_now
    where order_id = p_order_id
      and dispatch_generation = v_order.dispatch_generation
      and wave_number = 1
      and status = 'offered'
      and expires_at <= v_now;
  end if;

  -- Fetch Store Pickup Location
  select location, location_verified into v_store_loc, v_store_verified
  from public.stores
  where id = v_order.store_id;

  if v_store_loc is null or not v_store_verified then
    raise exception 'Store % does not have verified pickup coordinates', v_order.store_id
      using errcode = '22023';
  end if;

  -- Query Nearest Eligible Candidates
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
          and prev_o.dispatch_generation = v_order.dispatch_generation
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
      dispatch_generation,
      distance_meters,
      status,
      expires_at,
      created_at
    ) values (
      v_order.id,
      v_candidate.partner_id,
      p_wave_number,
      v_order.dispatch_generation,
      round(v_candidate.dist_meters::numeric, 2),
      'offered',
      v_expires_at,
      v_now
    ) on conflict (order_id, partner_id, dispatch_generation, wave_number) do nothing;

    if found then
      v_offers_created := v_offers_created + 1;
      v_rider_ids := v_rider_ids || to_jsonb(v_candidate.partner_id);
    end if;
  end loop;

  -- Handle No Candidates Found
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
-- 8. Order Dispatch Fallback Processor: orders_private.process_order_dispatch_fallback
-- ----------------------------------------------------------------------------
create or replace function orders_private.process_order_dispatch_fallback(p_order_id uuid)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_order public.orders%rowtype;
  v_now timestamptz;
  v_max_wave integer := 0;
  v_active_wave_offers integer := 0;
  v_wave_res jsonb;
  v_escalation_id uuid;
begin
  if p_order_id is null then
    raise exception 'Order ID is required' using errcode = '22023';
  end if;

  -- 1. Lock the order row exclusively
  select * into v_order
  from public.orders
  where id = p_order_id
  for update;

  if not found then
    return jsonb_build_object('status', 'ERROR', 'code', 'ORDER_NOT_FOUND');
  end if;

  v_now := clock_timestamp();
  perform set_config('orders.internal_caller', 'true', true);

  -- 2. Validate order status: must be ready_for_delivery
  if v_order.order_status <> 'ready_for_delivery' then
    return jsonb_build_object('status', 'SKIPPED', 'reason', 'ORDER_NOT_READY', 'order_status', v_order.order_status);
  end if;

  -- 3. Check if already assigned
  if exists (
    select 1 from public.delivery_assignments
    where order_id = v_order.id and status = 'assigned'
  ) then
    return jsonb_build_object('status', 'SKIPPED', 'reason', 'ALREADY_ASSIGNED');
  end if;

  -- 4. Check if cancellation requested/pending
  if exists (
    select 1 from public.order_cancellation_requests
    where order_id = v_order.id and status in ('pending', 'escalated')
  ) then
    return jsonb_build_object('status', 'SKIPPED', 'reason', 'CANCELLATION_PENDING');
  end if;

  -- 5. Expire any stale offers for this order in current generation
  update public.delivery_offers
  set status = 'expired',
      responded_at = v_now
  where order_id = v_order.id
    and dispatch_generation = v_order.dispatch_generation
    and status = 'offered'
    and expires_at <= v_now;

  -- 6. Check highest wave attempted in current dispatch generation
  select coalesce(max(wave_number), 0) into v_max_wave
  from public.delivery_offers
  where order_id = v_order.id
    and dispatch_generation = v_order.dispatch_generation;

  -- 7. State Machine Evaluation:
  if v_max_wave = 0 then
    -- No offers yet in this generation -> Dispatch Wave 1 (3 km)
    v_wave_res := orders_private.create_dispatch_wave(v_order.id, 1);

    if v_wave_res->>'status' = 'OFFERS_DISPATCHED' then
      return jsonb_build_object('status', 'WAVE_1_DISPATCHED', 'order_id', v_order.id, 'details', v_wave_res);
    elsif v_wave_res->>'status' = 'NO_ELIGIBLE_RIDERS' then
      -- Empty Wave 1 -> Immediate Fallback to Wave 2 (6 km)!
      v_wave_res := orders_private.create_dispatch_wave(v_order.id, 2);

      if v_wave_res->>'status' = 'OFFERS_DISPATCHED' then
        return jsonb_build_object('status', 'WAVE_2_DISPATCHED', 'order_id', v_order.id, 'fallback_from', 'WAVE_1_EMPTY', 'details', v_wave_res);
      elsif v_wave_res->>'status' = 'NO_ELIGIBLE_RIDERS' then
        -- Wave 2 ALSO empty -> Escalate immediately to Admin!
        insert into public.delivery_admin_escalations (
          order_id, dispatch_generation, failure_reason, last_wave_attempted
        ) values (
          v_order.id, v_order.dispatch_generation, 'NO_ELIGIBLE_RIDERS', 2
        ) on conflict (order_id, dispatch_generation) do nothing
        returning id into v_escalation_id;

        return jsonb_build_object('status', 'ESCALATED', 'order_id', v_order.id, 'reason', 'NO_ELIGIBLE_RIDERS', 'last_wave', 2);
      end if;
    end if;

  elsif v_max_wave = 1 then
    -- Wave 1 was dispatched previously. Are any Wave 1 offers still unexpired?
    select count(*) into v_active_wave_offers
    from public.delivery_offers
    where order_id = v_order.id
      and dispatch_generation = v_order.dispatch_generation
      and wave_number = 1
      and status = 'offered'
      and expires_at > v_now;

    if v_active_wave_offers > 0 then
      -- Wave 1 still in flight! Do not dispatch Wave 2 prematurely.
      return jsonb_build_object('status', 'WAITING_WAVE_1', 'order_id', v_order.id, 'active_offers', v_active_wave_offers);
    end if;

    -- All Wave 1 offers have expired! Dispatch Wave 2 (6 km).
    v_wave_res := orders_private.create_dispatch_wave(v_order.id, 2);

    if v_wave_res->>'status' = 'OFFERS_DISPATCHED' then
      return jsonb_build_object('status', 'WAVE_2_DISPATCHED', 'order_id', v_order.id, 'details', v_wave_res);
    elsif v_wave_res->>'status' = 'NO_ELIGIBLE_RIDERS' then
      -- Wave 2 has no new eligible riders -> Escalate to Admin!
      insert into public.delivery_admin_escalations (
        order_id, dispatch_generation, failure_reason, last_wave_attempted
      ) values (
        v_order.id, v_order.dispatch_generation, 'NO_ELIGIBLE_RIDERS', 2
      ) on conflict (order_id, dispatch_generation) do nothing
      returning id into v_escalation_id;

      return jsonb_build_object('status', 'ESCALATED', 'order_id', v_order.id, 'reason', 'NO_ELIGIBLE_RIDERS', 'last_wave', 2);
    elsif v_wave_res->>'status' = 'WAVE_ALREADY_ACTIVE' then
      return jsonb_build_object('status', 'WAITING_WAVE_2', 'order_id', v_order.id);
    end if;

  elsif v_max_wave >= 2 then
    -- Wave 2 was dispatched previously. Are any Wave 2 offers still unexpired?
    select count(*) into v_active_wave_offers
    from public.delivery_offers
    where order_id = v_order.id
      and dispatch_generation = v_order.dispatch_generation
      and wave_number = 2
      and status = 'offered'
      and expires_at > v_now;

    if v_active_wave_offers > 0 then
      -- Wave 2 still in flight!
      return jsonb_build_object('status', 'WAITING_WAVE_2', 'order_id', v_order.id, 'active_offers', v_active_wave_offers);
    end if;

    -- All Wave 2 offers have expired without an assignment!
    -- Escalate to Admin!
    insert into public.delivery_admin_escalations (
      order_id, dispatch_generation, failure_reason, last_wave_attempted
    ) values (
      v_order.id, v_order.dispatch_generation, 'ALL_OFFERS_EXPIRED', 2
    ) on conflict (order_id, dispatch_generation) do nothing
    returning id into v_escalation_id;

    return jsonb_build_object(
      'status', 'ESCALATED',
      'order_id', v_order.id,
      'reason', 'ALL_OFFERS_EXPIRED',
      'last_wave', 2,
      'escalation_id', v_escalation_id
    );
  end if;

  return jsonb_build_object('status', 'NO_ACTION', 'order_id', v_order.id);
end $$;

revoke all on function orders_private.process_order_dispatch_fallback(uuid) from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 9. Scheduler Batch Worker: orders_private.cron_dispatch_worker
-- ----------------------------------------------------------------------------
create or replace function orders_private.cron_dispatch_worker(p_batch_size integer default 20)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_order_id uuid;
  v_processed integer := 0;
  v_res jsonb;
  v_results jsonb := '[]'::jsonb;
begin
  perform set_config('orders.internal_caller', 'true', true);

  -- 1. Expire any global stale offers first
  perform orders_private.expire_stale_offers(null, 100);

  -- 2. Select ready_for_delivery orders needing dispatch attention
  -- Using FOR UPDATE SKIP LOCKED to prevent duplicate processing across concurrent workers
  for v_order_id in
    select o.id
    from public.orders o
    where o.order_status = 'ready_for_delivery'
      and not exists (
        select 1 from public.delivery_assignments da
        where da.order_id = o.id and da.status = 'assigned'
      )
      and not exists (
        select 1 from public.delivery_admin_escalations ae
        where ae.order_id = o.id
          and ae.dispatch_generation = o.dispatch_generation
          and ae.resolution_state = 'pending'
      )
    order by o.created_at asc
    limit coalesce(p_batch_size, 20)
    for update of o skip locked
  loop
    v_res := orders_private.process_order_dispatch_fallback(v_order_id);
    v_results := v_results || jsonb_build_object('order_id', v_order_id, 'result', v_res);
    v_processed := v_processed + 1;
  end loop;

  return jsonb_build_object(
    'orders_processed', v_processed,
    'results', v_results,
    'timestamp', clock_timestamp()
  );
end $$;

revoke all on function orders_private.cron_dispatch_worker(integer) from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 10. Notification Outbox Worker: orders_private.process_notification_outbox
-- ----------------------------------------------------------------------------
create or replace function orders_private.process_notification_outbox(
  p_batch_size integer default 50,
  p_simulate_failure boolean default false
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_rec record;
  v_delivered integer := 0;
  v_failed integer := 0;
  v_abandoned integer := 0;
  v_now timestamptz := clock_timestamp();
begin
  for v_rec in
    select id, attempts, max_attempts
    from orders_private.notification_outbox
    where status in ('pending', 'failed')
      and next_attempt_at <= v_now
    order by created_at asc
    limit coalesce(p_batch_size, 50)
    for update skip locked
  loop
    if p_simulate_failure then
      if v_rec.attempts + 1 >= v_rec.max_attempts then
        update orders_private.notification_outbox
        set status = 'abandoned',
            attempts = attempts + 1,
            last_error = 'Simulated delivery failure (exhausted retries)',
            next_attempt_at = v_now + interval '1 day'
        where id = v_rec.id;
        v_abandoned := v_abandoned + 1;
      else
        update orders_private.notification_outbox
        set status = 'failed',
            attempts = attempts + 1,
            last_error = 'Simulated delivery network failure',
            next_attempt_at = v_now + (power(2, attempts + 1) || ' seconds')::interval
        where id = v_rec.id;
        v_failed := v_failed + 1;
      end if;
    else
      -- Successful delivery to synthetic sink
      update orders_private.notification_outbox
      set status = 'delivered',
          attempts = attempts + 1,
          delivered_at = v_now,
          last_error = null
      where id = v_rec.id;
      v_delivered := v_delivered + 1;
    end if;
  end loop;

  return jsonb_build_object(
    'delivered', v_delivered,
    'failed', v_failed,
    'abandoned', v_abandoned,
    'processed_at', v_now
  );
end $$;

revoke all on function orders_private.process_notification_outbox(integer, boolean) from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 11. Admin Escalation Resolution: orders_private.resolve_dispatch_escalation
-- ----------------------------------------------------------------------------
create or replace function orders_private.resolve_dispatch_escalation(
  p_escalation_id uuid,
  p_resolution_state text,
  p_notes text
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_admin_id uuid := auth.uid();
  v_esc public.delivery_admin_escalations%rowtype;
begin
  if v_admin_id is null or not orders_private.is_admin() then
    raise exception 'Platform admin privileges required' using errcode = '42501';
  end if;

  if p_escalation_id is null then
    raise exception 'Escalation ID is required' using errcode = '22023';
  end if;

  if p_resolution_state not in ('manual_reassigned', 'dismissed', 'order_cancelled') then
    raise exception 'Invalid resolution state %', p_resolution_state using errcode = '22023';
  end if;

  select * into v_esc
  from public.delivery_admin_escalations
  where id = p_escalation_id
  for update;

  if not found then
    raise exception 'Escalation record not found' using errcode = '22023';
  end if;

  if v_esc.resolution_state <> 'pending' then
    return jsonb_build_object(
      'status', 'ALREADY_RESOLVED',
      'escalation_id', v_esc.id,
      'resolution_state', v_esc.resolution_state
    );
  end if;

  update public.delivery_admin_escalations
  set resolution_state = p_resolution_state,
      resolved_at = clock_timestamp(),
      resolved_by = v_admin_id,
      resolution_notes = btrim(p_notes),
      updated_at = clock_timestamp()
  where id = v_esc.id;

  return jsonb_build_object(
    'status', 'RESOLVED',
    'escalation_id', v_esc.id,
    'resolution_state', p_resolution_state,
    'resolved_by', v_admin_id
  );
end $$;

revoke all on function orders_private.resolve_dispatch_escalation(uuid, text, text) from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 12. Device Token Management: orders_private.register/unregister_device_token
-- ----------------------------------------------------------------------------
create or replace function orders_private.register_device_token(
  p_device_token text,
  p_platform text
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_token_id uuid;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if p_device_token is null or length(btrim(p_device_token)) < 10 then
    raise exception 'Valid device token is required' using errcode = '22023';
  end if;

  if p_platform not in ('android', 'ios', 'web') then
    raise exception 'Platform must be android, ios, or web' using errcode = '22023';
  end if;

  insert into public.fcm_device_tokens (
    user_id, device_token, platform, is_active, last_seen_at, updated_at
  ) values (
    v_uid, btrim(p_device_token), p_platform, true, clock_timestamp(), clock_timestamp()
  ) on conflict (device_token) do update
  set user_id = excluded.user_id,
      platform = excluded.platform,
      is_active = true,
      last_seen_at = clock_timestamp(),
      updated_at = clock_timestamp()
  returning id into v_token_id;

  return jsonb_build_object(
    'status', 'REGISTERED',
    'token_id', v_token_id,
    'user_id', v_uid
  );
end $$;

create or replace function orders_private.unregister_device_token(
  p_device_token text
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  update public.fcm_device_tokens
  set is_active = false,
      updated_at = clock_timestamp()
  where device_token = btrim(p_device_token)
    and user_id = v_uid;

  return jsonb_build_object('status', 'UNREGISTERED');
end $$;

revoke all on function orders_private.register_device_token(text, text),
  orders_private.unregister_device_token(text) from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 13. Public SECURITY INVOKER Entrypoints
-- ----------------------------------------------------------------------------
create or replace function public.dispatch_cron_tick(p_batch_size integer default 20)
returns jsonb language sql security invoker set search_path = '' as $$
  select orders_private.cron_dispatch_worker(p_batch_size);
$$;

create or replace function public.notification_outbox_process(p_batch_size integer default 50, p_simulate_failure boolean default false)
returns jsonb language sql security invoker set search_path = '' as $$
  select orders_private.process_notification_outbox(p_batch_size, p_simulate_failure);
$$;

create or replace function public.rider_register_device_token(p_device_token text, p_platform text)
returns jsonb language sql security invoker set search_path = '' as $$
  select orders_private.register_device_token(p_device_token, p_platform);
$$;

create or replace function public.rider_unregister_device_token(p_device_token text)
returns jsonb language sql security invoker set search_path = '' as $$
  select orders_private.unregister_device_token(p_device_token);
$$;

create or replace function public.admin_list_dispatch_escalations(p_status text default 'pending')
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare
  v_res jsonb;
begin
  if not orders_private.is_admin() then
    raise exception 'Platform admin privileges required' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', e.id,
      'order_id', e.order_id,
      'order_reference', o.order_reference,
      'store_id', o.store_id,
      'store_name', o.store_name,
      'dispatch_generation', e.dispatch_generation,
      'failure_reason', e.failure_reason,
      'last_wave_attempted', e.last_wave_attempted,
      'escalated_at', e.escalated_at,
      'resolution_state', e.resolution_state,
      'resolved_at', e.resolved_at,
      'resolved_by', e.resolved_by,
      'resolution_notes', e.resolution_notes
    ) order by e.escalated_at desc
  ), '[]'::jsonb) into v_res
  from public.delivery_admin_escalations e
  join public.orders o on o.id = e.order_id
  where (p_status is null or e.resolution_state = p_status);

  return jsonb_build_object('escalations', v_res);
end $$;

create or replace function public.admin_resolve_dispatch_escalation(
  p_escalation_id uuid,
  p_resolution_state text,
  p_notes text default null
) returns jsonb language sql security invoker set search_path = '' as $$
  select orders_private.resolve_dispatch_escalation(p_escalation_id, p_resolution_state, p_notes);
$$;

create or replace function public.rider_get_notifications(p_limit integer default 20)
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_res jsonb;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', n.id,
      'event_type', n.event_type,
      'payload', n.payload,
      'created_at', n.created_at,
      'status', n.status
    ) order by n.created_at desc
  ), '[]'::jsonb) into v_res
  from orders_private.notification_outbox n
  where n.recipient_user_id = v_uid
  limit coalesce(p_limit, 20);

  return jsonb_build_object('notifications', v_res);
end $$;

create or replace function public.order_dispatch_create_wave(
  p_order_id uuid,
  p_wave_number integer default 1
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_store_id uuid;
begin
  select store_id into v_store_id from public.orders where id = p_order_id;
  if not found then
    raise exception 'Order not found' using errcode = '22023';
  end if;

  if not (orders_private.is_store_staff(v_store_id::text) or orders_private.is_admin()) then
    raise exception 'Unauthorized to create dispatch for this store' using errcode = '42501';
  end if;

  return orders_private.create_dispatch_wave(
    p_order_id => p_order_id,
    p_wave_number => p_wave_number
  );
end $$;

revoke all on function public.dispatch_cron_tick(integer),
  public.notification_outbox_process(integer, boolean),
  public.rider_register_device_token(text, text),
  public.rider_unregister_device_token(text),
  public.admin_list_dispatch_escalations(text),
  public.admin_resolve_dispatch_escalation(uuid, text, text),
  public.rider_get_notifications(integer),
  public.order_dispatch_create_wave(uuid, integer)
  from public, anon, authenticated;

grant execute on function public.dispatch_cron_tick(integer),
  public.notification_outbox_process(integer, boolean),
  public.rider_register_device_token(text, text),
  public.rider_unregister_device_token(text),
  public.admin_list_dispatch_escalations(text),
  public.admin_resolve_dispatch_escalation(uuid, text, text),
  public.rider_get_notifications(integer),
  public.order_dispatch_create_wave(uuid, integer)
  to authenticated;
