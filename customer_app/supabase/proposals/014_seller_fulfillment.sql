-- ============================================================================
-- MYOON Orders Stage 3: Seller Fulfillment & Status Advancement (Proposal 014)
--
-- Architecture Conformance:
-- - Strict server-validated sequential status progression:
--     placed -> confirmed -> packing -> ready_for_delivery
-- - No skipping stages, no backwards transitions.
-- - Authenticated boutique staff authorization via auth.uid() (or platform admin).
-- - Row-level locking (SELECT ... FOR UPDATE) preventing race conditions.
-- - Safe idempotent retry behavior (ALREADY_IN_TARGET_STATUS) without duplicate audit events.
-- - Strict cancellation request guarding:
--     * Pending or escalated packing cancellation request blocks transition to ready_for_delivery.
--     * Rejected cancellation request permits advancement.
--     * Cancelled orders permanently refuse advancement.
-- - Append-only chronological audit logging in public.order_status_events.
-- - Financial, tax, address, items, and inventory remain strictly immutable.
-- - Ready for Delivery boundary: marks preparation complete; delivery broadcast & claiming deferred to Step 7.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Private Engine: Seller Status Advancement
-- ----------------------------------------------------------------------------
create or replace function orders_private.seller_advance_order_status(
  p_order_id uuid,
  p_target_status text,
  p_notes text default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
  v_target text;
  v_trimmed_notes text;
  v_order public.orders%rowtype;
  v_cancel_req_id uuid;
  v_cancel_req_status text;
  v_prev_status text;
  v_now timestamptz := clock_timestamp();
begin
  -- 1. Authentication
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  -- 2. Validate input parameters
  if p_order_id is null then
    raise exception 'Order ID is required' using errcode = '22023';
  end if;

  v_target := lower(btrim(coalesce(p_target_status, '')));
  if v_target not in ('confirmed', 'packing', 'ready_for_delivery') then
    raise exception 'Invalid target status "%" for seller fulfillment. Allowed: confirmed, packing, ready_for_delivery', p_target_status
      using errcode = '22023';
  end if;

  v_trimmed_notes := nullif(btrim(coalesce(p_notes, '')), '');
  if v_trimmed_notes is not null and char_length(v_trimmed_notes) > 500 then
    raise exception 'Notes cannot exceed 500 characters' using errcode = '22023';
  end if;

  -- 3. Lock order row exclusively for update
  select * into v_order
  from public.orders
  where id = p_order_id
  for update;

  if not found then
    raise exception 'Order not found' using errcode = '22023';
  end if;

  -- 4. Authorization check: caller must be active staff for the order's boutique or platform admin
  if not (orders_private.is_store_staff(v_order.store_id) or orders_private.is_admin()) then
    raise exception 'Unauthorized: caller is not active staff for boutique %', v_order.store_id
      using errcode = '42501';
  end if;

  -- 5. Terminal & Cancelled Guards
  if v_order.order_status = 'cancelled' then
    raise exception 'Cannot advance cancelled order %', v_order.order_reference
      using errcode = '40001';
  end if;

  if v_order.order_status = 'delivered' then
    raise exception 'Cannot advance delivered order %', v_order.order_reference
      using errcode = '40001';
  end if;

  -- 6. Idempotent Retry: Already in target status
  if v_order.order_status = v_target then
    return jsonb_build_object(
      'status', 'ALREADY_IN_TARGET_STATUS',
      'order_id', v_order.id,
      'order_reference', v_order.order_reference,
      'order_status', v_order.order_status,
      'previous_status', v_order.order_status,
      'message', 'Order is already in ' || v_target || ' status',
      'updated_at', v_order.updated_at
    );
  end if;

  -- 7. Sequential Progression Validation (No skipping stages)
  if v_target = 'confirmed' and v_order.order_status <> 'placed' then
    raise exception 'Invalid status transition: cannot advance to confirmed from % (expected placed)', v_order.order_status
      using errcode = '40001';
  end if;

  if v_target = 'packing' and v_order.order_status <> 'confirmed' then
    raise exception 'Invalid status transition: cannot advance to packing from % (expected confirmed)', v_order.order_status
      using errcode = '40001';
  end if;

  if v_target = 'ready_for_delivery' and v_order.order_status <> 'packing' then
    raise exception 'Invalid status transition: cannot advance to ready_for_delivery from % (expected packing)', v_order.order_status
      using errcode = '40001';
  end if;

  -- 8. Cancellation Request Guard
  -- A pending or escalated cancellation request blocks advancement until resolved
  select id, status into v_cancel_req_id, v_cancel_req_status
  from public.order_cancellation_requests
  where order_id = v_order.id
    and status in ('pending', 'escalated')
  limit 1;

  if found then
    raise exception 'Cannot advance order % from packing: cancellation request is % (request ID %)',
      v_order.order_reference, v_cancel_req_status, v_cancel_req_id
      using errcode = '40001';
  end if;

  -- 9. Apply the Status Transition
  v_prev_status := v_order.order_status;

  update public.orders
  set order_status = v_target,
      updated_at = v_now
  where id = v_order.id;

  -- 10. Record Append-Only Audit Event
  insert into public.order_status_events (
    order_id,
    from_status,
    to_status,
    actor_type,
    actor_id,
    notes,
    created_at
  ) values (
    v_order.id,
    v_prev_status,
    v_target,
    'seller',
    v_user_id,
    coalesce(v_trimmed_notes, case v_target
      when 'confirmed' then 'Order confirmed by boutique'
      when 'packing' then 'Order packing started'
      when 'ready_for_delivery' then 'Order packed and ready for delivery'
      else 'Order status updated by seller'
    end),
    v_now
  );

  -- 11. Return Response Payload
  return jsonb_build_object(
    'status', 'SUCCESS',
    'order_id', v_order.id,
    'order_reference', v_order.order_reference,
    'previous_status', v_prev_status,
    'order_status', v_target,
    'notes', coalesce(v_trimmed_notes, case v_target
      when 'confirmed' then 'Order confirmed by boutique'
      when 'packing' then 'Order packing started'
      when 'ready_for_delivery' then 'Order packed and ready for delivery'
      else 'Order status updated by seller'
    end),
    'updated_at', v_now
  );
end;
$$;

revoke all on function orders_private.seller_advance_order_status(uuid, text, text) from public, anon, authenticated;
grant execute on function orders_private.seller_advance_order_status(uuid, text, text) to authenticated;


-- ----------------------------------------------------------------------------
-- 2. Public Security Invoker Entrypoints
-- ----------------------------------------------------------------------------

-- Universal seller advancement RPC
create or replace function public.order_seller_advance_status(
  p_order_id uuid,
  p_target_status text,
  p_notes text default null
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
begin
  return orders_private.seller_advance_order_status(
    p_order_id => p_order_id,
    p_target_status => p_target_status,
    p_notes => p_notes
  );
end;
$$;

-- Stage-specific convenience RPCs
create or replace function public.order_confirm(
  p_order_id uuid,
  p_notes text default null
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
begin
  return orders_private.seller_advance_order_status(
    p_order_id => p_order_id,
    p_target_status => 'confirmed',
    p_notes => p_notes
  );
end;
$$;

create or replace function public.order_pack(
  p_order_id uuid,
  p_notes text default null
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
begin
  return orders_private.seller_advance_order_status(
    p_order_id => p_order_id,
    p_target_status => 'packing',
    p_notes => p_notes
  );
end;
$$;

create or replace function public.order_ready_for_delivery(
  p_order_id uuid,
  p_notes text default null
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
begin
  return orders_private.seller_advance_order_status(
    p_order_id => p_order_id,
    p_target_status => 'ready_for_delivery',
    p_notes => p_notes
  );
end;
$$;

-- Permissions: revoke all from public and anon, grant execute strictly to authenticated
revoke all on function public.order_seller_advance_status(uuid, text, text) from public, anon;
grant execute on function public.order_seller_advance_status(uuid, text, text) to authenticated;

revoke all on function public.order_confirm(uuid, text) from public, anon;
grant execute on function public.order_confirm(uuid, text) to authenticated;

revoke all on function public.order_pack(uuid, text) from public, anon;
grant execute on function public.order_pack(uuid, text) to authenticated;

revoke all on function public.order_ready_for_delivery(uuid, text) from public, anon;
grant execute on function public.order_ready_for_delivery(uuid, text) to authenticated;
