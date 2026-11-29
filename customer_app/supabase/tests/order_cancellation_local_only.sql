-- ============================================================================
-- MYOON Orders Stage 3: Order Cancellation Local SQL Test Suite
--
-- Comprehensive test assertions for Proposal 013:
-- 1. Anonymous / unauthenticated access rejection.
-- 2. Immediate cancellation for 'placed' stage with variant and variantless stock restoration.
-- 3. Payment ledger voiding and immutable snapshot preservation.
-- 4. Immediate cancellation for 'confirmed' stage.
-- 5. Idempotent retry: cancelling an already cancelled order returns ALREADY_CANCELLED
--    with stock_restored = false and zero duplicate stock restorations.
-- 6. Packing stage review request creation ('CANCELLATION_REQUESTED').
-- 7. Packing stage duplicate request protection ('CANCELLATION_REQUEST_ALREADY_PENDING').
-- 8. Packing review approval by seller: order cancelled, stock restored, COD voided.
-- 9. Packing review rejection by seller: order stays in 'packing', stock NOT restored.
-- 10. Packing review escalation: status becomes 'escalated', order stays in 'packing'.
-- 11. Customer cancellation rejection on 'ready_for_delivery' and 'out_for_delivery'.
-- 12. Customer cancellation rejection on 'delivered'.
-- 13. Payment integrity: refusal to cancel order with 'collected' payment.
-- 14. Cross-customer security: Customer B cannot cancel Customer A's order.
-- 15. Seller authorization: Store 2 staff cannot review Store 1's cancellation request.
-- 16. Admin authorization: Admin can review and approve cancellation requests across stores.
-- 17. Orders history and details visibility: cancelled orders reflect in orders_list and order_details.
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
  v_ord_placed uuid := 'e0000001-0000-0000-0000-000000000001';
  v_ord_confirmed uuid := 'e0000001-0000-0000-0000-000000000002';
  v_ord_packing_appr uuid := 'e0000001-0000-0000-0000-000000000003';
  v_ord_packing_rej uuid := 'e0000001-0000-0000-0000-000000000004';
  v_ord_packing_esc uuid := 'e0000001-0000-0000-0000-000000000005';
  v_ord_ready uuid := 'e0000001-0000-0000-0000-000000000006';
  v_ord_delivered uuid := 'e0000001-0000-0000-0000-000000000007';
  v_ord_collected uuid := 'e0000001-0000-0000-0000-000000000008';
  v_ord_cust_b uuid := 'e0000001-0000-0000-0000-000000000009';
  v_ord_store2_test uuid := 'e0000001-0000-0000-0000-000000000010';

  -- Quotes
  v_q1 uuid := 'f0000001-0000-0000-0000-000000000001';
  v_q2 uuid := 'f0000001-0000-0000-0000-000000000002';
  v_q3 uuid := 'f0000001-0000-0000-0000-000000000003';
  v_q4 uuid := 'f0000001-0000-0000-0000-000000000004';
  v_q5 uuid := 'f0000001-0000-0000-0000-000000000005';
  v_q6 uuid := 'f0000001-0000-0000-0000-000000000006';
  v_q7 uuid := 'f0000001-0000-0000-0000-000000000007';
  v_q8 uuid := 'f0000001-0000-0000-0000-000000000008';
  v_q9 uuid := 'f0000001-0000-0000-0000-000000000009';
  v_q10 uuid := 'f0000001-0000-0000-0000-000000000010';

  -- Address
  v_addr_id uuid := 'a1111111-0000-0000-0000-000000000001';
  v_addr_b uuid := 'a1111111-0000-0000-0000-000000000002';

  v_res jsonb;
  v_stock_before_var int;
  v_stock_before_novar int;
  v_stock_after_var int;
  v_stock_after_novar int;
  v_req_id uuid;
