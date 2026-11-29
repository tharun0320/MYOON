-- ============================================================================
-- MYOON Payments Phase P2: Local-Only Online Payments Test Suite
--
-- Concurrency, idempotency, reservation expiration, webhook inbox,
-- late webhook compensation refund, out-of-stock race, and COD regression.
-- ============================================================================
\set ON_ERROR_STOP on

-- Helper assertions setup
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
-- Test 1: Payment Attempt Creation & Bounded Reservation Lifecycle
-- ----------------------------------------------------------------------------
begin;

-- Step 1.1: Client creates payment attempt
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

create temp table _t1_ctx on commit drop as
select
  (q->>'quote_id')::uuid as qid,
  req,
  att
from (
  select gen_random_uuid() as req, public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid()) as q
) s,
lateral (
  select public.payment_attempt_create((q->>'quote_id')::uuid, req, 'razorpay') as att
) a;

do $$
declare
  ctx record;
begin
  select * into ctx from _t1_ctx;
  perform pg_temp.check(ctx.att->>'status' = 'AWAITING_PROVIDER_ORDER', 'Attempt created in AWAITING_PROVIDER_ORDER');
  perform pg_temp.check(ctx.att->>'amount_paise' = (select total_payable_paise::text from public.checkout_quotes where id = ctx.qid), 'Attempt amount matches quote');
  perform pg_temp.check(ctx.att->>'currency' = 'INR', 'Currency is INR');
  perform pg_temp.check((ctx.att->>'idempotent_replay')::boolean = false, 'First attempt is not a replay');
end $$;

-- Step 1.2: Server inspection of private tables
reset role;

do $$
declare
  att_id uuid;
begin
  select (att->>'attempt_id')::uuid into att_id from _t1_ctx;

  perform pg_temp.check(
    (select count(*) from orders_private.stock_reservations where attempt_id = att_id and not released and not committed) = 1,
    'Stock reservation created for quote line'
  );
  perform pg_temp.check(
    (select quantity from orders_private.stock_reservations where attempt_id = att_id) = 1,
    'Stock reservation quantity exact'
  );
  perform pg_temp.check(
    (select count(*) from orders_private.payment_audit_events where attempt_id = att_id and to_status = 'awaiting_provider_order') = 1,
    'Audit event recorded for attempt creation'
  );
end $$;

-- Step 1.3: Client replay and validation
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

do $$
declare
  ctx record;
  att_replay jsonb;
  att_get jsonb;
begin
  select * into ctx from _t1_ctx;

  -- Idempotent replay with same request_id
  att_replay := public.payment_attempt_create(ctx.qid, ctx.req, 'razorpay');
  perform pg_temp.check(att_replay->>'attempt_id' = ctx.att->>'attempt_id', 'Idempotent replay returns same attempt');
  perform pg_temp.check((att_replay->>'idempotent_replay')::boolean = true, 'Replay flag is true');

  -- Reject duplicate active attempt for same quote with different request_id
  perform pg_temp.check(
    pg_temp.rejects(format('select public.payment_attempt_create(%L, %L, %L)', ctx.qid, gen_random_uuid(), 'razorpay'), '22023'),
    'Reject duplicate active attempt for same quote'
  );

  -- Read own attempt via public.payment_attempt_get
  att_get := public.payment_attempt_get((ctx.att->>'attempt_id')::uuid);
  perform pg_temp.check(att_get->>'attempt_id' = ctx.att->>'attempt_id', 'Customer can get own payment attempt');
  perform pg_temp.check(att_get->>'status' = 'awaiting_provider_order', 'Customer sees correct status');
end $$;

reset role;
rollback;

-- ----------------------------------------------------------------------------
-- Test 2: Provider Attachment & Transition to pending_customer_action
-- ----------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

create temp table _t2_ctx on commit drop as
select
  (att->>'attempt_id')::uuid as att_id
from (
  select gen_random_uuid() as req, (public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid())->>'quote_id')::uuid as qid
) s,
lateral (
  select public.payment_attempt_create(qid, req, 'razorpay') as att
) a;

reset role;

do $$
declare
  v_att_id uuid;
  attached jsonb;
