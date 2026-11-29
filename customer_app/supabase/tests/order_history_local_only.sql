-- ============================================================================
-- MYOON Orders Stage 3: Order History & Details Local Test Suite
-- 
-- Verifies:
-- 1. Anonymous access denial.
-- 2. Customer with no orders (empty state handling).
-- 3. Customer with multiple orders and pagination.
-- 4. Multi-item order details and immutable price preservation.
-- 5. Chronological status events.
-- 6. Cancelled order details and packing review status.
-- 7. Partner contact protection: exposed ONLY when assigned & in active delivery.
-- 8. Cross-customer isolation (foreign order denial).
-- 9. Seller / store staff access vs foreign store rejection.
-- 10. Admin oversight access.
-- ============================================================================

\set ON_ERROR_STOP on
\o /dev/null
begin;

-- Helper check functions
create function pg_temp.check(ok boolean, label text) returns void language plpgsql as $$
begin
  if ok is distinct from true then
    raise exception 'FAIL: %', label;
  end if;
  raise notice 'PASS: %', label;
end $$;

create function pg_temp.rejects(stmt text, expected_code text default null) returns boolean language plpgsql as $$
begin
  execute stmt;
  return false;
exception when others then
  if expected_code is not null and sqlstate <> expected_code then
    raise notice 'Rejected with unexpected sqlstate % (expected %): %', sqlstate, expected_code, sqlerrm;
    return false;
  end if;
  return true;
end $$;

-- ----------------------------------------------------------------------------
-- Synthetic Test Fixtures
-- ----------------------------------------------------------------------------
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000a1', 'customer-a@test.invalid'),
  ('00000000-0000-0000-0000-0000000000b1', 'customer-b@test.invalid'),
  ('00000000-0000-0000-0000-0000000000e0', 'customer-empty@test.invalid'),
  ('00000000-0000-0000-0000-0000000000e1', 'seller-store1@test.invalid'),
  ('00000000-0000-0000-0000-0000000000e2', 'seller-store2@test.invalid'),
  ('00000000-0000-0000-0000-0000000000c1', 'rider-active@test.invalid'),
  ('00000000-0000-0000-0000-0000000000ad', 'admin@test.invalid')
on conflict (id) do nothing;

insert into public.profiles (id, display_name) values
  ('00000000-0000-0000-0000-0000000000a1', 'Customer A'),
  ('00000000-0000-0000-0000-0000000000b1', 'Customer B'),
  ('00000000-0000-0000-0000-0000000000e0', 'Customer Empty'),
  ('00000000-0000-0000-0000-0000000000e1', 'Seller Store 1'),
  ('00000000-0000-0000-0000-0000000000e2', 'Seller Store 2'),
  ('00000000-0000-0000-0000-0000000000c1', 'Rider Active'),
  ('00000000-0000-0000-0000-0000000000ad', 'Admin')
on conflict (id) do nothing;

insert into public.stores (id, name, status, location_verified, address) values
  ('store-hist-01', 'Boutique One', 'approved', false, '10 Alwarpet, Chennai'),
  ('store-hist-02', 'Boutique Two', 'approved', false, '20 T Nagar, Chennai')
on conflict (id) do nothing;

insert into public.products (id, name, is_active) values
  ('prod-h-01', 'Silk Kurta', true),
  ('prod-h-02', 'Silk Dupatta', true)
on conflict (id) do nothing;

insert into public.store_staff (user_id, store_id, role, is_active) values
  ('00000000-0000-0000-0000-0000000000e1', 'store-hist-01', 'owner', true),
  ('00000000-0000-0000-0000-0000000000e2', 'store-hist-02', 'manager', true)
on conflict (user_id, store_id) do nothing;

insert into public.delivery_partners (user_id, full_name, phone_number, is_active, is_verified) values
  ('00000000-0000-0000-0000-0000000000c1', 'Active Rider Ramesh', '+919876543210', true, true)
on conflict (user_id) do nothing;

insert into public.admin_users (user_id, role, is_active) values
  ('00000000-0000-0000-0000-0000000000ad', 'super_admin', true)
on conflict (user_id) do nothing;

