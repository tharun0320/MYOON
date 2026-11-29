-- MYOON Step 7B. LOCAL PROPOSAL ONLY. Requires 011 (both), 012-015.
-- No pickup/status advancement, payment, inventory or Flutter activation.
alter table public.orders add column dispatch_generation integer not null default 1
  check (dispatch_generation > 0);
alter table public.delivery_offers add column dispatch_generation integer not null default 1
  check (dispatch_generation > 0);
alter table public.delivery_offers drop constraint delivery_offers_order_id_partner_id_wave_number_key;
alter table public.delivery_offers add constraint delivery_offers_generation_key
  unique (order_id, partner_id, dispatch_generation, wave_number);
alter table public.delivery_assignments add column accepted_offer_id uuid
  unique references public.delivery_offers(id);
-- Deliberately fail if legacy duplicates exist; never silently repair assignments.
create unique index delivery_assignments_one_rider_idx
  on public.delivery_assignments(partner_id) where status = 'assigned' and partner_id is not null;

create table orders_private.delivery_assignment_events (
  id uuid primary key default gen_random_uuid(),
  assignment_id uuid not null references public.delivery_assignments(id),
  order_id uuid not null references public.orders(id),
  partner_id uuid references auth.users(id),
  event_type text not null check (event_type in ('accepted','revoked','completed')),
  actor_id uuid,
  reason text,
  created_at timestamptz not null default clock_timestamp(),
  unique (assignment_id, event_type)
);
alter table orders_private.delivery_assignment_events enable row level security;
revoke all on orders_private.delivery_assignment_events from public, anon, authenticated;
create trigger delivery_assignment_events_immutable before update or delete
  on orders_private.delivery_assignment_events for each row
  execute function orders_private.prevent_audit_tampering();

create function orders_private.audit_delivery_assignment() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.status in ('assigned','revoked','completed') and
     (tg_op = 'INSERT' or old.status is distinct from new.status) then
    insert into orders_private.delivery_assignment_events
      (assignment_id, order_id, partner_id, event_type, actor_id, reason)
    values (new.id, new.order_id, new.partner_id,
      case new.status when 'assigned' then 'accepted' else new.status end,
      auth.uid(), new.revocation_reason);
  end if;
  return new;
end $$;
revoke all on function orders_private.audit_delivery_assignment() from public, anon, authenticated;
create trigger delivery_assignment_audit after insert or update of status
  on public.delivery_assignments for each row execute function orders_private.audit_delivery_assignment();

-- Terminal transitions also invalidate offers/release riders through existing cancellation paths.
create function orders_private.close_delivery_on_terminal_order() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.order_status in ('cancelled','delivered') and old.order_status is distinct from new.order_status then
    update public.delivery_offers set status = 'cancelled', responded_at = clock_timestamp()
      where order_id = new.id and status = 'offered';
    update public.delivery_assignments set
      status = case when new.order_status = 'delivered' then 'completed' else 'revoked' end,
      completed_at = case when new.order_status = 'delivered' then clock_timestamp() else completed_at end,
      revoked_at = case when new.order_status = 'cancelled' then clock_timestamp() else revoked_at end,
      revocation_reason = case when new.order_status = 'cancelled' then 'Order cancelled' else revocation_reason end
      where order_id = new.id and status in ('broadcast','assigned');
  end if;
  return new;
end $$;
revoke all on function orders_private.close_delivery_on_terminal_order() from public, anon, authenticated;
create trigger orders_close_delivery after update of order_status on public.orders
  for each row execute function orders_private.close_delivery_on_terminal_order();