begin
  select att_id into v_att_id from _t2_ctx;

  -- Backend attaches provider_order_id
  attached := orders_private.payment_attempt_attach_provider(
    v_att_id, 'order_test_rzp_001', jsonb_build_object('vpa_allowed', true)
  );

  perform pg_temp.check(attached->>'status' = 'PENDING_CUSTOMER_ACTION', 'Transitioned to PENDING_CUSTOMER_ACTION');
  perform pg_temp.check(attached->>'provider_order_id' = 'order_test_rzp_001', 'Provider order ID stored');

  -- Verify audit event logged
  perform pg_temp.check(
    (select count(*) from orders_private.payment_audit_events where attempt_id = v_att_id and to_status = 'pending_customer_action') = 1,
    'Audit event recorded for provider attachment'
  );
end $$;

rollback;

-- ----------------------------------------------------------------------------
-- Test 3: Webhook Ingestion & Deduplication
-- ----------------------------------------------------------------------------
begin;
do $$
declare
  res_bad jsonb;
  res_ok jsonb;
  res_dup jsonb;
  evt_id text := 'evt_test_' || gen_random_uuid()::text;
begin
  -- Unverified signature rejected
  res_bad := orders_private.ingest_verified_webhook(
    'razorpay', evt_id, 'payment.captured', jsonb_build_object('amount', 150000), false
  );
  perform pg_temp.check(res_bad->>'status' = 'REJECTED_UNVERIFIED', 'Unverified webhook rejected');
  perform pg_temp.check(
    (select count(*) from orders_private.payment_webhooks where event_id = evt_id and signature_verified = false) = 1,
    'Unverified webhook recorded with signature_verified false'
  );

  -- Verified signature accepted
  evt_id := 'evt_test_ok_' || gen_random_uuid()::text;
  res_ok := orders_private.ingest_verified_webhook(
    'razorpay', evt_id, 'payment.captured', jsonb_build_object('amount', 150000), true
  );
  perform pg_temp.check(res_ok->>'status' = 'ACCEPTED', 'Verified webhook accepted');
  perform pg_temp.check(
    (select count(*) from orders_private.payment_webhooks where event_id = evt_id and signature_verified = true) = 1,
    'Verified webhook stored'
  );

  -- Replay of same event_id is deduplicated
  res_dup := orders_private.ingest_verified_webhook(
    'razorpay', evt_id, 'payment.captured', jsonb_build_object('amount', 150000), true
  );
  perform pg_temp.check(res_dup->>'status' = 'ALREADY_PROCESSED', 'Duplicate webhook returns ALREADY_PROCESSED');
  perform pg_temp.check(
    (select count(*) from orders_private.payment_webhooks where event_id = evt_id) = 1,
    'Duplicate webhook does not create additional rows'
  );
end $$;
rollback;

-- ----------------------------------------------------------------------------
-- Test 4: Full Online Payment Reconciliation & Order Creation
-- ----------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

create temp table _t4_ctx on commit drop as
select
  (q->>'quote_id')::uuid as qid,
  (q->'pricing'->>'total_payable_paise')::bigint as total_paise,
  (att->>'attempt_id')::uuid as att_id,
  'order_test_rzp_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10) as rzp_order_id
from (
  select gen_random_uuid() as req, public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid()) as q
) s,
lateral (
  select public.payment_attempt_create((q->>'quote_id')::uuid, req, 'razorpay') as att
) a;

reset role;

do $$
declare
  ctx record;
  rec jsonb;
  rec_replay jsonb;
  oid uuid;
  ord_rec public.orders%rowtype;
  pay_rec public.order_payments%rowtype;
  settle_rec orders_private.store_settlements%rowtype;
