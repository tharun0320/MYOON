-- ============================================================================
-- MYOON Orders Stage 3: Orders Foundation Test Suite (Local Only)
-- 
-- Verifies:
-- 1. Table constraints and check expressions.
-- 2. Database-enforced uniqueness of active delivery assignments.
-- 3. Immutability and tamper-prevention triggers (orders, items, audit events).
-- 4. RLS isolation: Customer A vs Customer B.
-- 5. Store seller isolation: Store A staff vs Store B staff.
-- 6. Delivery partner authorization: active & verified vs unverified.
-- 7. Partner contact visibility and immediate revocation.
-- 8. Cancellation request uniqueness and review status.
-- 9. Numeric stock tracking on product_offers.
-- ============================================================================

\set ON_ERROR_STOP on
\o /dev/null
begin;

-- ----------------------------------------------------------------------------
-- Test harness helpers
-- ----------------------------------------------------------------------------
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

-- Test Users
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000a1', 'customer-a@test.invalid'),
  ('00000000-0000-0000-0000-0000000000b1', 'customer-b@test.invalid'),
  ('00000000-0000-0000-0000-0000000000e1', 'seller-store1@test.invalid'),
  ('00000000-0000-0000-0000-0000000000e2', 'seller-store2@test.invalid'),
  ('00000000-0000-0000-0000-0000000000c1', 'rider-active@test.invalid'),
  ('00000000-0000-0000-0000-0000000000c2', 'rider-unverified@test.invalid'),
  ('00000000-0000-0000-0000-0000000000ad', 'admin@test.invalid')
on conflict (id) do nothing;

-- Profiles
insert into public.profiles (id, display_name) values
  ('00000000-0000-0000-0000-0000000000a1', 'Customer A'),
  ('00000000-0000-0000-0000-0000000000b1', 'Customer B'),
  ('00000000-0000-0000-0000-0000000000e1', 'Seller Store 1'),
  ('00000000-0000-0000-0000-0000000000e2', 'Seller Store 2'),
  ('00000000-0000-0000-0000-0000000000c1', 'Rider Active'),
  ('00000000-0000-0000-0000-0000000000c2', 'Rider Unverified'),
  ('00000000-0000-0000-0000-0000000000ad', 'MYOON Admin')
on conflict (id) do nothing;

-- Stores
insert into public.stores (id, name, status, location_verified) values
  ('test-store-01', 'Store One Boutique', 'approved', false),
  ('test-store-02', 'Store Two Boutique', 'approved', false)
on conflict (id) do nothing;

-- Products & Offers
insert into public.products (id, name, is_active) values
  ('prod-01', 'Silk Kurta', true),
  ('prod-02', 'Cotton Shirt', true)
on conflict (id) do nothing;

insert into public.product_offers (id, product_id, store_id, price_paise, in_stock, stock_quantity) values
  ('offer-01', 'prod-01', 'test-store-01', 150000, true, 10),
  ('offer-02', 'prod-02', 'test-store-02', 200000, true, 5)
on conflict (id) do update set stock_quantity = excluded.stock_quantity;

-- Staff memberships
insert into public.store_staff (user_id, store_id, role, is_active) values
  ('00000000-0000-0000-0000-0000000000e1', 'test-store-01', 'owner', true),
  ('00000000-0000-0000-0000-0000000000e2', 'test-store-02', 'manager', true)
on conflict (user_id, store_id) do nothing;

-- Delivery partners
insert into public.delivery_partners (user_id, full_name, phone_number, is_active, is_verified) values
  ('00000000-0000-0000-0000-0000000000c1', 'Active Rider Ramesh', '+919876543210', true, true),
  ('00000000-0000-0000-0000-0000000000c2', 'Unverified Rider Suresh', '+919876543211', true, false)
on conflict (user_id) do nothing;

-- Admin user
insert into public.admin_users (user_id, role, is_active) values
  ('00000000-0000-0000-0000-0000000000ad', 'super_admin', true)
on conflict (user_id) do nothing;

-- Synthetic Quote for Customer A
insert into public.checkout_quotes (
  id, user_id, request_id, canonical_fingerprint, store_id, address_id,
  destination_postal_code, destination_state_code, seller_state_code, is_interstate,
  status, subtotal_paise, delivery_fee_paise, total_payable_paise,
  quote_payload, expires_at
) values (
  '11111111-1111-1111-1111-111111111111',
  '00000000-0000-0000-0000-0000000000a1',
  '22222222-2222-2222-2222-222222222222',
  'test-fingerprint',
  'test-store-01',
  '33333333-3333-3333-3333-333333333333',
  '600018', '33', '33', false,
  'READY', 150000, 10000, 160000,
  '{}'::jsonb, clock_timestamp() + interval '1 hour'
) on conflict (id) do nothing;

