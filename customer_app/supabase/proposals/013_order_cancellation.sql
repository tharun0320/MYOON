-- ============================================================================
-- MYOON Orders Stage 3: Order Cancellation Backend (Proposal 013)
--
-- Architecture Conformance:
-- - Secure customer order cancellation for early stages (placed, confirmed).
-- - Controlled packing-stage review workflow (request -> pending/escalated -> approved/rejected).
-- - Exactly-once stock restoration for variant and variantless products.
-- - Payment ledger integrity: void pending COD; refuse cancellation if payment collected.
-- - Append-only chronological audit logging (order_status_events).
-- - Strict customer isolation via auth.uid() and row-level locking (FOR UPDATE).
-- - Seller and admin authorization for packing review and escalation.
-- - Prevention of double-cancellation, double-restoration, and race conditions.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Private Helper: Apply Order Cancellation Core Logic
-- ----------------------------------------------------------------------------
create or replace function orders_private.apply_order_cancellation(
  p_order_id uuid,
  p_actor_type text,
  p_actor_id uuid,
  p_reason text
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order public.orders%rowtype;
  v_payment public.order_payments%rowtype;
  v_item record;
  v_stock_restored boolean := false;
  v_now timestamptz := clock_timestamp();
begin
  -- 1. Lock the order row exclusively to prevent concurrent state transitions
  select * into v_order
  from public.orders
  where id = p_order_id
  for update;

  if not found then
    raise exception 'Order % not found', p_order_id using errcode = '22023';
  end if;

  -- 2. Idempotency check: if already cancelled, return safe idempotent result
  if v_order.order_status = 'cancelled' then
    return jsonb_build_object(
      'status', 'ALREADY_CANCELLED',
      'order_id', v_order.id,
      'order_reference', v_order.order_reference,
      'order_status', 'cancelled',
      'cancellation_reason', v_order.cancellation_reason,
      'cancellation_actor', v_order.cancellation_actor,
      'stock_restored', false,
      'cancelled_at', v_order.cancelled_at
    );
  end if;

  -- 3. Payment integrity check: never cancel an order with collected / reconciled payment
  select * into v_payment
  from public.order_payments
  where order_id = p_order_id
  for update;

  if found and v_payment.payment_status in ('collected', 'reconciled') then
    raise exception 'Cannot cancel order with collected payment (%)', v_payment.payment_status
      using errcode = '22023';
  end if;

  -- 4. Void pending COD payment
  if found and v_payment.payment_status = 'pending_collection' then
    update public.order_payments
    set payment_status = 'voided',
        updated_at = v_now
    where id = v_payment.id;
  end if;

  -- 5. Exactly-once stock restoration
  if v_order.stock_allocated = true and v_order.stock_restored = false then
    for v_item in
      select offer_id, variant_id, quantity
      from public.order_items
      where order_id = p_order_id
      order by id
    loop
      if v_item.variant_id is null then
        -- Variantless product: restore stock on product_offers
        update public.product_offers
        set stock_quantity = coalesce(stock_quantity, 0) + v_item.quantity,
            in_stock = true
        where id = v_item.offer_id;
      else
        -- Variant product: restore stock on offer_variant_stock and ensure offer in_stock
        update public.offer_variant_stock
        set stock_quantity = coalesce(stock_quantity, 0) + v_item.quantity,
            in_stock = true
        where offer_id = v_item.offer_id and variant_id = v_item.variant_id;

        update public.product_offers
        set in_stock = true
        where id = v_item.offer_id;
      end if;
    end loop;
    v_stock_restored := true;
  end if;

  -- 6. Revoke any active delivery assignments if present
  update public.delivery_assignments
  set status = 'revoked',
      revoked_at = v_now,
      revocation_reason = 'Order cancelled (' || coalesce(p_reason, 'No reason') || ')'
  where order_id = p_order_id and status in ('broadcast', 'assigned');

  -- 7. Update order record to cancelled
  update public.orders
  set order_status = 'cancelled',
      cancellation_reason = p_reason,
      cancellation_actor = p_actor_type,
      cancelled_at = v_now,
      stock_allocated = false,
      stock_restored = true,
      updated_at = v_now
  where id = p_order_id;

  -- 8. Record audit event in append-only status log
  insert into public.order_status_events (
    order_id,
    from_status,
    to_status,
    actor_type,
    actor_id,
    notes,
    created_at
  ) values (
    p_order_id,
    v_order.order_status,
    'cancelled',
    p_actor_type,
    p_actor_id,
    p_reason,
    v_now
  );

  return jsonb_build_object(
    'status', 'CANCELLED',
    'order_id', v_order.id,
    'order_reference', v_order.order_reference,
    'order_status', 'cancelled',
    'previous_status', v_order.order_status,
    'cancellation_reason', p_reason,
    'cancellation_actor', p_actor_type,
    'stock_restored', v_stock_restored,
    'cancelled_at', v_now
  );
end;
$$;

revoke all on function orders_private.apply_order_cancellation(uuid, text, uuid, text) from public, anon, authenticated;


-- ----------------------------------------------------------------------------
-- 2. Private Helper: Customer Cancellation Entrypoint
-- ----------------------------------------------------------------------------
create or replace function orders_private.customer_cancel_order(
  p_order_id uuid,
  p_reason text
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
  v_order public.orders%rowtype;
  v_trimmed_reason text;
  v_request_id uuid;
  v_now timestamptz := clock_timestamp();
begin
  -- 1. Authentication
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  -- 2. Input validation
  v_trimmed_reason := btrim(coalesce(p_reason, ''));
  if char_length(v_trimmed_reason) < 3 then
    raise exception 'Cancellation reason must be at least 3 characters' using errcode = '22023';
  end if;
  if char_length(v_trimmed_reason) > 500 then
    raise exception 'Cancellation reason cannot exceed 500 characters' using errcode = '22023';
  end if;

  -- 3. Order lookup and ownership verification with row lock
  select * into v_order
  from public.orders
  where id = p_order_id and user_id = v_user_id
  for update;

  if not found then
    -- Verify whether the order exists under another user to avoid information leakage
    perform 1 from public.orders where id = p_order_id;
    if found then
      raise exception 'Unauthorized to access this order' using errcode = '42501';
    else
      raise exception 'Order not found' using errcode = '22023';
    end if;
  end if;

  -- 4. Idempotency: if already cancelled, return safe idempotent result
  if v_order.order_status = 'cancelled' then
    return jsonb_build_object(
      'status', 'ALREADY_CANCELLED',
      'order_id', v_order.id,
      'order_reference', v_order.order_reference,
      'order_status', 'cancelled',
      'cancellation_reason', v_order.cancellation_reason,
      'cancellation_actor', v_order.cancellation_actor,
      'stock_restored', false,
      'cancelled_at', v_order.cancelled_at
    );
  end if;

  -- 5. Immediate cancellation for placed or confirmed stages
  if v_order.order_status in ('placed', 'confirmed') then
    return orders_private.apply_order_cancellation(
      p_order_id => v_order.id,
      p_actor_type => 'customer',
      p_actor_id => v_user_id,
      p_reason => v_trimmed_reason
    );
  end if;

  -- 6. Packing stage: create / verify cancellation review request
  if v_order.order_status = 'packing' then
    -- Check if an active request is already pending or escalated
    select id into v_request_id
    from public.order_cancellation_requests
    where order_id = v_order.id and status in ('pending', 'escalated');

    if found then
      return jsonb_build_object(
        'status', 'CANCELLATION_REQUEST_ALREADY_PENDING',
        'order_id', v_order.id,
        'order_reference', v_order.order_reference,
        'order_status', 'packing',
        'request_id', v_request_id,
        'message', 'A cancellation review request is already pending for this order'
      );
    end if;

    -- Insert new cancellation request
    insert into public.order_cancellation_requests (
      order_id,
      user_id,
      reason,
      status,
      created_at,
      updated_at
    ) values (
      v_order.id,
      v_user_id,
      v_trimmed_reason,
      'pending',
      v_now,
      v_now
    ) returning id into v_request_id;

    -- Append audit event for cancellation request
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
      'packing',
      'cancellation_requested',
      'customer',
      v_user_id,
      v_trimmed_reason,
      v_now
    );

    return jsonb_build_object(
      'status', 'CANCELLATION_REQUESTED',
      'order_id', v_order.id,
      'order_reference', v_order.order_reference,
      'order_status', 'packing',
      'request_id', v_request_id,
      'request_status', 'pending',
      'reason', v_trimmed_reason,
      'created_at', v_now
    );
  end if;

  -- 7. Later stages: customer cancellation unavailable
  if v_order.order_status in ('ready_for_delivery', 'out_for_delivery') then
    raise exception 'Order is ready or out for delivery and cannot be cancelled by customer'
      using errcode = '22023';
  end if;

  if v_order.order_status = 'delivered' then
    raise exception 'Delivered order cannot be cancelled'
      using errcode = '22023';
  end if;

  raise exception 'Order in status % cannot be cancelled', v_order.order_status
    using errcode = '22023';
end;
$$;

revoke all on function orders_private.customer_cancel_order(uuid, text) from public, anon, authenticated;
grant execute on function orders_private.customer_cancel_order(uuid, text) to authenticated;


-- ----------------------------------------------------------------------------
-- 3. Private Helper: Seller / Admin Packing Cancellation Review
-- ----------------------------------------------------------------------------
create or replace function orders_private.review_cancellation_request(
  p_request_id uuid,
  p_decision text,
  p_review_notes text default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
  v_req public.order_cancellation_requests%rowtype;
  v_order public.orders%rowtype;
  v_decision text;
  v_actor_type text;
  v_now timestamptz := clock_timestamp();
  v_cancel_result jsonb;
begin
  -- 1. Authentication
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  -- 2. Validate decision
  v_decision := lower(btrim(coalesce(p_decision, '')));
  if v_decision not in ('approve', 'approved', 'reject', 'rejected', 'escalate', 'escalated') then
    raise exception 'Invalid review decision. Must be approve, reject, or escalate'
      using errcode = '22023';
  end if;

  -- 3. Lock request row
  select * into v_req
  from public.order_cancellation_requests
  where id = p_request_id
  for update;

  if not found then
    raise exception 'Cancellation request % not found', p_request_id using errcode = '22023';
  end if;

  -- 4. Lock order row
  select * into v_order
  from public.orders
  where id = v_req.order_id
  for update;

  if not found then
    raise exception 'Order % not found', v_req.order_id using errcode = '22023';
  end if;

  -- 5. Authorization: Caller must be admin or store staff for order's boutique
  if orders_private.is_admin() then
    v_actor_type := 'admin';
  elsif orders_private.is_store_staff(v_order.store_id) then
    v_actor_type := 'seller';
  else
    raise exception 'Unauthorized to review cancellation request' using errcode = '42501';
  end if;

  -- 6. Check if request is already decided
  if v_req.status in ('approved', 'rejected') then
    raise exception 'Cancellation request has already been decided (%)', v_req.status
      using errcode = '22023';
  end if;

  -- 7. Execute decision
  if v_decision in ('approve', 'approved') then
    -- Check order stage: cannot approve cancellation if order advanced to dispatch or delivery
    if v_order.order_status in ('ready_for_delivery', 'out_for_delivery', 'delivered') then
      raise exception 'Cannot approve cancellation for order in % stage', v_order.order_status
        using errcode = '22023';
    end if;

    -- Update cancellation request record
    update public.order_cancellation_requests
    set status = 'approved',
        review_notes = p_review_notes,
        reviewed_by = v_user_id,
        reviewed_at = v_now,
        updated_at = v_now
    where id = v_req.id;

    -- Apply cancellation to order
    v_cancel_result := orders_private.apply_order_cancellation(
      p_order_id => v_order.id,
      p_actor_type => v_actor_type,
      p_actor_id => v_user_id,
      p_reason => coalesce(p_review_notes, v_req.reason)
    );

    return jsonb_build_object(
      'status', 'APPROVED_AND_CANCELLED',
      'request_id', v_req.id,
      'order_id', v_order.id,
      'order_reference', v_order.order_reference,
      'order_status', 'cancelled',
      'stock_restored', (v_cancel_result->>'stock_restored')::boolean,
      'reviewed_by', v_user_id,
      'reviewer_role', v_actor_type,
      'reviewed_at', v_now
    );

  elsif v_decision in ('reject', 'rejected') then
    -- Update cancellation request record to rejected
    update public.order_cancellation_requests
    set status = 'rejected',
        review_notes = p_review_notes,
        reviewed_by = v_user_id,
        reviewed_at = v_now,
        updated_at = v_now
    where id = v_req.id;

    -- Order stays active in packing stage; record rejection audit event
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
      v_order.order_status,
      v_order.order_status,
      v_actor_type,
      v_user_id,
      coalesce(p_review_notes, 'Cancellation request rejected by ' || v_actor_type),
      v_now
    );

    return jsonb_build_object(
      'status', 'REJECTED',
      'request_id', v_req.id,
      'order_id', v_order.id,
      'order_reference', v_order.order_reference,
      'order_status', v_order.order_status,
      'request_status', 'rejected',
      'reviewed_by', v_user_id,
      'reviewer_role', v_actor_type,
      'reviewed_at', v_now
    );

  elsif v_decision in ('escalate', 'escalated') then
    -- Update cancellation request to escalated
    update public.order_cancellation_requests
    set status = 'escalated',
        review_notes = coalesce(p_review_notes, 'Escalated to admin for dispute resolution'),
        updated_at = v_now
    where id = v_req.id;

    -- Audit event for escalation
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
      v_order.order_status,
      v_order.order_status,
      v_actor_type,
      v_user_id,
      coalesce(p_review_notes, 'Cancellation request escalated to admin by ' || v_actor_type),
      v_now
    );

    return jsonb_build_object(
      'status', 'ESCALATED',
      'request_id', v_req.id,
      'order_id', v_order.id,
      'order_reference', v_order.order_reference,
      'order_status', v_order.order_status,
      'request_status', 'escalated',
      'escalated_by', v_user_id,
      'reviewer_role', v_actor_type,
      'escalated_at', v_now
    );
  end if;

