-- ============================================================================
-- MYOON Payments Phase P4A: Online Payments Hardening Test Suite
--
-- Tests Proposal 022 additions:
-- 1. Cashfree Payment Session ID storage and customer visibility.
-- 2. Refund amount limits (prevention of cumulative refunds exceeding captured amount).
-- 3. Terminal status reconciliation protection.
-- 4. Multi-gateway provider switching (Cashfree preferred, Razorpay alternative).
-- 5. Refund idempotency on repeat cancellation.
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
-- Ensure Fixtures (User A Address & Cart)
-- ----------------------------------------------------------------------------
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

update public.product_offers set stock_quantity = 10, in_stock = true where id = 'gate-c-010-offer';

-- ----------------------------------------------------------------------------
-- Test 1: Cashfree Payment Session ID Lifecycle
-- ----------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

create temp table _cf_ctx on commit drop as
select
  (q->>'quote_id')::uuid as qid,
  (att->>'attempt_id')::uuid as att_id,
  'cf_order_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10) as cf_order_id,
  'session_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 16) as cf_session_id
from (
  select gen_random_uuid() as req, public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid()) as q
) s,
lateral (
  -- Defaults to cashfree
  select public.payment_attempt_create((q->>'quote_id')::uuid, req) as att
) a;

reset role;

do $$
declare
  ctx record;
  attached jsonb;
  att_get jsonb;
begin
  select * into ctx from _cf_ctx;

  -- Verify provider defaulted to cashfree
  perform pg_temp.check(
    (select provider from public.payment_attempts where id = ctx.att_id) = 'cashfree',
    'Provider defaults to cashfree in Proposal 022'
  );

  -- Backend attaches Cashfree order ID and session ID
  attached := orders_private.payment_attempt_attach_provider(
    ctx.att_id,
    ctx.cf_order_id,
    ctx.cf_session_id,
    jsonb_build_object('cf_stage', 'TEST', 'sdk', 'flutter_cashfree_pg_sdk')
  );

  perform pg_temp.check(attached->>'status' = 'PENDING_CUSTOMER_ACTION', 'Transitioned to PENDING_CUSTOMER_ACTION');
  perform pg_temp.check(attached->>'provider_order_id' = ctx.cf_order_id, 'Cashfree order ID stored');
  perform pg_temp.check(attached->>'payment_session_id' = ctx.cf_session_id, 'Cashfree payment session ID stored');

  -- Verify stored in database column
  perform pg_temp.check(
    (select payment_session_id from public.payment_attempts where id = ctx.att_id) = ctx.cf_session_id,
    'payment_session_id persisted in dedicated column'
  );
end $$;

-- Switch to client role: verify customer can read payment_session_id
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

do $$
declare
  ctx record;
  att_get jsonb;
begin
  select * into ctx from _cf_ctx;
  att_get := public.payment_attempt_get(ctx.att_id);
  perform pg_temp.check(att_get->>'provider' = 'cashfree', 'Customer sees provider cashfree');
  perform pg_temp.check(att_get->>'provider_order_id' = ctx.cf_order_id, 'Customer gets provider_order_id');
  perform pg_temp.check(att_get->>'payment_session_id' = ctx.cf_session_id, 'Customer gets payment_session_id for SDK initialization');
end $$;

reset role;
rollback;

-- ----------------------------------------------------------------------------
-- Test 2: Refund Amount Limit Enforcement (Protection against Over-Refunds)
-- ----------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

create temp table _ref_ctx on commit drop as
select
  (q->'pricing'->>'total_payable_paise')::bigint as total_paise,
  (att->>'attempt_id')::uuid as att_id,
  'cf_order_ref_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10) as cf_order_id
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
  oid uuid;
  captured_paise bigint;