-- Synthetic Order for Customer A
insert into public.orders (
  id, order_reference, user_id, store_id, quote_id, request_id,
  order_status, fulfillment_method,
  store_name, store_address,
  recipient_name, contact_mobile, address_line1, city, state, postal_code,
  currency, subtotal_paise, delivery_fee_paise, tax_paise,
  cgst_paise, sgst_paise, igst_paise, is_interstate, total_payable_paise
) values (
  '44444444-4444-4444-4444-444444444444',
  'MY-20261110-A1B2C3',
  '00000000-0000-0000-0000-0000000000a1',
  'test-store-01',
  '11111111-1111-1111-1111-111111111111',
  '55555555-5555-5555-5555-555555555555',
  'placed', 'home_delivery',
  'Store One Boutique', '123 Boutique Street, Chennai',
  'Customer A', '9876543210', '12 Test Road', 'Chennai', 'Tamil Nadu', '600018',
  'INR', 150000, 10000, 7500,
  3750, 3750, 0, false, 160000
);

-- Synthetic Order Items
insert into public.order_items (
  order_id, product_id, offer_id, product_name, variant_size, variant_color,
  hsn_code, quantity, unit_price_paise, line_total_paise, tax_paise, cgst_paise, sgst_paise
) values (
  '44444444-4444-4444-4444-444444444444',
  'prod-01', 'offer-01', 'Silk Kurta', 'M', 'Navy Blue',
  '6204', 1, 150000, 150000, 7500, 3750, 3750
);

-- Synthetic Initial Status Event
insert into public.order_status_events (
  order_id, from_status, to_status, actor_type, actor_id, notes
) values (
  '44444444-4444-4444-4444-444444444444',
  null, 'placed', 'customer', '00000000-0000-0000-0000-0000000000a1', 'Order placed successfully'
);

-- Synthetic Initial Payment
insert into public.order_payments (
  order_id, payment_method, payment_status, amount_paise
) values (
  '44444444-4444-4444-4444-444444444444',
  'cash_on_delivery', 'pending_collection', 160000
);

-- ----------------------------------------------------------------------------
-- 1. Table Constraints Verification
-- ----------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.rejects($q$
    insert into public.orders (
      order_reference, user_id, store_id, quote_id, request_id, order_status,
      store_name, store_address, recipient_name, contact_mobile, address_line1,
      city, state, postal_code, subtotal_paise, total_payable_paise, is_interstate
    ) values (
      'MY-20261110-ERR1', '00000000-0000-0000-0000-0000000000a1', 'test-store-01',
      gen_random_uuid(), gen_random_uuid(), 'shipped',
      'Store', 'Addr', 'Name', '9876543210', 'Line1', 'City', 'State', '600018',
      1000, 1000, false
    )
  $q$, '23514'),
  'shipped status rejected from order_status check'
);

select pg_temp.check(
  pg_temp.rejects($q$
    insert into public.orders (
      order_reference, user_id, store_id, quote_id, request_id, order_status,
      store_name, store_address, recipient_name, contact_mobile, address_line1,
      city, state, postal_code, subtotal_paise, total_payable_paise, is_interstate,
      currency
    ) values (
      'MY-20261110-ERR2', '00000000-0000-0000-0000-0000000000a1', 'test-store-01',
      gen_random_uuid(), gen_random_uuid(), 'placed',
      'Store', 'Addr', 'Name', '9876543210', 'Line1', 'City', 'State', '600018',
      1000, 1000, false, 'USD'
    )
  $q$, '23514'),
  'non-INR currency rejected from orders check'
);

select pg_temp.check(
  pg_temp.rejects($q$
    insert into public.order_items (
      order_id, product_id, offer_id, product_name, hsn_code, quantity, unit_price_paise, line_total_paise
    ) values (
      '44444444-4444-4444-4444-444444444444', 'prod-01', 'offer-01', 'Item', 'INVALID_HSN', 1, 1000, 1000
    )
  $q$, '23514'),
  'malformed HSN code rejected from order_items check'
);

