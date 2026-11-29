-- ============================================================================
-- MYOON Payments Phase P2: Online Payments Foundation (Proposal 021)
--
-- Architecture Conformance:
-- - Server-authoritative online payment lifecycle: initiated -> awaiting_provider_order
--   -> pending_customer_action -> authorized/captured -> order_created.
-- - Nullable initial provider_order_id on payment_attempts.
-- - Bounded stock reservations with 12-minute TTL preventing overselling.
-- - Both COD and online checkout respect active reservations.
-- - Atomic reconciliation from webhook or provider verification.
-- - Failsafe compensation path: if payment captured after TTL and stock exhausted,
--   auto-enqueue refund without creating unfulfillable order.
-- - Append-only verified webhook inbox with (provider, event_id) deduplication.
-- - Immutable refund ledger and audit trail.
-- - Marketplace boutique settlement ledger foundation.
-- - RLS enabled on all user-facing tables.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Extend Order Payments Constraints & Schema
-- ----------------------------------------------------------------------------
do $$
begin
  -- Relax payment_method check constraint to support online methods
  alter table public.order_payments
    drop constraint if exists order_payments_payment_method_check;

  alter table public.order_payments
    add constraint order_payments_payment_method_check check (
      payment_method in (
        'cash_on_delivery',
        'online_upi',
        'online_card',
        'online_netbanking',
        'online_wallet',
        'online_generic'
      )
    );

  -- Relax payment_status check constraint to support refund lifecycles
  alter table public.order_payments
    drop constraint if exists order_payments_payment_status_check;

  alter table public.order_payments
    add constraint order_payments_payment_status_check check (
      payment_status in (
        'pending_collection',
        'collected',
        'voided',
        'reconciled',
        'refund_pending',
        'refunded'
      )
    );
end $$;

-- ----------------------------------------------------------------------------
-- 2. Payment Attempts Table
-- ----------------------------------------------------------------------------
create table if not exists public.payment_attempts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id),
  quote_id uuid not null references public.checkout_quotes(id),
  store_id text not null references public.stores(id),
  request_id uuid not null unique,

  -- Provider Attributes (provider_order_id nullable until gateway response)
  provider text not null check (provider in ('razorpay', 'cashfree', 'mock_gateway')),
  provider_order_id text,
  provider_payment_id text,
  provider_signature text,

  -- Financial Ledger (immutable INR snapshot)
  amount_paise bigint not null check (amount_paise > 0),
  currency text not null default 'INR' check (currency = 'INR'),

  -- Verified Lifecycle States
  status text not null default 'initiated' check (
    status in (
      'initiated',
      'awaiting_provider_order',
      'pending_customer_action',
      'authorized',
      'captured',
      'reconciliation_pending',
      'order_created',
      'failed',
      'expired',
      'refund_required',
      'refund_processing',
      'refunded',
      'manual_review_required',
      'reconciliation_failed'
    )
  ),

  -- Payment Instrument Details (populated on capture, e.g. masked VPA or card last4)
  payment_instrument text check (
    payment_instrument is null or payment_instrument in ('upi', 'card', 'netbanking', 'wallet', 'generic_online')
  ),
  instrument_details jsonb not null default '{}'::jsonb,

  -- Reservation and Quote Snapshot
  reserved_until timestamptz not null,
  quote_snapshot jsonb not null,
  order_id uuid references public.orders(id),
  failure_reason text,

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Partial unique index: provider_order_id unique per provider when populated
create unique index if not exists payment_attempts_provider_order_idx
  on public.payment_attempts(provider, provider_order_id)
  where provider_order_id is not null;

create index if not exists payment_attempts_user_created_idx
  on public.payment_attempts(user_id, created_at desc);

create index if not exists payment_attempts_quote_idx
  on public.payment_attempts(quote_id);

-- Attach foreign key on order_payments to payment_attempts
do $$
begin
  if not exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and table_name = 'order_payments'
      and column_name = 'payment_attempt_id'
  ) then
    alter table public.order_payments
      add column payment_attempt_id uuid references public.payment_attempts(id);
  end if;
end $$;

