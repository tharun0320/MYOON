-- ============================================================================
-- MYOON Proposal 023 — customer_order_details LOCAL test suite
--
-- Runs on a disposable local container after: baseline migrations,
-- orders_stage3_v1 bundle (= Proposals 011–020) and 023. Everything below is
-- inside one transaction and rolled back. Synthetic fixtures only.
--
-- Verifies:
--  1. anon cannot execute; authenticated without a subject is rejected (42501).
--  2. Owner receives the identical payload to order_details.
--  3. Foreign, missing and null ids return {"order": null} (no oracle).
--  4. A user who is ALSO store staff sees only their own orders here, while
--     order_details keeps seller access (not weakened).
--  5. A user who is ALSO an admin sees only their own orders here, while
--     order_details keeps admin oversight (not weakened).
--  6. orders_list remains owner-only.
--  7. Function security properties and grants.
-- ============================================================================

\set ON_ERROR_STOP on
\o /dev/null
begin;

create function pg_temp.check(ok boolean, label text) returns void language plpgsql as $$
begin
  if ok is distinct from true then
    raise exception 'FAIL: %', label;
  end if;
  raise notice 'PASS: %', label;
end $$;

create function pg_temp.rejects(stmt text, expected_code text) returns boolean language plpgsql as $$
begin
  execute stmt;
  return false;
exception when others then
  if sqlstate <> expected_code then
    raise notice 'Rejected with unexpected sqlstate % (expected %): %', sqlstate, expected_code, sqlerrm;
    return false;
  end if;
  return true;
end $$;

-- ----------------------------------------------------------------------------
-- Synthetic fixtures (test.invalid identities, TEST ONLY names)
-- ----------------------------------------------------------------------------
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000c0a1', 'cod-customer-a@test.invalid'),
  ('00000000-0000-0000-0000-00000000c0b1', 'cod-customer-b@test.invalid'),
  ('00000000-0000-0000-0000-00000000c0e1', 'cod-staff-and-customer@test.invalid'),
  ('00000000-0000-0000-0000-00000000c0ad', 'cod-admin-and-customer@test.invalid'),
  ('00000000-0000-0000-0000-00000000c0e0', 'cod-empty@test.invalid');

insert into public.stores (id, name, status, location_verified, address) values
  ('store-cod-01', 'TEST ONLY Boutique One', 'approved', false, '1 Test Street, Chennai'),
  ('store-cod-02', 'TEST ONLY Boutique Two', 'approved', false, '2 Test Street, Chennai');

insert into public.products (id, name, is_active) values
  ('prod-test-023', 'TEST ONLY Kurta', true);

insert into public.store_staff (user_id, store_id, role, is_active) values
  ('00000000-0000-0000-0000-00000000c0e1', 'store-cod-01', 'owner', true);

insert into public.admin_users (user_id, role, is_active) values
  ('00000000-0000-0000-0000-00000000c0ad', 'super_admin', true);

insert into public.checkout_quotes (
  id, user_id, request_id, canonical_fingerprint, store_id, address_id,
  destination_postal_code, destination_state_code, seller_state_code, is_interstate,
  status, subtotal_paise, delivery_fee_paise, total_payable_paise, quote_payload, expires_at, superseded_at
)
select q.id, q.user_id, gen_random_uuid(), 'fp-' || q.id, q.store_id, gen_random_uuid(),
       '600018', '33', '33', false, 'READY', 100000, 10000, 110000, '{}'::jsonb,
       now() + interval '1 hour', now() - interval '1 day'
from (values
  ('c0000023-0000-0000-0000-0000000000a1'::uuid, '00000000-0000-0000-0000-00000000c0a1'::uuid, 'store-cod-01'),
  ('c0000023-0000-0000-0000-0000000000b1'::uuid, '00000000-0000-0000-0000-00000000c0b1'::uuid, 'store-cod-02'),
  ('c0000023-0000-0000-0000-0000000000e1'::uuid, '00000000-0000-0000-0000-00000000c0e1'::uuid, 'store-cod-02'),
  ('c0000023-0000-0000-0000-0000000000ad'::uuid, '00000000-0000-0000-0000-00000000c0ad'::uuid, 'store-cod-01')
) as q(id, user_id, store_id);

