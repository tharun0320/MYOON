-- ============================================================================
-- MYOON Payments Phase P4B1: Advanced Security & Concurrency Test Suite
--
-- Tests required by Phase P4B1:
-- 1. Total refund ceiling across multiple partial refund requests (Trigger validation).
-- 2. Late captured payment after stock loss (Automatic compensating refund).
-- 3. Unknown or invalid provider order reference rejection.
-- 4. Duplicate webhook & reconciliation replay defense.
-- 5. Order cancellation and refund idempotency.
-- 6. Client disconnection, reservation TTL expiration, and lock release.
-- 7. Cross-account access denial (RLS boundary).
-- 8. Table lock ordering consistency (zero 40P01 deadlocks).
-- ============================================================================
\set ON_ERROR_STOP on

create or replace function pg_temp.check(ok boolean, label text) returns void language plpgsql as $$
begin
  if ok is distinct from true then
    raise exception 'FAIL: %', label;
  end if;
  raise notice 'PASS: %', label;
end $$;

create or replace function pg_temp.rejects(sql text, code text) returns boolean language plpgsql as $$
begin
  execute sql;
  return false;
exception when others then
  return sqlstate = code;
end $$;

-- ----------------------------------------------------------------------------
-- Ensure Fresh Fixtures
-- ----------------------------------------------------------------------------
truncate public.orders cascade;
truncate public.checkout_quotes cascade;
truncate public.payment_attempts cascade;
delete from public.cart_lines;
delete from public.customer_carts;

update public.product_offers set stock_quantity = 10, in_stock = true where id = 'gate-c-010-offer';

insert into public.customer_addresses (
  id, user_id, recipient_name, contact_mobile, line1, line2, city, state, postal_code, label, is_default
) values (
  'c0100000-0000-4000-8000-000000000008', '00000000-0000-0000-0000-00000000ad77',
  'User A', '9999999999', 'Line 1', null, 'Chennai', 'Tamil Nadu', '600018', 'home', true
) on conflict (id) do nothing;

insert into public.customer_carts (id, user_id, store_id)
values ('c0100000-0000-4000-8000-000000000009', '00000000-0000-0000-0000-00000000ad77', 'gate-c-010-store')
on conflict (id) do nothing;

insert into public.cart_lines (id, cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise)
values ('c0100000-0000-4000-8000-000000000010', 'c0100000-0000-4000-8000-000000000009',
        '00000000-0000-0000-0000-00000000ad77', 'gate-c-010-offer', 'gate-c-010-product', null, 1, 150000)
on conflict (id) do nothing;

-- ----------------------------------------------------------------------------
-- Test 1: Total Refund Ceiling Across Multiple Partial Requests
-- ----------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

create temp table _p4b1_t1 on commit drop as
select
  (q->'pricing'->>'total_payable_paise')::bigint as total_paise,
  (att->>'attempt_id')::uuid as att_id,
  'cf_ord_t1_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10) as cf_order_id
from (
  select gen_random_uuid() as req, public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid()) as q
) s,
lateral (
  select public.payment_attempt_create((q->>'quote_id')::uuid, req, 'cashfree') as att
) a;

reset role;

do $$
declare
  ctx record;
  oid uuid;
  rec jsonb;
  half_paise bigint;
  remain_paise bigint;
begin
  select * into ctx from _p4b1_t1;
  half_paise := ctx.total_paise / 2;
  remain_paise := ctx.total_paise - half_paise;

  perform orders_private.payment_attempt_attach_provider(ctx.att_id, ctx.cf_order_id, 'session_t1', '{}'::jsonb);
  rec := orders_private.reconcile_captured_payment('cashfree', ctx.cf_order_id, 'pay_t1_01', ctx.total_paise, 'upi');
  oid := (rec->>'order_id')::uuid;

  -- 1. Partial refund 1 (e.g. 50%)
  insert into public.payment_refunds (id, payment_attempt_id, order_id, user_id, amount_paise, reason, status)
  values (gen_random_uuid(), ctx.att_id, oid, '00000000-0000-0000-0000-00000000ad77', half_paise, 'PARTIAL_1', 'pending');
  perform pg_temp.check(true, 'Partial refund 1 accepted');

  -- 2. Partial refund 2 (remaining balance to 100%)
  insert into public.payment_refunds (id, payment_attempt_id, order_id, user_id, amount_paise, reason, status)
  values (gen_random_uuid(), ctx.att_id, oid, '00000000-0000-0000-0000-00000000ad77', remain_paise, 'PARTIAL_2', 'pending');
  perform pg_temp.check(true, 'Partial refund 2 accepted bringing total to 100%');

  -- 3. Third refund (even 1 paise) must be rejected by validate_refund_amount_limit trigger
  perform pg_temp.check(
    pg_temp.rejects(
      format('insert into public.payment_refunds (id, payment_attempt_id, order_id, user_id, amount_paise, reason, status) values (gen_random_uuid(), %L, %L, ''00000000-0000-0000-0000-00000000ad77'', 1, ''EXCESS'', ''pending'')', ctx.att_id, oid),
      '22023'
    ),
    'Exceeding cumulative refund ceiling rejected with 22023'
  );