-- ----------------------------------------------------------------------------
-- 3. Bounded Stock Reservations Table
-- ----------------------------------------------------------------------------
create table if not exists orders_private.stock_reservations (
  id uuid primary key default gen_random_uuid(),
  attempt_id uuid not null references public.payment_attempts(id) on delete cascade,
  offer_id text not null references public.product_offers(id),
  variant_id text references public.product_variants(id),
  quantity integer not null check (quantity > 0),
  expires_at timestamptz not null,
  released boolean not null default false,
  committed boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists stock_reservations_active_idx
  on orders_private.stock_reservations(offer_id, variant_id)
  where not released and not committed;

create index if not exists stock_reservations_expires_idx
  on orders_private.stock_reservations(expires_at)
  where not released and not committed;

-- ----------------------------------------------------------------------------
-- 4. Append-Only Webhook Inbox
-- ----------------------------------------------------------------------------
create table if not exists orders_private.payment_webhooks (
  id uuid primary key default gen_random_uuid(),
  provider text not null check (provider in ('razorpay', 'cashfree', 'mock_gateway')),
  event_id text not null check (length(btrim(event_id)) > 0),
  event_type text not null check (length(btrim(event_type)) > 0),
  payload jsonb not null,
  signature_verified boolean not null default false,
  processed boolean not null default false,
  processing_error text,
  received_at timestamptz not null default now(),
  processed_at timestamptz,
  constraint payment_webhooks_unique_event unique (provider, event_id)
);

create index if not exists payment_webhooks_unprocessed_idx
  on orders_private.payment_webhooks(received_at)
  where not processed;

-- ----------------------------------------------------------------------------
-- 5. Payment Refunds Table
-- ----------------------------------------------------------------------------
create table if not exists public.payment_refunds (
  id uuid primary key default gen_random_uuid(),
  payment_attempt_id uuid not null references public.payment_attempts(id),
  order_id uuid references public.orders(id),
  user_id uuid not null references auth.users(id),
  provider_refund_id text unique,
  amount_paise bigint not null check (amount_paise > 0),
  reason text not null check (char_length(btrim(reason)) >= 3),
  status text not null default 'pending' check (
    status in ('pending', 'processing', 'processed', 'failed')
  ),
  gateway_response jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists payment_refunds_attempt_idx
  on public.payment_refunds(payment_attempt_id);

create index if not exists payment_refunds_user_idx
  on public.payment_refunds(user_id, created_at desc);

-- ----------------------------------------------------------------------------
-- 6. Store Settlements Table (Marketplace Compatibility)
-- ----------------------------------------------------------------------------
create table if not exists orders_private.store_settlements (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.orders(id),
  store_id text not null references public.stores(id),
  gross_order_paise bigint not null check (gross_order_paise >= 0),
  delivery_fee_paise bigint not null default 0 check (delivery_fee_paise >= 0),
  platform_commission_paise bigint not null default 0 check (platform_commission_paise >= 0),
  net_boutique_payout_paise bigint not null check (net_boutique_payout_paise >= 0),
  settlement_status text not null default 'unsettled' check (
    settlement_status in ('unsettled', 'queued_for_transfer', 'transferred', 'clawed_back', 'disputed')
  ),
  gateway_transfer_id text,
  transferred_at timestamptz,
  created_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- 7. Payment Audit Events Table (Append-Only)
-- ----------------------------------------------------------------------------
create table if not exists orders_private.payment_audit_events (
  id uuid primary key default gen_random_uuid(),
  attempt_id uuid not null references public.payment_attempts(id) on delete cascade,
  from_status text,
  to_status text not null,
  actor_type text not null check (actor_type in ('customer', 'system', 'webhook', 'admin')),
  actor_id uuid references auth.users(id),
  notes text,
  event_data jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists payment_audit_attempt_idx
  on orders_private.payment_audit_events(attempt_id, created_at asc);

drop trigger if exists payment_audit_immutable on orders_private.payment_audit_events;
create trigger payment_audit_immutable
  before update or delete on orders_private.payment_audit_events
  for each row execute function orders_private.prevent_audit_tampering();

-- ----------------------------------------------------------------------------
-- 8. Row Level Security Policies
-- ----------------------------------------------------------------------------
alter table public.payment_attempts enable row level security;
alter table orders_private.stock_reservations enable row level security;
alter table orders_private.payment_webhooks enable row level security;
alter table public.payment_refunds enable row level security;
alter table orders_private.store_settlements enable row level security;
alter table orders_private.payment_audit_events enable row level security;

-- Customer can select own payment attempts
drop policy if exists payment_attempts_select_own on public.payment_attempts;
create policy payment_attempts_select_own on public.payment_attempts
  for select using (auth.uid() = user_id);

-- Customer can select own refunds
drop policy if exists payment_refunds_select_own on public.payment_refunds;
create policy payment_refunds_select_own on public.payment_refunds
  for select using (auth.uid() = user_id);

-- Revoke direct mutations from client roles
revoke insert, update, delete on public.payment_attempts from public, anon, authenticated;
revoke insert, update, delete on public.payment_refunds from public, anon, authenticated;
revoke all on schema orders_private from public, anon;
revoke all on orders_private.stock_reservations from public, anon, authenticated;
revoke all on orders_private.payment_webhooks from public, anon, authenticated;
revoke all on orders_private.store_settlements from public, anon, authenticated;
revoke all on orders_private.payment_audit_events from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 9. Active Reservation & Expiry Helpers
-- ----------------------------------------------------------------------------
create or replace function orders_private.get_active_reserved_quantity(
  p_offer_id text,
  p_variant_id text
) returns integer
language sql stable security definer set search_path = '' as $$
  select coalesce(sum(quantity), 0)::integer
  from orders_private.stock_reservations
  where offer_id = p_offer_id
    and variant_id is not distinct from p_variant_id
    and not released
    and not committed
    and expires_at > clock_timestamp();
$$;

revoke all on function orders_private.get_active_reserved_quantity(text, text) from public, anon, authenticated;

create or replace function orders_private.release_expired_reservations()
returns integer
language plpgsql security definer set search_path = '' as $$
declare
  v_count integer := 0;
  v_att record;
begin
  -- Mark uncommitted expired reservations as released
  with exp as (
    update orders_private.stock_reservations
    set released = true
    where not released
      and not committed
      and expires_at <= clock_timestamp()
    returning attempt_id
  )
  select count(*) into v_count from exp;

  -- Update associated payment attempts that timed out
  for v_att in
    select id, status from public.payment_attempts
    where status in ('initiated', 'awaiting_provider_order', 'pending_customer_action')
      and reserved_until <= clock_timestamp()
    for update
  loop
    update public.payment_attempts
    set status = 'expired',
        updated_at = clock_timestamp()
    where id = v_att.id;

    insert into orders_private.payment_audit_events(
      attempt_id, from_status, to_status, actor_type, notes
    ) values (
      v_att.id, v_att.status, 'expired', 'system', 'Reservation TTL expired'
    );
  end loop;

  return v_count;
end $$;

revoke all on function orders_private.release_expired_reservations() from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 10. Payment Attempt Creation RPC
-- ----------------------------------------------------------------------------
create or replace function orders_private.create_payment_attempt(
  p_quote_id uuid,
  p_request_id uuid,
  p_provider text default 'razorpay'
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  u uuid := auth.uid();
  q public.checkout_quotes%rowtype;
  existing public.payment_attempts%rowtype;
  a public.customer_addresses%rowtype;
  x record;
  stock integer;
  active_reserved integer;
  checked jsonb;
  fresh jsonb;
  n integer := 0;
  v_attempt_id uuid := gen_random_uuid();
  v_reserved_until timestamptz := clock_timestamp() + interval '12 minutes';
begin
  if u is null then
    raise exception 'Sign in required' using errcode = '42501';
  end if;
  if p_request_id is null or p_quote_id is null then
    raise exception 'Quote and request UUID required' using errcode = '22023';
  end if;
  if p_provider is null or p_provider not in ('razorpay', 'cashfree', 'mock_gateway') then
    raise exception 'Supported payment provider required' using errcode = '22023';
  end if;

  -- Lock tables in consistent order to prevent deadlocks
  lock table public.hsn_rate_rules, public.offer_variant_stock, public.product_offers,
             public.product_tax_classifications, public.product_variants, public.products,
             public.store_delivery_policies, public.store_delivery_zones, public.store_serviceable_pincodes,
             public.store_tax_profiles, public.stores, orders_private.stock_reservations in share row exclusive mode;

  u := checkout_private.lock_owner();

  -- Idempotency check: request_id uniqueness per user
  select * into existing from public.payment_attempts where request_id = p_request_id;
  if found then
    if existing.user_id <> u then
      raise exception 'Request UUID already bound to another user' using errcode = '42501';
    end if;
    if existing.quote_id <> p_quote_id then
      raise exception 'Request UUID already bound to a different quote' using errcode = '22023';
    end if;
    return jsonb_build_object(
      'status', existing.status,
      'attempt_id', existing.id,
      'provider', existing.provider,
      'provider_order_id', existing.provider_order_id,
      'amount_paise', existing.amount_paise,
      'currency', existing.currency,
      'reserved_until', existing.reserved_until,
      'idempotent_replay', true
    );
  end if;

  -- Lock and validate quote
  select * into q from public.checkout_quotes where id = p_quote_id and user_id = u for update;
  if not found then
    raise exception 'Quote unavailable' using errcode = '42501';
  end if;
  if exists (select 1 from public.orders where quote_id = q.id) then
    raise exception 'Quote already consumed' using errcode = '22023';
  end if;
  if q.status <> 'READY' or q.superseded_at is not null or q.expires_at <= clock_timestamp() then
    raise exception 'Quote not current and READY' using errcode = '22023';
  end if;

  -- Reject duplicate active attempt for the same quote
  if exists (
    select 1 from public.payment_attempts
    where quote_id = q.id
      and status in ('initiated', 'awaiting_provider_order', 'pending_customer_action')
      and reserved_until > clock_timestamp()
  ) then
    raise exception 'An active payment attempt already exists for this quote' using errcode = '22023';
  end if;

  -- Validate address
  select * into a from public.customer_addresses where id = q.address_id and user_id = u for share;
  if not found then
    raise exception 'Address unavailable' using errcode = '42501';
  end if;

  -- Lock cart
  perform 1 from public.customer_carts where user_id = u and store_id = q.store_id order by id for update;
  perform 1 from public.cart_lines where user_id = u and cart_id in
    (select id from public.customer_carts where user_id = u and store_id = q.store_id) order by id for update;

  checked := checkout_private.status_owned(q.id);
  if checked->>'status' is distinct from 'READY' then
    raise exception 'Quote revalidation failed' using errcode = '22023';
  end if;

  -- Re-evaluate current delivery, tax and pricing via 010 quote_owned
  begin
    fresh := checkout_private.quote_owned(q.store_id, q.address_id, gen_random_uuid());
    raise exception 'rollback evaluation-only issuance' using errcode = 'PZ010';
  exception when sqlstate 'PZ010' then null;
  end;

  if fresh->>'status' is distinct from 'READY'
     or fresh->'pricing' is distinct from q.quote_payload->'pricing'
     or fresh->'lines' is distinct from q.quote_payload->'lines' then
    raise exception 'Quote no longer matches checkout' using errcode = '22023';
  end if;

  -- Defend against financial mismatch
  for x in select key, value from jsonb_each(fresh->'pricing') loop
    if to_jsonb(q) ? x.key and (to_jsonb(q)->x.key) is distinct from x.value then
      raise exception 'Quote financial snapshot mismatch' using errcode = '22023';
    end if;
  end loop;

  -- Inventory validation with active reservations check
  for x in select * from public.checkout_quote_lines where quote_id = q.id order by offer_id, variant_id nulls first, id loop
    n := n + 1;
    if x.variant_id is null then
      select stock_quantity into stock from public.product_offers where id = x.offer_id and product_id = x.product_id and store_id = q.store_id for update;
    else
      perform 1 from public.product_offers where id = x.offer_id and store_id = q.store_id and product_id = x.product_id for update;
      if not found then raise exception 'Offer unavailable' using errcode = '22023'; end if;
      select stock_quantity into stock from public.offer_variant_stock where offer_id = x.offer_id and product_id = x.product_id and variant_id = x.variant_id for update;
    end if;

    if not found or stock is null then
      raise exception 'Verified numeric inventory required' using errcode = '22023';
    end if;

    active_reserved := orders_private.get_active_reserved_quantity(x.offer_id, x.variant_id);
    if (stock - active_reserved) < x.quantity then
      raise exception 'Insufficient stock available (stock: %, active reservations: %)', stock, active_reserved using errcode = '22023';
    end if;
  end loop;

  if n = 0 or q.expires_at <= clock_timestamp() then
    raise exception 'Empty or expired quote' using errcode = '22023';
  end if;

  -- Insert payment_attempts in awaiting_provider_order state
  insert into public.payment_attempts (
    id, user_id, quote_id, store_id, request_id,
    provider, provider_order_id, amount_paise, currency,
    status, reserved_until, quote_snapshot
  ) values (
    v_attempt_id, u, q.id, q.store_id, p_request_id,
    p_provider, null, q.total_payable_paise, 'INR',
    'awaiting_provider_order', v_reserved_until, to_jsonb(q)
  );

  -- Insert stock reservations
  for x in select * from public.checkout_quote_lines where quote_id = q.id order by offer_id, variant_id nulls first, id loop
    insert into orders_private.stock_reservations (
      attempt_id, offer_id, variant_id, quantity, expires_at
    ) values (
      v_attempt_id, x.offer_id, x.variant_id, x.quantity, v_reserved_until
    );
  end loop;

  -- Record audit event
  insert into orders_private.payment_audit_events (
    attempt_id, from_status, to_status, actor_type, actor_id, notes
  ) values (
    v_attempt_id, null, 'awaiting_provider_order', 'customer', u, 'Payment attempt created, stock reserved for 12m'
  );

  return jsonb_build_object(
    'status', 'AWAITING_PROVIDER_ORDER',
    'attempt_id', v_attempt_id,
    'request_id', p_request_id,
    'provider', p_provider,
    'amount_paise', q.total_payable_paise,
    'currency', 'INR',
    'reserved_until', v_reserved_until,
    'idempotent_replay', false
  );
end $$;

revoke all on function orders_private.create_payment_attempt(uuid, uuid, text) from public, anon, authenticated;
grant execute on function orders_private.create_payment_attempt(uuid, uuid, text) to authenticated;

create or replace function public.payment_attempt_create(
  p_quote_id uuid,
  p_request_id uuid,
  p_provider text default 'razorpay'
) returns jsonb
language sql security invoker set search_path = '' as $$
  select orders_private.create_payment_attempt(p_quote_id, p_request_id, p_provider);
$$;

revoke all on function public.payment_attempt_create(uuid, uuid, text) from public, anon;
grant execute on function public.payment_attempt_create(uuid, uuid, text) to authenticated;

-- ----------------------------------------------------------------------------
-- 11. Backend Provider Order Attachment
-- ----------------------------------------------------------------------------
create or replace function orders_private.payment_attempt_attach_provider(
  p_attempt_id uuid,
  p_provider_order_id text,
  p_gateway_metadata jsonb default '{}'::jsonb
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_att public.payment_attempts%rowtype;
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

  update public.payment_attempts
  set provider_order_id = btrim(p_provider_order_id),
      status = 'pending_customer_action',
      instrument_details = coalesce(p_gateway_metadata, '{}'::jsonb),
      updated_at = clock_timestamp()
  where id = v_att.id;

  insert into orders_private.payment_audit_events (
    attempt_id, from_status, to_status, actor_type, notes, event_data
  ) values (
    v_att.id, 'awaiting_provider_order', 'pending_customer_action', 'system',
    'Provider order ID attached', jsonb_build_object('provider_order_id', btrim(p_provider_order_id))
  );

  return jsonb_build_object(
    'status', 'PENDING_CUSTOMER_ACTION',
    'attempt_id', v_att.id,
    'provider', v_att.provider,
    'provider_order_id', btrim(p_provider_order_id),
    'amount_paise', v_att.amount_paise,
    'currency', v_att.currency,
    'reserved_until', v_att.reserved_until
  );
end $$;

revoke all on function orders_private.payment_attempt_attach_provider(uuid, text, jsonb) from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 12. Verified Webhook Ingestion
-- ----------------------------------------------------------------------------
create or replace function orders_private.ingest_verified_webhook(
  p_provider text,
  p_event_id text,
  p_event_type text,
  p_payload jsonb,
  p_signature_verified boolean
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_existing orders_private.payment_webhooks%rowtype;
  v_webhook_id uuid := gen_random_uuid();
begin
  if p_provider is null or p_provider not in ('razorpay', 'cashfree', 'mock_gateway') then
    raise exception 'Valid payment provider required' using errcode = '22023';
  end if;
  if p_event_id is null or length(btrim(p_event_id)) = 0 then
    raise exception 'Event ID required' using errcode = '22023';
  end if;
  if p_event_type is null or length(btrim(p_event_type)) = 0 then
    raise exception 'Event type required' using errcode = '22023';
  end if;
  if p_payload is null then
    raise exception 'Payload required' using errcode = '22023';
  end if;

  -- Rejection of unverified signatures
  if p_signature_verified is not true then
    insert into orders_private.payment_webhooks (
      provider, event_id, event_type, payload, signature_verified, processing_error
    ) values (
      p_provider, btrim(p_event_id), btrim(p_event_type), p_payload, false, 'SIGNATURE_VERIFICATION_FAILED'
    ) on conflict (provider, event_id) do nothing;

    return jsonb_build_object(
      'status', 'REJECTED_UNVERIFIED',
      'provider', p_provider,
      'event_id', btrim(p_event_id),
      'signature_verified', false
    );
  end if;

  -- Deduplication check on (provider, event_id)
  select * into v_existing from orders_private.payment_webhooks
  where provider = p_provider and event_id = btrim(p_event_id);
  if found then
    return jsonb_build_object(
      'status', 'ALREADY_PROCESSED',
      'provider', p_provider,
      'event_id', btrim(p_event_id),
      'processed', v_existing.processed
    );
  end if;

  insert into orders_private.payment_webhooks (
    id, provider, event_id, event_type, payload, signature_verified, processed
  ) values (
    v_webhook_id, p_provider, btrim(p_event_id), btrim(p_event_type), p_payload, true, false
  );

  return jsonb_build_object(
    'status', 'ACCEPTED',
    'webhook_id', v_webhook_id,
    'provider', p_provider,
    'event_id', btrim(p_event_id)
  );
end $$;

revoke all on function orders_private.ingest_verified_webhook(text, text, text, jsonb, boolean) from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 13. Payment Reconciliation & Order Creation Engine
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

  -- Idempotency check: if order already created, return existing details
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

  -- Reject conflicting amounts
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
    -- Check if items can still be safely fulfilled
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

-- ----------------------------------------------------------------------------
-- 14. Preserve COD Integration & Respect Active Reservations
-- ----------------------------------------------------------------------------
-- Update orders_private.create_cod_order to account for active online reservations
create or replace function orders_private.create_cod_order(
  p_quote_id uuid,
  p_request_id uuid
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  u uuid := auth.uid();
  q public.checkout_quotes%rowtype;
  existing public.orders%rowtype;
  a public.customer_addresses%rowtype;
  s public.stores%rowtype;
  x record;
  stock integer;
  active_reserved integer;
  fresh jsonb;
  checked jsonb;
  oid uuid := gen_random_uuid();
  n integer;
begin
  if u is null then raise exception 'Sign in required' using errcode = '42501'; end if;
  if p_request_id is null or p_quote_id is null then raise exception 'Quote and request UUID required' using errcode = '22023'; end if;

  lock table public.hsn_rate_rules, public.offer_variant_stock, public.product_offers,
             public.product_tax_classifications, public.product_variants, public.products,
             public.store_delivery_policies, public.store_delivery_zones, public.store_serviceable_pincodes,
             public.store_tax_profiles, public.stores, orders_private.cod_permissions,
             orders_private.stock_reservations in share row exclusive mode;

  u := checkout_private.lock_owner();

  select * into existing from public.orders where user_id = u and request_id = p_request_id;
  if found then
    if existing.quote_id <> p_quote_id then raise exception 'Request UUID already bound to a different quote' using errcode = '22023'; end if;
    return jsonb_build_object('status', 'ORDER_CREATED', 'order_id', existing.id, 'order_reference', existing.order_reference, 'total_payable_paise', existing.total_payable_paise, 'payment_method', 'cash_on_delivery');
  end if;

  select * into q from public.checkout_quotes where id = p_quote_id and user_id = u for update;
  if not found then raise exception 'Quote unavailable' using errcode = '42501'; end if;
  if exists (select 1 from public.orders where quote_id = q.id) then raise exception 'Quote already consumed' using errcode = '22023'; end if;
  if q.status <> 'READY' or q.superseded_at is not null or q.expires_at <= clock_timestamp() then
    raise exception 'Quote not current and READY' using errcode = '22023'; end if;
  if not exists (select 1 from orders_private.cod_permissions where store_id = q.store_id and enabled) then
    raise exception 'COD not configured for this store' using errcode = '22023'; end if;

  select * into a from public.customer_addresses where id = q.address_id and user_id = u for share;
  if not found then raise exception 'Address unavailable' using errcode = '42501'; end if;

  perform 1 from public.customer_carts where user_id = u and store_id = q.store_id order by id for update;
  perform 1 from public.cart_lines where user_id = u and cart_id in
    (select id from public.customer_carts where user_id = u and store_id = q.store_id) order by id for update;

  checked := checkout_private.status_owned(q.id);
  if checked->>'status' is distinct from 'READY' then raise exception 'Quote revalidation failed' using errcode = '22023'; end if;

  begin
    fresh := checkout_private.quote_owned(q.store_id, q.address_id, gen_random_uuid());
    raise exception 'rollback evaluation-only issuance' using errcode = 'PZ010';
  exception when sqlstate 'PZ010' then null;
  end;

  if fresh->>'status' is distinct from 'READY' or fresh->'pricing' is distinct from q.quote_payload->'pricing'
     or fresh->'lines' is distinct from q.quote_payload->'lines' then
    raise exception 'Quote no longer matches checkout' using errcode = '22023'; end if;

  select * into s from public.stores where id = q.store_id;

  for x in select key, value from jsonb_each(fresh->'pricing') loop
    if to_jsonb(q) ? x.key and (to_jsonb(q)->x.key) is distinct from x.value then
      raise exception 'Quote financial snapshot mismatch' using errcode = '22023';
    end if;
  end loop;

  if (select jsonb_agg(v order by v::text) from (
        select to_jsonb(l) - 'id' - 'quote_id' - 'created_at' v from public.checkout_quote_lines l where quote_id = q.id) a)
     is distinct from (select jsonb_agg(v order by v::text) from jsonb_array_elements(fresh->'lines') a(v)) then
    raise exception 'Quote line snapshot mismatch' using errcode = '22023';
  end if;

  n := 0;
  for x in select * from public.checkout_quote_lines where quote_id = q.id order by offer_id, variant_id nulls first, id loop
    n := n + 1;
    if x.variant_id is null then
      select stock_quantity into stock from public.product_offers where id = x.offer_id and product_id = x.product_id and store_id = q.store_id for update;
    else
      perform 1 from public.product_offers where id = x.offer_id and store_id = q.store_id and product_id = x.product_id for update;
      if not found then raise exception 'Offer unavailable' using errcode = '22023'; end if;
      select stock_quantity into stock from public.offer_variant_stock where offer_id = x.offer_id and product_id = x.product_id and variant_id = x.variant_id for update;
    end if;
    if not found or stock is null then raise exception 'Verified numeric inventory required' using errcode = '22023'; end if;

    -- Phase P2: account for active online reservations
    active_reserved := orders_private.get_active_reserved_quantity(x.offer_id, x.variant_id);
    if (stock - active_reserved) < x.quantity then
      raise exception 'Verified numeric inventory required' using errcode = '22023';
    end if;
  end loop;

  if n = 0 or q.expires_at <= clock_timestamp() then raise exception 'Empty or expired quote' using errcode = '22023'; end if;

  insert into public.orders (
    id, order_reference, user_id, store_id, quote_id, request_id,
    store_name, store_address, recipient_name, contact_mobile,
    address_line1, address_line2, city, state, postal_code,
    subtotal_paise, delivery_fee_paise, tax_paise, cgst_paise, sgst_paise, igst_paise, is_interstate, total_payable_paise
  ) values (
    oid, 'MY-' || to_char(clock_timestamp(), 'YYYYMMDD') || '-' || upper(substr(replace(oid::text, '-', ''), 1, 8)),
    u, q.store_id, q.id, p_request_id,
    s.name, s.address, a.recipient_name, a.contact_mobile, a.line1, a.line2, a.city, a.state, a.postal_code,
    q.subtotal_paise, q.delivery_fee_paise, q.tax_included_in_subtotal_paise + q.added_goods_tax_paise + q.delivery_tax_paise,
    q.cgst_paise + q.delivery_cgst_paise, q.sgst_paise + q.delivery_sgst_paise, q.igst_paise + q.delivery_igst_paise, q.is_interstate, q.total_payable_paise
  );

  insert into orders_private.creation_receipts (
    order_id, quote_snapshot, line_snapshots, delivery_policy_snapshot, tax_profile_snapshot
  ) select
    oid, to_jsonb(q), coalesce((select jsonb_agg(to_jsonb(l) order by offer_id, variant_id nulls first, id) from public.checkout_quote_lines l where quote_id = q.id), '[]'::jsonb),
    (select to_jsonb(p) from public.store_delivery_policies p where id = q.policy_id),
    (select to_jsonb(t) from public.store_tax_profiles t where id = q.tax_profile_id);

  for x in select l.*, p.name, p.image_url, v.size_label, v.color_name from public.checkout_quote_lines l
  join public.products p on p.id = l.product_id left join public.product_variants v on v.id = l.variant_id
  where quote_id = q.id order by offer_id, variant_id nulls first, l.id loop
    insert into public.order_items (
      order_id, product_id, variant_id, offer_id, product_name, variant_size, variant_color, image_url, hsn_code,
      quantity, unit_price_paise, line_total_paise, tax_paise, cgst_paise, sgst_paise, igst_paise
    ) values (
      oid, x.product_id, x.variant_id, x.offer_id, x.name, x.size_label, x.color_name, x.image_url, x.hsn_code,
      x.quantity, x.unit_price_paise, x.line_total_paise, x.tax_paise, x.cgst_paise, x.sgst_paise, x.igst_paise
    );
    if x.variant_id is null then
      update public.product_offers set stock_quantity = stock_quantity - x.quantity, in_stock = (stock_quantity - x.quantity > 0)
      where id = x.offer_id and stock_quantity >= x.quantity;
    else
      update public.offer_variant_stock set stock_quantity = stock_quantity - x.quantity, in_stock = (stock_quantity - x.quantity > 0)
      where offer_id = x.offer_id and variant_id = x.variant_id and stock_quantity >= x.quantity;
    end if;
    if not found then raise exception 'Inventory changed' using errcode = '40001'; end if;
  end loop;

  insert into public.order_payments (order_id, amount_paise) values (oid, q.total_payable_paise);
  insert into public.order_status_events (order_id, to_status, actor_type, actor_id) values (oid, 'placed', 'customer', u);
  delete from public.cart_lines where user_id = u and cart_id in (select id from public.customer_carts where user_id = u and store_id = q.store_id);
  delete from public.customer_carts where user_id = u and store_id = q.store_id;
  update public.checkout_quotes set superseded_at = clock_timestamp(), reason_code = 'ORDER_CREATED' where id = q.id;

  return jsonb_build_object('status', 'ORDER_CREATED', 'order_id', oid, 'order_reference', (select order_reference from public.orders where id = oid), 'total_payable_paise', q.total_payable_paise, 'payment_method', 'cash_on_delivery');
end $$;

revoke all on function orders_private.create_cod_order(uuid, uuid) from public, anon, authenticated;
grant execute on function orders_private.create_cod_order(uuid, uuid) to authenticated;

-- ----------------------------------------------------------------------------
-- 15. Enhanced Order Cancellation (Refund Support for Online Payments)
-- ----------------------------------------------------------------------------
create or replace function orders_private.apply_order_cancellation(
  p_order_id uuid,
  p_actor_type text,
  p_actor_id uuid,
  p_reason text
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_order public.orders%rowtype;
  v_payment public.order_payments%rowtype;
  v_item record;
  v_stock_restored boolean := false;
  v_refund_enqueued boolean := false;
  v_now timestamptz := clock_timestamp();
begin
  select * into v_order from public.orders where id = p_order_id for update;
  if not found then
    raise exception 'Order % not found', p_order_id using errcode = '22023';
  end if;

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

  select * into v_payment from public.order_payments where order_id = p_order_id for update;

  if found then
    if v_payment.payment_method = 'cash_on_delivery' then
      if v_payment.payment_status in ('collected', 'reconciled') then
        raise exception 'Cannot cancel order with collected payment (%)', v_payment.payment_status using errcode = '22023';
      end if;
      if v_payment.payment_status = 'pending_collection' then
        update public.order_payments set payment_status = 'voided', updated_at = v_now where id = v_payment.id;
      end if;
    elsif v_payment.payment_method like 'online_%' then
      -- Online payment cancellation: if payment was collected, enqueue refund!
      if v_payment.payment_status in ('collected', 'reconciled') then
        insert into public.payment_refunds (
          payment_attempt_id, order_id, user_id, amount_paise, reason, status
        ) values (
          v_payment.payment_attempt_id, v_order.id, v_order.user_id, v_payment.amount_paise,
          coalesce(p_reason, 'CUSTOMER_CANCELLED'), 'pending'
        );

        update public.order_payments set payment_status = 'refund_pending', updated_at = v_now where id = v_payment.id;
        v_refund_enqueued := true;
      elsif v_payment.payment_status = 'refund_pending' then
        v_refund_enqueued := true;
      else
        update public.order_payments set payment_status = 'voided', updated_at = v_now where id = v_payment.id;
      end if;
    end if;
  end if;

  -- Stock restoration
  if v_order.stock_allocated = true and v_order.stock_restored = false then
    for v_item in select offer_id, variant_id, quantity from public.order_items where order_id = p_order_id order by id loop
      if v_item.variant_id is null then
        update public.product_offers set stock_quantity = coalesce(stock_quantity, 0) + v_item.quantity, in_stock = true where id = v_item.offer_id;
      else
        update public.offer_variant_stock set stock_quantity = coalesce(stock_quantity, 0) + v_item.quantity, in_stock = true where offer_id = v_item.offer_id and variant_id = v_item.variant_id;
        update public.product_offers set in_stock = true where id = v_item.offer_id;
      end if;
    end loop;
    v_stock_restored := true;
  end if;

  -- Revoke delivery assignments if present
  update public.delivery_assignments
  set status = 'revoked', revoked_at = v_now, revocation_reason = 'Order cancelled (' || coalesce(p_reason, 'No reason') || ')'
  where order_id = p_order_id and status in ('broadcast', 'assigned');

  -- Update order record
  update public.orders
  set order_status = 'cancelled',
      cancellation_reason = p_reason,
      cancellation_actor = p_actor_type,
      cancelled_at = v_now,
      stock_allocated = false,
      stock_restored = true,
      updated_at = v_now
  where id = p_order_id;

  -- Audit event
  insert into public.order_status_events (
    order_id, from_status, to_status, actor_type, actor_id, notes, created_at
  ) values (
    p_order_id, v_order.order_status, 'cancelled', p_actor_type, p_actor_id,
    'Order cancelled (' || coalesce(p_reason, 'No reason') || ')', v_now
  );

  return jsonb_build_object(
    'status', 'CANCELLED',
    'order_id', v_order.id,
    'order_reference', v_order.order_reference,
    'order_status', 'cancelled',
    'cancellation_reason', p_reason,
    'cancellation_actor', p_actor_type,
    'stock_restored', v_stock_restored,
    'refund_enqueued', v_refund_enqueued,
    'cancelled_at', v_now
  );
end $$;

revoke all on function orders_private.apply_order_cancellation(uuid, text, uuid, text) from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 16. Customer Read-Only Inspection RPCs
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

create or replace function public.payment_refunds_list()
returns jsonb
language plpgsql stable security invoker set search_path = '' as $$
declare
  u uuid := auth.uid();
  r jsonb;
begin
  if u is null then raise exception 'Sign in required' using errcode = '42501'; end if;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'refund_id', pr.id,
      'payment_attempt_id', pr.payment_attempt_id,
      'order_id', pr.order_id,
      'order_reference', o.order_reference,
      'amount_paise', pr.amount_paise,
      'reason', pr.reason,
      'status', pr.status,
      'created_at', pr.created_at
    ) order by pr.created_at desc
  ), '[]'::jsonb) into r
  from public.payment_refunds pr
  left join public.orders o on o.id = pr.order_id
  where pr.user_id = u;

  return jsonb_build_object('refunds', r);
end $$;

revoke all on function public.payment_refunds_list() from public, anon;
grant execute on function public.payment_refunds_list() to authenticated;