begin
  select * into ctx from _t4_ctx;

  -- Backend attaches provider order
  perform orders_private.payment_attempt_attach_provider(ctx.att_id, ctx.rzp_order_id, '{}'::jsonb);

  -- Backend reconciles captured payment
  rec := orders_private.reconcile_captured_payment(
    'razorpay',
    ctx.rzp_order_id,
    'pay_test_001',
    ctx.total_paise,
    'upi',
    jsonb_build_object('vpa', 'testuser@okaxis')
  );

  perform pg_temp.check(rec->>'status' = 'ORDER_CREATED', 'Reconciliation creates order');
  perform pg_temp.check(rec->>'payment_method' = 'online_upi', 'Payment method is online_upi');
  oid := (rec->>'order_id')::uuid;

  -- Verify orders row
  select * into ord_rec from public.orders where id = oid;
  perform pg_temp.check(ord_rec.order_status = 'placed', 'Order status is placed');
  perform pg_temp.check(ord_rec.stock_allocated = true, 'Stock allocated is true');
  perform pg_temp.check(ord_rec.total_payable_paise = ctx.total_paise, 'Order total matches quote');

  -- Verify order_payments row
  select * into pay_rec from public.order_payments where order_id = oid;
  perform pg_temp.check(pay_rec.payment_method = 'online_upi', 'Payment ledger method online_upi');
  perform pg_temp.check(pay_rec.payment_status = 'collected', 'Payment ledger status collected');
  perform pg_temp.check(pay_rec.payment_attempt_id = ctx.att_id, 'Payment ledger links to attempt');
  perform pg_temp.check(pay_rec.collected_at is not null, 'Payment collection timestamp set');

  -- Verify inventory decremented
  perform pg_temp.check((select stock_quantity from public.product_offers where id = 'gate-c-010-offer') = 9, 'Stock decremented to 9');

  -- Verify reservation marked committed
  perform pg_temp.check(
    (select count(*) from orders_private.stock_reservations where attempt_id = ctx.att_id and committed = true and not released) = 1,
    'Reservation committed'
  );

  -- Verify quote invalidated
  perform pg_temp.check(
    (select reason_code = 'ORDER_CREATED' and superseded_at is not null from public.checkout_quotes where id = ctx.qid),
    'Quote marked SUPERSEDED with reason ORDER_CREATED'
  );

  -- Verify customer cart cleared
  perform pg_temp.check(
    (select count(*) from public.customer_carts where user_id = '00000000-0000-0000-0000-00000000ad77') = 0,
    'Cart cleared after order creation'
  );

  -- Verify store settlement record created
  select * into settle_rec from orders_private.store_settlements where order_id = oid;
  perform pg_temp.check(settle_rec.settlement_status = 'unsettled', 'Settlement record initialized as unsettled');
  perform pg_temp.check(settle_rec.gross_order_paise = ord_rec.total_payable_paise, 'Gross settlement matches total');
  perform pg_temp.check(settle_rec.platform_commission_paise > 0, 'Platform commission computed');
  perform pg_temp.check(settle_rec.net_boutique_payout_paise > 0, 'Net boutique payout computed');

  -- Idempotent reconciliation replay
  rec_replay := orders_private.reconcile_captured_payment(
    'razorpay',
    ctx.rzp_order_id,
    'pay_test_001',
    ctx.total_paise,
    'upi',
    jsonb_build_object('vpa', 'testuser@okaxis')
  );
  perform pg_temp.check(rec_replay->>'status' = 'ALREADY_ORDER_CREATED', 'Reconciliation replay returns ALREADY_ORDER_CREATED');
  perform pg_temp.check((rec_replay->>'order_id')::uuid = oid, 'Replay returns identical order_id');
  perform pg_temp.check((select stock_quantity from public.product_offers where id = 'gate-c-010-offer') = 9, 'Stock not double-decremented on replay');
end $$;

rollback;

-- ----------------------------------------------------------------------------
-- Test 5: Amount Mismatch Protection & Automated Audit
-- ----------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

create temp table _t5_ctx on commit drop as
select
  (att->>'attempt_id')::uuid as att_id,
  'order_test_mismatch_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10) as rzp_order_id
from (
  select gen_random_uuid() as req, (public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid())->>'quote_id')::uuid as qid
) s,
lateral (
  select public.payment_attempt_create(qid, req, 'razorpay') as att
) a;

reset role;

do $$
declare
  ctx record;
  rec jsonb;