create function orders_private.claim_delivery(p_offer_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_offer public.delivery_offers%rowtype;
  v_order public.orders%rowtype;
  v_partner public.delivery_partners%rowtype;
  v_presence public.rider_presence%rowtype;
  v_assignment public.delivery_assignments%rowtype;
  v_cfg public.delivery_dispatch_config%rowtype;
  v_store public.stores%rowtype;
  v_now timestamptz;
  v_radius integer;
begin
  if v_uid is null then raise exception 'Authentication required' using errcode='42501'; end if;
  if p_offer_id is null then raise exception 'Offer ID required' using errcode='22023'; end if;
  select * into v_offer from public.delivery_offers where id=p_offer_id and partner_id=v_uid;
  if not found then raise exception 'Offer unavailable to this rider' using errcode='42501'; end if;
  -- Global mutation ordering: order -> rider -> presence/config -> offers -> assignment.
  select * into v_order from public.orders where id=v_offer.order_id for update;
  select * into v_partner from public.delivery_partners where user_id=v_uid for update;
  if not found or not v_partner.is_active or not v_partner.is_verified then
    return jsonb_build_object('status','REJECTED','code','RIDER_INELIGIBLE');
  end if;
  perform 1 from public.delivery_offers where order_id=v_order.id order by id for update;
  select * into v_offer from public.delivery_offers where id=p_offer_id;
  select * into v_assignment from public.delivery_assignments
    where order_id=v_order.id and status in ('broadcast','assigned') for update;
  if v_order.order_status <> 'ready_for_delivery' then
    return jsonb_build_object('status','REJECTED','code','ORDER_NOT_READY'); end if;
  if v_assignment.status='assigned' then
    if v_assignment.partner_id=v_uid and v_assignment.accepted_offer_id=p_offer_id then
      return jsonb_build_object('status','ALREADY_ASSIGNED','assignment_id',v_assignment.id,
        'order_id',v_order.id,'order_status',v_order.order_status);
    end if;
    return jsonb_build_object('status','REJECTED','code','ORDER_ALREADY_ASSIGNED');
  end if;
  if v_offer.dispatch_generation <> v_order.dispatch_generation or v_offer.status <> 'offered' then
    return jsonb_build_object('status','REJECTED','code','OFFER_INACTIVE'); end if;
  if exists(select 1 from public.order_cancellation_requests where order_id=v_order.id and status in ('pending','escalated')) then
    return jsonb_build_object('status','REJECTED','code','CANCELLATION_PENDING'); end if;
  if exists(select 1 from public.delivery_assignments where partner_id=v_uid and status='assigned') then
    return jsonb_build_object('status','REJECTED','code','RIDER_BUSY'); end if;
  select * into v_presence from public.rider_presence where user_id=v_uid for share;
  select * into v_cfg from public.delivery_dispatch_config where id='default' for share;
  if not found then return jsonb_build_object('status','REJECTED','code','DISPATCH_UNCONFIGURED'); end if;
  select * into v_store from public.stores where id=v_order.store_id for share;
  -- Freeze zone policy during the decision. No customer DML is granted on this table.
  lock table public.delivery_zones in share mode;
  v_now := clock_timestamp(); -- AFTER every potentially blocking validation lock.
  if v_offer.expires_at <= v_now then
    update public.delivery_offers set status='expired',responded_at=v_now where id=p_offer_id;
    return jsonb_build_object('status','REJECTED','code','OFFER_EXPIRED'); end if;
  if v_presence.user_id is null or not v_presence.is_online or v_presence.last_seen_at > v_now
    or v_now-v_presence.last_seen_at > make_interval(secs=>v_cfg.location_freshness_seconds) then
    return jsonb_build_object('status','REJECTED','code','RIDER_UNAVAILABLE'); end if;
  v_radius := case v_offer.wave_number when 1 then v_cfg.wave_1_radius_meters when 2 then v_cfg.wave_2_radius_meters end;
  if v_radius is null or v_store.location is null or v_store.location_verified is not true
    or not extensions.st_dwithin(v_presence.location,v_store.location,v_radius)
    or not exists(select 1 from public.delivery_zones dz where dz.is_active
      and extensions.st_contains(dz.boundary::extensions.geometry,v_presence.location::extensions.geometry)) then
    return jsonb_build_object('status','REJECTED','code','RIDER_OUTSIDE_COVERAGE'); end if;
  if v_assignment.id is not null then
    update public.delivery_assignments set status='assigned',partner_id=v_uid,assigned_at=v_now,
      accepted_offer_id=p_offer_id where id=v_assignment.id returning * into v_assignment;
  else
    insert into public.delivery_assignments(order_id,partner_id,status,assigned_at,accepted_offer_id)
      values(v_order.id,v_uid,'assigned',v_now,p_offer_id) returning * into v_assignment;
  end if;
  update public.delivery_offers set status=case when id=p_offer_id then 'claimed' else 'cancelled' end,
    responded_at=v_now where order_id=v_order.id and status='offered';
  return jsonb_build_object('status','ASSIGNED','assignment_id',v_assignment.id,
    'order_id',v_order.id,'order_status',v_order.order_status);
end $$;

create function orders_private.release_delivery(p_assignment_id uuid,p_reason text,p_admin boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_a public.delivery_assignments%rowtype;
  v_o public.orders%rowtype;
begin
  if v_uid is null then raise exception 'Authentication required' using errcode='42501'; end if;
  if p_admin is null or p_assignment_id is null or p_reason is null or length(btrim(p_reason)) not between 1 and 500 then
    raise exception 'Assignment and reason required (1-500 characters)' using errcode='22023'; end if;
  select * into v_a from public.delivery_assignments where id=p_assignment_id;
  if not found or (p_admin and not orders_private.is_admin()) or
    (not p_admin and v_a.partner_id is distinct from v_uid) then
    raise exception 'Assignment unavailable to this actor' using errcode='42501'; end if;
  select * into v_o from public.orders where id=v_a.order_id for update;
  perform 1 from public.delivery_partners where user_id=v_a.partner_id for update;
  perform 1 from public.delivery_offers where order_id=v_o.id order by id for update;
  select * into v_a from public.delivery_assignments where id=p_assignment_id for update;
  if v_a.status='revoked' then return jsonb_build_object('status','ALREADY_REVOKED','assignment_id',v_a.id); end if;
  if v_a.status <> 'assigned' or v_o.order_status <> 'ready_for_delivery' then
    return jsonb_build_object('status','REJECTED','code','ASSIGNMENT_NOT_RELEASABLE'); end if;
  update public.delivery_assignments set status='revoked',revoked_at=clock_timestamp(),
    revocation_reason=btrim(p_reason) where id=v_a.id;
  update public.delivery_offers set status='cancelled',responded_at=clock_timestamp()
    where order_id=v_o.id and status='offered';
  update public.orders set dispatch_generation=dispatch_generation+1 where id=v_o.id;
  return jsonb_build_object('status','REVOKED','assignment_id',v_a.id,'order_id',v_o.id);
end $$;

create function public.order_claim_delivery(p_offer_id uuid) returns jsonb
language sql security invoker set search_path='' as $$ select orders_private.claim_delivery(p_offer_id) $$;
create function public.rider_withdraw_delivery(p_assignment_id uuid,p_reason text) returns jsonb
language sql security invoker set search_path='' as $$ select orders_private.release_delivery(p_assignment_id,p_reason,false) $$;
create function public.order_revoke_delivery(p_assignment_id uuid,p_reason text) returns jsonb
language sql security invoker set search_path='' as $$ select orders_private.release_delivery(p_assignment_id,p_reason,true) $$;
revoke all on function orders_private.claim_delivery(uuid),orders_private.release_delivery(uuid,text,boolean),
  public.order_claim_delivery(uuid),public.rider_withdraw_delivery(uuid,text),public.order_revoke_delivery(uuid,text)
  from public,anon,authenticated;
grant execute on function orders_private.claim_delivery(uuid),orders_private.release_delivery(uuid,text,boolean),
  public.order_claim_delivery(uuid),public.rider_withdraw_delivery(uuid,text),public.order_revoke_delivery(uuid,text)
  to authenticated;

-- Direct reads and customer RPC projections must agree on current contact authority.
create or replace function orders_private.is_delivery_partner_assigned(p_order_id uuid)
returns boolean language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.delivery_assignments da
    join public.orders o on o.id=da.order_id
    join public.delivery_partners dp on dp.user_id=da.partner_id
    where da.order_id=p_order_id and da.partner_id=auth.uid() and da.status='assigned'
    and dp.is_active and dp.is_verified and o.order_status in ('ready_for_delivery','out_for_delivery'))
$$;
create or replace function orders_private.can_customer_view_partner(p_partner_id uuid)
returns boolean language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.delivery_assignments da
    join public.orders o on o.id=da.order_id
    join public.delivery_partners dp on dp.user_id=da.partner_id
    where da.partner_id=p_partner_id and da.status='assigned' and o.user_id=auth.uid()
    and dp.is_active and dp.is_verified and o.order_status in ('ready_for_delivery','out_for_delivery'))