-- Mock quotes for foreign key constraints
insert into public.checkout_quotes (
  id, user_id, request_id, canonical_fingerprint, store_id, address_id,
  destination_postal_code, destination_state_code, seller_state_code, is_interstate,
  status, subtotal_paise, delivery_fee_paise, total_payable_paise, quote_payload, expires_at, superseded_at
) values
  ('a0000001-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000a1', gen_random_uuid(), 'fp1', 'store-hist-01', gen_random_uuid(), '600018', '33', '33', false, 'READY', 250000, 10000, 260000, '{}'::jsonb, now() + interval '1 hour', now() - interval '5 days'),
  ('a0000001-0000-0000-0000-000000000002', '00000000-0000-0000-0000-0000000000a1', gen_random_uuid(), 'fp2', 'store-hist-01', gen_random_uuid(), '600018', '33', '33', false, 'READY', 150000, 10000, 160000, '{}'::jsonb, now() + interval '1 hour', now() - interval '4 days'),
  ('a0000001-0000-0000-0000-000000000003', '00000000-0000-0000-0000-0000000000a1', gen_random_uuid(), 'fp3', 'store-hist-01', gen_random_uuid(), '600018', '33', '33', false, 'READY', 120000, 10000, 130000, '{}'::jsonb, now() + interval '1 hour', now() - interval '3 days'),
  ('a0000001-0000-0000-0000-000000000004', '00000000-0000-0000-0000-0000000000a1', gen_random_uuid(), 'fp4', 'store-hist-01', gen_random_uuid(), '600018', '33', '33', false, 'READY', 180000, 10000, 190000, '{}'::jsonb, now() + interval '1 hour', now() - interval '2 days'),
  ('a0000001-0000-0000-0000-000000000005', '00000000-0000-0000-0000-0000000000a1', gen_random_uuid(), 'fp5', 'store-hist-01', gen_random_uuid(), '600018', '33', '33', false, 'READY', 300000, 10000, 310000, '{}'::jsonb, now() + interval '1 hour', now() - interval '1 hour'),
  ('b0000001-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000b1', gen_random_uuid(), 'fpb1', 'store-hist-02', gen_random_uuid(), '600018', '33', '33', false, 'READY', 50000, 10000, 60000, '{}'::jsonb, now() + interval '1 hour', now() - interval '2 days')
on conflict (id) do nothing;

-- Order 1: Customer A, Multi-item, Status: confirmed
insert into public.orders (
  id, order_reference, user_id, store_id, quote_id, request_id, order_status, fulfillment_method,
  store_name, store_address, recipient_name, contact_mobile, address_line1, city, state, postal_code,
  currency, subtotal_paise, delivery_fee_paise, tax_paise, cgst_paise, sgst_paise, igst_paise, is_interstate, total_payable_paise,
  placed_at
) values (
  '10000000-0000-0000-0000-000000000001', 'MY-20261110-ORD01', '00000000-0000-0000-0000-0000000000a1', 'store-hist-01',
  'a0000001-0000-0000-0000-000000000001', gen_random_uuid(), 'confirmed', 'home_delivery',
  'Boutique One', '10 Alwarpet, Chennai', 'Customer A', '9876543210', '12 Test Road', 'Chennai', 'Tamil Nadu', '600018',
  'INR', 250000, 10000, 12500, 6250, 6250, 0, false, 260000,
  now() - interval '5 days'
);