begin
  select * into ctx from _t5_ctx;
  perform orders_private.payment_attempt_attach_provider(ctx.att_id, ctx.rzp_order_id, '{}'::jsonb);

  -- Reconcile with mismatching amount (9999 paise instead of quote total)
  rec := orders_private.reconcile_captured_payment('razorpay', ctx.rzp_order_id, 'pay_mismatch_001', 9999, 'upi');
  perform pg_temp.check(rec->>'status' = 'AMOUNT_MISMATCH_MANUAL_REVIEW', 'Reconcile returns AMOUNT_MISMATCH_MANUAL_REVIEW');
  perform pg_temp.check((rec->>'refund_enqueued')::boolean = true, 'Refund enqueued flag is true');

  -- Verify attempt status marked manual_review_required
  perform pg_temp.check(
    (select status from public.payment_attempts where id = ctx.att_id) = 'manual_review_required',
    'Attempt marked manual_review_required'
  );

  -- Verify refund enqueued for captured mismatched amount
  perform pg_temp.check(
    (select amount_paise from public.payment_refunds where payment_attempt_id = ctx.att_id and reason = 'PAYMENT_AMOUNT_MISMATCH') = 9999,
    'Compensating refund enqueued for mismatched amount'
  );
end $$;

rollback;

-- ----------------------------------------------------------------------------
-- Test 6: Reservation Expiration & Background Cleanup
-- ----------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

create temp table _t6_ctx on commit drop as
select
  (att->>'attempt_id')::uuid as att_id
from (
  select gen_random_uuid() as req, (public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid())->>'quote_id')::uuid as qid
) s,
lateral (
  select public.payment_attempt_create(qid, req, 'razorpay') as att
) a;

reset role;

do $$
declare
  v_att_id uuid;
  cleaned integer;
begin
  select att_id into v_att_id from _t6_ctx;

  -- Artificially advance timestamps past expiration
  update public.payment_attempts set reserved_until = clock_timestamp() - interval '1 minute' where id = v_att_id;
  update orders_private.stock_reservations set expires_at = clock_timestamp() - interval '1 minute' where attempt_id = v_att_id;

  -- Run background cleanup helper
  cleaned := orders_private.release_expired_reservations();
  perform pg_temp.check(cleaned >= 1, 'Cleanup released expired reservation');

  -- Verify attempt is expired
  perform pg_temp.check(
    (select status from public.payment_attempts where id = v_att_id) = 'expired',
    'Timed-out payment attempt marked expired'
  );
  perform pg_temp.check(
    (select released from orders_private.stock_reservations where attempt_id = v_att_id) = true,
    'Expired reservation marked released'
  );
end $$;

rollback;

-- ----------------------------------------------------------------------------
-- Test 7: Late Webhook Post-Expiry with Stock Exhausted (Failsafe Auto-Refund)
-- ----------------------------------------------------------------------------
begin;
-- Set stock to exactly 1
update public.product_offers set stock_quantity = 1 where id = 'gate-c-010-offer';

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

create temp table _t7_ctx on commit drop as
select
  (q->'pricing'->>'total_payable_paise')::bigint as pay_amt,
  (att->>'attempt_id')::uuid as att_id,
  'order_late_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10) as rzp_order_id
from (
  select gen_random_uuid() as req, public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid()) as q
) s,
lateral (
  select public.payment_attempt_create((q->>'quote_id')::uuid, req, 'razorpay') as att
) a;

reset role;

do $$
declare
  ctx record;
  rec jsonb;
begin
  select * into ctx from _t7_ctx;

  perform orders_private.payment_attempt_attach_provider(ctx.att_id, ctx.rzp_order_id, '{}'::jsonb);

  -- Simulate expiration of reservation
  update public.payment_attempts set reserved_until = clock_timestamp() - interval '5 minutes' where id = ctx.att_id;
  update orders_private.stock_reservations set expires_at = clock_timestamp() - interval '5 minutes', released = true where attempt_id = ctx.att_id;

  -- Another customer or process completely exhausts stock to 0
  update public.product_offers set stock_quantity = 0, in_stock = false where id = 'gate-c-010-offer';

  -- Webhook arrives from Razorpay with payment.captured!
  rec := orders_private.reconcile_captured_payment(
    'razorpay', ctx.rzp_order_id, 'pay_late_001', ctx.pay_amt, 'upi'
  );

  -- Verify system refuses to create unfulfillable order and enqueues refund
  perform pg_temp.check(rec->>'status' = 'REFUND_ENQUEUED_OUT_OF_STOCK', 'System triggers REFUND_ENQUEUED_OUT_OF_STOCK');
  perform pg_temp.check(rec->>'reason' = 'INVENTORY_UNAVAILABLE_AFTER_PAYMENT', 'Reason is INVENTORY_UNAVAILABLE_AFTER_PAYMENT');
  perform pg_temp.check((select count(*) from public.orders) = 0, 'No unfulfillable order created');

  -- Verify payment_attempts status is reconciliation_failed
  perform pg_temp.check(
    (select status from public.payment_attempts where id = ctx.att_id) = 'reconciliation_failed',
    'Payment attempt status updated to reconciliation_failed'
  );

  -- Verify refund entry in public.payment_refunds
  perform pg_temp.check(
    (select count(*) from public.payment_refunds where payment_attempt_id = ctx.att_id and reason = 'INVENTORY_UNAVAILABLE_AFTER_PAYMENT' and status = 'pending') = 1,
    'Compensating refund enqueued in pending state'
  );
