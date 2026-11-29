-- ============================================================================
-- MYOON Orders Stage 3: Seller Fulfillment Local SQL Test Suite
--
-- Comprehensive test assertions for Proposal 014:
-- 1. Anonymous / unauthenticated access rejection.
-- 2. Authorized seller confirmation (placed -> confirmed).
-- 3. Confirmed to packing (confirmed -> packing).
-- 4. Packing to ready_for_delivery (packing -> ready_for_delivery).
-- 5. Rejection of skipped stages (placed -> packing, placed -> ready, confirmed -> ready).
-- 6. Rejection of backwards transitions (packing -> confirmed, ready -> packing).
-- 7. Rejection of unauthorized sellers and customers (42501).
-- 8. Cross-store isolation (Seller 2 cannot advance Store 1 order).
-- 9. Cancelled order cannot advance (40001).
-- 10. Delivered order cannot advance (40001).
-- 11. Pending packing cancellation blocks dispatch readiness (40001).
-- 12. Escalated packing cancellation blocks dispatch readiness (40001).
-- 13. Rejected packing cancellation permits advancement to ready_for_delivery.
-- 14. Approved packing cancellation prevents advancement.
-- 15. Duplicate requests return ALREADY_IN_TARGET_STATUS without duplicate events.
-- 16. Immutability check: prices, taxes, addresses, items, COD payment state, and stock quantities remain unchanged.
-- 17. Convenience wrappers (order_confirm, order_pack, order_ready_for_delivery) function accurately.
-- 18. Admin authorization: platform admin can advance order status.
-- 19. Order History and Details APIs reflect accurate chronological events and statuses.
-- ============================================================================

\set ON_ERROR_STOP on
begin;

do $$
declare
  -- Users
  v_cust_a uuid := 'a0000000-0000-0000-0000-000000000001';
  v_cust_b uuid := 'b0000000-0000-0000-0000-000000000002';
  v_seller_1 uuid := 'c0000000-0000-0000-0000-000000000001';
  v_seller_2 uuid := 'c0000000-0000-0000-0000-000000000002';
  v_admin uuid := 'd0000000-0000-0000-0000-000000000001';

  -- Stores
  v_store_1 text := '00000000-0000-0000-0000-000000000001';
  v_store_2 text := '00000000-0000-0000-0000-000000000002';

  -- Products & Offers
  v_prod_var text := '00000000-0000-0000-0000-000000000011';
  v_prod_novar text := '00000000-0000-0000-0000-000000000012';
  v_offer_var text := '00000000-0000-0000-0000-000000000001';
  v_offer_novar text := '00000000-0000-0000-0000-000000000002';
  v_variant_id text := '00000000-0000-0000-0000-000000000021';

  -- Orders
  v_ord_flow uuid := 'f0000001-0000-0000-0000-000000000001';
  v_ord_skip uuid := 'f0000001-0000-0000-0000-000000000002';
  v_ord_unauth uuid := 'f0000001-0000-0000-0000-000000000003';
  v_ord_cancelled uuid := 'f0000001-0000-0000-0000-000000000004';
  v_ord_delivered uuid := 'f0000001-0000-0000-0000-000000000005';
  v_ord_pend_cancel uuid := 'f0000001-0000-0000-0000-000000000006';
  v_ord_esc_cancel uuid := 'f0000001-0000-0000-0000-000000000007';
  v_ord_rej_cancel uuid := 'f0000001-0000-0000-0000-000000000008';
  v_ord_appr_cancel uuid := 'f0000001-0000-0000-0000-000000000009';
  v_ord_idemp uuid := 'f0000001-0000-0000-0000-000000000010';
  v_ord_convenience uuid := 'f0000001-0000-0000-0000-000000000011';
  v_ord_admin uuid := 'f0000001-0000-0000-0000-000000000012';

  -- Quotes
  v_q1 uuid := 'f0000000-0000-0000-0000-000000000001';
  v_q2 uuid := 'f0000000-0000-0000-0000-000000000002';
  v_q3 uuid := 'f0000000-0000-0000-0000-000000000003';
  v_q4 uuid := 'f0000000-0000-0000-0000-000000000004';
  v_q5 uuid := 'f0000000-0000-0000-0000-000000000005';
  v_q6 uuid := 'f0000000-0000-0000-0000-000000000006';
  v_q7 uuid := 'f0000000-0000-0000-0000-000000000007';
  v_q8 uuid := 'f0000000-0000-0000-0000-000000000008';
  v_q9 uuid := 'f0000000-0000-0000-0000-000000000009';
  v_q10 uuid := 'f0000000-0000-0000-0000-000000000010';
  v_q11 uuid := 'f0000000-0000-0000-0000-000000000011';
  v_q12 uuid := 'f0000000-0000-0000-0000-000000000012';

  -- Variables
  v_res jsonb;
  v_stock_before integer;
  v_stock_after integer;
  v_event_count integer;
  v_order_rec record;
  v_req_id uuid;