insert into public.orders (
  id, order_reference, user_id, store_id, quote_id, request_id, order_status, fulfillment_method,
  store_name, store_address, recipient_name, contact_mobile, address_line1, city, state, postal_code,
  currency, subtotal_paise, delivery_fee_paise, tax_paise, cgst_paise, sgst_paise, igst_paise,
  is_interstate, total_payable_paise, placed_at
)
select o.id, o.ref, o.user_id, o.store_id, o.quote_id, gen_random_uuid(), 'placed', 'home_delivery',
       o.store_name, '1 Test Street, Chennai', 'TEST ONLY Recipient', '9000000000', 'TEST ONLY line',
       'Chennai', 'Tamil Nadu', '600018',
       'INR', 100000, 10000, 5000, 2500, 2500, 0, false, 110000, now() - interval '1 day'
from (values
  ('d0000023-0000-0000-0000-0000000000a1'::uuid, 'MY-20261112-CODA1', '00000000-0000-0000-0000-00000000c0a1'::uuid, 'store-cod-01', 'c0000023-0000-0000-0000-0000000000a1'::uuid, 'TEST ONLY Boutique One'),
  ('d0000023-0000-0000-0000-0000000000b1'::uuid, 'MY-20261112-CODB1', '00000000-0000-0000-0000-00000000c0b1'::uuid, 'store-cod-02', 'c0000023-0000-0000-0000-0000000000b1'::uuid, 'TEST ONLY Boutique Two'),
  ('d0000023-0000-0000-0000-0000000000e1'::uuid, 'MY-20261112-CODE1', '00000000-0000-0000-0000-00000000c0e1'::uuid, 'store-cod-02', 'c0000023-0000-0000-0000-0000000000e1'::uuid, 'TEST ONLY Boutique Two'),
  ('d0000023-0000-0000-0000-0000000000ad'::uuid, 'MY-20261112-CODAD', '00000000-0000-0000-0000-00000000c0ad'::uuid, 'store-cod-01', 'c0000023-0000-0000-0000-0000000000ad'::uuid, 'TEST ONLY Boutique One')
) as o(id, ref, user_id, store_id, quote_id, store_name);

insert into public.order_items (order_id, product_id, offer_id, product_name, hsn_code, quantity, unit_price_paise, line_total_paise)
select id, 'prod-test-023', 'offer-test-023', 'TEST ONLY Kurta', '6204', 1, 100000, 100000
from public.orders where id::text like 'd0000023-%';

insert into public.order_payments (order_id, payment_method, payment_status, amount_paise)
select id, 'cash_on_delivery', 'pending_collection', 110000
from public.orders where id::text like 'd0000023-%';

insert into public.order_status_events (order_id, to_status, actor_type, actor_id, notes)
select id, 'placed', 'customer', user_id, 'TEST ONLY placed'
from public.orders where id::text like 'd0000023-%';

-- ----------------------------------------------------------------------------
-- 1. Anonymous and subject-less callers
-- ----------------------------------------------------------------------------
set local role anon;
select pg_temp.check(
  pg_temp.rejects($$select public.customer_order_details('d0000023-0000-0000-0000-0000000000a1')$$, '42501'),
  'anon cannot execute customer_order_details'
);
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', '', true);
select set_config('request.jwt.claims', '', true);
select pg_temp.check(
  pg_temp.rejects($$select public.customer_order_details('d0000023-0000-0000-0000-0000000000a1')$$, '42501'),
  'authenticated without a subject is rejected with 42501'
);
select pg_temp.check(
  pg_temp.rejects($$select orders_private.format_order(o) from public.orders o limit 1$$, '42501'),
  'authenticated still cannot call format_order directly'
);

-- ----------------------------------------------------------------------------
-- 2/3. Owner, foreign, missing, null
-- ----------------------------------------------------------------------------
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000c0a1', true);
select pg_temp.check(
  public.customer_order_details('d0000023-0000-0000-0000-0000000000a1')
    = public.order_details('d0000023-0000-0000-0000-0000000000a1'),
  'owner payload is identical to order_details'
);
select pg_temp.check(
  public.customer_order_details('d0000023-0000-0000-0000-0000000000a1') #>> '{order,order_reference}' = 'MY-20261112-CODA1',
  'owner receives own order'
);
select pg_temp.check(
  public.customer_order_details('d0000023-0000-0000-0000-0000000000b1') = '{"order": null}'::jsonb,
  'foreign customer order returns order null'
);
select pg_temp.check(
  public.customer_order_details('d0000023-0000-0000-0000-00000000ffff') = '{"order": null}'::jsonb,
  'non-existent order returns order null (same as foreign)'
);
select pg_temp.check(
  public.customer_order_details(null) = '{"order": null}'::jsonb,
  'null id returns order null'
);