end $$;

-- Switch back to User A and verify customer refund visibility
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

do $$
declare
  ctx record;
  user_refunds jsonb;
begin
  select * into ctx from _t7_ctx;
  user_refunds := public.payment_refunds_list();
  perform pg_temp.check(jsonb_array_length(user_refunds->'refunds') = 1, 'Customer sees 1 pending refund');
  perform pg_temp.check((user_refunds->'refunds'->0->>'amount_paise')::bigint = ctx.pay_amt, 'Customer refund amount matches payment');
end $$;

reset role;
rollback;

-- ----------------------------------------------------------------------------
-- Test 8: Concurrency & Last Item Race between COD and Online
-- ----------------------------------------------------------------------------
begin;
-- Stock = 1
update public.product_offers set stock_quantity = 1 where id = 'gate-c-010-offer';

-- Setup User B address and cart under postgres
insert into public.customer_addresses (
  id, user_id, recipient_name, contact_mobile, line1, line2, city, state, postal_code, label, is_default
) values (
  'c0100000-0000-4000-8000-000000000088', '00000000-0000-0000-0000-00000000ad78',
  'User B', '9888888888', 'Line 1', null, 'Chennai', 'Tamil Nadu', '600018', 'home', true
) on conflict (id) do nothing;

insert into public.customer_carts (id, user_id, store_id)
values ('c0100000-0000-4000-8000-000000000089', '00000000-0000-0000-0000-00000000ad78', 'gate-c-010-store')
on conflict (id) do nothing;

insert into public.cart_lines (id, cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise)
values ('c0100000-0000-4000-8000-000000000090', 'c0100000-0000-4000-8000-000000000089',
        '00000000-0000-0000-0000-00000000ad78', 'gate-c-010-offer', 'gate-c-010-product', null, 1, 150000)
on conflict (id) do nothing;

-- User A initiates online checkout and reserves the item
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

do $$
declare
  q jsonb;
  qid uuid;
  att jsonb;
  req_a uuid := gen_random_uuid();
begin
  q := public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid());
  qid := (q->>'quote_id')::uuid;
  att := public.payment_attempt_create(qid, req_a, 'razorpay');
  perform pg_temp.check(att->>'status' = 'AWAITING_PROVIDER_ORDER', 'User A got online reservation for the single item');
end $$;

-- Switch to User B trying to place COD order for the same item
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad78', true);

do $$
declare
  q_b jsonb;
  qid_b uuid;
  req_b uuid := gen_random_uuid();
begin
  q_b := public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000088', gen_random_uuid());
  qid_b := (q_b->>'quote_id')::uuid;

  -- User B attempts COD order: MUST BE REJECTED because stock (1) - active reservations (1) = 0!
  begin
    perform public.order_create_cod(qid_b, req_b);
    raise exception 'COD should have been rejected due to active online reservation';
  exception when others then
    perform pg_temp.check(sqlstate = '22023', 'COD order rejected due to active online reservation (22023)');
  end;
end $$;

reset role;
rollback;

-- ----------------------------------------------------------------------------
-- Test 9: Two Concurrent Online Reservations for Single Stock Item
-- ----------------------------------------------------------------------------
begin;
-- Stock = 1
update public.product_offers set stock_quantity = 1 where id = 'gate-c-010-offer';

-- Setup User B address and cart under postgres
insert into public.customer_addresses (
  id, user_id, recipient_name, contact_mobile, line1, line2, city, state, postal_code, label, is_default
) values (
  'c0100000-0000-4000-8000-000000000088', '00000000-0000-0000-0000-00000000ad78',
  'User B', '9888888888', 'Line 1', null, 'Chennai', 'Tamil Nadu', '600018', 'home', true
) on conflict (id) do nothing;

