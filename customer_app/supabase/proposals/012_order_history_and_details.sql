-- ============================================================================
-- MYOON Orders Stage 3: Order History & Details Backend (Proposal 012)
-- 
-- Architecture Conformance:
-- - Read-only APIs for customer order history and order details.
-- - Public SECURITY INVOKER wrappers calling narrow SECURITY DEFINER functions in orders_private.
-- - Strict identity from auth.uid(); zero cross-customer data leakage.
-- - Projections include store identity, items, variants, immutable prices/taxes,
--   chronological status events, COD payment status, and delivery address snapshot.
-- - Delivery partner contact info is protected: exposed ONLY during active delivery
--   (ready_for_delivery / out_for_delivery) when an assignment is confirmed.
-- - Deterministic sorting (placed_at DESC, id DESC) and pagination (limit, offset).
-- - Zero write locks (no FOR UPDATE or lock table) ensuring concurrent reader throughput.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Helper: Single Order Formatter
-- ----------------------------------------------------------------------------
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
         and da.partner_id is not null then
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

revoke all on function orders_private.format_order(public.orders) from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 2. Private Logic: Orders List Owned
-- ----------------------------------------------------------------------------
create or replace function orders_private.orders_list_owned(
  p_limit integer default 20,
  p_offset integer default 0
) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_user uuid := auth.uid();
  v_limit integer;
  v_offset integer;
  v_total_count integer;
  v_orders jsonb;
begin
  if v_user is null then
    raise exception 'Sign in required' using errcode = '42501';
  end if;

  v_limit := least(greatest(coalesce(p_limit, 20), 1), 100);
  v_offset := greatest(coalesce(p_offset, 0), 0);

  select count(*) into v_total_count
  from public.orders
  where user_id = v_user;

  select coalesce(jsonb_agg(
    orders_private.format_order(o)
  ), '[]'::jsonb) into v_orders
  from (
    select * from public.orders
    where user_id = v_user
    order by placed_at desc, id desc
    limit v_limit offset v_offset
  ) o;

  return jsonb_build_object(
    'orders', v_orders,
    'pagination', jsonb_build_object(
      'limit', v_limit,
      'offset', v_offset,
      'total_count', v_total_count
    )
  );
end;
$$;

revoke all on function orders_private.orders_list_owned(integer, integer) from public, anon, authenticated;
grant execute on function orders_private.orders_list_owned(integer, integer) to authenticated;

-- ----------------------------------------------------------------------------
-- 3. Private Logic: Order Details Owned
-- ----------------------------------------------------------------------------
create or replace function orders_private.order_details_owned(
  p_order_id uuid
) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_user uuid := auth.uid();
  v_order public.orders%rowtype;
begin
  if v_user is null then
    raise exception 'Sign in required' using errcode = '42501';
  end if;

  if p_order_id is null then
    return jsonb_build_object('order', null);
  end if;

  select * into v_order
  from public.orders
  where id = p_order_id
    and (
      user_id = v_user
      or orders_private.is_store_staff(store_id)
      or orders_private.is_admin()
    );

  if not found then
    return jsonb_build_object('order', null);
  end if;

  return jsonb_build_object('order', orders_private.format_order(v_order));
end;
$$;

revoke all on function orders_private.order_details_owned(uuid) from public, anon, authenticated;
grant execute on function orders_private.order_details_owned(uuid) to authenticated;

-- ----------------------------------------------------------------------------
-- 4. Public Invoker Wrappers
-- ----------------------------------------------------------------------------
create or replace function public.orders_list(
  p_limit integer default 20,
  p_offset integer default 0
) returns jsonb language sql stable security invoker set search_path = '' as $$
  select orders_private.orders_list_owned(p_limit, p_offset);
$$;

revoke all on function public.orders_list(integer, integer) from public, anon, authenticated;
grant execute on function public.orders_list(integer, integer) to authenticated;

create or replace function public.order_details(
  p_order_id uuid
) returns jsonb language sql stable security invoker set search_path = '' as $$
  select orders_private.order_details_owned(p_order_id);
$$;

revoke all on function public.order_details(uuid) from public, anon, authenticated;
grant execute on function public.order_details(uuid) to authenticated;
