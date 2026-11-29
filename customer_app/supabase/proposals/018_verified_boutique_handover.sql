-- Step 7D LOCAL-ONLY. Requires both 011 proposals and 012-017. Not a hosted migration.
-- Two distinct authenticated parties attest physical handover; no GPS-only proof.
create table orders_private.delivery_handover_requests (
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.orders(id),
 assignment_id uuid not null references public.delivery_assignments(id),
 rider_id uuid not null references auth.users(id),
 seller_id uuid not null references auth.users(id),
 request_id uuid not null,
 acknowledged_at timestamptz not null,
 expires_at timestamptz not null check(expires_at > acknowledged_at),
 status text not null default 'pending' check(status in ('pending','consumed','expired','revoked')),
 check(seller_id <> rider_id),
 unique(seller_id,request_id)
);
create unique index delivery_handover_one_pending on orders_private.delivery_handover_requests(assignment_id)
 where status='pending';
create table orders_private.delivery_pickup_events (
 id uuid primary key default gen_random_uuid(),
 handover_id uuid not null unique references orders_private.delivery_handover_requests(id),
 order_id uuid not null unique references public.orders(id),
 assignment_id uuid not null unique references public.delivery_assignments(id),
 seller_id uuid not null references auth.users(id),
 rider_id uuid not null references auth.users(id),
 seller_acknowledged_at timestamptz not null,
 picked_up_at timestamptz not null,
 verification_method text not null default 'seller_and_rider_ack' check(verification_method='seller_and_rider_ack'),
 check(seller_id <> rider_id),check(picked_up_at >= seller_acknowledged_at)
);
alter table orders_private.delivery_handover_requests enable row level security;
alter table orders_private.delivery_pickup_events enable row level security;
revoke all on orders_private.delivery_handover_requests,orders_private.delivery_pickup_events from public,anon,authenticated;
create trigger delivery_pickup_events_immutable before update or delete on orders_private.delivery_pickup_events
 for each row execute function orders_private.prevent_audit_tampering();

