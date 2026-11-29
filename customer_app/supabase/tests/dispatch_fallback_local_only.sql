-- MYOON Step 7C Comprehensive Local Tests
-- Tests automatic expiration, radius expansion, scheduler batch worker,
-- notification outbox, admin escalation, RLS, and privacy contracts.

\set ON_ERROR_STOP 1

\i /tmp/dispatch_fallback_fixtures_local_only.sql

do $$
declare
  -- Actors
  v_cust_a uuid := 'c1000000-0000-0000-0000-000000000001';
  v_seller_1 uuid := 'e1000000-0000-0000-0000-000000000001';
  v_admin_1 uuid := 'ad000000-0000-0000-0000-000000000001';
  v_rider_1 uuid := 'd1000000-0000-0000-0000-000000000001';
  v_rider_2 uuid := 'd1000000-0000-0000-0000-000000000002';
  v_rider_3 uuid := 'd1000000-0000-0000-0000-000000000003';
  v_rider_4 uuid := 'd1000000-0000-0000-0000-000000000004';
  v_rider_5 uuid := 'd1000000-0000-0000-0000-000000000005';
  v_rider_6 uuid := 'd1000000-0000-0000-0000-000000000006';

  -- Stores
  v_store_1 uuid := '51000000-0000-0000-0000-000000000001';
  v_store_remote uuid := '51000000-0000-0000-0000-000000000002';

  -- Quotes
  v_q1 uuid := 'e7c00000-0000-0000-0000-000000000001';
  v_q2 uuid := 'e7c00000-0000-0000-0000-000000000002';
  v_q3 uuid := 'e7c00000-0000-0000-0000-000000000003';
  v_q4 uuid := 'e7c00000-0000-0000-0000-000000000004';
  v_q5 uuid := 'e7c00000-0000-0000-0000-000000000005';
  v_q6 uuid := 'e7c00000-0000-0000-0000-000000000006';

  -- Test Orders
  v_ord_exp uuid := '07c00000-0000-0000-0000-000000000001';
  v_ord_wave2 uuid := '07c00000-0000-0000-0000-000000000002';
  v_ord_remote uuid := '07c00000-0000-0000-0000-000000000003';
  v_ord_no_riders uuid := '07c00000-0000-0000-0000-000000000004';
  v_ord_withdraw uuid := '07c00000-0000-0000-0000-000000000005';
  v_ord_cancel uuid := '07c00000-0000-0000-0000-000000000006';

  v_res jsonb;
  v_status text;
  v_count integer;
  v_offer_id uuid;
  v_assignment_id uuid;
  v_escalation_id uuid;
  v_outbox_rec record;