-- ----------------------------------------------------------------------------
-- 4. Store staff who is also a customer
-- ----------------------------------------------------------------------------
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000c0e1', true);
select pg_temp.check(
  public.customer_order_details('d0000023-0000-0000-0000-0000000000a1') = '{"order": null}'::jsonb,
  'staff of store 1 cannot read a store-1 customer order via customer RPC'
);
select pg_temp.check(
  public.order_details('d0000023-0000-0000-0000-0000000000a1') #>> '{order,order_reference}' = 'MY-20261112-CODA1',
  'order_details still grants store staff access (seller authority unchanged)'
);
select pg_temp.check(
  public.customer_order_details('d0000023-0000-0000-0000-0000000000e1') #>> '{order,order_reference}' = 'MY-20261112-CODE1',
  'staff member still reads their own customer order'
);
select pg_temp.check(
  (public.orders_list(20, 0) #>> '{pagination,total_count}')::int = 1
    and public.orders_list(20, 0) #>> '{orders,0,id}' = 'd0000023-0000-0000-0000-0000000000e1',
  'orders_list is already owner-only for a staff member'
);

-- ----------------------------------------------------------------------------
-- 5. Admin who is also a customer
-- ----------------------------------------------------------------------------
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000c0ad', true);
select pg_temp.check(
  public.customer_order_details('d0000023-0000-0000-0000-0000000000b1') = '{"order": null}'::jsonb,
  'admin cannot read another customer order via customer RPC'
);
select pg_temp.check(
  public.order_details('d0000023-0000-0000-0000-0000000000b1') #>> '{order,order_reference}' = 'MY-20261112-CODB1',
  'order_details still grants admin oversight (admin authority unchanged)'
);
select pg_temp.check(
  public.customer_order_details('d0000023-0000-0000-0000-0000000000ad') #>> '{order,order_reference}' = 'MY-20261112-CODAD',
  'admin still reads their own customer order'
);

-- ----------------------------------------------------------------------------
-- 6. Empty customer
-- ----------------------------------------------------------------------------
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000c0e0', true);
select pg_temp.check(
  public.customer_order_details('d0000023-0000-0000-0000-0000000000a1') = '{"order": null}'::jsonb
    and (public.orders_list(20, 0) #>> '{pagination,total_count}')::int = 0,
  'customer with no orders sees nothing'
);
reset role;

-- ----------------------------------------------------------------------------
-- 7. Security properties and grants
-- ----------------------------------------------------------------------------
select pg_temp.check(
  (select prosecdef from pg_proc where oid = 'public.customer_order_details(uuid)'::regprocedure) = false
    and (select prosecdef from pg_proc where oid = 'orders_private.customer_order_details_owned(uuid)'::regprocedure) = true,
  'public wrapper is SECURITY INVOKER; private lookup is SECURITY DEFINER'
);
select pg_temp.check(
  (select provolatile from pg_proc where oid = 'public.customer_order_details(uuid)'::regprocedure) = 's'
    and (select provolatile from pg_proc where oid = 'orders_private.customer_order_details_owned(uuid)'::regprocedure) = 's',
  'both functions are STABLE (read-only)'
);
select pg_temp.check(
  (select proconfig from pg_proc where oid = 'public.customer_order_details(uuid)'::regprocedure) = array['search_path=""']
    and (select proconfig from pg_proc where oid = 'orders_private.customer_order_details_owned(uuid)'::regprocedure) = array['search_path=""'],
  'both functions pin an empty search_path'
);
select pg_temp.check(
  (select pg_get_userbyid(proowner) from pg_proc where oid = 'public.customer_order_details(uuid)'::regprocedure) = 'postgres'
    and (select pg_get_userbyid(proowner) from pg_proc where oid = 'orders_private.customer_order_details_owned(uuid)'::regprocedure) = 'postgres',
  'both functions are owned by postgres like the baseline'
);
select pg_temp.check(
  not has_function_privilege('anon', 'public.customer_order_details(uuid)', 'execute')
    and not has_function_privilege('anon', 'orders_private.customer_order_details_owned(uuid)', 'execute')
    and has_function_privilege('authenticated', 'public.customer_order_details(uuid)', 'execute')
    and not exists (
      select 1 from pg_proc p, aclexplode(p.proacl) a
      where p.oid in ('public.customer_order_details(uuid)'::regprocedure,
                      'orders_private.customer_order_details_owned(uuid)'::regprocedure)
        and a.grantee = 0
    ),
  'grants: authenticated only; no anon and no PUBLIC execute'
);

rollback;