select pg_temp.check(
  pg_temp.rejects($q$
    insert into public.order_items (
      order_id, product_id, offer_id, product_name, hsn_code, quantity, unit_price_paise, line_total_paise
    ) values (
      '44444444-4444-4444-4444-444444444444', 'prod-01', 'offer-01', 'Item', '6204', 0, 1000, 1000
    )
  $q$, '23514'),
  'zero quantity rejected from order_items check'
);

-- Numeric stock quantity on variantless product_offers
select pg_temp.check(
  pg_temp.rejects($q$
    update public.product_offers set stock_quantity = -1 where id = 'offer-01'
  $q$, '23514'),
  'negative stock quantity rejected on product_offers'
);

-- ----------------------------------------------------------------------------
-- 2. Delivery Assignment Partial Unique Index
-- ----------------------------------------------------------------------------
-- Broadcast assignment for Order A
insert into public.delivery_assignments (
  id, order_id, status
) values (
  '66666666-6666-6666-6666-666666666666',
  '44444444-4444-4444-4444-444444444444',
  'broadcast'
);

select pg_temp.check(
  pg_temp.rejects($q$
    insert into public.delivery_assignments (
      order_id, status
    ) values (
      '44444444-4444-4444-4444-444444444444',
      'broadcast'
    )
  $q$, '23505'),
  'duplicate active broadcast assignment rejected by partial unique index'
);

select pg_temp.check(
  pg_temp.rejects($q$
    insert into public.delivery_assignments (
      order_id, partner_id, status
    ) values (
      '44444444-4444-4444-4444-444444444444',
      '00000000-0000-0000-0000-0000000000c1',
      'assigned'
    )
  $q$, '23505'),
  'competing assigned delivery rejected while broadcast is active'
);

-- ----------------------------------------------------------------------------
-- 3. Immutability & Tamper Prevention Triggers
-- ----------------------------------------------------------------------------
-- Orders cannot be deleted
select pg_temp.check(
  pg_temp.rejects($q$
    delete from public.orders where id = '44444444-4444-4444-4444-444444444444'
  $q$, '42501'),
  'hard delete on orders rejected by trigger'
);

-- Financial snapshot on orders cannot be modified
select pg_temp.check(
  pg_temp.rejects($q$
    update public.orders set total_payable_paise = 999999 where id = '44444444-4444-4444-4444-444444444444'
  $q$, '42501'),
  'tampering total_payable_paise rejected by trigger'
);

select pg_temp.check(
  pg_temp.rejects($q$
    update public.orders set recipient_name = 'Hacker' where id = '44444444-4444-4444-4444-444444444444'
  $q$, '42501'),
  'tampering delivery address snapshot rejected by trigger'
);

-- Order items are completely immutable
select pg_temp.check(
  pg_temp.rejects($q$
    update public.order_items set unit_price_paise = 1 where order_id = '44444444-4444-4444-4444-444444444444'
  $q$, '42501'),
  'updating order items rejected by trigger'
);

select pg_temp.check(
  pg_temp.rejects($q$
    delete from public.order_items where order_id = '44444444-4444-4444-4444-444444444444'
  $q$, '42501'),
  'deleting order items rejected by trigger'
);

-- Order status events are append-only
select pg_temp.check(
  pg_temp.rejects($q$
    update public.order_status_events set notes = 'tampered' where order_id = '44444444-4444-4444-4444-444444444444'
  $q$, '42501'),
  'updating status events rejected by trigger'
);

select pg_temp.check(
  pg_temp.rejects($q$
    delete from public.order_status_events where order_id = '44444444-4444-4444-4444-444444444444'
  $q$, '42501'),
  'deleting status events rejected by trigger'
);

-- ----------------------------------------------------------------------------
-- 4. RLS: Customer A vs Customer B Isolation
-- ----------------------------------------------------------------------------
set local role authenticated;

-- Customer A
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000a1', true);
select pg_temp.check((select count(*) from public.orders) = 1, 'customer A sees own order');
select pg_temp.check((select count(*) from public.order_items) = 1, 'customer A sees own order items');
select pg_temp.check((select count(*) from public.order_payments) = 1, 'customer A sees own payment');

-- Direct DML by customer rejected by table privilege
select pg_temp.check(
  pg_temp.rejects($q$
    insert into public.orders (order_reference, user_id, store_id, quote_id, request_id, store_name, store_address, recipient_name, contact_mobile, address_line1, city, state, postal_code, subtotal_paise, total_payable_paise, is_interstate)
    values ('MY-20261110-DML1', '00000000-0000-0000-0000-0000000000a1', 'test-store-01', gen_random_uuid(), gen_random_uuid(), 'Store', 'Addr', 'Name', '9876543210', 'Line1', 'City', 'State', '600018', 100, 100, false)
  $q$, '42501'),
  'direct insert by authenticated customer rejected'
);