insert into public.customer_carts (id, user_id, store_id)
values ('c0100000-0000-4000-8000-000000000089', '00000000-0000-0000-0000-00000000ad78', 'gate-c-010-store')
on conflict (id) do nothing;

insert into public.cart_lines (id, cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise)
values ('c0100000-0000-4000-8000-000000000090', 'c0100000-0000-4000-8000-000000000089',
        '00000000-0000-0000-0000-00000000ad78', 'gate-c-010-offer', 'gate-c-010-product', null, 1, 150000)
on conflict (id) do nothing;

-- User A reserves item
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

do $$
declare
  q jsonb;
  qid uuid;
begin
  q := public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid());
  qid := (q->>'quote_id')::uuid;
  perform public.payment_attempt_create(qid, gen_random_uuid(), 'razorpay');
end $$;

-- User B tries to reserve same item
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad78', true);

do $$
declare
  q_b jsonb;
  qid_b uuid;
begin
  q_b := public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000088', gen_random_uuid());
  qid_b := (q_b->>'quote_id')::uuid;

  begin
    perform public.payment_attempt_create(qid_b, gen_random_uuid(), 'razorpay');
    raise exception 'Second online reservation should have been rejected';
  exception when others then
    perform pg_temp.check(sqlstate = '22023', 'Second online reservation rejected for insufficient stock (22023)');
  end;
end $$;

reset role;
rollback;

-- ----------------------------------------------------------------------------
-- Test 10: Online Order Cancellation & Refund Flow
-- ----------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

create temp table _t10_ctx on commit drop as
select
  (q->'pricing'->>'total_payable_paise')::bigint as total_paise,
  (att->>'attempt_id')::uuid as att_id,
  'order_cancel_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10) as rzp_order_id
from (
  select gen_random_uuid() as req, public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid()) as q
) s,
lateral (
  select public.payment_attempt_create((q->>'quote_id')::uuid, req, 'razorpay') as att
) a;

reset role;

do $$
declare
  ctx record;
  rec jsonb;
  oid uuid;
  cancel_res jsonb;
  cancel_replay jsonb;
begin
  select * into ctx from _t10_ctx;
  perform orders_private.payment_attempt_attach_provider(ctx.att_id, ctx.rzp_order_id, '{}'::jsonb);
  rec := orders_private.reconcile_captured_payment(
    'razorpay', ctx.rzp_order_id, 'pay_cancel_001', ctx.total_paise, 'upi'
  );
  oid := (rec->>'order_id')::uuid;

  -- Initial stock was 10, decremented to 9
  perform pg_temp.check((select stock_quantity from public.product_offers where id = 'gate-c-010-offer') = 9, 'Stock was decremented to 9');

  -- Cancel the online paid order
  cancel_res := orders_private.apply_order_cancellation(oid, 'customer', '00000000-0000-0000-0000-00000000ad77'::uuid, 'Customer requested cancellation');

  perform pg_temp.check(cancel_res->>'status' = 'CANCELLED', 'Order cancelled');
  perform pg_temp.check((cancel_res->>'stock_restored')::boolean = true, 'Stock restored flag is true');
  perform pg_temp.check((cancel_res->>'refund_enqueued')::boolean = true, 'Refund enqueued flag is true');

  -- Verify stock restored back to 10
  perform pg_temp.check((select stock_quantity from public.product_offers where id = 'gate-c-010-offer') = 10, 'Stock restored back to 10');

  -- Verify refund entry in public.payment_refunds
  perform pg_temp.check(
    (select count(*) from public.payment_refunds where order_id = oid and status = 'pending') = 1,
    'Compensating refund enqueued in public.payment_refunds'
  );

  -- Verify order_payments status is refund_pending
  perform pg_temp.check(
    (select payment_status from public.order_payments where order_id = oid) = 'refund_pending',
    'Order payment status updated to refund_pending'
  );

  -- Cancellation idempotency: repeated cancellation returns ALREADY_CANCELLED
  cancel_replay := orders_private.apply_order_cancellation(oid, 'customer', '00000000-0000-0000-0000-00000000ad77'::uuid, 'Repeat cancel');
  perform pg_temp.check(cancel_replay->>'status' = 'ALREADY_CANCELLED', 'Repeated cancel returns ALREADY_CANCELLED');
  perform pg_temp.check((select stock_quantity from public.product_offers where id = 'gate-c-010-offer') = 10, 'Stock not double-restored');
  perform pg_temp.check((select count(*) from public.payment_refunds where order_id = oid) = 1, 'Refund not duplicated');