$$;

-- Preserve existing signatures, OIDs and grants.
create or replace function orders_private.format_order(p_order public.orders)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_items jsonb;
  v_events jsonb;
  v_payment jsonb;
  v_cancellation jsonb;
  v_delivery_partner jsonb;
  v_address jsonb;
  v_charges jsonb;
begin
  -- Items snapshot
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', oi.id,
      'product_id', oi.product_id,
      'variant_id', oi.variant_id,
      'offer_id', oi.offer_id,
      'name', oi.product_name,
      'size', oi.variant_size,
      'color', oi.variant_color,
      'image', oi.image_url,
      'hsn_code', oi.hsn_code,
      'quantity', oi.quantity,
      'unit_price_paise', oi.unit_price_paise,
      'line_total_paise', oi.line_total_paise,
      'tax_paise', oi.tax_paise,
      'cgst_paise', oi.cgst_paise,
      'sgst_paise', oi.sgst_paise,
      'igst_paise', oi.igst_paise
    ) order by oi.created_at asc, oi.id asc
  ), '[]'::jsonb) into v_items
  from public.order_items oi
  where oi.order_id = p_order.id;

  -- Chronological status events
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', ose.id,
      'from_status', ose.from_status,
      'to_status', ose.to_status,
      'label', case ose.to_status
        when 'placed' then 'Placed'
        when 'confirmed' then 'Confirmed'
        when 'packing' then 'Packing'
        when 'ready_for_delivery' then 'Ready for Delivery'
        when 'out_for_delivery' then 'Out for Delivery'
        when 'delivered' then 'Delivered'
        when 'cancelled' then 'Cancelled'
        when 'cancellation_requested' then 'Cancellation Requested'
        else initcap(replace(ose.to_status, '_', ' '))
      end,
      'actor_type', ose.actor_type,
      'notes', ose.notes,
      'created_at', ose.created_at
    ) order by ose.created_at asc, ose.id asc
  ), '[]'::jsonb) into v_events
  from public.order_status_events ose
  where ose.order_id = p_order.id;

  -- Payment snapshot (COD ledger)
  select jsonb_build_object(
    'payment_method', op.payment_method,
    'payment_status', op.payment_status,
    'amount_paise', op.amount_paise,
    'collected_at', op.collected_at
  ) into v_payment
  from public.order_payments op
  where op.order_id = p_order.id;

  -- Cancellation status & request review
  select jsonb_build_object(
    'reason', p_order.cancellation_reason,
    'actor', p_order.cancellation_actor,
    'cancelled_at', p_order.cancelled_at,
    'requested', exists(
      select 1 from public.order_cancellation_requests ocr
      where ocr.order_id = p_order.id and ocr.status in ('pending', 'escalated')
    ),
    'request_status', (
      select ocr.status from public.order_cancellation_requests ocr
      where ocr.order_id = p_order.id
      order by ocr.created_at desc limit 1
    )
  ) into v_cancellation;

  -- Delivery partner (authorized projection ONLY during active delivery)
  select case
    when p_order.order_status in ('ready_for_delivery', 'out_for_delivery')
         and da.status = 'assigned'
         and da.partner_id is not null and dp.is_active and dp.is_verified then
      jsonb_build_object(
        'order_id', p_order.id,
        'assignment_id', da.id,
        'state', 'available',
        'authorized', true,
        'name', dp.full_name,
        'phone_number', dp.phone_number,
        'call_available', true,
        'message_available', true,
        'tracking_available', true,
        'is_preview', false
      )
    else null
  end into v_delivery_partner
  from public.delivery_assignments da
  left join public.delivery_partners dp on dp.user_id = da.partner_id
  where da.order_id = p_order.id and da.status in ('assigned', 'broadcast')
  order by da.created_at desc limit 1;

  -- Delivery address snapshot
  v_address := jsonb_build_object(
    'recipient_name', p_order.recipient_name,
    'contact_mobile', p_order.contact_mobile,
    'line1', p_order.address_line1,
    'line2', p_order.address_line2,
    'city', p_order.city,
    'state', p_order.state,
    'postal_code', p_order.postal_code
  );

  -- Charges snapshot
  v_charges := jsonb_build_object(
    'fulfillment_fee_paise', p_order.delivery_fee_paise,
    'tax_paise', p_order.tax_paise,
    'cgst_paise', p_order.cgst_paise,
    'sgst_paise', p_order.sgst_paise,
    'igst_paise', p_order.igst_paise,
    'is_interstate', p_order.is_interstate,
    'tax_included', true
  );

  return jsonb_build_object(
    'id', p_order.id,
    'order_reference', p_order.order_reference,
    'store_id', p_order.store_id,
    'store_name', p_order.store_name,
    'store_address', p_order.store_address,
    'status', p_order.order_status,
    'status_label', case p_order.order_status
      when 'placed' then 'Placed'
      when 'confirmed' then 'Confirmed'
      when 'packing' then 'Packing'
      when 'ready_for_delivery' then 'Ready for Delivery'
      when 'out_for_delivery' then 'Out for Delivery'
      when 'delivered' then 'Delivered'
      when 'cancelled' then 'Cancelled'
      else initcap(replace(p_order.order_status, '_', ' '))
    end,
    'fulfillment', p_order.fulfillment_method,
    'placed_at', p_order.placed_at,
    'created_at', p_order.created_at,
    'currency', p_order.currency,
    'subtotal_paise', p_order.subtotal_paise,
    'delivery_fee_paise', p_order.delivery_fee_paise,
    'tax_paise', p_order.tax_paise,
    'total_payable_paise', p_order.total_payable_paise,
    'payment_method', coalesce(v_payment->>'payment_method', 'cash_on_delivery'),
    'payment_status', coalesce(v_payment->>'payment_status', 'pending_collection'),
    'cancellation', v_cancellation,
    'delivery_partner', v_delivery_partner,
    'delivery_address', v_address,
    'charges', v_charges,
    'items', v_items,
    'events', v_events
  );
end;
$$;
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

  v_now := clock_timestamp(); -- Refresh after order lock wait.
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
    set status = 'expired'
    where order_id = p_order_id
      and dispatch_generation = v_order.dispatch_generation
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