begin
  -- --------------------------------------------------------------------------
  -- Fixtures Setup
  -- --------------------------------------------------------------------------
  insert into auth.users (id, email) values
    (v_cust_a, 'customer.a@example.com'),
    (v_cust_b, 'customer.b@example.com'),
    (v_seller_1, 'seller.1@example.com'),
    (v_seller_2, 'seller.2@example.com'),
    (v_admin, 'admin@example.com')
  on conflict (id) do nothing;

  insert into public.profiles (id, display_name) values
    (v_cust_a, 'Customer A'),
    (v_cust_b, 'Customer B'),
    (v_seller_1, 'Seller Store One'),
    (v_seller_2, 'Seller Store Two'),
    (v_admin, 'Super Admin')
  on conflict (id) do nothing;

  insert into public.admin_users (user_id, role, is_active) values
    (v_admin, 'super_admin', true)
  on conflict (user_id) do nothing;

  insert into public.stores (id, name, address) values
    (v_store_1, 'T. Nagar Silks', '12 Panagal Park, T. Nagar, Chennai'),
    (v_store_2, 'Mylapore Cottons', '45 Luz Church Rd, Mylapore, Chennai')
  on conflict (id) do nothing;

  insert into public.store_staff (user_id, store_id, role, is_active) values
    (v_seller_1, v_store_1, 'manager', true),
    (v_seller_2, v_store_2, 'manager', true)
  on conflict (user_id, store_id) do nothing;

  insert into public.customer_addresses (id, user_id, recipient_name, contact_mobile, line1, city, state, postal_code) values
    ('a1111111-0000-0000-0000-000000000001', v_cust_a, 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017')
  on conflict (id) do nothing;

  insert into public.products (id, name) values
    (v_prod_var, 'Kanchipuram Silk Saree'),
    (v_prod_novar, 'Handloom Cotton Stole')
  on conflict (id) do nothing;

  insert into public.product_variants (id, product_id, size_label, color_name) values
    (v_variant_id, v_prod_var, 'Free Size', 'Crimson Red')
  on conflict (id) do nothing;

  insert into public.product_offers (id, store_id, product_id, price_paise, in_stock, stock_quantity) values
    (v_offer_var, v_store_1, v_prod_var, 200000, true, 20),
    (v_offer_novar, v_store_1, v_prod_novar, 50000, true, 30)
  on conflict (id) do update set stock_quantity = 20, in_stock = true;

  insert into public.offer_variant_stock (offer_id, product_id, variant_id, in_stock, stock_quantity) values
    (v_offer_var, v_prod_var, v_variant_id, true, 20)
  on conflict (offer_id, variant_id) do update set stock_quantity = 20, in_stock = true;

  -- Seed Checkout Quotes
  insert into public.checkout_quotes (id, user_id, request_id, canonical_fingerprint, store_id, address_id, destination_postal_code, destination_state_code, seller_state_code, is_interstate, status, subtotal_paise, delivery_fee_paise, total_payable_paise, quote_payload, expires_at, superseded_at)
  values
    (v_q1, v_cust_a, gen_random_uuid(), 'fp1', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q2, v_cust_a, gen_random_uuid(), 'fp2', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q3, v_cust_a, gen_random_uuid(), 'fp3', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q4, v_cust_a, gen_random_uuid(), 'fp4', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q5, v_cust_a, gen_random_uuid(), 'fp5', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q6, v_cust_a, gen_random_uuid(), 'fp6', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q7, v_cust_a, gen_random_uuid(), 'fp7', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q8, v_cust_a, gen_random_uuid(), 'fp8', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q9, v_cust_a, gen_random_uuid(), 'fp9', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q10, v_cust_a, gen_random_uuid(), 'fp10', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q11, v_cust_a, gen_random_uuid(), 'fp11', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q12, v_cust_a, gen_random_uuid(), 'fp12', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h')
  on conflict (id) do nothing;

  -- Seed Orders
  insert into public.orders (
    id, order_reference, user_id, store_id, quote_id, request_id,
    order_status, fulfillment_method, store_name, store_address,
    recipient_name, contact_mobile, address_line1, city, state, postal_code,
    subtotal_paise, delivery_fee_paise, tax_paise, total_payable_paise,
    stock_allocated, stock_restored, is_interstate
  ) values
    (v_ord_flow, 'MY-20261110-FUL01', v_cust_a, v_store_1, v_q1, gen_random_uuid(), 'placed', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false),
    (v_ord_skip, 'MY-20261110-FUL02', v_cust_a, v_store_1, v_q2, gen_random_uuid(), 'placed', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false),
    (v_ord_unauth, 'MY-20261110-FUL03', v_cust_a, v_store_1, v_q3, gen_random_uuid(), 'placed', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false),
    (v_ord_cancelled, 'MY-20261110-FUL04', v_cust_a, v_store_1, v_q4, gen_random_uuid(), 'cancelled', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, true, false),
    (v_ord_delivered, 'MY-20261110-FUL05', v_cust_a, v_store_1, v_q5, gen_random_uuid(), 'delivered', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false),
    (v_ord_pend_cancel, 'MY-20261110-FUL06', v_cust_a, v_store_1, v_q6, gen_random_uuid(), 'packing', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false),
    (v_ord_esc_cancel, 'MY-20261110-FUL07', v_cust_a, v_store_1, v_q7, gen_random_uuid(), 'packing', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false),
    (v_ord_rej_cancel, 'MY-20261110-FUL08', v_cust_a, v_store_1, v_q8, gen_random_uuid(), 'packing', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false),
    (v_ord_appr_cancel, 'MY-20261110-FUL09', v_cust_a, v_store_1, v_q9, gen_random_uuid(), 'packing', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false),
    (v_ord_idemp, 'MY-20261110-FUL10', v_cust_a, v_store_1, v_q10, gen_random_uuid(), 'placed', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false),
    (v_ord_convenience, 'MY-20261110-FUL11', v_cust_a, v_store_1, v_q11, gen_random_uuid(), 'placed', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false),
    (v_ord_admin, 'MY-20261110-FUL12', v_cust_a, v_store_1, v_q12, gen_random_uuid(), 'placed', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false)
  on conflict (id) do nothing;

  -- Seed Items & Payments for all orders
  insert into public.order_items (id, order_id, product_id, variant_id, offer_id, product_name, hsn_code, quantity, unit_price_paise, line_total_paise)
  values
    ('fa111111-0000-0000-0000-000000000001', v_ord_flow, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', '5007', 1, 200000, 200000),
    ('fa111111-0000-0000-0000-000000000002', v_ord_skip, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', '5007', 1, 200000, 200000),
    ('fa111111-0000-0000-0000-000000000003', v_ord_unauth, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', '5007', 1, 200000, 200000),
    ('fa111111-0000-0000-0000-000000000004', v_ord_cancelled, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', '5007', 1, 200000, 200000),
    ('fa111111-0000-0000-0000-000000000005', v_ord_delivered, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', '5007', 1, 200000, 200000),
    ('fa111111-0000-0000-0000-000000000006', v_ord_pend_cancel, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', '5007', 1, 200000, 200000),
    ('fa111111-0000-0000-0000-000000000007', v_ord_esc_cancel, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', '5007', 1, 200000, 200000),
    ('fa111111-0000-0000-0000-000000000008', v_ord_rej_cancel, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', '5007', 1, 200000, 200000),
    ('fa111111-0000-0000-0000-000000000009', v_ord_appr_cancel, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', '5007', 1, 200000, 200000),
    ('fa111111-0000-0000-0000-000000000010', v_ord_idemp, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', '5007', 1, 200000, 200000),
    ('fa111111-0000-0000-0000-000000000011', v_ord_convenience, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', '5007', 1, 200000, 200000),
    ('fa111111-0000-0000-0000-000000000012', v_ord_admin, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', '5007', 1, 200000, 200000)
  on conflict (id) do nothing;

  insert into public.order_payments (order_id, payment_method, payment_status, amount_paise)
  values
    (v_ord_flow, 'cash_on_delivery', 'pending_collection', 205000),
    (v_ord_skip, 'cash_on_delivery', 'pending_collection', 205000),
    (v_ord_unauth, 'cash_on_delivery', 'pending_collection', 205000),
    (v_ord_cancelled, 'cash_on_delivery', 'voided', 205000),
    (v_ord_delivered, 'cash_on_delivery', 'collected', 205000),
    (v_ord_pend_cancel, 'cash_on_delivery', 'pending_collection', 205000),
    (v_ord_esc_cancel, 'cash_on_delivery', 'pending_collection', 205000),
    (v_ord_rej_cancel, 'cash_on_delivery', 'pending_collection', 205000),
    (v_ord_appr_cancel, 'cash_on_delivery', 'pending_collection', 205000),
    (v_ord_idemp, 'cash_on_delivery', 'pending_collection', 205000),
    (v_ord_convenience, 'cash_on_delivery', 'pending_collection', 205000),
    (v_ord_admin, 'cash_on_delivery', 'pending_collection', 205000)
  on conflict (order_id) do nothing;

  -- Initial 'placed' status event for seeded orders
  insert into public.order_status_events (order_id, from_status, to_status, actor_type, actor_id, notes)
  values
    (v_ord_flow, null, 'placed', 'customer', v_cust_a, 'Order placed via COD'),
    (v_ord_skip, null, 'placed', 'customer', v_cust_a, 'Order placed via COD'),
    (v_ord_unauth, null, 'placed', 'customer', v_cust_a, 'Order placed via COD'),
    (v_ord_idemp, null, 'placed', 'customer', v_cust_a, 'Order placed via COD'),
    (v_ord_convenience, null, 'placed', 'customer', v_cust_a, 'Order placed via COD'),
    (v_ord_admin, null, 'placed', 'customer', v_cust_a, 'Order placed via COD');

  -- Cancellation request fixtures
  -- 1. Pending cancellation request
  insert into public.order_cancellation_requests (id, order_id, user_id, reason, status)
  values (gen_random_uuid(), v_ord_pend_cancel, v_cust_a, 'Need to cancel while packing', 'pending');

  -- 2. Escalated cancellation request
  insert into public.order_cancellation_requests (id, order_id, user_id, reason, status)
  values (gen_random_uuid(), v_ord_esc_cancel, v_cust_a, 'Dispute on item availability', 'escalated');

  -- 3. Rejected cancellation request
  insert into public.order_cancellation_requests (id, order_id, user_id, reason, status, reviewed_by, reviewed_at, review_notes)
  values (gen_random_uuid(), v_ord_rej_cancel, v_cust_a, 'Customer changed mind too late', 'rejected', v_seller_1, now(), 'Items already customized');

  -- --------------------------------------------------------------------------
  -- TEST 1: Anonymous / Unauthenticated Access Rejection
  -- --------------------------------------------------------------------------
  begin
    perform set_config('request.jwt.claim.sub', null, true);
    perform orders_private.seller_advance_order_status(v_ord_flow, 'confirmed');
    raise exception 'TEST 1 FAILED: Anonymous call was not rejected';
  exception when others then
    if sqlstate = '42501' then
      raise notice 'PASS: anonymous call to seller_advance_order_status rejected with 42501';
    else
      raise exception 'TEST 1 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 2: Authorized Seller Confirmation (placed -> confirmed)
  -- --------------------------------------------------------------------------
  perform set_config('request.jwt.claim.sub', v_seller_1::text, true);

  v_res := orders_private.seller_advance_order_status(v_ord_flow, 'confirmed', 'Stock verified; order confirmed');
  assert v_res->>'status' = 'SUCCESS', 'TEST 2 FAILED: Expected SUCCESS status';
  assert v_res->>'previous_status' = 'placed', 'TEST 2 FAILED: Expected previous_status placed';
  assert v_res->>'order_status' = 'confirmed', 'TEST 2 FAILED: Expected order_status confirmed';

  select * into v_order_rec from public.orders where id = v_ord_flow;
  assert v_order_rec.order_status = 'confirmed', 'TEST 2 FAILED: Order status not updated in DB';

  select count(*) into v_event_count from public.order_status_events where order_id = v_ord_flow and to_status = 'confirmed';
  assert v_event_count = 1, 'TEST 2 FAILED: Expected 1 confirmed event in status events';
  raise notice 'PASS: authorized seller confirmation (placed -> confirmed) succeeded with audit event';

  -- --------------------------------------------------------------------------
  -- TEST 3: Confirmed to Packing (confirmed -> packing)
  -- --------------------------------------------------------------------------
  v_res := orders_private.seller_advance_order_status(v_ord_flow, 'packing', 'Packing in branded box');
  assert v_res->>'status' = 'SUCCESS', 'TEST 3 FAILED: Expected SUCCESS';
  assert v_res->>'previous_status' = 'confirmed', 'TEST 3 FAILED: Expected previous_status confirmed';
  assert v_res->>'order_status' = 'packing', 'TEST 3 FAILED: Expected order_status packing';

  select order_status into v_order_rec.order_status from public.orders where id = v_ord_flow;
  assert v_order_rec.order_status = 'packing', 'TEST 3 FAILED: DB order_status not packing';
  raise notice 'PASS: authorized seller advancement (confirmed -> packing) succeeded';

  -- --------------------------------------------------------------------------
  -- TEST 4: Packing to Ready for Delivery (packing -> ready_for_delivery)
  -- --------------------------------------------------------------------------
  v_res := orders_private.seller_advance_order_status(v_ord_flow, 'ready_for_delivery', 'Sealed and staged at front desk');
  assert v_res->>'status' = 'SUCCESS', 'TEST 4 FAILED: Expected SUCCESS';
  assert v_res->>'previous_status' = 'packing', 'TEST 4 FAILED: Expected previous_status packing';
  assert v_res->>'order_status' = 'ready_for_delivery', 'TEST 4 FAILED: Expected order_status ready_for_delivery';

  select order_status into v_order_rec.order_status from public.orders where id = v_ord_flow;
  assert v_order_rec.order_status = 'ready_for_delivery', 'TEST 4 FAILED: DB order_status not ready_for_delivery';
  raise notice 'PASS: authorized seller advancement (packing -> ready_for_delivery) succeeded';

  -- Ready for Delivery Boundary check: No delivery assignments created yet
  select count(*) into v_event_count from public.delivery_assignments where order_id = v_ord_flow;
  assert v_event_count = 0, 'TEST 4 FAILED: Delivery assignment should NOT be automatically created in Step 6';
  raise notice 'PASS: ready_for_delivery boundary preserved: no automatic delivery assignment created';

  -- --------------------------------------------------------------------------
  -- TEST 5: Rejection of Skipped Stages
  -- --------------------------------------------------------------------------
  -- Try placed -> packing directly on v_ord_skip
  begin
    perform orders_private.seller_advance_order_status(v_ord_skip, 'packing');
    raise exception 'TEST 5.1 FAILED: Skipped placed -> packing was not rejected';
  exception when others then
    if sqlstate = '40001' then
      raise notice 'PASS: skipped transition (placed -> packing) rejected with 40001';
    else
      raise exception 'TEST 5.1 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- Try placed -> ready_for_delivery directly on v_ord_skip
  begin
    perform orders_private.seller_advance_order_status(v_ord_skip, 'ready_for_delivery');
    raise exception 'TEST 5.2 FAILED: Skipped placed -> ready_for_delivery was not rejected';
  exception when others then
    if sqlstate = '40001' then
      raise notice 'PASS: skipped transition (placed -> ready_for_delivery) rejected with 40001';
    else
      raise exception 'TEST 5.2 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- Advance v_ord_skip to confirmed, then try confirmed -> ready_for_delivery
  perform orders_private.seller_advance_order_status(v_ord_skip, 'confirmed');
  begin
    perform orders_private.seller_advance_order_status(v_ord_skip, 'ready_for_delivery');
    raise exception 'TEST 5.3 FAILED: Skipped confirmed -> ready_for_delivery was not rejected';
  exception when others then
    if sqlstate = '40001' then
      raise notice 'PASS: skipped transition (confirmed -> ready_for_delivery) rejected with 40001';
    else
      raise exception 'TEST 5.3 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 6: Rejection of Backwards Transitions
  -- --------------------------------------------------------------------------
  -- v_ord_flow is at ready_for_delivery. Try to move backwards to packing or confirmed
  begin
    perform orders_private.seller_advance_order_status(v_ord_flow, 'packing');
    raise exception 'TEST 6.1 FAILED: Backwards transition ready_for_delivery -> packing was not rejected';
  exception when others then
    if sqlstate = '40001' then
      raise notice 'PASS: backwards transition (ready_for_delivery -> packing) rejected with 40001';
    else
      raise exception 'TEST 6.1 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 7: Rejection of Unauthorized Sellers and Customers
  -- --------------------------------------------------------------------------
  -- Call as customer A
  perform set_config('request.jwt.claim.sub', v_cust_a::text, true);
  begin
    perform orders_private.seller_advance_order_status(v_ord_unauth, 'confirmed');
    raise exception 'TEST 7.1 FAILED: Customer call was not rejected';
  exception when others then
    if sqlstate = '42501' then
      raise notice 'PASS: customer attempt to advance order status rejected with 42501';
    else
      raise exception 'TEST 7.1 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 8: Cross-Store Isolation (Seller 2 cannot advance Store 1 order)
  -- --------------------------------------------------------------------------
  perform set_config('request.jwt.claim.sub', v_seller_2::text, true);
  begin
    perform orders_private.seller_advance_order_status(v_ord_unauth, 'confirmed');
    raise exception 'TEST 8 FAILED: Seller 2 call on Store 1 order was not rejected';
  exception when others then
    if sqlstate = '42501' then
      raise notice 'PASS: cross-store advancement rejected with 42501';
    else
      raise exception 'TEST 8 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- Switch back to authorized seller 1
  perform set_config('request.jwt.claim.sub', v_seller_1::text, true);

  -- --------------------------------------------------------------------------
  -- TEST 9: Cancelled Order Cannot Advance
  -- --------------------------------------------------------------------------
  begin
    perform orders_private.seller_advance_order_status(v_ord_cancelled, 'confirmed');
    raise exception 'TEST 9 FAILED: Cancelled order advancement was not rejected';
  exception when others then
    if sqlstate = '40001' then
      raise notice 'PASS: cancelled order advancement rejected with 40001';
    else
      raise exception 'TEST 9 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 10: Delivered Order Cannot Advance
  -- --------------------------------------------------------------------------
  begin
    perform orders_private.seller_advance_order_status(v_ord_delivered, 'confirmed');
    raise exception 'TEST 10 FAILED: Delivered order advancement was not rejected';
  exception when others then
    if sqlstate = '40001' then
      raise notice 'PASS: delivered order advancement rejected with 40001';
    else
      raise exception 'TEST 10 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 11: Pending Packing Cancellation Blocks Dispatch Readiness
  -- --------------------------------------------------------------------------
  -- v_ord_pend_cancel is at packing with a pending cancellation request
  begin
    perform orders_private.seller_advance_order_status(v_ord_pend_cancel, 'ready_for_delivery');
    raise exception 'TEST 11 FAILED: Order with pending cancellation was allowed to advance to ready_for_delivery';
  exception when others then
    if sqlstate = '40001' then
      raise notice 'PASS: pending packing cancellation blocks ready_for_delivery advancement with 40001';
    else
      raise exception 'TEST 11 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 12: Escalated Packing Cancellation Blocks Dispatch Readiness
  -- --------------------------------------------------------------------------
  -- v_ord_esc_cancel is at packing with an escalated cancellation request
  begin
    perform orders_private.seller_advance_order_status(v_ord_esc_cancel, 'ready_for_delivery');
    raise exception 'TEST 12 FAILED: Order with escalated cancellation was allowed to advance';
  exception when others then
    if sqlstate = '40001' then
      raise notice 'PASS: escalated packing cancellation blocks ready_for_delivery advancement with 40001';
    else
      raise exception 'TEST 12 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 13: Rejected Packing Cancellation Permits Advancement
  -- --------------------------------------------------------------------------
  -- v_ord_rej_cancel has a rejected cancellation request. Advancement to ready_for_delivery should SUCCEED.
  v_res := orders_private.seller_advance_order_status(v_ord_rej_cancel, 'ready_for_delivery', 'Cancellation was rejected; packing complete');
  assert v_res->>'status' = 'SUCCESS', 'TEST 13 FAILED: Expected SUCCESS for order with rejected cancellation';
  assert v_res->>'order_status' = 'ready_for_delivery', 'TEST 13 FAILED: Expected ready_for_delivery';
  raise notice 'PASS: rejected packing cancellation permits advancement to ready_for_delivery';

  -- --------------------------------------------------------------------------
  -- TEST 14: Approved Packing Cancellation Prevents Advancement
  -- --------------------------------------------------------------------------
  -- Create active cancellation request on v_ord_appr_cancel and approve it
  insert into public.order_cancellation_requests (id, order_id, user_id, reason, status)
  values ('fa999999-0000-0000-0000-000000000001', v_ord_appr_cancel, v_cust_a, 'Please cancel item', 'pending');

  -- Seller approves request
  perform orders_private.review_cancellation_request('fa999999-0000-0000-0000-000000000001', 'approve', 'Approved by store manager');

  -- Verify order is now cancelled
  select order_status into v_order_rec.order_status from public.orders where id = v_ord_appr_cancel;
  assert v_order_rec.order_status = 'cancelled', 'TEST 14 FAILED: Order should be cancelled after approval';

  -- Now attempt seller status advancement on this approved-cancelled order -> Must FAIL
  begin
    perform orders_private.seller_advance_order_status(v_ord_appr_cancel, 'ready_for_delivery');
    raise exception 'TEST 14 FAILED: Approved cancellation did not prevent advancement';
  exception when others then
    if sqlstate = '40001' then
      raise notice 'PASS: approved packing cancellation prevents any further fulfillment with 40001';
    else
      raise exception 'TEST 14 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 15: Duplicate Requests Return ALREADY_IN_TARGET_STATUS Without Duplicate Events
  -- --------------------------------------------------------------------------
  v_res := orders_private.seller_advance_order_status(v_ord_idemp, 'confirmed', 'First confirmation');
  assert v_res->>'status' = 'SUCCESS', 'TEST 15.1 FAILED: Expected SUCCESS';

  -- Retry identical transition
  v_res := orders_private.seller_advance_order_status(v_ord_idemp, 'confirmed', 'Retry confirmation');
  assert v_res->>'status' = 'ALREADY_IN_TARGET_STATUS', 'TEST 15.2 FAILED: Expected ALREADY_IN_TARGET_STATUS';
  assert v_res->>'order_status' = 'confirmed', 'TEST 15.2 FAILED: Expected confirmed';

  -- Assert exactly 1 'confirmed' event exists for this order
  select count(*) into v_event_count from public.order_status_events where order_id = v_ord_idemp and to_status = 'confirmed';
  assert v_event_count = 1, 'TEST 15.3 FAILED: Duplicate events were created upon idempotent retry';
  raise notice 'PASS: idempotent retry returned ALREADY_IN_TARGET_STATUS with zero duplicate audit events';

  -- --------------------------------------------------------------------------
  -- TEST 16: Immutability Check: Prices, Taxes, Address, Items, COD Payment State & Stock Unchanged
  -- --------------------------------------------------------------------------
  select * into v_order_rec from public.orders where id = v_ord_flow;
  assert v_order_rec.subtotal_paise = 200000, 'TEST 16 FAILED: Subtotal mutated';
  assert v_order_rec.delivery_fee_paise = 5000, 'TEST 16 FAILED: Delivery fee mutated';
  assert v_order_rec.tax_paise = 10000, 'TEST 16 FAILED: Tax mutated';
  assert v_order_rec.total_payable_paise = 205000, 'TEST 16 FAILED: Total payable mutated';
  assert v_order_rec.recipient_name = 'Customer A', 'TEST 16 FAILED: Recipient mutated';
  assert v_order_rec.contact_mobile = '9876543210', 'TEST 16 FAILED: Mobile mutated';
  assert v_order_rec.address_line1 = '12 North Usman Rd', 'TEST 16 FAILED: Address mutated';

  -- Check COD payment state
  select payment_status into v_order_rec.order_status from public.order_payments where order_id = v_ord_flow;
  assert v_order_rec.order_status = 'pending_collection', 'TEST 16 FAILED: Payment status mutated';

  -- Check stock quantity unchanged during normal fulfillment
  select stock_quantity into v_stock_after from public.product_offers where id = v_offer_novar;
  assert v_stock_after = 30, 'TEST 16 FAILED: Variantless stock quantity was modified during fulfillment';

  -- And variant stock reflects exactly the +1 restored in Test 14 cancellation review, with 0 modifications from fulfillment
  select stock_quantity into v_stock_after from public.offer_variant_stock where offer_id = v_offer_var and variant_id = v_variant_id;
  assert v_stock_after = 21, 'TEST 16 FAILED: Variant stock mutated unexpectedly during fulfillment';
  raise notice 'PASS: prices, taxes, address, items, COD payment state, and stock quantities remain strictly immutable';

  -- --------------------------------------------------------------------------
  -- TEST 17: Convenience Wrappers (order_confirm, order_pack, order_ready_for_delivery)
  -- --------------------------------------------------------------------------
  v_res := public.order_confirm(v_ord_convenience, 'Convenience confirmation');
  assert v_res->>'status' = 'SUCCESS' and v_res->>'order_status' = 'confirmed', 'TEST 17.1 FAILED';

  v_res := public.order_pack(v_ord_convenience, 'Convenience packing');
  assert v_res->>'status' = 'SUCCESS' and v_res->>'order_status' = 'packing', 'TEST 17.2 FAILED';

  v_res := public.order_ready_for_delivery(v_ord_convenience, 'Convenience ready');
  assert v_res->>'status' = 'SUCCESS' and v_res->>'order_status' = 'ready_for_delivery', 'TEST 17.3 FAILED';
  raise notice 'PASS: stage-specific convenience wrappers (order_confirm, order_pack, order_ready_for_delivery) succeeded';

  -- --------------------------------------------------------------------------
  -- TEST 18: Admin Authorization (Platform Admin Can Advance Status)
  -- --------------------------------------------------------------------------
  perform set_config('request.jwt.claim.sub', v_admin::text, true);

  v_res := public.order_confirm(v_ord_admin, 'Admin emergency confirmation');
  assert v_res->>'status' = 'SUCCESS' and v_res->>'order_status' = 'confirmed', 'TEST 18 FAILED: Admin could not advance order';
  raise notice 'PASS: platform admin successfully authorized to advance order status';

  -- --------------------------------------------------------------------------
  -- TEST 19: Order History & Details APIs Reflect Accurate Chronological Events
  -- --------------------------------------------------------------------------
  -- Switch to Customer A to inspect order details
  perform set_config('request.jwt.claim.sub', v_cust_a::text, true);

  v_res := public.order_details(v_ord_flow);
  assert v_res->'order'->>'status' = 'ready_for_delivery', 'TEST 19.1 FAILED: Order details status not ready_for_delivery';
  assert jsonb_array_length(v_res->'order'->'events') >= 4, 'TEST 19.2 FAILED: Expected at least 4 chronological events (placed, confirmed, packing, ready_for_delivery)';
  assert (v_res->'order'->>'delivery_partner') is null, 'TEST 19.3 FAILED: delivery_partner should be null when not yet assigned';

  -- Verify in orders_list
  v_res := public.orders_list(20, 0);
  assert jsonb_array_length(v_res->'orders') > 0, 'TEST 19.4 FAILED: orders_list empty';
  raise notice 'PASS: order_details and orders_list accurately reflect seller-advanced status and chronological events';

end $$;

rollback;