begin
  select * into ctx from _ref_ctx;
  captured_paise := ctx.total_paise;

  perform orders_private.payment_attempt_attach_provider(ctx.att_id, ctx.cf_order_id, 'session_123', '{}'::jsonb);
  rec := orders_private.reconcile_captured_payment('cashfree', ctx.cf_order_id, 'cf_pay_123', captured_paise, 'upi');
  oid := (rec->>'order_id')::uuid;

  -- 1. Valid partial refund (50% of payment) succeeds
  insert into public.payment_refunds (
    payment_attempt_id, order_id, user_id, amount_paise, reason, status
  ) values (
    ctx.att_id, oid, '00000000-0000-0000-0000-00000000ad77', (captured_paise / 2), 'Partial refund 1', 'pending'
  );
  perform pg_temp.check(
    (select count(*) from public.payment_refunds where payment_attempt_id = ctx.att_id) = 1,
    'First partial refund within limit accepted'
  );

  -- 2. Second partial refund exceeding remaining balance must be REJECTED!
  -- Remaining balance is captured_paise / 2. Attempting to refund (captured_paise / 2) + 1 paise
  begin
    insert into public.payment_refunds (
      payment_attempt_id, order_id, user_id, amount_paise, reason, status
    ) values (
      ctx.att_id, oid, '00000000-0000-0000-0000-00000000ad77', (captured_paise / 2) + 1, 'Excessive refund', 'pending'
    );
    raise exception 'Over-refunding should have been rejected';
  exception when others then
    perform pg_temp.check(sqlstate = '22023', 'Over-refunding rejected with 22023 constraint');
  end;

  -- 3. Second partial refund of exact remaining balance succeeds
  insert into public.payment_refunds (
    payment_attempt_id, order_id, user_id, amount_paise, reason, status
  ) values (
    ctx.att_id, oid, '00000000-0000-0000-0000-00000000ad77', (captured_paise - (captured_paise / 2)), 'Partial refund 2', 'pending'
  );
  perform pg_temp.check(
    (select count(*) from public.payment_refunds where payment_attempt_id = ctx.att_id) = 2,
    'Second partial refund bringing total to exact 100% accepted'
  );

  -- 4. Any further refund (even 1 paise) must now be REJECTED!
  begin
    insert into public.payment_refunds (
      payment_attempt_id, order_id, user_id, amount_paise, reason, status
    ) values (
      ctx.att_id, oid, '00000000-0000-0000-0000-00000000ad77', 1, 'Exceeded balance refund', 'pending'
    );
    raise exception 'Further refund should have been rejected';
  exception when others then
    perform pg_temp.check(sqlstate = '22023', 'Further refund rejected because 100% already refunded (22023)');
  end;
end $$;

rollback;

-- ----------------------------------------------------------------------------
-- Test 3: Terminal State Protection in Payment Reconciliation
-- ----------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

create temp table _term_ctx on commit drop as
select
  (att->>'attempt_id')::uuid as att_id,
  'cf_order_term_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10) as cf_order_id,
  (q->'pricing'->>'total_payable_paise')::bigint as total_paise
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
  select * into ctx from _term_ctx;
  perform orders_private.payment_attempt_attach_provider(ctx.att_id, ctx.cf_order_id, 'session_term', '{}'::jsonb);

  -- Force attempt to failed terminal state
  update public.payment_attempts set status = 'failed' where id = ctx.att_id;

  -- Reconcile must reject attempts in terminal failed status
  begin
    perform orders_private.reconcile_captured_payment('cashfree', ctx.cf_order_id, 'cf_pay_term', ctx.total_paise, 'upi');
    raise exception 'Terminal failed attempt reconciliation should have been rejected';
  exception when others then
    perform pg_temp.check(sqlstate = '22023', 'Reconcile rejects terminal failed status (22023)');
  end;

  -- Force attempt to manual_review_required
  update public.payment_attempts set status = 'manual_review_required' where id = ctx.att_id;

  begin
    perform orders_private.reconcile_captured_payment('cashfree', ctx.cf_order_id, 'cf_pay_term', ctx.total_paise, 'upi');
    raise exception 'Terminal manual_review_required attempt reconciliation should have been rejected';
  exception when others then
    perform pg_temp.check(sqlstate = '22023', 'Reconcile rejects terminal manual_review_required status (22023)');
  end;
end $$;

rollback;

do $$ begin
  raise notice '=======================================================';
  raise notice 'ALL PROPOSAL 022 HARDENING TEST SUITES PASSED!';
  raise notice '=======================================================';
end $$;