end $$;

rollback;

-- ----------------------------------------------------------------------------
-- Test 11: Foreign Account Isolation & RLS Security
-- ----------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

do $$
declare
  q jsonb;
  qid uuid;
  req uuid := gen_random_uuid();
  att jsonb;
  att_id uuid;
begin
  q := public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid());
  qid := (q->>'quote_id')::uuid;
  att := public.payment_attempt_create(qid, req, 'razorpay');
  att_id := (att->>'attempt_id')::uuid;

  -- Switch to User B
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad78', true);

  -- User B cannot inspect User A's payment attempt
  perform pg_temp.check(
    pg_temp.rejects(format('select public.payment_attempt_get(%L)', att_id), '22023'),
    'User B cannot get User A payment attempt'
  );

  -- User B cannot select User A's attempt row directly from public.payment_attempts
  perform pg_temp.check(
    (select count(*) from public.payment_attempts where id = att_id) = 0,
    'RLS blocks User B from seeing User A payment attempt rows'
  );

  -- User B cannot create payment attempt for User A's quote
  perform pg_temp.check(
    pg_temp.rejects(format('select public.payment_attempt_create(%L, %L, %L)', qid, gen_random_uuid(), 'razorpay'), '42501'),
    'User B cannot create payment attempt for User A quote'
  );

  -- Unauthenticated caller rejected
  perform set_config('request.jwt.claim.sub', '', true);
  perform pg_temp.check(
    pg_temp.rejects(format('select public.payment_attempt_create(%L, %L, %L)', qid, gen_random_uuid(), 'razorpay'), '42501'),
    'Unauthenticated caller rejected'
  );
end $$;

reset role;
rollback;

-- ----------------------------------------------------------------------------
-- Test 12: COD Regression Verification
-- ----------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

create temp table _t12_ctx on commit drop as
select
  (q->>'quote_id')::uuid as qid,
  gen_random_uuid() as req
from (
  select public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid()) as q
) s;

do $$
declare
  ctx record;
  r jsonb;
  oid uuid;
begin
  select * into ctx from _t12_ctx;

  -- Regular COD order creation passes
  r := public.order_create_cod(ctx.qid, ctx.req);
  perform pg_temp.check(r->>'status' = 'ORDER_CREATED', 'COD order created successfully');
  perform pg_temp.check(r->>'payment_method' = 'cash_on_delivery', 'Payment method is cash_on_delivery');
end $$;

reset role;

do $$
declare
  ctx record;
  oid uuid;
  cancel_res jsonb;
begin
  select * into ctx from _t12_ctx;
  select id into oid from public.orders where quote_id = ctx.qid;

  -- Stock was 10, decremented to 9
  perform pg_temp.check((select stock_quantity from public.product_offers where id = 'gate-c-010-offer') = 9, 'COD decremented stock to 9');

  -- Cancellation of COD order voids pending_collection and restores stock without refund
  cancel_res := orders_private.apply_order_cancellation(oid, 'customer', '00000000-0000-0000-0000-00000000ad77'::uuid, 'COD cancel');
  perform pg_temp.check(cancel_res->>'status' = 'CANCELLED', 'COD order cancelled');
  perform pg_temp.check((cancel_res->>'stock_restored')::boolean = true, 'COD stock restored');
  perform pg_temp.check((cancel_res->>'refund_enqueued')::boolean = false, 'No refund enqueued for COD');
  perform pg_temp.check((select payment_status from public.order_payments where order_id = oid) = 'voided', 'COD payment voided');
  perform pg_temp.check((select stock_quantity from public.product_offers where id = 'gate-c-010-offer') = 10, 'Stock restored back to 10');
end $$;

rollback;

do $$ begin
  raise notice '=======================================================';
  raise notice 'ALL 12 ONLINE PAYMENTS TEST SUITES PASSED SUCCESSFULLY!';
  raise notice '=======================================================';
end $$;