create function orders_private.acknowledge_handover(p_order_id uuid,p_assignment_id uuid,p_request_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 u uuid:=auth.uid();o public.orders%rowtype;a public.delivery_assignments%rowtype;
 dp public.delivery_partners%rowtype;h orders_private.delivery_handover_requests%rowtype;
 t timestamptz;
begin
 if u is null then raise exception 'Authentication required' using errcode='42501';end if;
 if p_order_id is null or p_assignment_id is null or p_request_id is null then
  raise exception 'Order, assignment and request UUID required' using errcode='22023';end if;
 select * into o from public.orders where id=p_order_id for update;
 if not found or not orders_private.is_store_staff(o.store_id) then
  raise exception 'Boutique staff authorization required' using errcode='42501';end if;
 -- Match the Step 7B order -> rider -> assignment locking discipline.
 select * into a from public.delivery_assignments where id=p_assignment_id and order_id=o.id;
 if not found then return jsonb_build_object('status','REJECTED','code','ASSIGNMENT_INACTIVE');end if;
 select * into dp from public.delivery_partners where user_id=a.partner_id for update;
 select * into a from public.delivery_assignments where id=p_assignment_id for update;
 if a.status<>'assigned' or dp.user_id is null or not dp.is_active or not dp.is_verified then
  return jsonb_build_object('status','REJECTED','code','ASSIGNMENT_INACTIVE');end if;
 if a.partner_id=u then raise exception 'Distinct seller and rider acknowledgments required' using errcode='42501';end if;
 select * into h from orders_private.delivery_handover_requests where seller_id=u and request_id=p_request_id for update;
 if found then
  if h.order_id<>p_order_id or h.assignment_id<>p_assignment_id then
   raise exception 'Request UUID already bound to another handover' using errcode='22023';end if;
  return jsonb_build_object('status',case when h.status='consumed' then 'ALREADY_PICKED_UP'
   when h.status='pending' and h.expires_at>clock_timestamp() then 'AWAITING_RIDER' else 'REJECTED' end,
   'code',case when h.status='pending' and h.expires_at<=clock_timestamp() then 'HANDOVER_EXPIRED' else h.status end,
   'handover_id',h.id,'expires_at',h.expires_at);
 end if;
 if o.order_status<>'ready_for_delivery' then return jsonb_build_object('status','REJECTED','code','ORDER_NOT_READY');end if;
 if exists(select 1 from public.order_cancellation_requests where order_id=o.id and status in ('pending','escalated')) then
  return jsonb_build_object('status','REJECTED','code','CANCELLATION_PENDING');end if;
 t:=clock_timestamp();
 update orders_private.delivery_handover_requests set status='expired'
  where assignment_id=a.id and status='pending' and expires_at<=t;
 select * into h from orders_private.delivery_handover_requests where assignment_id=a.id and status='pending';
 if found then
  return jsonb_build_object('status','REJECTED','code','HANDOVER_ALREADY_PENDING');
 else
  insert into orders_private.delivery_handover_requests(order_id,assignment_id,rider_id,seller_id,request_id,acknowledged_at,expires_at)
   values(o.id,a.id,a.partner_id,u,p_request_id,t,t+interval '5 minutes') returning * into h;
 end if;
 return jsonb_build_object('status','AWAITING_RIDER','handover_id',h.id,'assignment_id',a.id,'expires_at',h.expires_at);
end $$;

create function orders_private.confirm_handover(p_handover_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 u uuid:=auth.uid();o public.orders%rowtype;a public.delivery_assignments%rowtype;
 dp public.delivery_partners%rowtype;h orders_private.delivery_handover_requests%rowtype;
 e orders_private.delivery_pickup_events%rowtype;t timestamptz;p public.order_payments%rowtype;
begin
 if u is null then raise exception 'Authentication required' using errcode='42501';end if;
 if p_handover_id is null then raise exception 'Handover UUID required' using errcode='22023';end if;
 select * into h from orders_private.delivery_handover_requests where id=p_handover_id and rider_id=u;
 if not found then raise exception 'Handover unavailable to this rider' using errcode='42501';end if;
 select * into o from public.orders where id=h.order_id for update;
 select * into dp from public.delivery_partners where user_id=u for update;
 select * into a from public.delivery_assignments where id=h.assignment_id for update;
 select * into h from orders_private.delivery_handover_requests where id=p_handover_id for update;
 if a.status<>'assigned' or a.partner_id is distinct from u or dp.user_id is null or not dp.is_active or not dp.is_verified then
  return jsonb_build_object('status','REJECTED','code','ASSIGNMENT_INACTIVE');end if;
 select * into e from orders_private.delivery_pickup_events where handover_id=h.id;
 if found then return jsonb_build_object('status','ALREADY_PICKED_UP','order_id',o.id,
  'assignment_id',a.id,'pickup_event_id',e.id,'picked_up_at',e.picked_up_at,'order_status','out_for_delivery');end if;
 if o.order_status<>'ready_for_delivery' then return jsonb_build_object('status','REJECTED','code','ORDER_NOT_READY');end if;
 -- Original staff authorization must still be active at receipt confirmation.
 perform 1 from public.store_staff where user_id=h.seller_id and store_id=o.store_id and is_active for share;
 if not found then return jsonb_build_object('status','REJECTED','code','SELLER_UNAUTHORIZED');end if;
 select * into p from public.order_payments where order_id=o.id for share;
 if not found or p.payment_method<>'cash_on_delivery' or p.payment_status<>'pending_collection' then
  return jsonb_build_object('status','REJECTED','code','PAYMENT_STATE_INVALID');end if;
 if exists(select 1 from public.order_cancellation_requests where order_id=o.id and status in ('pending','escalated')) then
  return jsonb_build_object('status','REJECTED','code','CANCELLATION_PENDING');end if;
 t:=clock_timestamp(); -- Read AFTER all waiting locks.
 if h.status<>'pending' then return jsonb_build_object('status','REJECTED','code','HANDOVER_INACTIVE');end if;
 if h.expires_at<=t then
  update orders_private.delivery_handover_requests set status='expired' where id=h.id;
  return jsonb_build_object('status','REJECTED','code','HANDOVER_EXPIRED');end if;
 insert into orders_private.delivery_pickup_events(handover_id,order_id,assignment_id,seller_id,rider_id,seller_acknowledged_at,picked_up_at)
  values(h.id,o.id,a.id,h.seller_id,u,h.acknowledged_at,t) returning * into e;
 update orders_private.delivery_handover_requests set status='consumed' where id=h.id;
 update public.orders set order_status='out_for_delivery' where id=o.id;
 insert into public.order_status_events(order_id,from_status,to_status,actor_type,actor_id,notes)
  values(o.id,'ready_for_delivery','out_for_delivery','delivery_partner',u,'Parcel handover acknowledged by boutique staff and assigned rider');
 return jsonb_build_object('status','PICKED_UP','order_id',o.id,'assignment_id',a.id,
  'pickup_event_id',e.id,'picked_up_at',e.picked_up_at,'order_status','out_for_delivery');
end $$;

-- Assignment invalidation retires pending acknowledgments; no lock-order reversal.
create function orders_private.retire_pending_handovers() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if old.status='assigned' and new.status<>'assigned' then
  update orders_private.delivery_handover_requests set status='revoked' where assignment_id=new.id and status='pending';
 end if;return new;
end $$;
create trigger delivery_assignment_retire_handovers after update of status on public.delivery_assignments
 for each row execute function orders_private.retire_pending_handovers();
revoke all on function orders_private.retire_pending_handovers() from public,anon,authenticated;

create function public.order_acknowledge_handover(p_order_id uuid,p_assignment_id uuid,p_request_id uuid)
returns jsonb language sql security invoker set search_path='' as $$
 select orders_private.acknowledge_handover(p_order_id,p_assignment_id,p_request_id) $$;
create function public.rider_confirm_handover(p_handover_id uuid)
returns jsonb language sql security invoker set search_path='' as $$ select orders_private.confirm_handover(p_handover_id) $$;
revoke all on function orders_private.acknowledge_handover(uuid,uuid,uuid),orders_private.confirm_handover(uuid),
 public.order_acknowledge_handover(uuid,uuid,uuid),public.rider_confirm_handover(uuid) from public,anon,authenticated;
grant execute on function orders_private.acknowledge_handover(uuid,uuid,uuid),orders_private.confirm_handover(uuid),
 public.order_acknowledge_handover(uuid,uuid,uuid),public.rider_confirm_handover(uuid) to authenticated;

-- The internal engine is separately ungranted. Caller-controlled GUCs grant nothing.
create or replace function orders_private.create_dispatch_wave(p_order_id uuid,p_wave_number integer default 1)
returns jsonb language plpgsql security definer set search_path='' as $$
declare s text;begin
 if auth.uid() is null then raise exception 'Authentication required' using errcode='42501';end if;
 select store_id into s from public.orders where id=p_order_id;
 if not found then raise exception 'Order not found' using errcode='22023';end if;
 if not (orders_private.is_store_staff(s) or orders_private.is_admin()) then
  raise exception 'Boutique staff or admin required' using errcode='42501';end if;
 return orders_private.dispatch_wave_internal(p_order_id,p_wave_number);
end $$;
create or replace function public.order_dispatch_create_wave(p_order_id uuid,p_wave_number integer default 1)
returns jsonb language sql security invoker set search_path='' as $$ select orders_private.create_dispatch_wave(p_order_id,p_wave_number) $$;
revoke all on function public.dispatch_cron_tick(integer),public.notification_outbox_process(integer,boolean)
 from public,anon,authenticated;

create or replace function orders_private.dispatch_wave_internal(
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
revoke all on function orders_private.dispatch_wave_internal(uuid,integer) from public,anon,authenticated;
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
    v_wave_res := orders_private.dispatch_wave_internal(v_order.id, 1);

    if v_wave_res->>'status' = 'OFFERS_DISPATCHED' then
      return jsonb_build_object('status', 'WAVE_1_DISPATCHED', 'order_id', v_order.id, 'details', v_wave_res);
    elsif v_wave_res->>'status' = 'NO_ELIGIBLE_RIDERS' then
      -- Empty Wave 1 -> Immediate Fallback to Wave 2 (6 km)!
      v_wave_res := orders_private.dispatch_wave_internal(v_order.id, 2);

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
    v_wave_res := orders_private.dispatch_wave_internal(v_order.id, 2);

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
create or replace function orders_private.cron_dispatch_worker(p_batch_size integer default 20)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_order_id uuid;
  v_processed integer := 0;
  v_res jsonb;
  v_results jsonb := '[]'::jsonb;
begin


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