end;
$$;

revoke all on function orders_private.review_cancellation_request(uuid, text, text) from public, anon, authenticated;
grant execute on function orders_private.review_cancellation_request(uuid, text, text) to authenticated;


-- ----------------------------------------------------------------------------
-- 4. Private Helper: Seller Direct Order Cancellation
-- ----------------------------------------------------------------------------
create or replace function orders_private.seller_cancel_order(
  p_order_id uuid,
  p_reason text
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
  v_order public.orders%rowtype;
  v_trimmed_reason text;
  v_actor_type text;
begin
  -- 1. Authentication
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  v_trimmed_reason := btrim(coalesce(p_reason, ''));
  if char_length(v_trimmed_reason) < 3 then
    raise exception 'Cancellation reason must be at least 3 characters' using errcode = '22023';
  end if;

  -- 2. Order lookup with lock
  select * into v_order
  from public.orders
  where id = p_order_id
  for update;

  if not found then
    raise exception 'Order not found' using errcode = '22023';
  end if;

  -- 3. Authorization check
  if orders_private.is_admin() then
    v_actor_type := 'admin';
  elsif orders_private.is_store_staff(v_order.store_id) then
    v_actor_type := 'seller';
  else
    raise exception 'Unauthorized to cancel this order' using errcode = '42501';
  end if;

  -- 4. Permitted stages for seller direct cancellation: placed, confirmed, packing
  if v_order.order_status in ('ready_for_delivery', 'out_for_delivery', 'delivered') then
    raise exception 'Order in % stage cannot be cancelled directly by seller', v_order.order_status
      using errcode = '22023';
  end if;

  -- 5. If an active review request was pending, mark it approved
  update public.order_cancellation_requests
  set status = 'approved',
      review_notes = v_trimmed_reason,
      reviewed_by = v_user_id,
      reviewed_at = clock_timestamp(),
      updated_at = clock_timestamp()
  where order_id = v_order.id and status in ('pending', 'escalated');

  -- 6. Apply cancellation
  return orders_private.apply_order_cancellation(
    p_order_id => v_order.id,
    p_actor_type => v_actor_type,
    p_actor_id => v_user_id,
    p_reason => v_trimmed_reason
  );
end;
$$;

revoke all on function orders_private.seller_cancel_order(uuid, text) from public, anon, authenticated;
grant execute on function orders_private.seller_cancel_order(uuid, text) to authenticated;


-- ----------------------------------------------------------------------------
-- 5. Public Security Invoker Wrappers
-- ----------------------------------------------------------------------------

-- Public Customer Cancellation API
create or replace function public.order_cancel(
  p_order_id uuid,
  p_reason text default 'Cancelled by customer'
) returns jsonb
language sql
security invoker
set search_path = ''
as $$
  select orders_private.customer_cancel_order(p_order_id, p_reason);
$$;

revoke all on function public.order_cancel(uuid, text) from public, anon, authenticated;
grant execute on function public.order_cancel(uuid, text) to authenticated;


-- Public Customer Cancellation Request API (explicit alias for packing stage)
create or replace function public.order_cancel_request(
  p_order_id uuid,
  p_reason text
) returns jsonb
language sql
security invoker
set search_path = ''
as $$
  select orders_private.customer_cancel_order(p_order_id, p_reason);
$$;

revoke all on function public.order_cancel_request(uuid, text) from public, anon, authenticated;
grant execute on function public.order_cancel_request(uuid, text) to authenticated;


-- Public Seller / Admin Cancellation Review API
create or replace function public.order_cancellation_review(
  p_request_id uuid,
  p_decision text,
  p_review_notes text default null
) returns jsonb
language sql
security invoker
set search_path = ''
as $$
  select orders_private.review_cancellation_request(p_request_id, p_decision, p_review_notes);
$$;

revoke all on function public.order_cancellation_review(uuid, text, text) from public, anon, authenticated;
grant execute on function public.order_cancellation_review(uuid, text, text) to authenticated;


-- Public Seller Direct Cancellation API
create or replace function public.order_cancel_by_seller(
  p_order_id uuid,
  p_reason text default 'Cancelled by seller'
) returns jsonb
language sql
security invoker
set search_path = ''
as $$
  select orders_private.seller_cancel_order(p_order_id, p_reason);
$$;

revoke all on function public.order_cancel_by_seller(uuid, text) from public, anon, authenticated;
grant execute on function public.order_cancel_by_seller(uuid, text) to authenticated;