insert into public.order_items (id, order_id, product_id, offer_id, product_name, variant_size, variant_color, hsn_code, quantity, unit_price_paise, line_total_paise) values
  ('11111111-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'prod-h-01', 'off-1', 'Silk Kurta', 'M', 'Navy Blue', '6204', 1, 150000, 150000),
  ('11111111-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000001', 'prod-h-02', 'off-2', 'Silk Dupatta', null, 'Golden', '6204', 1, 100000, 100000);

insert into public.order_payments (order_id, payment_method, payment_status, amount_paise) values
  ('10000000-0000-0000-0000-000000000001', 'cash_on_delivery', 'pending_collection', 260000);

insert into public.order_status_events (order_id, from_status, to_status, actor_type, actor_id, notes, created_at) values
  ('10000000-0000-0000-0000-000000000001', null, 'placed', 'customer', '00000000-0000-0000-0000-0000000000a1', 'Order placed', now() - interval '5 days'),
  ('10000000-0000-0000-0000-000000000001', 'placed', 'confirmed', 'seller', '00000000-0000-0000-0000-0000000000e1', 'Boutique confirmed order', now() - interval '5 days' + interval '1 hour');

-- Order 2: Customer A, Status: out_for_delivery with Assigned Rider
insert into public.orders (
  id, order_reference, user_id, store_id, quote_id, request_id, order_status, fulfillment_method,
  store_name, store_address, recipient_name, contact_mobile, address_line1, city, state, postal_code,
  currency, subtotal_paise, delivery_fee_paise, tax_paise, cgst_paise, sgst_paise, igst_paise, is_interstate, total_payable_paise,
  placed_at
) values (
  '10000000-0000-0000-0000-000000000002', 'MY-20261110-ORD02', '00000000-0000-0000-0000-0000000000a1', 'store-hist-01',
  'a0000001-0000-0000-0000-000000000002', gen_random_uuid(), 'out_for_delivery', 'home_delivery',
  'Boutique One', '10 Alwarpet, Chennai', 'Customer A', '9876543210', '12 Test Road', 'Chennai', 'Tamil Nadu', '600018',
  'INR', 150000, 10000, 7500, 3750, 3750, 0, false, 160000,
  now() - interval '4 days'
);

insert into public.order_items (order_id, product_id, offer_id, product_name, variant_size, variant_color, hsn_code, quantity, unit_price_paise, line_total_paise) values
  ('10000000-0000-0000-0000-000000000002', 'prod-h-01', 'off-1', 'Silk Kurta', 'L', 'Maroon', '6204', 1, 150000, 150000);

insert into public.order_payments (order_id, payment_method, payment_status, amount_paise) values
  ('10000000-0000-0000-0000-000000000002', 'cash_on_delivery', 'pending_collection', 160000);

insert into public.delivery_assignments (id, order_id, partner_id, status, assigned_at) values
  ('20000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-0000000000c1', 'assigned', now() - interval '1 hour');

-- Order 3: Customer A, Status: delivered
insert into public.orders (
  id, order_reference, user_id, store_id, quote_id, request_id, order_status, fulfillment_method,
  store_name, store_address, recipient_name, contact_mobile, address_line1, city, state, postal_code,
  currency, subtotal_paise, delivery_fee_paise, tax_paise, cgst_paise, sgst_paise, igst_paise, is_interstate, total_payable_paise,
  placed_at
) values (
  '10000000-0000-0000-0000-000000000003', 'MY-20261110-ORD03', '00000000-0000-0000-0000-0000000000a1', 'store-hist-01',
  'a0000001-0000-0000-0000-000000000003', gen_random_uuid(), 'delivered', 'home_delivery',
  'Boutique One', '10 Alwarpet, Chennai', 'Customer A', '9876543210', '12 Test Road', 'Chennai', 'Tamil Nadu', '600018',
  'INR', 120000, 10000, 6000, 3000, 3000, 0, false, 130000,
  now() - interval '3 days'
);

insert into public.order_payments (order_id, payment_method, payment_status, amount_paise, collected_at, collected_by_partner_id) values
  ('10000000-0000-0000-0000-000000000003', 'cash_on_delivery', 'collected', 130000, now() - interval '2 days', '00000000-0000-0000-0000-0000000000c1');

-- Order 4: Customer A, Status: cancelled
insert into public.orders (
  id, order_reference, user_id, store_id, quote_id, request_id, order_status, fulfillment_method,
  store_name, store_address, recipient_name, contact_mobile, address_line1, city, state, postal_code,
  currency, subtotal_paise, delivery_fee_paise, tax_paise, cgst_paise, sgst_paise, igst_paise, is_interstate, total_payable_paise,
  cancellation_reason, cancellation_actor, cancelled_at, placed_at
) values (
  '10000000-0000-0000-0000-000000000004', 'MY-20261110-ORD04', '00000000-0000-0000-0000-0000000000a1', 'store-hist-01',
  'a0000001-0000-0000-0000-000000000004', gen_random_uuid(), 'cancelled', 'home_delivery',
  'Boutique One', '10 Alwarpet, Chennai', 'Customer A', '9876543210', '12 Test Road', 'Chennai', 'Tamil Nadu', '600018',
  'INR', 180000, 10000, 9000, 4500, 4500, 0, false, 190000,
  'Customer requested size change', 'customer', now() - interval '1 day', now() - interval '2 days'
);

insert into public.order_payments (order_id, payment_method, payment_status, amount_paise) values
  ('10000000-0000-0000-0000-000000000004', 'cash_on_delivery', 'voided', 190000);

-- Order 5: Customer A, Status: packing with pending cancellation request
insert into public.orders (
  id, order_reference, user_id, store_id, quote_id, request_id, order_status, fulfillment_method,
  store_name, store_address, recipient_name, contact_mobile, address_line1, city, state, postal_code,
  currency, subtotal_paise, delivery_fee_paise, tax_paise, cgst_paise, sgst_paise, igst_paise, is_interstate, total_payable_paise,
  placed_at
) values (
  '10000000-0000-0000-0000-000000000005', 'MY-20261110-ORD05', '00000000-0000-0000-0000-0000000000a1', 'store-hist-01',
  'a0000001-0000-0000-0000-000000000005', gen_random_uuid(), 'packing', 'home_delivery',
  'Boutique One', '10 Alwarpet, Chennai', 'Customer A', '9876543210', '12 Test Road', 'Chennai', 'Tamil Nadu', '600018',
  'INR', 300000, 10000, 15000, 7500, 7500, 0, false, 310000,
  now() - interval '1 hour'
);

insert into public.order_cancellation_requests (order_id, user_id, reason, status) values
  ('10000000-0000-0000-0000-000000000005', '00000000-0000-0000-0000-0000000000a1', 'Urgent change of plans', 'pending');

-- Order B1: Customer B Order
insert into public.orders (
  id, order_reference, user_id, store_id, quote_id, request_id, order_status, fulfillment_method,
  store_name, store_address, recipient_name, contact_mobile, address_line1, city, state, postal_code,
  currency, subtotal_paise, delivery_fee_paise, tax_paise, cgst_paise, sgst_paise, igst_paise, is_interstate, total_payable_paise,
  placed_at
) values (
  'b0000000-0000-0000-0000-000000000001', 'MY-20261110-ORDB1', '00000000-0000-0000-0000-0000000000b1', 'store-hist-02',
  'b0000001-0000-0000-0000-000000000001', gen_random_uuid(), 'placed', 'home_delivery',
  'Boutique Two', '20 T Nagar, Chennai', 'Customer B', '9876543211', '99 Market St', 'Chennai', 'Tamil Nadu', '600018',
  'INR', 50000, 10000, 2500, 1250, 1250, 0, false, 60000,
  now() - interval '2 days'
);

-- ----------------------------------------------------------------------------
-- 1. Anonymous Access Denial
-- ----------------------------------------------------------------------------
reset role;
select pg_temp.check(
  pg_temp.rejects($q$select public.orders_list()$q$, '42501'),
  'anonymous call to orders_list rejected'
);

select pg_temp.check(
  pg_temp.rejects($q$select public.order_details('10000000-0000-0000-0000-000000000001')$q$, '42501'),
  'anonymous call to order_details rejected'
);

-- ----------------------------------------------------------------------------
-- 2. Customer with No Orders
-- ----------------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000e0', true);

select pg_temp.check(
  (public.orders_list()->>'orders')::jsonb = '[]'::jsonb,
  'empty customer history returns empty JSON array'
);

select pg_temp.check(
  (public.orders_list()#>>'{pagination,total_count}')::int = 0,
  'empty customer pagination total_count is 0'
);

-- ----------------------------------------------------------------------------
-- 3. Customer with Multiple Orders & Pagination
-- ----------------------------------------------------------------------------
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000a1', true);

-- Total count check
select pg_temp.check(
  (public.orders_list()#>>'{pagination,total_count}')::int = 5,
  'customer A has exactly 5 orders in total'
);

-- Default limit
select pg_temp.check(
  jsonb_array_length(public.orders_list()->'orders') = 5,
  'default limit returns all 5 orders'
);

-- Page 1: limit 2, offset 0 (newest orders first: ORD05, ORD04)
select pg_temp.check(
  jsonb_array_length(public.orders_list(2, 0)->'orders') = 2,
  'pagination page 1 returns 2 orders'
);
select pg_temp.check(
  public.orders_list(2, 0)#>>'{orders,0,order_reference}' = 'MY-20261110-ORD05' and
  public.orders_list(2, 0)#>>'{orders,1,order_reference}' = 'MY-20261110-ORD04',
  'orders are sorted deterministically newest first'
);

-- Page 2: limit 2, offset 2 (ORD03, ORD02)
select pg_temp.check(
  public.orders_list(2, 2)#>>'{orders,0,order_reference}' = 'MY-20261110-ORD03' and
  public.orders_list(2, 2)#>>'{orders,1,order_reference}' = 'MY-20261110-ORD02',
  'pagination page 2 returns correct sequential orders'
);

-- Page out of bounds
select pg_temp.check(
  jsonb_array_length(public.orders_list(2, 10)->'orders') = 0,
  'offset exceeding count returns empty orders array'
);

-- ----------------------------------------------------------------------------
-- 4. Multi-Item Order Projection & Price Invariants
-- ----------------------------------------------------------------------------
select pg_temp.check(
  jsonb_array_length(public.order_details('10000000-0000-0000-0000-000000000001') #> '{order,items}') = 2,
  'order 1 contains exactly 2 items'
);

select pg_temp.check(
  (public.order_details('10000000-0000-0000-0000-000000000001')#>>'{order,items,0,name}') = 'Silk Kurta' and
  (public.order_details('10000000-0000-0000-0000-000000000001')#>>'{order,items,0,size}') = 'M' and
  (public.order_details('10000000-0000-0000-0000-000000000001')#>>'{order,items,0,color}') = 'Navy Blue' and
  (public.order_details('10000000-0000-0000-0000-000000000001')#>>'{order,items,0,unit_price_paise}')::bigint = 150000 and
  (public.order_details('10000000-0000-0000-0000-000000000001')#>>'{order,items,1,name}') = 'Silk Dupatta' and
  (public.order_details('10000000-0000-0000-0000-000000000001')#>>'{order,items,1,unit_price_paise}')::bigint = 100000,
  'historical items, variants, and unit prices accurately projected'
);

select pg_temp.check(
  (public.order_details('10000000-0000-0000-0000-000000000001')#>>'{order,subtotal_paise}')::bigint = 250000 and
  (public.order_details('10000000-0000-0000-0000-000000000001')#>>'{order,delivery_fee_paise}')::bigint = 10000 and
  (public.order_details('10000000-0000-0000-0000-000000000001')#>>'{order,total_payable_paise}')::bigint = 260000,
  'financial subtotal, delivery fee and total payable match exact paise values'
);

-- ----------------------------------------------------------------------------
-- 5. Status Events & Chronological Timeline
-- ----------------------------------------------------------------------------
select pg_temp.check(
  jsonb_array_length(public.order_details('10000000-0000-0000-0000-000000000001') #> '{order,events}') = 2 and
  (public.order_details('10000000-0000-0000-0000-000000000001')#>>'{order,events,0,to_status}') = 'placed' and
  (public.order_details('10000000-0000-0000-0000-000000000001')#>>'{order,events,1,to_status}') = 'confirmed',
  'order events timeline preserves chronological progression'
);

-- ----------------------------------------------------------------------------
-- 6. Cancelled Order Projection & Packing Review
-- ----------------------------------------------------------------------------
-- Cancelled order (Order 4)
select pg_temp.check(
  (public.order_details('10000000-0000-0000-0000-000000000004')#>>'{order,status}') = 'cancelled' and
  (public.order_details('10000000-0000-0000-0000-000000000004')#>>'{order,status_label}') = 'Cancelled' and
  (public.order_details('10000000-0000-0000-0000-000000000004')#>>'{order,cancellation,reason}') = 'Customer requested size change' and
  (public.order_details('10000000-0000-0000-0000-000000000004')#>>'{order,cancellation,actor}') = 'customer' and
  (public.order_details('10000000-0000-0000-0000-000000000004')#>>'{order,payment_status}') = 'voided',
  'cancelled order reflects cancellation reason, customer actor and voided payment'
);

-- Packing order with cancellation request (Order 5)
select pg_temp.check(
  (public.order_details('10000000-0000-0000-0000-000000000005')#>>'{order,status}') = 'packing' and
  (public.order_details('10000000-0000-0000-0000-000000000005')#>>'{order,cancellation,requested}')::boolean = true and
  (public.order_details('10000000-0000-0000-0000-000000000005')#>>'{order,cancellation,request_status}') = 'pending',
  'packing order with review request reports cancellation.requested = true'
);

-- ----------------------------------------------------------------------------
-- 7. Partner Contact Protection
-- ----------------------------------------------------------------------------
-- Order 1 (confirmed, no partner assigned): delivery_partner must be null
select pg_temp.check(
  (public.order_details('10000000-0000-0000-0000-000000000001')->'order'->'delivery_partner') is null or
  (public.order_details('10000000-0000-0000-0000-000000000001')#>>'{order,delivery_partner}') is null,
  'order in confirmed stage projects null delivery_partner'
);

-- Order 2 (out_for_delivery, assigned rider): delivery_partner must be populated
select pg_temp.check(
  (public.order_details('10000000-0000-0000-0000-000000000002')#>>'{order,delivery_partner,authorized}')::boolean = true and
  (public.order_details('10000000-0000-0000-0000-000000000002')#>>'{order,delivery_partner,name}') = 'Active Rider Ramesh' and
  (public.order_details('10000000-0000-0000-0000-000000000002')#>>'{order,delivery_partner,phone_number}') = '+919876543210',
  'order in out_for_delivery stage with assignment projects authorized partner contact'
);

-- Order 3 (delivered): delivery_partner must be null
select pg_temp.check(
  (public.order_details('10000000-0000-0000-0000-000000000003')#>>'{order,delivery_partner}') is null,
  'order in delivered stage projects null delivery_partner'
);

-- Order 4 (cancelled): delivery_partner must be null
select pg_temp.check(
  (public.order_details('10000000-0000-0000-0000-000000000004')#>>'{order,delivery_partner}') is null,
  'order in cancelled stage projects null delivery_partner'
);

-- ----------------------------------------------------------------------------
-- 8. Owner-Only Visibility & Foreign-Order Denial
-- ----------------------------------------------------------------------------
-- Customer A accessing Customer B's order: returns {"order": null}
select pg_temp.check(
  (public.order_details('b0000000-0000-0000-0000-000000000001')->>'order') is null,
  'accessing foreign customer order returns null order object'
);

-- Customer A accessing non-existent order: returns {"order": null}
select pg_temp.check(
  (public.order_details('ffffffff-ffff-ffff-ffff-ffffffffffff')->>'order') is null,
  'accessing non-existent order returns null order object'
);

-- Customer B cannot see Customer A's orders in orders_list
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000b1', true);
select pg_temp.check(
  (public.orders_list()#>>'{pagination,total_count}')::int = 1 and
  (public.orders_list()#>>'{orders,0,order_reference}') = 'MY-20261110-ORDB1',
  'customer B orders_list sees only customer B order'
);

-- Customer B accessing Customer A's order: returns {"order": null}
select pg_temp.check(
  (public.order_details('10000000-0000-0000-0000-000000000001')->>'order') is null,
  'customer B denied read access to customer A order'
);

-- ----------------------------------------------------------------------------
-- 9. Seller / Store Staff Access vs Foreign Store Rejection
-- ----------------------------------------------------------------------------
-- Seller Store 1: can view Order 1 (store-hist-01 order)
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000e1', true);
select pg_temp.check(
  (public.order_details('10000000-0000-0000-0000-000000000001')#>>'{order,store_id}') = 'store-hist-01',
  'store 1 staff can view store 1 order details'
);

-- Seller Store 2: CANNOT view Order 1 (store-hist-01 order)
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000e2', true);
select pg_temp.check(
  (public.order_details('10000000-0000-0000-0000-000000000001')->>'order') is null,
  'store 2 staff denied read access to store 1 order'
);

-- ----------------------------------------------------------------------------
-- 10. Admin Oversight Access
-- ----------------------------------------------------------------------------
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000ad', true);
select pg_temp.check(
  (public.order_details('10000000-0000-0000-0000-000000000001')#>>'{order,order_reference}') = 'MY-20261110-ORD01' and
  (public.order_details('b0000000-0000-0000-0000-000000000001')#>>'{order,order_reference}') = 'MY-20261110-ORDB1',
  'admin can view orders across stores for dispute oversight'
);

reset role;
rollback;