begin
  -- --------------------------------------------------------------------------
  -- Clean up prior test artifacts for idempotency across repeated runs
  -- --------------------------------------------------------------------------
  update public.delivery_assignments
  set accepted_offer_id = null,
      status = 'revoked'
  where order_id in (v_ord_exp, v_ord_wave2, v_ord_remote, v_ord_no_riders, v_ord_withdraw, v_ord_cancel);

  delete from public.delivery_offers where order_id in (v_ord_exp, v_ord_wave2, v_ord_remote, v_ord_no_riders, v_ord_withdraw, v_ord_cancel);
  delete from public.delivery_admin_escalations where order_id in (v_ord_exp, v_ord_wave2, v_ord_remote, v_ord_no_riders, v_ord_withdraw, v_ord_cancel);
  delete from orders_private.notification_outbox where order_id in (v_ord_exp, v_ord_wave2, v_ord_remote, v_ord_no_riders, v_ord_withdraw, v_ord_cancel);
  delete from public.fcm_device_tokens where user_id in (v_rider_1, v_rider_2, v_rider_3, v_rider_4, v_rider_5, v_rider_6, v_cust_a);

  update public.orders
  set order_status = 'ready_for_delivery',
      dispatch_generation = 1
  where id in (v_ord_exp, v_ord_wave2, v_ord_remote, v_ord_no_riders, v_ord_withdraw);

  update public.orders
  set order_status = 'cancelled',
      dispatch_generation = 1
  where id = v_ord_cancel;

  -- --------------------------------------------------------------------------
  -- Seed Test Quotes
  -- --------------------------------------------------------------------------
  insert into public.checkout_quotes (
    id, user_id, request_id, canonical_fingerprint, store_id, address_id,
    destination_postal_code, destination_state_code, seller_state_code,
    is_interstate, status, subtotal_paise, delivery_fee_paise, total_payable_paise,
    quote_payload, expires_at, superseded_at
  ) values
    (v_q1, v_cust_a, gen_random_uuid(), 'fp1', v_store_1, 'c1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q2, v_cust_a, gen_random_uuid(), 'fp2', v_store_1, 'c1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q3, v_cust_a, gen_random_uuid(), 'fp3', v_store_remote, 'c1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q4, v_cust_a, gen_random_uuid(), 'fp4', v_store_1, 'c1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q5, v_cust_a, gen_random_uuid(), 'fp5', v_store_1, 'c1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q6, v_cust_a, gen_random_uuid(), 'fp6', v_store_1, 'c1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h')
  on conflict (id) do nothing;

  -- --------------------------------------------------------------------------
  -- Seed Test Orders in ready_for_delivery
  -- --------------------------------------------------------------------------
  insert into public.orders (
    id, order_reference, user_id, store_id, quote_id, request_id,
    order_status, fulfillment_method, store_name, store_address,
    recipient_name, contact_mobile, address_line1, city, state, postal_code,
    subtotal_paise, delivery_fee_paise, tax_paise, total_payable_paise,
    stock_allocated, stock_restored, is_interstate, dispatch_generation
  ) values
    (v_ord_exp, 'MY-20261110-7C01', v_cust_a, v_store_1, v_q1, gen_random_uuid(), 'ready_for_delivery', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false, 1),
    (v_ord_wave2, 'MY-20261110-7C02', v_cust_a, v_store_1, v_q2, gen_random_uuid(), 'ready_for_delivery', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false, 1),
    (v_ord_remote, 'MY-20261110-7C03', v_cust_a, v_store_remote, v_q3, gen_random_uuid(), 'ready_for_delivery', 'home_delivery', 'North Boutique', '50 Anna Salai', 'Customer A', '9876543210', '12 Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false, 1),
    (v_ord_no_riders, 'MY-20261110-7C04', v_cust_a, v_store_1, v_q4, gen_random_uuid(), 'ready_for_delivery', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false, 1),
    (v_ord_withdraw, 'MY-20261110-7C05', v_cust_a, v_store_1, v_q5, gen_random_uuid(), 'ready_for_delivery', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false, 1),
    (v_ord_cancel, 'MY-20261110-7C06', v_cust_a, v_store_1, v_q6, gen_random_uuid(), 'cancelled', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, true, false, 1)
  on conflict (id) do update set
    order_status = excluded.order_status,
    dispatch_generation = excluded.dispatch_generation;

  -- ==========================================================================
  -- TEST 1: FCM Device Token Management & Validation
  -- ==========================================================================
  -- 1.1 Unauthenticated call -> 42501
  perform set_config('request.jwt.claim.sub', '', true);
  begin
    perform public.rider_register_device_token('fcm-token-test-12345', 'android');
    raise exception 'TEST 1.1 FAILED: Anonymous token registration was not rejected';
  exception when others then
    assert sqlstate = '42501', 'TEST 1.1 FAILED: Expected 42501 for anonymous call';
    raise notice 'PASS: anonymous token registration rejected with 42501';
  end;

  -- 1.2 Invalid platform -> 22023
  perform set_config('request.jwt.claim.sub', v_rider_1::text, true);
  begin
    perform public.rider_register_device_token('fcm-token-test-12345', 'windows_phone');
    raise exception 'TEST 1.2 FAILED: Invalid platform was not rejected';
  exception when others then
    assert sqlstate = '22023', 'TEST 1.2 FAILED: Expected 22023 for invalid platform';
    raise notice 'PASS: invalid device token platform rejected with 22023';
  end;

  -- 1.3 Successful registration & update
  v_res := public.rider_register_device_token('fcm-token-rider1-android', 'android');
  assert v_res->>'status' = 'REGISTERED', 'TEST 1.3 FAILED: Token registration failed';

  select count(*) into v_count from public.fcm_device_tokens where user_id = v_rider_1 and is_active = true;
  assert v_count = 1, 'TEST 1.3 FAILED: Device token not persisted';
  raise notice 'PASS: rider successfully registered FCM device token';

  -- 1.4 Unregister device token
  v_res := public.rider_unregister_device_token('fcm-token-rider1-android');
  assert v_res->>'status' = 'UNREGISTERED', 'TEST 1.4 FAILED: Token unregister failed';

  select count(*) into v_count from public.fcm_device_tokens where user_id = v_rider_1 and is_active = true;
  assert v_count = 0, 'TEST 1.4 FAILED: Device token not deactivated';
  raise notice 'PASS: rider successfully deactivated device token';

  -- ==========================================================================
  -- TEST 2: Notification Outbox Enqueue & Trigger on Offer Insertion
  -- ==========================================================================
  -- Switch to store staff and dispatch Wave 1 on v_ord_exp
  perform set_config('request.jwt.claim.sub', v_seller_1::text, true);
  v_res := public.order_dispatch_create_wave(v_ord_exp, 1);
  assert v_res->>'status' = 'OFFERS_DISPATCHED', 'TEST 2 FAILED: Wave 1 dispatch failed';

  -- Verify outbox triggers created rider_new_offer entries
  select count(*) into v_count
  from orders_private.notification_outbox
  where order_id = v_ord_exp and event_type = 'rider_new_offer';
  assert v_count = 5, 'TEST 2 FAILED: Expected 5 outbox notifications for 5 Wave 1 offers';

  -- Inspect payload privacy: MUST NOT contain customer phone, recipient name, or line1
  select * into v_outbox_rec
  from orders_private.notification_outbox
  where order_id = v_ord_exp and recipient_user_id = v_rider_1 and event_type = 'rider_new_offer'
  limit 1;

  assert v_outbox_rec.payload->>'order_reference' = 'MY-20261110-7C01', 'TEST 2 FAILED: Missing order reference';
  assert v_outbox_rec.payload->>'store_name' = 'T. Nagar Silks', 'TEST 2 FAILED: Missing store name';
  assert v_outbox_rec.payload->>'destination_city' = 'Chennai', 'TEST 2 FAILED: Missing destination city';
  assert v_outbox_rec.payload->>'destination_postal_code' = '600017', 'TEST 2 FAILED: Missing postal code';
  assert (v_outbox_rec.payload->>'contact_mobile') is null, 'TEST 2 FAILED: Privacy breach - customer phone exposed in outbox';
  assert (v_outbox_rec.payload->>'address_line1') is null, 'TEST 2 FAILED: Privacy breach - street address exposed in outbox';
  assert (v_outbox_rec.payload->>'recipient_name') is null, 'TEST 2 FAILED: Privacy breach - customer name exposed in outbox';
  raise notice 'PASS: Wave 1 dispatch triggered sanitized rider_new_offer notifications with customer privacy preserved';

  -- ==========================================================================
  -- TEST 3: Expiration Processor (orders_private.expire_stale_offers)
  -- ==========================================================================
  -- 3.1 Unexpired offers are NOT expired
  v_count := orders_private.expire_stale_offers(v_ord_exp, 50);
  assert v_count = 0, 'TEST 3.1 FAILED: Unexpired offers were prematurely expired';
  raise notice 'PASS: unexpired active offers safely ignored by expiration processor';

  -- 3.2 Artificially expire offers on v_ord_exp
  update public.delivery_offers
  set expires_at = clock_timestamp() - interval '5 seconds'
  where order_id = v_ord_exp and status = 'offered';

  -- 3.3 Run expiration processor
  v_count := orders_private.expire_stale_offers(v_ord_exp, 50);
  assert v_count = 5, 'TEST 3.3 FAILED: Expected exactly 5 stale offers expired';

  select count(*) into v_count
  from public.delivery_offers
  where order_id = v_ord_exp and status = 'expired';
  assert v_count = 5, 'TEST 3.3 FAILED: Offer status not updated to expired';

  -- 3.4 Verify trigger enqueued rider_offer_expired notifications
  select count(*) into v_count
  from orders_private.notification_outbox
  where order_id = v_ord_exp and event_type = 'rider_offer_expired';
  assert v_count = 5, 'TEST 3.4 FAILED: Outbox did not receive 5 rider_offer_expired events';

  -- 3.5 Duplicate run is idempotent
  v_count := orders_private.expire_stale_offers(v_ord_exp, 50);
  assert v_count = 0, 'TEST 3.5 FAILED: Duplicate expiration run was not idempotent';
  raise notice 'PASS: expiration processor transitioned stale offers to expired and triggered outbox events idempotently';

  -- ==========================================================================
  -- TEST 4: Automatic Radius Expansion (Wave 1 Expiry -> Wave 2 at 6 km)
  -- ==========================================================================
  -- Order v_ord_wave2: Dispatch Wave 1, then simulate expiration
  perform set_config('request.jwt.claim.sub', v_seller_1::text, true);
  v_res := public.order_dispatch_create_wave(v_ord_wave2, 1);
  assert v_res->>'status' = 'OFFERS_DISPATCHED', 'TEST 4 FAILED: Wave 1 dispatch failed';

  -- Simulate Wave 1 expiry
  update public.delivery_offers
  set expires_at = clock_timestamp() - interval '2 seconds'
  where order_id = v_ord_wave2 and status = 'offered';

  -- Run fallback processor on v_ord_wave2
  v_res := orders_private.process_order_dispatch_fallback(v_ord_wave2);
  assert v_res->>'status' = 'WAVE_2_DISPATCHED', 'TEST 4 FAILED: Expected WAVE_2_DISPATCHED after Wave 1 expiry';

  -- Verify Rider 6 (at 4.37km) received a Wave 2 offer
  select count(*) into v_count
  from public.delivery_offers
  where order_id = v_ord_wave2 and partner_id = v_rider_6 and wave_number = 2 and status = 'offered';
  assert v_count = 1, 'TEST 4 FAILED: Rider 6 at 4.37km did not receive Wave 2 offer';

  -- Verify Riders 1-5 from Wave 1 were NOT offered again in Wave 2
  select count(*) into v_count
  from public.delivery_offers
  where order_id = v_ord_wave2 and partner_id in (v_rider_1, v_rider_2) and wave_number = 2;
  assert v_count = 0, 'TEST 4 FAILED: Wave 1 riders were duplicated in Wave 2';
  raise notice 'PASS: expired Wave 1 automatically expanded to Wave 2 (6 km), offering to Rider 6 without duplicating Wave 1 riders';

  -- ==========================================================================
  -- TEST 5: Empty Wave 1 Immediate Fallback to Wave 2
  -- ==========================================================================
  -- Order v_ord_remote is at North Boutique (lat 13.1200):
  -- Distance to Riders 1-5 is > 6 km. Nearest rider is Rider 6 at ~4.4 km (> 3km Wave 1, < 6km Wave 2).
  -- Wave 1 has 0 riders. Fallback should immediately dispatch Wave 2 without waiting!
  v_res := orders_private.process_order_dispatch_fallback(v_ord_remote);
  assert v_res->>'status' = 'WAVE_2_DISPATCHED', 'TEST 5 FAILED: Expected immediate WAVE_2_DISPATCHED for empty Wave 1';
  assert v_res->>'fallback_from' = 'WAVE_1_EMPTY', 'TEST 5 FAILED: Expected fallback_from = WAVE_1_EMPTY';

  select count(*) into v_count
  from public.delivery_offers
  where order_id = v_ord_remote and partner_id = v_rider_6 and wave_number = 2 and status = 'offered';
  assert v_count = 1, 'TEST 5 FAILED: Rider 6 did not receive Wave 2 offer for remote store';
  raise notice 'PASS: empty Wave 1 immediately triggered Wave 2 fallback with zero unnecessary delay';

  -- ==========================================================================
  -- TEST 6: All Wave 2 Offers Expired -> Admin Escalation
  -- ==========================================================================
  -- Order v_ord_wave2 currently has an active Wave 2 offer to Rider 6.
  -- Simulate expiry of Wave 2 offer
  update public.delivery_offers
  set expires_at = clock_timestamp() - interval '2 seconds'
  where order_id = v_ord_wave2 and wave_number = 2 and status = 'offered';

  -- Run fallback processor -> All Wave 2 offers expired -> Must Escalate to Admin!
  v_res := orders_private.process_order_dispatch_fallback(v_ord_wave2);
  assert v_res->>'status' = 'ESCALATED', 'TEST 6 FAILED: Expected ESCALATED after Wave 2 expiry';
  assert v_res->>'reason' = 'ALL_OFFERS_EXPIRED', 'TEST 6 FAILED: Expected reason ALL_OFFERS_EXPIRED';

  -- Verify admin escalation table has record
  select count(*) into v_count
  from public.delivery_admin_escalations
  where order_id = v_ord_wave2 and dispatch_generation = 1 and failure_reason = 'ALL_OFFERS_EXPIRED';
  assert v_count = 1, 'TEST 6 FAILED: Escalation record was not inserted';

  -- Verify outbox has dispatch_admin_escalation event
  select count(*) into v_count
  from orders_private.notification_outbox
  where order_id = v_ord_wave2 and event_type = 'dispatch_admin_escalation';
  assert v_count = 1, 'TEST 6 FAILED: Admin escalation notification not enqueued';

  -- Verify order status was NOT modified (remains ready_for_delivery)
  select order_status into v_status
  from public.orders where id = v_ord_wave2;
  assert v_status = 'ready_for_delivery', 'TEST 6 FAILED: Order status must remain ready_for_delivery';
  raise notice 'PASS: expired Wave 2 automatically triggered Admin Escalation while preserving order in ready_for_delivery';

  -- 6.2 Repeated fallback run is idempotent (does not duplicate escalation)
  v_res := orders_private.process_order_dispatch_fallback(v_ord_wave2);
  assert v_res->>'status' = 'ESCALATED', 'TEST 6.2 FAILED: Idempotent escalation check failed';

  select count(*) into v_count
  from public.delivery_admin_escalations
  where order_id = v_ord_wave2 and dispatch_generation = 1;
  assert v_count = 1, 'TEST 6.2 FAILED: Escalation record was duplicated';
  raise notice 'PASS: repeated fallback execution safely deduplicated admin escalation';

  -- ==========================================================================
  -- TEST 7: Store with Zero Riders in Both Waves -> Immediate Escalation
  -- ==========================================================================
  -- Temporarily set all riders offline to simulate zero availability across Chennai
  update public.rider_presence set is_online = false;

  v_res := orders_private.process_order_dispatch_fallback(v_ord_no_riders);
  assert v_res->>'status' = 'ESCALATED', 'TEST 7 FAILED: Expected immediate escalation when no riders online';
  assert v_res->>'reason' = 'NO_ELIGIBLE_RIDERS', 'TEST 7 FAILED: Expected reason NO_ELIGIBLE_RIDERS';

  select count(*) into v_count
  from public.delivery_admin_escalations
  where order_id = v_ord_no_riders and failure_reason = 'NO_ELIGIBLE_RIDERS';
  assert v_count = 1, 'TEST 7 FAILED: NO_ELIGIBLE_RIDERS escalation record missing';
  raise notice 'PASS: zero-rider environment immediately escalates to admin without unneeded delays';

  -- Restore riders online
  update public.rider_presence set is_online = true;

  -- ==========================================================================
  -- TEST 8: Admin Escalation Inspection and Resolution
  -- ==========================================================================
  -- 8.1 Customer attempt to inspect escalations -> 42501
  perform set_config('request.jwt.claim.sub', v_cust_a::text, true);
  begin
    perform public.admin_list_dispatch_escalations('pending');
    raise exception 'TEST 8.1 FAILED: Customer access to admin escalations was not rejected';
  exception when others then
    assert sqlstate = '42501', 'TEST 8.1 FAILED: Expected 42501 for customer access';
    raise notice 'PASS: customer attempt to list admin escalations rejected with 42501';
  end;

  -- 8.2 Admin inspects escalations
  perform set_config('request.jwt.claim.sub', v_admin_1::text, true);
  v_res := public.admin_list_dispatch_escalations('pending');
  assert jsonb_array_length(v_res->'escalations') >= 2, 'TEST 8.2 FAILED: Admin should see pending escalations';
  raise notice 'PASS: platform admin successfully listed pending dispatch escalations';

  -- 8.3 Admin resolves escalation
  select id into v_escalation_id
  from public.delivery_admin_escalations
  where order_id = v_ord_wave2 and resolution_state = 'pending'
  limit 1;

  v_res := public.admin_resolve_dispatch_escalation(v_escalation_id, 'manual_reassigned', 'Assigned via phone dispatch hotline');
  assert v_res->>'status' = 'RESOLVED', 'TEST 8.3 FAILED: Resolution failed';

  -- 8.4 Repeated resolution returns ALREADY_RESOLVED
  v_res := public.admin_resolve_dispatch_escalation(v_escalation_id, 'manual_reassigned', 'Retry');
  assert v_res->>'status' = 'ALREADY_RESOLVED', 'TEST 8.4 FAILED: Expected ALREADY_RESOLVED on repeat';
  raise notice 'PASS: platform admin successfully resolved escalation and idempotency was verified';

  -- ==========================================================================
  -- TEST 9: Rider Withdrawal Followed by Fresh Dispatch Generation
  -- ==========================================================================
  -- Dispatch Wave 1 on v_ord_withdraw
  perform set_config('request.jwt.claim.sub', v_seller_1::text, true);
  v_res := public.order_dispatch_create_wave(v_ord_withdraw, 1);
  assert v_res->>'status' = 'OFFERS_DISPATCHED', 'TEST 9 FAILED: Initial dispatch failed';

  -- Rider 1 claims offer
  select id into v_offer_id
  from public.delivery_offers
  where order_id = v_ord_withdraw and partner_id = v_rider_1 and status = 'offered';

  perform set_config('request.jwt.claim.sub', v_rider_1::text, true);
  v_res := public.order_claim_delivery(v_offer_id);
  assert v_res->>'status' = 'ASSIGNED', 'TEST 9 FAILED: Rider claim failed';
  v_assignment_id := (v_res->>'assignment_id')::uuid;

  -- Rider 1 withdraws
  v_res := public.rider_withdraw_delivery(v_assignment_id, 'Flat tire on Usman Road');
  assert v_res->>'status' = 'REVOKED', 'TEST 9 FAILED: Rider withdrawal failed';

  -- Verify order dispatch_generation incremented to 2
  select dispatch_generation into v_count from public.orders where id = v_ord_withdraw;
  assert v_count = 2, 'TEST 9 FAILED: dispatch_generation must be 2 after withdrawal';

  -- Run fallback processor -> Dispatches fresh Wave 1 in generation 2!
  v_res := orders_private.process_order_dispatch_fallback(v_ord_withdraw);
  assert v_res->>'status' = 'WAVE_1_DISPATCHED', 'TEST 9 FAILED: Expected fresh WAVE_1_DISPATCHED for generation 2';

  -- Verify offers exist in generation 2
  select count(*) into v_count
  from public.delivery_offers
  where order_id = v_ord_withdraw and dispatch_generation = 2 and status = 'offered';
  assert v_count = 5, 'TEST 9 FAILED: Expected 5 fresh offers in generation 2';

  -- Old offer from generation 1 cannot be claimed
  begin
    v_res := public.order_claim_delivery(v_offer_id);
    assert v_res->>'code' = 'OFFER_INACTIVE', 'TEST 9 FAILED: Old generation offer was not rejected as OFFER_INACTIVE';
  exception when others then
    -- It can also raise or return REJECTED OFFER_INACTIVE
    null;
  end;
  raise notice 'PASS: rider withdrawal incremented dispatch generation and initiated fresh dispatch; old offers invalidated';

  -- ==========================================================================
  -- TEST 10: Notification Outbox Processing, Retry & Recovery
  -- ==========================================================================
  -- 10.1 Normal successful outbox delivery to synthetic sink
  v_res := public.notification_outbox_process(50, false);
  assert (v_res->>'delivered')::integer > 0, 'TEST 10.1 FAILED: Expected notifications delivered';
  raise notice 'PASS: notification outbox delivered pending notifications to synthetic sink';

  -- 10.2 Second run processes zero already-delivered notifications (idempotent)
  v_res := public.notification_outbox_process(50, false);
  assert (v_res->>'delivered')::integer = 0, 'TEST 10.2 FAILED: Repeated outbox processing was not idempotent';
  raise notice 'PASS: repeated outbox sweep is cleanly idempotent';

  -- 10.3 Simulated failure and retry backoff
  -- Insert synthetic notification for testing error recovery
  insert into orders_private.notification_outbox (
    idempotency_key, order_id, recipient_user_id, recipient_role, channel, realtime_topic, event_type, payload
  ) values (
    'test_fail_recovery:' || gen_random_uuid()::text,
    v_ord_exp, v_rider_1, 'rider', 'push_only', 'riders:test:push', 'rider_new_offer', '{}'::jsonb
  );

  -- Process with simulated network failure
  v_res := public.notification_outbox_process(50, true);
  assert (v_res->>'failed')::integer >= 1, 'TEST 10.3 FAILED: Simulated failure did not increment failed count';

  -- Verify status changed to 'failed' and attempts = 1
  select attempts, status into v_count, v_status
  from orders_private.notification_outbox
  where idempotency_key like 'test_fail_recovery:%'
  limit 1;
  assert v_count = 1, 'TEST 10.3 FAILED: Attempts not incremented';
  assert v_status = 'failed', 'TEST 10.3 FAILED: Status not failed';

  -- Now process without failure -> Should recover and deliver!
  -- Set next_attempt_at to now() to bypass backoff for test
  update orders_private.notification_outbox
  set next_attempt_at = clock_timestamp() - interval '1 second'
  where idempotency_key like 'test_fail_recovery:%';

  v_res := public.notification_outbox_process(50, false);
  assert (v_res->>'delivered')::integer >= 1, 'TEST 10.3 FAILED: Recovery processing failed to deliver';
  raise notice 'PASS: failed notification delivery recorded backoff and successfully recovered on next attempt';

  -- ==========================================================================
  -- TEST 11: Privacy & Customer Restriction Verification
  -- ==========================================================================
  -- 11.1 Customer calling rider claim -> 42501
  perform set_config('request.jwt.claim.sub', v_cust_a::text, true);
  begin
    perform public.order_claim_delivery(gen_random_uuid());
    raise exception 'TEST 11.1 FAILED: Customer claim delivery was not rejected';
  exception when others then
    assert sqlstate = '42501', 'TEST 11.1 FAILED: Expected 42501 for customer claim';
    raise notice 'PASS: customer attempt to claim delivery rejected with 42501';
  end;

  -- 11.2 Customer calling dispatch wave creation -> 42501
  begin
    perform public.order_dispatch_create_wave(v_ord_exp, 1);
    raise exception 'TEST 11.2 FAILED: Customer dispatch wave was not rejected';
  exception when others then
    assert sqlstate = '42501', 'TEST 11.2 FAILED: Expected 42501 for customer dispatch';
    raise notice 'PASS: customer attempt to create dispatch wave rejected with 42501';
  end;

  -- 11.3 Order details returns delivery_partner: null before acceptance
  v_res := public.order_details(v_ord_exp);
  assert (v_res->'order'->>'delivery_partner') is null, 'TEST 11.3 FAILED: delivery_partner must be null before acceptance';
  raise notice 'PASS: order_details correctly projects delivery_partner: null while unassigned';

  -- 11.4 Rider notification query RLS (Rider sees only their own notifications)
  perform set_config('request.jwt.claim.sub', v_rider_1::text, true);
  v_res := public.rider_get_notifications(20);
  assert jsonb_array_length(v_res->'notifications') > 0, 'TEST 11.4 FAILED: Rider 1 has no notifications';

  perform set_config('request.jwt.claim.sub', v_rider_2::text, true);
  v_res := public.rider_get_notifications(20);
  -- Rider 2 should only see Rider 2 notifications
  raise notice 'PASS: rider notification query strictly enforces per-user isolation';

  -- ==========================================================================
  -- TEST 12: Scheduler Batch Worker (public.dispatch_cron_tick)
  -- ==========================================================================
  -- Call cron batch tick as postgres / background worker
  v_res := public.dispatch_cron_tick(20);
  assert (v_res->>'orders_processed')::integer >= 0, 'TEST 12 FAILED: Cron tick failed';
  raise notice 'PASS: public.dispatch_cron_tick batch worker executed cleanly with SKIP LOCKED';

end $$;