-- Customer B
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000b1', true);
select pg_temp.check((select count(*) from public.orders) = 0, 'customer B cannot see customer A order');
select pg_temp.check((select count(*) from public.order_items) = 0, 'customer B cannot see customer A items');
select pg_temp.check((select count(*) from public.order_payments) = 0, 'customer B cannot see customer A payment');

-- ----------------------------------------------------------------------------
-- 5. RLS: Store Staff Isolation
-- ----------------------------------------------------------------------------
-- Seller 1 (Store 1 staff)
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000e1', true);
select pg_temp.check((select count(*) from public.orders where store_id = 'test-store-01') = 1, 'store 1 staff sees store 1 order');

-- Seller 2 (Store 2 staff)
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000e2', true);
select pg_temp.check((select count(*) from public.orders where store_id = 'test-store-01') = 0, 'store 2 staff cannot see store 1 order');

-- ----------------------------------------------------------------------------
-- 6. RLS: Delivery Partner Discovery & Assignment
-- ----------------------------------------------------------------------------
-- Unverified rider: cannot see broadcast assignments
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000c2', true);
select pg_temp.check((select count(*) from public.delivery_assignments) = 0, 'unverified rider cannot see broadcast assignments');

-- Active verified rider: CAN see broadcast assignments
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000c1', true);
select pg_temp.check((select count(*) from public.delivery_assignments where status = 'broadcast') = 1, 'active verified rider sees broadcast assignment');

-- ----------------------------------------------------------------------------
-- 7. Partner Contact Visibility & Immediate Revocation
-- ----------------------------------------------------------------------------
reset role;

-- While status is 'placed', customer cannot see rider contact even if partner is assigned
update public.delivery_assignments
set partner_id = '00000000-0000-0000-0000-0000000000c1',
    status = 'assigned',
    assigned_at = clock_timestamp()
where id = '66666666-6666-6666-6666-666666666666';

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000a1', true);
select pg_temp.check(
  (select count(*) from public.delivery_partners where user_id = '00000000-0000-0000-0000-0000000000c1') = 0,
  'customer cannot see partner phone when order is in placed status'
);

-- Advance order to ready_for_delivery
reset role;
update public.orders set order_status = 'ready_for_delivery' where id = '44444444-4444-4444-4444-444444444444';

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000a1', true);
select pg_temp.check(
  (select phone_number from public.delivery_partners where user_id = '00000000-0000-0000-0000-0000000000c1') = '+919876543210',
  'customer CAN see partner phone when order is assigned and ready_for_delivery'
);

-- Revoke assignment
reset role;
update public.delivery_assignments
set status = 'revoked',
    revoked_at = clock_timestamp(),
    revocation_reason = 'Vehicle breakdown'
where id = '66666666-6666-6666-6666-666666666666';

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000a1', true);
select pg_temp.check(
  (select count(*) from public.delivery_partners where user_id = '00000000-0000-0000-0000-0000000000c1') = 0,
  'contact access revoked immediately when assignment status is revoked'
);

-- ----------------------------------------------------------------------------
-- 8. Cancellation Request Uniqueness
-- ----------------------------------------------------------------------------
reset role;

insert into public.order_cancellation_requests (
  order_id, user_id, reason, status
) values (
  '44444444-4444-4444-4444-444444444444',
  '00000000-0000-0000-0000-0000000000a1',
  'Need to change size',
  'pending'
);

select pg_temp.check(
  pg_temp.rejects($q$
    insert into public.order_cancellation_requests (
      order_id, user_id, reason, status
    ) values (
      '44444444-4444-4444-4444-444444444444',
      '00000000-0000-0000-0000-0000000000a1',
      'Second request',
      'pending'
    )
  $q$, '23505'),
  'duplicate pending cancellation request rejected by unique partial index'
);

-- ----------------------------------------------------------------------------
-- 9. Admin Access
-- ----------------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000ad', true);
select pg_temp.check((select count(*) from public.orders) = 1, 'admin can view orders for oversight');
select pg_temp.check((select count(*) from public.delivery_assignments) = 1, 'admin can view delivery assignments');
select pg_temp.check((select count(*) from public.order_cancellation_requests) = 1, 'admin can view cancellation requests');

reset role;
rollback;
