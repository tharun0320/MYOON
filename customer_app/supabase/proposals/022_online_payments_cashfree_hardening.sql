-- ============================================================================
-- MYOON Payments Phase P4A: Cashfree Readiness & Payment Backend Hardening (Proposal 022)
--
-- Additive hardening on top of Proposal 021:
-- 1. First-class Cashfree Payment Session ID support (flutter_cashfree_pg_sdk requirement).
-- 2. Strict refund limits: cumulative non-failed refunds cannot exceed captured payment amount.
-- 3. State transition hardening on reconcile_captured_payment (terminal failure protection).
-- 4. Provider order & session ID uniqueness constraints.
-- 5. Updated public.payment_attempt_get returning payment_session_id to client.
-- 6. Updated public.payment_attempt_create with Cashfree support as preferred gateway.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Extend Payment Attempts with Payment Session ID
-- ----------------------------------------------------------------------------
do $$
begin
  if not exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and table_name = 'payment_attempts'
      and column_name = 'payment_session_id'
  ) then
    alter table public.payment_attempts
      add column payment_session_id text;
  end if;
end $$;

-- Uniqueness constraint: payment_session_id unique per provider when populated
create unique index if not exists payment_attempts_provider_session_idx
  on public.payment_attempts(provider, payment_session_id)
  where payment_session_id is not null;

-- ----------------------------------------------------------------------------
-- 2. Enforce Refund Amount Limits (Protection against Over-Refunding)
-- ----------------------------------------------------------------------------
create or replace function orders_private.validate_refund_amount_limit()
returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_att public.payment_attempts%rowtype;
  v_total_refunded bigint;
begin
  -- Fetch payment attempt
  select * into v_att
  from public.payment_attempts
  where id = NEW.payment_attempt_id
  for share;

  if not found then
    raise exception 'Payment attempt % not found for refund', NEW.payment_attempt_id using errcode = '22023';
  end if;

  -- Calculate sum of existing non-failed refunds
  select coalesce(sum(amount_paise), 0) into v_total_refunded
  from public.payment_refunds
  where payment_attempt_id = NEW.payment_attempt_id
    and status in ('pending', 'processing', 'processed')
    and id <> coalesce(NEW.id, '00000000-0000-0000-0000-000000000000'::uuid);

  if (v_total_refunded + NEW.amount_paise) > v_att.amount_paise then
    raise exception 'Cumulative refund amount (% paise) exceeds captured payment amount (% paise)',
      (v_total_refunded + NEW.amount_paise), v_att.amount_paise using errcode = '22023';
  end if;

  return NEW;
end $$;

revoke all on function orders_private.validate_refund_amount_limit() from public, anon, authenticated;

drop trigger if exists payment_refunds_limit_check on public.payment_refunds;
create trigger payment_refunds_limit_check
  before insert or update on public.payment_refunds
  for each row execute function orders_private.validate_refund_amount_limit();

-- ----------------------------------------------------------------------------
-- 3. Backend Provider Order & Session Attachment RPC
-- ----------------------------------------------------------------------------
drop function if exists orders_private.payment_attempt_attach_provider(uuid, text, jsonb);
drop function if exists orders_private.payment_attempt_attach_provider(uuid, text, text, jsonb);