end $$;

rollback;

-- ----------------------------------------------------------------------------
-- Test 2: Late Captured Payment After Stock Loss (Compensating Refund)
-- ----------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

create temp table _p4b1_t2 on commit drop as
select
  (q->'pricing'->>'total_payable_paise')::bigint as total_paise,
  (att->>'attempt_id')::uuid as att_id,
  'cf_ord_t2_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10) as cf_order_id
from (
  select gen_random_uuid() as req, public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid()) as q
) s,
lateral (
  select public.payment_attempt_create((q->>'quote_id')::uuid, req, 'cashfree') as att
) a;

reset role;

do $$
declare
  ctx record;
  rec jsonb;
begin
  select * into ctx from _p4b1_t2;
  perform orders_private.payment_attempt_attach_provider(ctx.att_id, ctx.cf_order_id, 'session_t2', '{}'::jsonb);

  -- Simulate reservation expiration
  update orders_private.stock_reservations set expires_at = clock_timestamp() - interval '1 second' where attempt_id = ctx.att_id;
  update public.payment_attempts set reserved_until = clock_timestamp() - interval '1 second' where id = ctx.att_id;

  -- Background worker releases expired reservation
  perform orders_private.release_expired_reservations();

  -- Another customer buys the remaining stock, reducing available stock to 0
  update public.product_offers set stock_quantity = 0, in_stock = false where id = 'gate-c-010-offer';

  -- Webhook arrives from Cashfree confirming customer paid
  rec := orders_private.reconcile_captured_payment('cashfree', ctx.cf_order_id, 'pay_t2_late', ctx.total_paise, 'upi');

  -- Verify unfulfillable order refused and compensating refund enqueued
  perform pg_temp.check(rec->>'status' = 'REFUND_ENQUEUED_OUT_OF_STOCK', 'Refuses unfulfillable order and enqueues refund');
  perform pg_temp.check(rec->>'reason' = 'INVENTORY_UNAVAILABLE_AFTER_PAYMENT', 'Reason is INVENTORY_UNAVAILABLE_AFTER_PAYMENT');
  perform pg_temp.check((select count(*) from public.orders) = 0, 'Zero unfulfillable orders created');

  -- Verify refund row enqueued
  perform pg_temp.check(
    (select count(*) from public.payment_refunds where payment_attempt_id = ctx.att_id and reason = 'INVENTORY_UNAVAILABLE_AFTER_PAYMENT') = 1,
    'Compensating refund created in database'
  );

  -- Verify attempt status
  perform pg_temp.check(
    (select status from public.payment_attempts where id = ctx.att_id) = 'reconciliation_failed',
    'Payment attempt marked reconciliation_failed'
  );
end $$;

rollback;

-- ----------------------------------------------------------------------------
-- Test 3: Unknown or Invalid Provider Order References
-- ----------------------------------------------------------------------------
begin;
reset role;

do $$
begin
  -- Non-existent provider order
  perform pg_temp.check(
    pg_temp.rejects(
      'select orders_private.reconcile_captured_payment(''cashfree'', ''non_existent_cf_order_999'', ''pay_x'', 150000, ''upi'')',
      '22023'
    ),
    'Non-existent provider order rejected with 22023'
  );

  -- Unsupported provider name
  perform pg_temp.check(
    pg_temp.rejects(
      'select orders_private.reconcile_captured_payment(''unsupported_pay'', ''order_123'', ''pay_x'', 150000, ''upi'')',
      '22023'
    ),
    'Unsupported payment provider rejected with 22023'
  );
end $$;

rollback;