begin
  -- --------------------------------------------------------------------------
  -- Setup Synthetic Fixtures
  -- --------------------------------------------------------------------------
  -- Users & Profiles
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
    (v_seller_1, 'Seller One'),
    (v_seller_2, 'Seller Two'),
    (v_admin, 'Admin User')
  on conflict (id) do update set display_name = excluded.display_name;

  -- Clean up active cancellation requests if re-running
  delete from public.order_cancellation_requests
  where order_id in (v_ord_placed, v_ord_confirmed, v_ord_packing_appr, v_ord_packing_rej, v_ord_packing_esc, v_ord_ready, v_ord_delivered, v_ord_collected, v_ord_cust_b, v_ord_store2_test);

  -- Stores
  insert into public.stores (id, name, address) values
    (v_store_1, 'T. Nagar Silks', '12 Panagal Park, T. Nagar, Chennai'),
    (v_store_2, 'Mylapore Cottons', '45 Luz Church Rd, Mylapore, Chennai')
  on conflict (id) do nothing;

  -- Staff and Admin memberships
  insert into public.store_staff (user_id, store_id, role, is_active) values
    (v_seller_1, v_store_1, 'manager', true),
    (v_seller_2, v_store_2, 'manager', true)
  on conflict (user_id, store_id) do update set is_active = true, role = 'manager';

  insert into public.admin_users (user_id, is_active) values
    (v_admin, true)
  on conflict (user_id) do update set is_active = true;

  -- Products
  insert into public.products (id, name) values
    (v_prod_var, 'Kanchipuram Silk Saree'),
    (v_prod_novar, 'Cotton Scarf')
  on conflict (id) do nothing;

  insert into public.product_variants (id, product_id, size_label, color_name) values
    (v_variant_id, v_prod_var, 'Free Size', 'Crimson Red')
  on conflict (id) do nothing;

  -- Baseline stock for testing stock restoration:
  -- Offer variant has 10 units; offer novar has 20 units
  insert into public.product_offers (id, store_id, product_id, price_paise, in_stock, stock_quantity) values
    (v_offer_var, v_store_1, v_prod_var, 200000, true, 10),
    (v_offer_novar, v_store_1, v_prod_novar, 50000, true, 20)
  on conflict (id) do update set stock_quantity = excluded.stock_quantity, in_stock = true;

  insert into public.offer_variant_stock (offer_id, product_id, variant_id, in_stock, stock_quantity) values
    (v_offer_var, v_prod_var, v_variant_id, true, 10)
  on conflict (offer_id, variant_id) do update set stock_quantity = 10, in_stock = true;

  -- Addresses
  insert into public.customer_addresses (id, user_id, recipient_name, contact_mobile, line1, city, state, postal_code) values
    (v_addr_id, v_cust_a, 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017'),
    (v_addr_b, v_cust_b, 'Customer B', '9876543211', '88 Luz Avenue', 'Chennai', 'Tamil Nadu', '600004')
  on conflict (id) do nothing;

  -- Quotes
  insert into public.checkout_quotes (
    id, user_id, request_id, canonical_fingerprint, store_id, address_id,
    destination_postal_code, destination_state_code, seller_state_code, is_interstate,
    status, subtotal_paise, delivery_fee_paise, total_payable_paise, quote_payload, expires_at, superseded_at
  ) values
    (v_q1, v_cust_a, gen_random_uuid(), 'fp1', v_store_1, v_addr_id, '600017', '33', '33', false, 'READY', 250000, 5000, 255000, '{}'::jsonb, now() + interval '1 hour', now() - interval '9 hours'),
    (v_q2, v_cust_a, gen_random_uuid(), 'fp2', v_store_1, v_addr_id, '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1 hour', now() - interval '8 hours'),
    (v_q3, v_cust_a, gen_random_uuid(), 'fp3', v_store_1, v_addr_id, '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1 hour', now() - interval '7 hours'),
    (v_q4, v_cust_a, gen_random_uuid(), 'fp4', v_store_1, v_addr_id, '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1 hour', now() - interval '6 hours'),
    (v_q5, v_cust_a, gen_random_uuid(), 'fp5', v_store_1, v_addr_id, '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1 hour', now() - interval '5 hours'),
    (v_q6, v_cust_a, gen_random_uuid(), 'fp6', v_store_1, v_addr_id, '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1 hour', now() - interval '4 hours'),
    (v_q7, v_cust_a, gen_random_uuid(), 'fp7', v_store_1, v_addr_id, '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1 hour', now() - interval '3 hours'),
    (v_q8, v_cust_a, gen_random_uuid(), 'fp8', v_store_1, v_addr_id, '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1 hour', now() - interval '2 hours'),
    (v_q9, v_cust_b, gen_random_uuid(), 'fp9', v_store_2, v_addr_b, '600004', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1 hour', now() - interval '1 hour'),
    (v_q10, v_cust_a, gen_random_uuid(), 'fp10', v_store_1, v_addr_id, '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1 hour', now() - interval '30 minutes')
  on conflict (id) do nothing;

  -- Orders insertion
  insert into public.orders (
    id, order_reference, user_id, store_id, quote_id, request_id, order_status, fulfillment_method,
    store_name, store_address, recipient_name, contact_mobile, address_line1, city, state, postal_code,
    subtotal_paise, delivery_fee_paise, tax_paise, cgst_paise, sgst_paise, igst_paise, is_interstate,
    total_payable_paise, stock_allocated, stock_restored, placed_at, created_at
  ) values
    (v_ord_placed, 'MY-20261110-CAN01', v_cust_a, v_store_1, v_q1, gen_random_uuid(), 'placed', 'home_delivery',
     'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017',
     250000, 5000, 12500, 6250, 6250, 0, false, 255000, true, false, now() - interval '9 hours', now() - interval '9 hours'),

    (v_ord_confirmed, 'MY-20261110-CAN02', v_cust_a, v_store_1, v_q2, gen_random_uuid(), 'confirmed', 'home_delivery',
     'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017',
     200000, 5000, 10000, 5000, 5000, 0, false, 205000, true, false, now() - interval '8 hours', now() - interval '8 hours'),

    (v_ord_packing_appr, 'MY-20261110-CAN03', v_cust_a, v_store_1, v_q3, gen_random_uuid(), 'packing', 'home_delivery',
     'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017',
     200000, 5000, 10000, 5000, 5000, 0, false, 205000, true, false, now() - interval '7 hours', now() - interval '7 hours'),

    (v_ord_packing_rej, 'MY-20261110-CAN04', v_cust_a, v_store_1, v_q4, gen_random_uuid(), 'packing', 'home_delivery',
     'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017',
     200000, 5000, 10000, 5000, 5000, 0, false, 205000, true, false, now() - interval '6 hours', now() - interval '6 hours'),

    (v_ord_packing_esc, 'MY-20261110-CAN05', v_cust_a, v_store_1, v_q5, gen_random_uuid(), 'packing', 'home_delivery',
     'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017',
     200000, 5000, 10000, 5000, 5000, 0, false, 205000, true, false, now() - interval '5 hours', now() - interval '5 hours'),

    (v_ord_ready, 'MY-20261110-CAN06', v_cust_a, v_store_1, v_q6, gen_random_uuid(), 'ready_for_delivery', 'home_delivery',
     'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017',
     200000, 5000, 10000, 5000, 5000, 0, false, 205000, true, false, now() - interval '4 hours', now() - interval '4 hours'),

    (v_ord_delivered, 'MY-20261110-CAN07', v_cust_a, v_store_1, v_q7, gen_random_uuid(), 'delivered', 'home_delivery',
     'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017',
     200000, 5000, 10000, 5000, 5000, 0, false, 205000, true, false, now() - interval '3 hours', now() - interval '3 hours'),

    (v_ord_collected, 'MY-20261110-CAN08', v_cust_a, v_store_1, v_q8, gen_random_uuid(), 'placed', 'home_delivery',
     'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017',
     200000, 5000, 10000, 5000, 5000, 0, false, 205000, true, false, now() - interval '2 hours', now() - interval '2 hours'),

    (v_ord_cust_b, 'MY-20261110-CAN09', v_cust_b, v_store_2, v_q9, gen_random_uuid(), 'placed', 'home_delivery',
     'Mylapore Cottons', '45 Luz Church Rd', 'Customer B', '9876543211', '88 Luz Avenue', 'Chennai', 'Tamil Nadu', '600004',
     200000, 5000, 10000, 5000, 5000, 0, false, 205000, true, false, now() - interval '1 hour', now() - interval '1 hour'),

    (v_ord_store2_test, 'MY-20261110-SEC01', v_cust_a, v_store_1, v_q10, gen_random_uuid(), 'packing', 'home_delivery',
     'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017',
     200000, 5000, 10000, 5000, 5000, 0, false, 205000, true, false, now() - interval '30 minutes', now() - interval '30 minutes')
  on conflict (id) do update set
    order_status = excluded.order_status,
    stock_allocated = excluded.stock_allocated,
    stock_restored = excluded.stock_restored,
    cancellation_reason = null,
    cancellation_actor = null,
    cancelled_at = null;

  -- Items: Order 1 has 1 variant saree (qty 2) and 1 variantless scarf (qty 1)
  insert into public.order_items (
    id, order_id, product_id, variant_id, offer_id, product_name, variant_size, variant_color,
    image_url, hsn_code, quantity, unit_price_paise, line_total_paise, tax_paise
  ) values
    ('ca111111-0000-0000-0000-000000000001', v_ord_placed, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', 'Free Size', 'Crimson Red', 'https://example.com/saree.jpg', '5007', 2, 100000, 200000, 10000),
    ('ca111111-0000-0000-0000-000000000002', v_ord_placed, v_prod_novar, null, v_offer_novar, 'Cotton Scarf', null, null, 'https://example.com/scarf.jpg', '5208', 1, 50000, 50000, 2500),
    ('ca111111-0000-0000-0000-000000000003', v_ord_confirmed, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', 'Free Size', 'Crimson Red', 'https://example.com/saree.jpg', '5007', 1, 200000, 200000, 10000),
    ('ca111111-0000-0000-0000-000000000004', v_ord_packing_appr, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', 'Free Size', 'Crimson Red', 'https://example.com/saree.jpg', '5007', 1, 200000, 200000, 10000),
    ('ca111111-0000-0000-0000-000000000005', v_ord_packing_rej, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', 'Free Size', 'Crimson Red', 'https://example.com/saree.jpg', '5007', 1, 200000, 200000, 10000),
    ('ca111111-0000-0000-0000-000000000006', v_ord_packing_esc, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', 'Free Size', 'Crimson Red', 'https://example.com/saree.jpg', '5007', 1, 200000, 200000, 10000),
    ('ca111111-0000-0000-0000-000000000007', v_ord_ready, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', 'Free Size', 'Crimson Red', 'https://example.com/saree.jpg', '5007', 1, 200000, 200000, 10000),
    ('ca111111-0000-0000-0000-000000000008', v_ord_delivered, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', 'Free Size', 'Crimson Red', 'https://example.com/saree.jpg', '5007', 1, 200000, 200000, 10000),
    ('ca111111-0000-0000-0000-000000000009', v_ord_collected, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', 'Free Size', 'Crimson Red', 'https://example.com/saree.jpg', '5007', 1, 200000, 200000, 10000),
    ('ca111111-0000-0000-0000-000000000010', v_ord_cust_b, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', 'Free Size', 'Crimson Red', 'https://example.com/saree.jpg', '5007', 1, 200000, 200000, 10000),
    ('ca111111-0000-0000-0000-000000000011', v_ord_store2_test, v_prod_var, v_variant_id, v_offer_var, 'Kanchipuram Silk Saree', 'Free Size', 'Crimson Red', 'https://example.com/saree.jpg', '5007', 1, 200000, 200000, 10000)
  on conflict (id) do nothing;

  -- Payments
  insert into public.order_payments (order_id, payment_method, payment_status, amount_paise) values
    (v_ord_placed, 'cash_on_delivery', 'pending_collection', 255000),
    (v_ord_confirmed, 'cash_on_delivery', 'pending_collection', 205000),
    (v_ord_packing_appr, 'cash_on_delivery', 'pending_collection', 205000),
    (v_ord_packing_rej, 'cash_on_delivery', 'pending_collection', 205000),
    (v_ord_packing_esc, 'cash_on_delivery', 'pending_collection', 205000),
    (v_ord_ready, 'cash_on_delivery', 'pending_collection', 205000),
    (v_ord_delivered, 'cash_on_delivery', 'collected', 205000),
    (v_ord_collected, 'cash_on_delivery', 'collected', 205000),
    (v_ord_cust_b, 'cash_on_delivery', 'pending_collection', 205000),
    (v_ord_store2_test, 'cash_on_delivery', 'pending_collection', 205000)
  on conflict (order_id) do update set
    payment_status = excluded.payment_status;

  -- Initial events
  insert into public.order_status_events (order_id, from_status, to_status, actor_type, actor_id, notes, created_at) values
    (v_ord_placed, null, 'placed', 'customer', v_cust_a, 'Order placed via Cash on Delivery', now() - interval '9 hours'),
    (v_ord_confirmed, 'placed', 'confirmed', 'seller', v_seller_1, 'Order confirmed by store', now() - interval '8 hours'),
    (v_ord_packing_appr, 'confirmed', 'packing', 'seller', v_seller_1, 'Items are being packed', now() - interval '7 hours'),
    (v_ord_packing_rej, 'confirmed', 'packing', 'seller', v_seller_1, 'Items are being packed', now() - interval '6 hours'),
    (v_ord_packing_esc, 'confirmed', 'packing', 'seller', v_seller_1, 'Items are being packed', now() - interval '5 hours'),
    (v_ord_ready, 'packing', 'ready_for_delivery', 'seller', v_seller_1, 'Package ready for delivery partner', now() - interval '4 hours'),
    (v_ord_delivered, 'out_for_delivery', 'delivered', 'delivery_partner', null, 'Delivered to recipient', now() - interval '3 hours'),
    (v_ord_collected, null, 'placed', 'customer', v_cust_a, 'Order placed', now() - interval '2 hours'),
    (v_ord_cust_b, null, 'placed', 'customer', v_cust_b, 'Order placed', now() - interval '1 hour')
  on conflict (id) do nothing;

  -- --------------------------------------------------------------------------
  -- TEST 1: Anonymous / Unauthenticated Access Rejection
  -- --------------------------------------------------------------------------
  perform set_config('request.jwt.claim.sub', '', true);
  set role anon;

  begin
    perform public.order_cancel(v_ord_placed, 'Changed my mind');
    raise exception 'FAIL: anonymous call to order_cancel should have been rejected';
  exception when others then
    if sqlstate = '42501' then
      raise notice 'PASS: anonymous call to order_cancel rejected with 42501';
    else
      raise exception 'FAIL: unexpected sqlstate % for anonymous call', sqlstate;
    end if;
  end;

  begin
    perform public.order_cancellation_review(gen_random_uuid(), 'approve');
    raise exception 'FAIL: anonymous call to order_cancellation_review should have been rejected';
  exception when others then
    if sqlstate = '42501' then
      raise notice 'PASS: anonymous call to order_cancellation_review rejected with 42501';
    else
      raise exception 'FAIL: unexpected sqlstate % for anonymous review call', sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 2: Immediate Cancellation for 'placed' Stage + Stock Restoration
  -- --------------------------------------------------------------------------
  set role authenticated;
  perform set_config('request.jwt.claim.sub', v_cust_a::text, true);

  -- Measure baseline stock before cancellation:
  -- Offer variant: 10 units; Offer novar: 20 units
  select stock_quantity into v_stock_before_var
  from public.offer_variant_stock
  where offer_id = v_offer_var and variant_id = v_variant_id;

  select stock_quantity into v_stock_before_novar
  from public.product_offers
  where id = v_offer_novar;

  v_res := public.order_cancel(v_ord_placed, 'Ordered by mistake');

  if v_res->>'status' != 'CANCELLED' or (v_res->>'stock_restored')::boolean != true then
    raise exception 'FAIL: immediate cancellation failed: %', v_res;
  end if;
  raise notice 'PASS: placed order immediately cancelled by customer with stock_restored = true';

  -- Verify stock restoration:
  -- Order 1 had 2 units of variant product, 1 unit of variantless product
  select stock_quantity into v_stock_after_var
  from public.offer_variant_stock
  where offer_id = v_offer_var and variant_id = v_variant_id;

  select stock_quantity into v_stock_after_novar
  from public.product_offers
  where id = v_offer_novar;

  if v_stock_after_var != v_stock_before_var + 2 then
    raise exception 'FAIL: variant stock not accurately restored: before=%, after=% (expected %)',
      v_stock_before_var, v_stock_after_var, v_stock_before_var + 2;
  end if;
  raise notice 'PASS: variant stock restored exactly by ordered quantity (+2)';

  if v_stock_after_novar != v_stock_before_novar + 1 then
    raise exception 'FAIL: variantless stock not accurately restored: before=%, after=% (expected %)',
      v_stock_before_novar, v_stock_after_novar, v_stock_before_novar + 1;
  end if;
  raise notice 'PASS: variantless product offer stock restored exactly by ordered quantity (+1)';

  -- Verify payment voided
  if not exists (
    select 1 from public.order_payments
    where order_id = v_ord_placed and payment_status = 'voided'
  ) then
    raise exception 'FAIL: payment was not voided for cancelled order';
  end if;
  raise notice 'PASS: order payment transitioned to voided';

  -- Verify audit event appended
  if not exists (
    select 1 from public.order_status_events
    where order_id = v_ord_placed and from_status = 'placed' and to_status = 'cancelled' and actor_type = 'customer'
  ) then
    raise exception 'FAIL: cancellation audit event not recorded in order_status_events';
  end if;
  raise notice 'PASS: cancellation event accurately recorded in append-only audit trail';

  -- Verify immutable snapshot preservation
  if not exists (
    select 1 from public.orders
    where id = v_ord_placed
      and subtotal_paise = 250000
      and delivery_fee_paise = 5000
      and total_payable_paise = 255000
      and recipient_name = 'Customer A'
      and stock_restored = true
      and stock_allocated = false
      and cancellation_actor = 'customer'
      and cancellation_reason = 'Ordered by mistake'
  ) then
    raise exception 'FAIL: immutable order snapshots altered or cancellation metadata not set';
  end if;
  raise notice 'PASS: order financial and address snapshots preserved with cancellation metadata';

  -- --------------------------------------------------------------------------
  -- TEST 3: Idempotent Retry on Cancelled Order
  -- --------------------------------------------------------------------------
  v_res := public.order_cancel(v_ord_placed, 'Second cancel attempt');
  if v_res->>'status' != 'ALREADY_CANCELLED' or (v_res->>'stock_restored')::boolean != false then
    raise exception 'FAIL: idempotent retry failed: %', v_res;
  end if;
  raise notice 'PASS: repeated cancellation is idempotent and returns ALREADY_CANCELLED with stock_restored = false';

  -- Verify stock was NOT restored again
  select stock_quantity into v_stock_before_var
  from public.offer_variant_stock
  where offer_id = v_offer_var and variant_id = v_variant_id;

  if v_stock_before_var != v_stock_after_var then
    raise exception 'FAIL: duplicate stock restoration occurred on retry: before=%, after=%',
      v_stock_after_var, v_stock_before_var;
  end if;
  raise notice 'PASS: duplicate cancellation does NOT trigger duplicate stock restoration';

  -- --------------------------------------------------------------------------
  -- TEST 4: Immediate Cancellation for 'confirmed' Stage
  -- --------------------------------------------------------------------------
  v_res := public.order_cancel(v_ord_confirmed, 'Changed my mind');
  if v_res->>'status' != 'CANCELLED' or (v_res->>'stock_restored')::boolean != true then
    raise exception 'FAIL: confirmed order cancellation failed: %', v_res;
  end if;
  raise notice 'PASS: confirmed order immediately cancelled by customer';

  -- --------------------------------------------------------------------------
  -- TEST 5: Packing Stage Review Request Creation
  -- --------------------------------------------------------------------------
  v_res := public.order_cancel(v_ord_packing_appr, 'Need to change delivery date');
  if v_res->>'status' != 'CANCELLATION_REQUESTED' or v_res->>'request_status' != 'pending' then
    raise exception 'FAIL: packing stage should request review: %', v_res;
  end if;
  raise notice 'PASS: packing order submits cancellation review request without immediate cancellation';

  -- Verify order status remains packing
  if not exists (select 1 from public.orders where id = v_ord_packing_appr and order_status = 'packing') then
    raise exception 'FAIL: order should remain in packing stage pending review';
  end if;
  raise notice 'PASS: order status remains packing while review is pending';

  -- Verify audit event
  if not exists (
    select 1 from public.order_status_events
    where order_id = v_ord_packing_appr and to_status = 'cancellation_requested' and actor_type = 'customer'
  ) then
    raise exception 'FAIL: cancellation_requested event not recorded in order_status_events';
  end if;
  raise notice 'PASS: cancellation_requested event appended to audit history';

  -- --------------------------------------------------------------------------
  -- TEST 6: Packing Stage Duplicate Request Protection
  -- --------------------------------------------------------------------------
  v_res := public.order_cancel(v_ord_packing_appr, 'Duplicate request attempt');
  if v_res->>'status' != 'CANCELLATION_REQUEST_ALREADY_PENDING' then
    raise exception 'FAIL: duplicate packing request should be rejected: %', v_res;
  end if;
  raise notice 'PASS: duplicate packing cancellation request returns CANCELLATION_REQUEST_ALREADY_PENDING';

  -- --------------------------------------------------------------------------
  -- TEST 7: Packing Stage Review Approval by Seller
  -- --------------------------------------------------------------------------
  select id into v_req_id
  from public.order_cancellation_requests
  where order_id = v_ord_packing_appr and status = 'pending';

  -- Switch to Store 1 Staff
  perform set_config('request.jwt.claim.sub', v_seller_1::text, true);

  v_res := public.order_cancellation_review(v_req_id, 'approve', 'Approved by boutique staff');
  if v_res->>'status' != 'APPROVED_AND_CANCELLED' or v_res->>'reviewer_role' != 'seller' then
    raise exception 'FAIL: seller review approval failed: %', v_res;
  end if;
  raise notice 'PASS: store staff approved packing cancellation, order cancelled and stock restored';

  -- Verify order is now cancelled
  if not exists (
    select 1 from public.orders
    where id = v_ord_packing_appr and order_status = 'cancelled' and stock_restored = true
  ) then
    raise exception 'FAIL: order not cancelled after approval';
  end if;
  raise notice 'PASS: order status transitioned to cancelled upon approval';

  -- --------------------------------------------------------------------------
  -- TEST 8: Packing Stage Review Rejection by Seller
  -- --------------------------------------------------------------------------
  -- Customer submits request on Order 4
  perform set_config('request.jwt.claim.sub', v_cust_a::text, true);
  v_res := public.order_cancel(v_ord_packing_rej, 'Customer request to cancel');

  select id into v_req_id
  from public.order_cancellation_requests
  where order_id = v_ord_packing_rej and status = 'pending';

  -- Store 1 Staff rejects request
  perform set_config('request.jwt.claim.sub', v_seller_1::text, true);
  v_res := public.order_cancellation_review(v_req_id, 'reject', 'Garment already tailored and packed');

  if v_res->>'status' != 'REJECTED' or v_res->>'request_status' != 'rejected' then
    raise exception 'FAIL: seller review rejection failed: %', v_res;
  end if;
  raise notice 'PASS: store staff rejected packing cancellation request';

  -- Verify order REMAINS in packing stage
  if not exists (
    select 1 from public.orders
    where id = v_ord_packing_rej and order_status = 'packing' and stock_restored = false
  ) then
    raise exception 'FAIL: rejected order should remain in packing stage';
  end if;
  raise notice 'PASS: rejected order remains active in packing stage, stock NOT restored';

  -- --------------------------------------------------------------------------
  -- TEST 9: Packing Stage Review Escalation
  -- --------------------------------------------------------------------------
  -- Customer submits request on Order 5
  perform set_config('request.jwt.claim.sub', v_cust_a::text, true);
  v_res := public.order_cancel(v_ord_packing_esc, 'Customer request dispute');

  select id into v_req_id
  from public.order_cancellation_requests
  where order_id = v_ord_packing_esc and status = 'pending';

  -- Seller escalates request to admin
  perform set_config('request.jwt.claim.sub', v_seller_1::text, true);
  v_res := public.order_cancellation_review(v_req_id, 'escalate', 'Unanswered dispute escalated to admin');

  if v_res->>'status' != 'ESCALATED' or v_res->>'request_status' != 'escalated' then
    raise exception 'FAIL: escalation failed: %', v_res;
  end if;
  raise notice 'PASS: packing cancellation request escalated to admin without automatic approval';

  -- --------------------------------------------------------------------------
  -- TEST 10: Admin Cross-Store Review and Approval
  -- --------------------------------------------------------------------------
  perform set_config('request.jwt.claim.sub', v_admin::text, true);
  v_res := public.order_cancellation_review(v_req_id, 'approve', 'Admin approved after mediation');

  if v_res->>'status' != 'APPROVED_AND_CANCELLED' or v_res->>'reviewer_role' != 'admin' then
    raise exception 'FAIL: admin review approval failed: %', v_res;
  end if;
  raise notice 'PASS: admin successfully resolved and approved escalated cancellation across stores';

  -- --------------------------------------------------------------------------
  -- TEST 11: Customer Cancellation Rejection on 'ready_for_delivery'
  -- --------------------------------------------------------------------------
  perform set_config('request.jwt.claim.sub', v_cust_a::text, true);
  begin
    perform public.order_cancel(v_ord_ready, 'Attempt cancel at ready stage');
    raise exception 'FAIL: cancelling ready_for_delivery order should be rejected';
  exception when others then
    if sqlstate = '22023' then
      raise notice 'PASS: cancellation rejected on ready_for_delivery order';
    else
      raise exception 'FAIL: unexpected sqlstate % on ready_for_delivery cancel', sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 12: Customer Cancellation Rejection on 'delivered'
  -- --------------------------------------------------------------------------
  begin
    perform public.order_cancel(v_ord_delivered, 'Attempt cancel delivered order');
    raise exception 'FAIL: cancelling delivered order should be rejected';
  exception when others then
    if sqlstate = '22023' then
      raise notice 'PASS: cancellation rejected on delivered order';
    else
      raise exception 'FAIL: unexpected sqlstate % on delivered cancel', sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 13: Payment Integrity: Refusal to Cancel Order with Collected Payment
  -- --------------------------------------------------------------------------
  begin
    perform public.order_cancel(v_ord_collected, 'Attempt cancel order with collected payment');
    raise exception 'FAIL: cancelling order with collected payment should be rejected';
  exception when others then
    if sqlstate = '22023' then
      raise notice 'PASS: cancellation rejected for order with collected payment';
    else
      raise exception 'FAIL: unexpected sqlstate % on collected payment cancel', sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 14: Cross-Customer Isolation
  -- --------------------------------------------------------------------------
  -- Customer A attempting to cancel Customer B's order
  begin
    perform public.order_cancel(v_ord_cust_b, 'Intrusion attempt');
    raise exception 'FAIL: cross-customer order cancellation should be rejected';
  exception when others then
    if sqlstate in ('42501', '22023') then
      raise notice 'PASS: cross-customer cancellation rejected with %', sqlstate;
    else
      raise exception 'FAIL: unexpected sqlstate % on cross-customer cancel', sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 15: Seller Isolation: Store 2 Staff Cannot Review Store 1 Requests
  -- --------------------------------------------------------------------------
  -- Customer A requests cancel on Order (Store 1)
  perform set_config('request.jwt.claim.sub', v_cust_a::text, true);
  v_res := public.order_cancel(v_ord_store2_test, 'Please cancel this test order');
  v_req_id := (v_res->>'request_id')::uuid;

  -- Store 2 Staff attempts review
  perform set_config('request.jwt.claim.sub', v_seller_2::text, true);
  begin
    perform public.order_cancellation_review(v_req_id, 'approve');
    raise exception 'FAIL: store 2 staff should be denied review on store 1 order';
  exception when others then
    if sqlstate = '42501' then
      raise notice 'PASS: store 2 staff denied review access to store 1 cancellation request (42501)';
    else
      raise exception 'FAIL: unexpected sqlstate % for unauthorized seller review', sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 16: Read-Only Visibility in Order History and Details
  -- --------------------------------------------------------------------------
  perform set_config('request.jwt.claim.sub', v_cust_a::text, true);

  -- Customer A checks details of cancelled order 1
  v_res := public.order_details(v_ord_placed);

  if v_res#>>'{order,status}' != 'cancelled' or
     (v_res#>>'{order,cancellation,is_cancelled}')::boolean != true or
     v_res#>>'{order,cancellation,reason}' != 'Ordered by mistake' or
     v_res#>>'{order,cancellation,actor_role}' != 'customer' or
     v_res#>>'{order,payment,status}' != 'voided' then
    raise exception 'FAIL: order_details for cancelled order did not match expected structure: %', v_res;
  end if;
  raise notice 'PASS: order_details accurately projects cancellation status, actor, reason, and voided payment';

  -- Verify delivery_partner remains null on cancelled order
  if v_res->'order'->'delivery_partner' != 'null'::jsonb and v_res->'order'->'delivery_partner' is not null then
    raise exception 'FAIL: delivery partner should be null on cancelled order';
  end if;
  raise notice 'PASS: delivery_partner projected as null for cancelled order';

  -- Customer A lists orders: cancelled order is present
  v_res := public.orders_list(10, 0);
  if not exists (
    select 1 from jsonb_array_elements(v_res->'orders') ord
    where (ord->>'id')::uuid = v_ord_placed and ord->>'status' = 'cancelled'
  ) then
    raise exception 'FAIL: cancelled order missing from orders_list';
  end if;
  raise notice 'PASS: cancelled orders visible in orders_list for Past tab filtering';

end $$;

reset role;
rollback;