create or replace function orders_private.payment_attempt_attach_provider(
  p_attempt_id uuid,
  p_provider_order_id text,
  p_payment_session_id text default null,
  p_gateway_metadata jsonb default '{}'::jsonb
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_att public.payment_attempts%rowtype;
  v_session_id text;
begin
  if p_attempt_id is null or p_provider_order_id is null or length(btrim(p_provider_order_id)) = 0 then
    raise exception 'Attempt UUID and provider order ID required' using errcode = '22023';
  end if;

  select * into v_att from public.payment_attempts where id = p_attempt_id for update;
  if not found then
    raise exception 'Payment attempt not found' using errcode = '22023';
  end if;

  if v_att.status <> 'awaiting_provider_order' then
    raise exception 'Payment attempt not awaiting provider order (current: %)', v_att.status using errcode = '22023';
  end if;

  if v_att.reserved_until <= clock_timestamp() then
    update public.payment_attempts set status = 'expired', updated_at = clock_timestamp() where id = v_att.id;
    raise exception 'Reservation expired before provider attachment' using errcode = '22023';
  end if;

  if p_payment_session_id is not null and length(btrim(p_payment_session_id)) > 0 then
    v_session_id := btrim(p_payment_session_id);
  else
    v_session_id := null;
  end if;

  update public.payment_attempts
  set provider_order_id = btrim(p_provider_order_id),
      payment_session_id = v_session_id,
      status = 'pending_customer_action',
      instrument_details = coalesce(p_gateway_metadata, '{}'::jsonb),
      updated_at = clock_timestamp()
  where id = v_att.id;

  insert into orders_private.payment_audit_events (
    attempt_id, from_status, to_status, actor_type, notes, event_data
  ) values (
    v_att.id, 'awaiting_provider_order', 'pending_customer_action', 'system',
    'Provider order ID attached', jsonb_build_object(
      'provider_order_id', btrim(p_provider_order_id),
      'payment_session_id', v_session_id
    )
  );

  return jsonb_build_object(
    'status', 'PENDING_CUSTOMER_ACTION',
    'attempt_id', v_att.id,
    'provider', v_att.provider,
    'provider_order_id', btrim(p_provider_order_id),
    'payment_session_id', v_session_id,
    'amount_paise', v_att.amount_paise,
    'currency', v_att.currency,
    'reserved_until', v_att.reserved_until
  );
end $$;

revoke all on function orders_private.payment_attempt_attach_provider(uuid, text, text, jsonb) from public, anon, authenticated;

-- Backwards-compatible 3-argument overload for existing tests/callers
create or replace function orders_private.payment_attempt_attach_provider(
  p_attempt_id uuid,
  p_provider_order_id text,
  p_gateway_metadata jsonb
) returns jsonb
language sql security definer set search_path = '' as $$
  select orders_private.payment_attempt_attach_provider(p_attempt_id, p_provider_order_id, null, p_gateway_metadata);
$$;

revoke all on function orders_private.payment_attempt_attach_provider(uuid, text, jsonb) from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 4. Customer Read-Only Inspection RPC (Exposing payment_session_id)
-- ----------------------------------------------------------------------------
create or replace function public.payment_attempt_get(p_attempt_id uuid)
returns jsonb
language plpgsql stable security invoker set search_path = '' as $$
declare
  u uuid := auth.uid();
  r record;
begin
  if u is null then raise exception 'Sign in required' using errcode = '42501'; end if;
  if p_attempt_id is null then raise exception 'Payment attempt UUID required' using errcode = '22023'; end if;

  select pa.*, o.order_reference
  into r
  from public.payment_attempts pa
  left join public.orders o on o.id = pa.order_id
  where pa.id = p_attempt_id and pa.user_id = u;

  if not found then
    raise exception 'Payment attempt not found' using errcode = '22023';
  end if;

  return jsonb_build_object(
    'attempt_id', r.id,
    'status', r.status,
    'provider', r.provider,
    'provider_order_id', r.provider_order_id,
    'payment_session_id', r.payment_session_id,
    'amount_paise', r.amount_paise,
    'currency', r.currency,
    'reserved_until', r.reserved_until,
    'order_id', r.order_id,
    'order_reference', r.order_reference,
    'payment_instrument', r.payment_instrument,
    'instrument_details', r.instrument_details,
    'failure_reason', r.failure_reason,
    'created_at', r.created_at
  );
end $$;

revoke all on function public.payment_attempt_get(uuid) from public, anon;
grant execute on function public.payment_attempt_get(uuid) to authenticated;

-- ----------------------------------------------------------------------------
-- 5. Updated Payment Attempt Creation (Cashfree as Preferred Gateway)
-- ----------------------------------------------------------------------------
create or replace function public.payment_attempt_create(
  p_quote_id uuid,
  p_request_id uuid,
  p_provider text default 'cashfree'
) returns jsonb
language sql security invoker set search_path = '' as $$
  select orders_private.create_payment_attempt(p_quote_id, p_request_id, p_provider);
$$;

revoke all on function public.payment_attempt_create(uuid, uuid, text) from public, anon;
grant execute on function public.payment_attempt_create(uuid, uuid, text) to authenticated;

-- ----------------------------------------------------------------------------
-- 6. Hardened Payment Reconciliation (Terminal States & Concurrency Guards)
-- ----------------------------------------------------------------------------
create or replace function orders_private.reconcile_captured_payment(
  p_provider text,
  p_provider_order_id text,
  p_provider_payment_id text,
  p_amount_paise bigint,
  p_payment_instrument text default 'upi',
  p_instrument_details jsonb default '{}'::jsonb
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_att public.payment_attempts%rowtype;
  v_ord public.orders%rowtype;
  q public.checkout_quotes%rowtype;
  s public.stores%rowtype;
  a public.customer_addresses%rowtype;
  x record;
  stock integer;
  active_reserved integer;
  v_res_count integer := 0;
  v_stock_available boolean := true;
  oid uuid := gen_random_uuid();
  v_delivery_fee bigint;
  v_commission bigint;
  v_net_boutique bigint;
begin
  if p_provider is null or p_provider_order_id is null or p_provider_payment_id is null or p_amount_paise is null then
    raise exception 'Provider, provider_order_id, payment_id and amount required' using errcode = '22023';
  end if;

  -- Lock tables in consistent order
  lock table public.offer_variant_stock, public.product_offers,
             orders_private.stock_reservations, public.orders in share row exclusive mode;

  -- Lock the payment attempt
  select * into v_att from public.payment_attempts
  where provider = p_provider and provider_order_id = btrim(p_provider_order_id)
  for update;

  if not found then
    raise exception 'Payment attempt not found for provider % and order %', p_provider, p_provider_order_id using errcode = '22023';
  end if;

  -- Idempotency check 1: if order already created, return existing details safely
  if v_att.status = 'order_created' and v_att.order_id is not null then
    select * into v_ord from public.orders where id = v_att.order_id;
    return jsonb_build_object(
      'status', 'ALREADY_ORDER_CREATED',
      'order_id', v_ord.id,
      'order_reference', v_ord.order_reference,
      'total_payable_paise', v_ord.total_payable_paise,
      'payment_method', 'online_' || coalesce(v_att.payment_instrument, 'generic'),
      'idempotent_replay', true
    );
  end if;

  -- Idempotency check 2: if already failed due to stock exhaustion, return safe idempotent replay
  if v_att.status = 'reconciliation_failed' then
    return jsonb_build_object(
      'status', 'ALREADY_RECONCILIATION_FAILED',
      'attempt_id', v_att.id,
      'amount_paise', v_att.amount_paise,
      'reason', coalesce(v_att.failure_reason, 'INVENTORY_UNAVAILABLE_AFTER_PAYMENT'),
      'refund_enqueued', true,
      'idempotent_replay', true
    );
  end if;

  -- Rejection of terminal manual review / failed states
  if v_att.status in ('failed', 'cancelled', 'manual_review_required') then
    raise exception 'Cannot reconcile payment in terminal status %', v_att.status using errcode = '22023';
  end if;

  -- Reject conflicting amounts: transition to manual_review_required and auto-enqueue refund
  if v_att.amount_paise <> p_amount_paise then
    update public.payment_attempts
    set status = 'manual_review_required',
        failure_reason = 'PAYMENT_AMOUNT_MISMATCH',
        updated_at = clock_timestamp()
    where id = v_att.id;

    insert into public.payment_refunds (
      payment_attempt_id, order_id, user_id, amount_paise, reason, status
    ) values (
      v_att.id, null, v_att.user_id, p_amount_paise, 'PAYMENT_AMOUNT_MISMATCH', 'pending'
    );

    insert into orders_private.payment_audit_events (
      attempt_id, from_status, to_status, actor_type, notes, event_data
    ) values (
      v_att.id, v_att.status, 'manual_review_required', 'webhook',
      'Amount mismatch: expected ' || v_att.amount_paise || ', got ' || p_amount_paise,
      jsonb_build_object('expected_paise', v_att.amount_paise, 'captured_paise', p_amount_paise)
    );

    return jsonb_build_object(
      'status', 'AMOUNT_MISMATCH_MANUAL_REVIEW',
      'attempt_id', v_att.id,
      'expected_amount_paise', v_att.amount_paise,
      'received_amount_paise', p_amount_paise,
      'refund_enqueued', true
    );
  end if;

  -- Fetch quote
  select * into q from public.checkout_quotes where id = v_att.quote_id for update;
  if not found then
    raise exception 'Quote not found' using errcode = '22023';
  end if;

  select * into s from public.stores where id = q.store_id;
  select * into a from public.customer_addresses where id = q.address_id;

  -- Inspect reservation state
  select count(*) into v_res_count
  from orders_private.stock_reservations
  where attempt_id = v_att.id
    and not released
    and not committed
    and expires_at > clock_timestamp();

  -- If reservation expired or released, verify if stock is still available to fulfill
  if v_res_count = 0 or v_att.reserved_until <= clock_timestamp() then
    for x in select * from public.checkout_quote_lines where quote_id = q.id order by offer_id, variant_id nulls first, id loop
      if x.variant_id is null then
        select stock_quantity into stock from public.product_offers where id = x.offer_id and product_id = x.product_id and store_id = q.store_id for update;
      else
        select stock_quantity into stock from public.offer_variant_stock where offer_id = x.offer_id and product_id = x.product_id and variant_id = x.variant_id for update;
      end if;

      active_reserved := orders_private.get_active_reserved_quantity(x.offer_id, x.variant_id);
      if stock is null or (stock - active_reserved) < x.quantity then
        v_stock_available := false;
        exit;
      end if;
    end loop;

    -- FAILSAFE COMPENSATION PATH: Stock exhausted post-expiry
    if not v_stock_available then
      update public.payment_attempts
      set status = 'reconciliation_failed',
          failure_reason = 'INVENTORY_UNAVAILABLE_AFTER_PAYMENT',
          updated_at = clock_timestamp()
      where id = v_att.id;

      -- Enqueue automated refund
      insert into public.payment_refunds (
        payment_attempt_id, order_id, user_id, amount_paise, reason, status
      ) values (
        v_att.id, null, v_att.user_id, p_amount_paise, 'INVENTORY_UNAVAILABLE_AFTER_PAYMENT', 'pending'
      );

      insert into orders_private.payment_audit_events (
        attempt_id, from_status, to_status, actor_type, notes
      ) values (
        v_att.id, v_att.status, 'reconciliation_failed', 'system',
        'Stock lost after reservation TTL expired. Compensating refund enqueued.'
      );

      return jsonb_build_object(
        'status', 'REFUND_ENQUEUED_OUT_OF_STOCK',
        'attempt_id', v_att.id,
        'amount_paise', p_amount_paise,
        'reason', 'INVENTORY_UNAVAILABLE_AFTER_PAYMENT'
      );
    end if;
  end if;

  -- Commit stock deduction
  for x in select * from public.checkout_quote_lines where quote_id = q.id order by offer_id, variant_id nulls first, id loop
    if x.variant_id is null then
      update public.product_offers
      set stock_quantity = stock_quantity - x.quantity,
          in_stock = (stock_quantity - x.quantity > 0)
      where id = x.offer_id and stock_quantity >= x.quantity;
    else
      update public.offer_variant_stock
      set stock_quantity = stock_quantity - x.quantity,
          in_stock = (stock_quantity - x.quantity > 0)
      where offer_id = x.offer_id and variant_id = x.variant_id and stock_quantity >= x.quantity;

      update public.product_offers
      set in_stock = (select coalesce(sum(stock_quantity), 0) > 0 from public.offer_variant_stock where offer_id = x.offer_id)
      where id = x.offer_id;
    end if;
    if not found then
      raise exception 'Stock decrement failed' using errcode = '40001';
    end if;
  end loop;

  -- Mark reservation committed
  update orders_private.stock_reservations
  set committed = true, released = false
  where attempt_id = v_att.id;

  -- Create public.orders row
  insert into public.orders (
    id, order_reference, user_id, store_id, quote_id, request_id,
    order_status, fulfillment_method,
    store_name, store_address, recipient_name, contact_mobile,
    address_line1, address_line2, city, state, postal_code,
    currency, subtotal_paise, delivery_fee_paise, tax_paise,
    cgst_paise, sgst_paise, igst_paise, is_interstate, total_payable_paise,
    stock_allocated, stock_restored, placed_at
  ) values (
    oid,
    'MY-' || to_char(clock_timestamp(), 'YYYYMMDD') || '-' || upper(substr(replace(oid::text, '-', ''), 1, 8)),
    v_att.user_id, q.store_id, q.id, v_att.request_id,
    'placed', 'home_delivery',
    s.name, s.address, a.recipient_name, a.contact_mobile,
    a.line1, a.line2, a.city, a.state, a.postal_code,
    'INR', q.subtotal_paise, q.delivery_fee_paise,
    q.tax_included_in_subtotal_paise + q.added_goods_tax_paise + q.delivery_tax_paise,
    q.cgst_paise + q.delivery_cgst_paise,
    q.sgst_paise + q.delivery_sgst_paise,
    q.igst_paise + q.delivery_igst_paise,
    q.is_interstate, q.total_payable_paise,
    true, false, clock_timestamp()
  );

  -- Creation receipt
  insert into orders_private.creation_receipts (
    order_id, quote_snapshot, line_snapshots, delivery_policy_snapshot, tax_profile_snapshot
  ) select
    oid, to_jsonb(q),
    coalesce((select jsonb_agg(to_jsonb(l) order by offer_id, variant_id nulls first, id) from public.checkout_quote_lines l where quote_id = q.id), '[]'::jsonb),
    (select to_jsonb(p) from public.store_delivery_policies p where id = q.policy_id),
    (select to_jsonb(t) from public.store_tax_profiles t where id = q.tax_profile_id);

  -- Order items
  for x in select l.*, p.name, p.image_url, v.size_label, v.color_name
           from public.checkout_quote_lines l
           join public.products p on p.id = l.product_id
           left join public.product_variants v on v.id = l.variant_id
           where quote_id = q.id order by offer_id, variant_id nulls first, l.id loop
    insert into public.order_items (
      order_id, product_id, variant_id, offer_id, product_name,
      variant_size, variant_color, image_url, hsn_code, quantity,
      unit_price_paise, line_total_paise, tax_paise, cgst_paise, sgst_paise, igst_paise
    ) values (
      oid, x.product_id, x.variant_id, x.offer_id, x.name,
      x.size_label, x.color_name, x.image_url, x.hsn_code, x.quantity,
      x.unit_price_paise, x.line_total_paise, x.tax_paise, x.cgst_paise, x.sgst_paise, x.igst_paise
    );
  end loop;

  -- Insert order_payments in collected state
  insert into public.order_payments (
    order_id, payment_method, payment_status, amount_paise,
    collected_at, payment_attempt_id, collection_notes
  ) values (
    oid,
    'online_' || coalesce(p_payment_instrument, 'upi'),
    'collected',
    v_att.amount_paise,
    clock_timestamp(),
    v_att.id,
    'Verified online payment via ' || p_provider || ' (' || p_provider_payment_id || ')'
  );

  -- Status event
  insert into public.order_status_events (
    order_id, to_status, actor_type, actor_id, notes
  ) values (
    oid, 'placed', 'system', v_att.user_id, 'Order created via verified online payment'
  );

  -- Store settlement calculation (Marketplace Compatibility)
  v_delivery_fee := q.delivery_fee_paise;
  v_commission := round(q.subtotal_paise * 0.10)::bigint; -- standard 10% platform commission
  v_net_boutique := q.total_payable_paise - v_delivery_fee - v_commission;
  if v_net_boutique < 0 then v_net_boutique := 0; end if;

  insert into orders_private.store_settlements (
    order_id, store_id, gross_order_paise, delivery_fee_paise,
    platform_commission_paise, net_boutique_payout_paise, settlement_status
  ) values (
    oid, q.store_id, q.total_payable_paise, v_delivery_fee,
    v_commission, v_net_boutique, 'unsettled'
  );

  -- Invalidate quote & clear cart
  update public.checkout_quotes
  set superseded_at = clock_timestamp(), reason_code = 'ORDER_CREATED'
  where id = q.id;

  delete from public.cart_lines
  where user_id = v_att.user_id
    and cart_id in (select id from public.customer_carts where user_id = v_att.user_id and store_id = q.store_id);

  delete from public.customer_carts
  where user_id = v_att.user_id and store_id = q.store_id;

  -- Update payment attempt to order_created
  update public.payment_attempts
  set status = 'order_created',
      order_id = oid,
      provider_payment_id = btrim(p_provider_payment_id),
      payment_instrument = p_payment_instrument,
      instrument_details = coalesce(p_instrument_details, '{}'::jsonb),
      updated_at = clock_timestamp()
  where id = v_att.id;

  insert into orders_private.payment_audit_events (
    attempt_id, from_status, to_status, actor_type, notes
  ) values (
    v_att.id, v_att.status, 'order_created', 'webhook', 'Payment reconciled and order created successfully'
  );

  return jsonb_build_object(
    'status', 'ORDER_CREATED',
    'order_id', oid,
    'order_reference', (select order_reference from public.orders where id = oid),
    'total_payable_paise', v_att.amount_paise,
    'payment_method', 'online_' || coalesce(p_payment_instrument, 'upi'),
    'idempotent_replay', false
  );
end $$;

revoke all on function orders_private.reconcile_captured_payment(text, text, text, bigint, text, jsonb) from public, anon, authenticated;
