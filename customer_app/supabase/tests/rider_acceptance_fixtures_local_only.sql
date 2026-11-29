-- ============================================================================
-- Step 7B synthetic fixture setup, derived from the validated local Dispatch fixture.
--
-- Comprehensive test assertions for Proposal 015:
-- 1. Anonymous / unauthenticated access rejection.
-- 2. Rider presence update (authenticated verified partner).
-- 3. Unauthorized presence update rejection (customer / unverified rider).
-- 4. Presence validation (invalid latitude / longitude rejected with 22023).
-- 5. Delivery zone creation and spatial boundaries.
-- 6. Geographic distance & 3 km Wave 1 radius inclusion / exclusion.
-- 7. 6 km Wave 2 radius inclusion.
-- 8. Zone-edge behavior (rider outside active zone boundary excluded).
-- 9. Inactive zone exclusion (riders in inactive zones excluded).
-- 10. 5-nearest-driver ordering (closest riders chosen up to limit 5).
-- 11. Stale GPS exclusion (> 60 seconds old).
-- 12. Offline rider exclusion (is_online = false).
-- 13. Busy rider exclusion (currently assigned to active delivery).
-- 14. No eligible riders handled gracefully (NO_ELIGIBLE_RIDERS).
-- 15. Cross-rider offer isolation (Rider B cannot see Rider A's offers).
-- 16. Customer privacy: offers mask recipient phone and address line1/line2.
-- 17. Duplicate dispatch prevention (WAVE_ALREADY_ACTIVE idempotency).
-- 18. Cancelled / Delivered order dispatch rejection (40001).
-- 19. Premature dispatch rejection on non-ready orders (40001).
-- 20. Ready for delivery boundary: no automatic assignment created (assignments = 0).
-- 21. Order History & Details compatibility: delivery_partner remains null before acceptance.
-- ============================================================================

\set ON_ERROR_STOP on
begin;

do $$
declare
  -- Users
  v_cust_a uuid := 'a0000000-0000-0000-0000-000000000001';
  v_cust_b uuid := 'b0000000-0000-0000-0000-000000000002';
  v_seller_1 uuid := 'c0000000-0000-0000-0000-000000000001';

  -- Riders
  v_rider_1 uuid := 'd1000000-0000-0000-0000-000000000001'; -- 500m (T. Nagar Usman Rd)
  v_rider_2 uuid := 'd1000000-0000-0000-0000-000000000002'; -- 1.5km (Kodambakkam)
  v_rider_3 uuid := 'd1000000-0000-0000-0000-000000000003'; -- 2.2km (Nungambakkam)
  v_rider_4 uuid := 'd1000000-0000-0000-0000-000000000004'; -- 2.8km (Teynampet)
  v_rider_5 uuid := 'd1000000-0000-0000-0000-000000000005'; -- 2.9km (CIT Nagar)
  v_rider_6 uuid := 'd1000000-0000-0000-0000-000000000006'; -- 4.5km (Guindy -> Wave 2 only!)
  v_rider_stale uuid := 'd1000000-0000-0000-0000-000000000007'; -- 600m but stale GPS
  v_rider_offline uuid := 'd1000000-0000-0000-0000-000000000008'; -- 700m but offline
  v_rider_busy uuid := 'd1000000-0000-0000-0000-000000000009'; -- 800m but busy (assigned)
  v_rider_outzone uuid := 'd1000000-0000-0000-0000-000000000010'; -- 1.2km but outside zone polygon

  -- Stores & Zones
  v_store_1 text := '00000000-0000-0000-0000-000000000001';
  v_zone_central uuid := 'da000000-0000-0000-0000-000000000001';
  v_zone_inactive uuid := 'da000000-0000-0000-0000-000000000002';

  -- Orders
  v_ord_ready uuid := 'f1000001-0000-0000-0000-000000000001';
  v_ord_wave2 uuid := 'f1000001-0000-0000-0000-000000000002';
  v_ord_no_riders uuid := 'f1000001-0000-0000-0000-000000000003';
  v_ord_cancelled uuid := 'f1000001-0000-0000-0000-000000000004';
  v_ord_packing uuid := 'f1000001-0000-0000-0000-000000000005';
  v_ord_busy_test uuid := 'f1000001-0000-0000-0000-000000000006';

  -- Quotes
  v_q1 uuid := 'fa000000-0000-0000-0000-000000000001';
  v_q2 uuid := 'fa000000-0000-0000-0000-000000000002';
  v_q3 uuid := 'fa000000-0000-0000-0000-000000000003';
  v_q4 uuid := 'fa000000-0000-0000-0000-000000000004';
  v_q5 uuid := 'fa000000-0000-0000-0000-000000000005';
  v_q6 uuid := 'fa000000-0000-0000-0000-000000000006';

  -- Products & Offers
  v_prod_id text := '00000000-0000-0000-0000-000000000011';
  v_offer_id text := '00000000-0000-0000-0000-000000000001';

  v_res jsonb;
  v_count integer;
begin
  -- --------------------------------------------------------------------------
  -- 1. Setup Base Users & Profiles
  -- --------------------------------------------------------------------------
  insert into auth.users (id, email) values
    (v_cust_a, 'customer.a@example.com'),
    (v_cust_b, 'customer.b@example.com'),
    (v_seller_1, 'seller.1@example.com'),
    (v_rider_1, 'rider.1@example.com'),
    (v_rider_2, 'rider.2@example.com'),
    (v_rider_3, 'rider.3@example.com'),
    (v_rider_4, 'rider.4@example.com'),
    (v_rider_5, 'rider.5@example.com'),
    (v_rider_6, 'rider.6@example.com'),
    (v_rider_stale, 'rider.stale@example.com'),
    (v_rider_offline, 'rider.offline@example.com'),
    (v_rider_busy, 'rider.busy@example.com'),
    (v_rider_outzone, 'rider.outzone@example.com')
  on conflict (id) do nothing;

  insert into public.profiles (id, display_name) values
    (v_cust_a, 'Customer A'),
    (v_cust_b, 'Customer B'),
    (v_seller_1, 'Seller Store One'),
    (v_rider_1, 'Rider One (500m)'),
    (v_rider_2, 'Rider Two (1.5km)'),
    (v_rider_3, 'Rider Three (2.2km)'),
    (v_rider_4, 'Rider Four (2.8km)'),
    (v_rider_5, 'Rider Five (2.9km)'),
    (v_rider_6, 'Rider Six (4.5km)'),
    (v_rider_stale, 'Rider Stale'),
    (v_rider_offline, 'Rider Offline'),
    (v_rider_busy, 'Rider Busy'),
    (v_rider_outzone, 'Rider Out of Zone')
  on conflict (id) do nothing;

  -- Delivery Partners (Active & Verified)
  insert into public.delivery_partners (id, user_id, full_name, phone_number, vehicle_type, is_active, is_verified) values
    (gen_random_uuid(), v_rider_1, 'Rider One', '+919876543201', 'scooter', true, true),
    (gen_random_uuid(), v_rider_2, 'Rider Two', '+919876543202', 'motorcycle', true, true),
    (gen_random_uuid(), v_rider_3, 'Rider Three', '+919876543203', 'motorcycle', true, true),
    (gen_random_uuid(), v_rider_4, 'Rider Four', '+919876543204', 'electric_vehicle', true, true),
    (gen_random_uuid(), v_rider_5, 'Rider Five', '+919876543205', 'scooter', true, true),
    (gen_random_uuid(), v_rider_6, 'Rider Six', '+919876543206', 'motorcycle', true, true),
    (gen_random_uuid(), v_rider_stale, 'Rider Stale', '+919876543207', 'scooter', true, true),
    (gen_random_uuid(), v_rider_offline, 'Rider Offline', '+919876543208', 'motorcycle', true, true),
    (gen_random_uuid(), v_rider_busy, 'Rider Busy', '+919876543209', 'scooter', true, true),
    (gen_random_uuid(), v_rider_outzone, 'Rider Outzone', '+919876543210', 'motorcycle', true, true)
  on conflict (user_id) do update set is_active = true, is_verified = true;

  -- --------------------------------------------------------------------------
  -- 2. Store with Verified Location (Panagal Park, T. Nagar: 13.0405 N, 80.2337 E)
  -- --------------------------------------------------------------------------
  insert into public.stores (id, name, address, location, location_verified, status) values
    (v_store_1, 'T. Nagar Silks', '12 Panagal Park, T. Nagar, Chennai',
     extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0405), 4326)::extensions.geography,
     true, 'approved')
  on conflict (id) do update set
    location = extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0405), 4326)::extensions.geography,
    location_verified = true,
    status = 'approved';

  insert into public.store_staff (user_id, store_id, role, is_active) values
    (v_seller_1, v_store_1, 'manager', true)
  on conflict (user_id, store_id) do nothing;

  -- --------------------------------------------------------------------------
  -- 3. Delivery Zones with PostGIS Geography Polygon
  -- Central Zone covers T. Nagar and surrounding neighborhoods (lat 13.0350 to 13.0900)
  -- --------------------------------------------------------------------------
  insert into public.delivery_zones (id, zone_code, name, city, boundary, center, is_active)
  values (
    v_zone_central,
    'CHN_CENTRAL',
    'Chennai Central Zone',
    'Chennai',
    extensions.st_geogfromtext('POLYGON((80.2000 13.0350, 80.2800 13.0350, 80.2800 13.0900, 80.2000 13.0900, 80.2000 13.0350))'),
    extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0405), 4326)::extensions.geography,
    true
  ) on conflict (zone_code) do update set is_active = true;

  -- Inactive Zone
  insert into public.delivery_zones (id, zone_code, name, city, boundary, center, is_active)
  values (
    v_zone_inactive,
    'CHN_INACTIVE',
    'Chennai Inactive Zone',
    'Chennai',
    extensions.st_geogfromtext('POLYGON((80.1000 12.9000, 80.1800 12.9000, 80.1800 12.9800, 80.1000 12.9800, 80.1000 12.9000))'),
    extensions.st_setsrid(extensions.st_makepoint(80.1400, 12.9400), 4326)::extensions.geography,
    false
  ) on conflict (zone_code) do update set is_active = false;

  -- --------------------------------------------------------------------------
  -- 4. Rider Presence Fixtures (GPS Locations relative to Panagal Park: 13.0405, 80.2337)
  -- Riders 1 to 5 are strictly ordered by ascending distance along longitude 80.2337:
  -- --------------------------------------------------------------------------
  -- Rider 1: ~498m North (lat 13.0450)
  insert into public.rider_presence (user_id, location, is_online, last_seen_at)
  values (v_rider_1, extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0450), 4326)::extensions.geography, true, clock_timestamp())
  on conflict (user_id) do update set location = excluded.location, is_online = true, last_seen_at = clock_timestamp();

  -- Rider 2: ~1051m North (lat 13.0500)
  insert into public.rider_presence (user_id, location, is_online, last_seen_at)
  values (v_rider_2, extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0500), 4326)::extensions.geography, true, clock_timestamp())
  on conflict (user_id) do update set location = excluded.location, is_online = true, last_seen_at = clock_timestamp();

  -- Rider 3: ~1604m North (lat 13.0550)
  insert into public.rider_presence (user_id, location, is_online, last_seen_at)
  values (v_rider_3, extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0550), 4326)::extensions.geography, true, clock_timestamp())
  on conflict (user_id) do update set location = excluded.location, is_online = true, last_seen_at = clock_timestamp();

  -- Rider 4: ~2157m North (lat 13.0600)
  insert into public.rider_presence (user_id, location, is_online, last_seen_at)
  values (v_rider_4, extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0600), 4326)::extensions.geography, true, clock_timestamp())
  on conflict (user_id) do update set location = excluded.location, is_online = true, last_seen_at = clock_timestamp();

  -- Rider 5: ~2710m North (lat 13.0650)
  insert into public.rider_presence (user_id, location, is_online, last_seen_at)
  values (v_rider_5, extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0650), 4326)::extensions.geography, true, clock_timestamp())
  on conflict (user_id) do update set location = excluded.location, is_online = true, last_seen_at = clock_timestamp();

  -- Rider 6: ~4370m North (lat 13.0800) -> Inside Central Zone polygon, Outside 3km Wave 1; Inside 6km Wave 2!
  insert into public.rider_presence (user_id, location, is_online, last_seen_at)
  values (v_rider_6, extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0800), 4326)::extensions.geography, true, clock_timestamp())
  on conflict (user_id) do update set location = excluded.location, is_online = true, last_seen_at = clock_timestamp();

  -- Rider Stale: ~276m North (lat 13.0430) but last_seen_at = now() - 120 seconds (> 60s threshold)
  insert into public.rider_presence (user_id, location, is_online, last_seen_at)
  values (v_rider_stale, extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0430), 4326)::extensions.geography, true, clock_timestamp() - interval '120 seconds')
  on conflict (user_id) do update set location = excluded.location, is_online = true, last_seen_at = clock_timestamp() - interval '120 seconds';

  -- Rider Offline: ~276m North (lat 13.0430) but is_online = false
  insert into public.rider_presence (user_id, location, is_online, last_seen_at)
  values (v_rider_offline, extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0430), 4326)::extensions.geography, false, clock_timestamp())
  on conflict (user_id) do update set location = excluded.location, is_online = false, last_seen_at = clock_timestamp();

  -- Rider Busy: ~276m North (lat 13.0430), but has an active assigned delivery on v_ord_busy_test
  insert into public.rider_presence (user_id, location, is_online, last_seen_at)
  values (v_rider_busy, extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0430), 4326)::extensions.geography, true, clock_timestamp())
  on conflict (user_id) do update set location = excluded.location, is_online = true, last_seen_at = clock_timestamp();

  -- Rider Out-of-Zone: ~1160m South of store (lat 13.0300 < zone boundary 13.0350) -> Within 3km radius but outside zone polygon
  insert into public.rider_presence (user_id, location, is_online, last_seen_at)
  values (v_rider_outzone, extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0300), 4326)::extensions.geography, true, clock_timestamp())
  on conflict (user_id) do update set location = excluded.location, is_online = true, last_seen_at = clock_timestamp();

  -- --------------------------------------------------------------------------
  -- 5. Seed Test Orders & Quotes
  -- --------------------------------------------------------------------------
  insert into public.customer_addresses (id, user_id, recipient_name, contact_mobile, line1, city, state, postal_code) values
    ('a1111111-0000-0000-0000-000000000001', v_cust_a, 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017')
  on conflict (id) do nothing;

  insert into public.checkout_quotes (id, user_id, request_id, canonical_fingerprint, store_id, address_id, destination_postal_code, destination_state_code, seller_state_code, is_interstate, status, subtotal_paise, delivery_fee_paise, total_payable_paise, quote_payload, expires_at, superseded_at)
  values
    (v_q1, v_cust_a, gen_random_uuid(), 'fp1', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q2, v_cust_a, gen_random_uuid(), 'fp2', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q3, v_cust_b, gen_random_uuid(), 'fp3', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q4, v_cust_b, gen_random_uuid(), 'fp4', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q5, v_cust_b, gen_random_uuid(), 'fp5', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q6, v_cust_b, gen_random_uuid(), 'fp6', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h')
  on conflict (id) do nothing;

  insert into public.orders (
    id, order_reference, user_id, store_id, quote_id, request_id,
    order_status, fulfillment_method, store_name, store_address,
    recipient_name, contact_mobile, address_line1, city, state, postal_code,
    subtotal_paise, delivery_fee_paise, tax_paise, total_payable_paise,
    stock_allocated, stock_restored, is_interstate
  ) values
    (v_ord_ready, 'MY-20261110-DIS01', v_cust_a, v_store_1, v_q1, gen_random_uuid(), 'ready_for_delivery', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false),
    (v_ord_wave2, 'MY-20261110-DIS02', v_cust_a, v_store_1, v_q2, gen_random_uuid(), 'ready_for_delivery', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false),
    (v_ord_no_riders, 'MY-20261110-DIS03', v_cust_b, v_store_1, v_q3, gen_random_uuid(), 'ready_for_delivery', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false),
    (v_ord_cancelled, 'MY-20261110-DIS04', v_cust_b, v_store_1, v_q4, gen_random_uuid(), 'cancelled', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, true, false),
    (v_ord_packing, 'MY-20261110-DIS05', v_cust_b, v_store_1, v_q5, gen_random_uuid(), 'packing', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false),
    (v_ord_busy_test, 'MY-20261110-DIS06', v_cust_b, v_store_1, v_q6, gen_random_uuid(), 'ready_for_delivery', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false)
  on conflict (id) do nothing;

  -- Assign v_rider_busy to v_ord_busy_test to simulate busy status
  insert into public.delivery_assignments (order_id, partner_id, status)
  values (v_ord_busy_test, v_rider_busy, 'assigned')
  on conflict do nothing;

  -- --------------------------------------------------------------------------

  insert into public.products(id,name) values(v_prod_id,'SYNTHETIC local dispatch product') on conflict(id) do nothing;
  insert into public.product_offers(id,store_id,product_id,price_paise,in_stock,stock_quantity)
    values(v_offer_id,v_store_1,v_prod_id,200000,true,10) on conflict(id) do nothing;
  insert into public.order_payments(order_id,payment_method,payment_status,amount_paise)
    values(v_ord_ready,'cash_on_delivery','pending_collection',205000) on conflict(order_id) do nothing;
  insert into public.order_items(order_id,product_id,offer_id,product_name,hsn_code,quantity,unit_price_paise,line_total_paise)
    select v_ord_ready,v_prod_id,v_offer_id,'SYNTHETIC local dispatch item','5007',1,200000,200000
    where not exists(select 1 from public.order_items where order_id=v_ord_ready);
  insert into public.order_status_events(order_id,from_status,to_status,actor_type,notes)
    select v_ord_ready,'packing','ready_for_delivery','system','Synthetic local fixture, not a real order'
    where not exists(select 1 from public.order_status_events where order_id=v_ord_ready);
end $$;
commit;