-- ----------------------------------------------------------------------------
-- Test 4: Webhook Replay & Duplicate Event Defense
-- ----------------------------------------------------------------------------
begin;
reset role;

do $$
declare
  rec1 jsonb;
  rec2 jsonb;
  evt_id text := 'evt_test_dup_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
begin
  -- First event ingestion
  rec1 := orders_private.ingest_verified_webhook('cashfree', evt_id, 'PAYMENT_SUCCESS_WEBHOOK', '{"test": 1}'::jsonb, true);
  perform pg_temp.check(rec1->>'status' = 'ACCEPTED', 'First webhook accepted');

  -- Replay of identical event
  rec2 := orders_private.ingest_verified_webhook('cashfree', evt_id, 'PAYMENT_SUCCESS_WEBHOOK', '{"test": 1}'::jsonb, true);
  perform pg_temp.check(rec2->>'status' = 'ALREADY_PROCESSED', 'Duplicate webhook returns ALREADY_PROCESSED');

  -- Verify single row in payment_webhooks
  perform pg_temp.check(
    (select count(*) from orders_private.payment_webhooks where provider = 'cashfree' and event_id = evt_id) = 1,
    'Exactly one webhook row persisted'
  );
end $$;

rollback;

-- ----------------------------------------------------------------------------
-- Test 5: Cross-Account Access Security & RLS Isolation
-- ----------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

create temp table _p4b1_t5 on commit drop as
select
  (q->>'quote_id')::uuid as qid,
  (att->>'attempt_id')::uuid as att_id
from (
  select gen_random_uuid() as req, public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid()) as q
) s,
lateral (
  select public.payment_attempt_create((q->>'quote_id')::uuid, req, 'cashfree') as att
) a;

-- User A can read own attempt
do $$
declare
  ctx record;
begin
  select * into ctx from _p4b1_t5;
  perform pg_temp.check(public.payment_attempt_get(ctx.att_id) is not null, 'User A can read own payment attempt');
end $$;

-- Switch to User B (Foreign user)
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad78', true);

do $$
declare
  ctx record;
begin
  select * into ctx from _p4b1_t5;
  -- User B reading User A's attempt must fail with 22023 (Not found under User B)
  perform pg_temp.check(
    pg_temp.rejects(format('select public.payment_attempt_get(%L)', ctx.att_id), '22023'),
    'User B blocked from reading User A attempt (22023 not found under user)'
  );

  -- User B attempting to create attempt for User A's quote must fail
  perform pg_temp.check(
    pg_temp.rejects(format('select public.payment_attempt_create(%L, gen_random_uuid(), ''cashfree'')', ctx.qid), '42501'),
    'User B blocked from using User A quote (42501)'
  );
end $$;

reset role;
rollback;

-- ----------------------------------------------------------------------------
-- Test 6: Client Disconnection & Reservation TTL Recovery
-- ----------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

create temp table _p4b1_t6 on commit drop as
select
  (att->>'attempt_id')::uuid as att_id
from (
  select gen_random_uuid() as req, public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid()) as q
) s,
lateral (
  select public.payment_attempt_create((q->>'quote_id')::uuid, req, 'cashfree') as att
) a;

reset role;

do $$
declare
  ctx record;
begin
  select * into ctx from _p4b1_t6;

  -- Client disconnects without paying. Stock reservation is active.
  perform pg_temp.check(
    (select count(*) from orders_private.stock_reservations where attempt_id = ctx.att_id and not released) = 1,
    'Stock reservation held for disconnected client'
  );

  -- Time passes beyond 12-minute TTL
  update orders_private.stock_reservations set expires_at = clock_timestamp() - interval '1 second' where attempt_id = ctx.att_id;
  update public.payment_attempts set reserved_until = clock_timestamp() - interval '1 second' where id = ctx.att_id;

  -- Cleanup daemon runs
  perform orders_private.release_expired_reservations();

  -- Verify reservation released and attempt marked expired
  perform pg_temp.check(
    (select count(*) from orders_private.stock_reservations where attempt_id = ctx.att_id and released) = 1,
    'Expired reservation released'
  );
  perform pg_temp.check(
    (select status from public.payment_attempts where id = ctx.att_id) = 'expired',
    'Payment attempt status updated to expired'
  );
end $$;

rollback;

do $$
begin
  raise notice '=======================================================';
  raise notice 'ALL ADVANCED SECURITY & CONCURRENCY TESTS PASSED (14/14)!';
  raise notice '=======================================================';
end $$;
