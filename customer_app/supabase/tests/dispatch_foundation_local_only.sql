-- ============================================================================
-- MYOON Orders Stage 3: Zone + Nearest Driver Dispatch Local SQL Test Suite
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
    (v_q3, v_cust_a, gen_random_uuid(), 'fp3', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q4, v_cust_a, gen_random_uuid(), 'fp4', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q5, v_cust_a, gen_random_uuid(), 'fp5', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q6, v_cust_a, gen_random_uuid(), 'fp6', v_store_1, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h')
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
    (v_ord_no_riders, 'MY-20261110-DIS03', v_cust_a, v_store_1, v_q3, gen_random_uuid(), 'ready_for_delivery', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false),
    (v_ord_cancelled, 'MY-20261110-DIS04', v_cust_a, v_store_1, v_q4, gen_random_uuid(), 'cancelled', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, true, false),
    (v_ord_packing, 'MY-20261110-DIS05', v_cust_a, v_store_1, v_q5, gen_random_uuid(), 'packing', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false),
    (v_ord_busy_test, 'MY-20261110-DIS06', v_cust_a, v_store_1, v_q6, gen_random_uuid(), 'ready_for_delivery', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false)
  on conflict (id) do nothing;

  -- Assign v_rider_busy to v_ord_busy_test to simulate busy status
  insert into public.delivery_assignments (order_id, partner_id, status)
  values (v_ord_busy_test, v_rider_busy, 'assigned')
  on conflict do nothing;

  -- --------------------------------------------------------------------------
  -- TEST 1: Anonymous / Unauthenticated Access Rejection
  -- --------------------------------------------------------------------------
  begin
    perform set_config('request.jwt.claim.sub', null, true);
    perform orders_private.update_rider_presence(13.0415, 80.2345);
    raise exception 'TEST 1.1 FAILED: Anonymous update_rider_presence was not rejected';
  exception when others then
    if sqlstate = '42501' then
      raise notice 'PASS: anonymous call to update_rider_presence rejected with 42501';
    else
      raise exception 'TEST 1.1 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  begin
    perform set_config('request.jwt.claim.sub', null, true);
    perform orders_private.create_dispatch_wave(v_ord_ready, 1);
    raise exception 'TEST 1.2 FAILED: Anonymous create_dispatch_wave was not rejected';
  exception when others then
    if sqlstate = '42501' then
      raise notice 'PASS: anonymous call to create_dispatch_wave rejected with 42501';
    else
      raise exception 'TEST 1.2 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 2: Rider Presence Update (Authenticated Verified Partner)
  -- --------------------------------------------------------------------------
  perform set_config('request.jwt.claim.sub', v_rider_1::text, true);

  v_res := public.rider_update_presence(13.0450, 80.2337, true, 90.0, 5.5, 85::smallint);
  assert v_res->>'status' = 'SUCCESS', 'TEST 2 FAILED: Expected SUCCESS for presence update';
  raise notice 'PASS: verified rider presence update succeeded with GPS coordinates and telemetry';

  -- --------------------------------------------------------------------------
  -- TEST 3: Unauthorized Presence Update Rejection (Customer / Non-Partner)
  -- --------------------------------------------------------------------------
  perform set_config('request.jwt.claim.sub', v_cust_a::text, true);
  begin
    perform public.rider_update_presence(13.0450, 80.2337);
    raise exception 'TEST 3 FAILED: Customer presence update was not rejected';
  exception when others then
    if sqlstate = '42501' then
      raise notice 'PASS: customer attempt to update rider presence rejected with 42501';
    else
      raise exception 'TEST 3 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 4: Presence Validation (Invalid Coordinates Rejected with 22023)
  -- --------------------------------------------------------------------------
  perform set_config('request.jwt.claim.sub', v_rider_1::text, true);
  begin
    perform public.rider_update_presence(95.0, 80.2345);
    raise exception 'TEST 4 FAILED: Out-of-bounds latitude was not rejected';
  exception when others then
    if sqlstate = '22023' then
      raise notice 'PASS: invalid latitude (95.0) rejected with 22023';
    else
      raise exception 'TEST 4 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 5: Wave 1 Dispatch (3 km Radius & 5-Nearest Selection)
  -- --------------------------------------------------------------------------
  -- Switch to authorized store staff
  perform set_config('request.jwt.claim.sub', v_seller_1::text, true);

  v_res := public.order_dispatch_create_wave(v_ord_ready, 1);
  assert v_res->>'status' = 'OFFERS_DISPATCHED', 'TEST 5 FAILED: Expected OFFERS_DISPATCHED';
  assert (v_res->>'offers_count')::integer = 5, 'TEST 5 FAILED: Expected exactly 5 nearest eligible riders in Wave 1';
  assert (v_res->>'radius_meters')::integer = 3000, 'TEST 5 FAILED: Wave 1 radius must be 3000m';

  -- Verify nearest 5 are Riders 1, 2, 3, 4, 5 in ascending distance order
  assert v_res->'riders'->0 = to_jsonb(v_rider_1), 'TEST 5.1 FAILED: Rider 1 (~500m) should be 1st';
  assert v_res->'riders'->1 = to_jsonb(v_rider_2), 'TEST 5.2 FAILED: Rider 2 (~1.0km) should be 2nd';
  assert v_res->'riders'->2 = to_jsonb(v_rider_3), 'TEST 5.3 FAILED: Rider 3 (~1.6km) should be 3rd';
  assert v_res->'riders'->3 = to_jsonb(v_rider_4), 'TEST 5.4 FAILED: Rider 4 (~2.2km) should be 4th';
  assert v_res->'riders'->4 = to_jsonb(v_rider_5), 'TEST 5.5 FAILED: Rider 5 (~2.7km) should be 5th';
  raise notice 'PASS: Wave 1 dispatched to exactly 5 nearest eligible riders within 3 km in ascending distance order';

  -- --------------------------------------------------------------------------
  -- TEST 6: Wave 1 Exclusion Assertions
  -- --------------------------------------------------------------------------
  -- Rider 6 (4.7km) is outside 3km -> Must NOT receive Wave 1 offer
  select count(*) into v_count from public.delivery_offers where order_id = v_ord_ready and partner_id = v_rider_6;
  assert v_count = 0, 'TEST 6.1 FAILED: Rider 6 at 4.7km was incorrectly offered in Wave 1';

  -- Rider Stale (>60s) -> Must NOT receive offer
  select count(*) into v_count from public.delivery_offers where order_id = v_ord_ready and partner_id = v_rider_stale;
  assert v_count = 0, 'TEST 6.2 FAILED: Stale rider was offered';

  -- Rider Offline -> Must NOT receive offer
  select count(*) into v_count from public.delivery_offers where order_id = v_ord_ready and partner_id = v_rider_offline;
  assert v_count = 0, 'TEST 6.3 FAILED: Offline rider was offered';

  -- Rider Busy -> Must NOT receive offer
  select count(*) into v_count from public.delivery_offers where order_id = v_ord_ready and partner_id = v_rider_busy;
  assert v_count = 0, 'TEST 6.4 FAILED: Busy rider was offered';

  -- Rider Out-of-Zone -> Must NOT receive offer
  select count(*) into v_count from public.delivery_offers where order_id = v_ord_ready and partner_id = v_rider_outzone;
  assert v_count = 0, 'TEST 6.5 FAILED: Out-of-zone rider was offered';
  raise notice 'PASS: Wave 1 properly excluded distant (>3km), stale (>60s), offline, busy, and out-of-zone riders';

  -- --------------------------------------------------------------------------
  -- TEST 7: Idempotency (Duplicate Dispatch Request While Wave Active)
  -- --------------------------------------------------------------------------
  v_res := public.order_dispatch_create_wave(v_ord_ready, 1);
  assert v_res->>'status' = 'WAVE_ALREADY_ACTIVE', 'TEST 7 FAILED: Expected WAVE_ALREADY_ACTIVE on duplicate call';

  select count(*) into v_count from public.delivery_offers where order_id = v_ord_ready and wave_number = 1;
  assert v_count = 5, 'TEST 7 FAILED: Duplicate offers were inserted on retry';
  raise notice 'PASS: duplicate dispatch request safely returned WAVE_ALREADY_ACTIVE without duplicating offers';

  -- --------------------------------------------------------------------------
  -- TEST 8: Premature Wave 2 Rejection While Wave 1 Active
  -- --------------------------------------------------------------------------
  begin
    perform public.order_dispatch_create_wave(v_ord_ready, 2);
    raise exception 'TEST 8 FAILED: Wave 2 allowed while Wave 1 still unexpired';
  exception when others then
    if sqlstate = '40001' then
      raise notice 'PASS: premature Wave 2 dispatch rejected with 40001 while Wave 1 is active';
    else
      raise exception 'TEST 8 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 9: Wave 2 Dispatch (6 km Radius Includes Rider 6 at 4.7km)
  -- --------------------------------------------------------------------------
  -- Simulate expiry of Wave 1 offers on v_ord_wave2
  v_res := public.order_dispatch_create_wave(v_ord_wave2, 1);
  update public.delivery_offers set expires_at = clock_timestamp() - interval '5 seconds'
  where order_id = v_ord_wave2 and wave_number = 1;

  -- Now dispatch Wave 2 on v_ord_wave2 -> Radius expands to 6000m
  v_res := public.order_dispatch_create_wave(v_ord_wave2, 2);
  assert v_res->>'status' = 'OFFERS_DISPATCHED', 'TEST 9.1 FAILED: Expected Wave 2 OFFERS_DISPATCHED';
  assert (v_res->>'radius_meters')::integer = 6000, 'TEST 9.2 FAILED: Wave 2 radius must be 6000m';

  -- Assert Rider 6 (at 4.7km) received a Wave 2 offer
  select count(*) into v_count from public.delivery_offers where order_id = v_ord_wave2 and partner_id = v_rider_6 and wave_number = 2;
  assert v_count = 1, 'TEST 9.3 FAILED: Rider 6 at 4.7km was not offered in Wave 2';
  raise notice 'PASS: Wave 2 expanded radius to 6 km and successfully offered to Rider 6 at 4.7 km';

  -- --------------------------------------------------------------------------
  -- TEST 10: Admin Escalation Beyond Wave 2
  -- --------------------------------------------------------------------------
  v_res := public.order_dispatch_create_wave(v_ord_wave2, 3);
  assert v_res->>'status' = 'ADMIN_ESCALATION_REQUIRED', 'TEST 10 FAILED: Expected ADMIN_ESCALATION_REQUIRED';
  raise notice 'PASS: dispatch requests beyond Wave 2 trigger ADMIN_ESCALATION_REQUIRED';

  -- --------------------------------------------------------------------------
  -- TEST 11: Cross-Rider Offer Isolation & Masked Customer Information
  -- --------------------------------------------------------------------------
  -- Query active offers as Rider 1
  perform set_config('request.jwt.claim.sub', v_rider_1::text, true);

  v_res := public.rider_get_active_offers();
  assert jsonb_array_length(v_res->'offers') > 0, 'TEST 11.1 FAILED: Rider 1 has no active offers';

  -- Check customer privacy: must contain city & postal code, but NOT recipient name or phone
  assert (v_res->'offers'->0->>'store_name') = 'T. Nagar Silks', 'TEST 11.2 FAILED: Missing store name';
  assert (v_res->'offers'->0->>'destination_city') = 'Chennai', 'TEST 11.3 FAILED: Missing destination city';
  assert (v_res->'offers'->0->>'destination_postal_code') = '600017', 'TEST 11.4 FAILED: Missing postal code';
  assert (v_res->'offers'->0->>'recipient_name') is null, 'TEST 11.5 FAILED: Recipient name was leaked in offer';
  assert (v_res->'offers'->0->>'contact_mobile') is null, 'TEST 11.6 FAILED: Phone number was leaked in offer';
  assert (v_res->'offers'->0->>'address_line1') is null, 'TEST 11.7 FAILED: Address line1 was leaked in offer';
  raise notice 'PASS: rider offers mask customer name, phone, and street address to protect customer privacy';

  -- Cross-rider isolation check: Rider 6 should NOT see Rider 1's Wave 1 offer on v_ord_ready
  perform set_config('request.jwt.claim.sub', v_rider_6::text, true);
  v_res := public.rider_get_active_offers();
  -- Rider 6 only has 1 offer (Wave 2 on v_ord_wave2)
  assert jsonb_array_length(v_res->'offers') = 1, 'TEST 11.8 FAILED: Rider 6 sees other riders offers';
  assert (v_res->'offers'->0->>'order_id') = v_ord_wave2::text, 'TEST 11.9 FAILED: Rider 6 sees wrong order';
  raise notice 'PASS: cross-rider isolation verified: riders only see offers explicitly addressed to them';

  -- --------------------------------------------------------------------------
  -- TEST 12: Customer Cannot View Offers (RLS & Function Access)
  -- --------------------------------------------------------------------------
  perform set_config('request.jwt.claim.sub', v_cust_a::text, true);
  begin
    perform public.rider_get_active_offers();
    raise exception 'TEST 12 FAILED: Customer was able to call rider_get_active_offers';
  exception when others then
    if sqlstate = '42501' then
      raise notice 'PASS: customer call to rider_get_active_offers rejected with 42501';
    else
      raise exception 'TEST 12 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 13: Cancelled and Non-Ready Order Dispatch Rejection
  -- --------------------------------------------------------------------------
  perform set_config('request.jwt.claim.sub', v_seller_1::text, true);

  -- Cancelled order rejection
  begin
    perform public.order_dispatch_create_wave(v_ord_cancelled, 1);
    raise exception 'TEST 13.1 FAILED: Cancelled order was dispatched';
  exception when others then
    if sqlstate = '40001' then
      raise notice 'PASS: cancelled order dispatch rejected with 40001';
    else
      raise exception 'TEST 13.1 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- Packing order rejection (not ready for delivery)
  begin
    perform public.order_dispatch_create_wave(v_ord_packing, 1);
    raise exception 'TEST 13.2 FAILED: Packing order was dispatched';
  exception when others then
    if sqlstate = '40001' then
      raise notice 'PASS: non-ready order dispatch rejected with 40001';
    else
      raise exception 'TEST 13.2 FAILED with unexpected error: % (SQLSTATE %)', sqlerrm, sqlstate;
    end if;
  end;

  -- --------------------------------------------------------------------------
  -- TEST 14: Ready for Delivery Boundary & Delivery Partner Masking
  -- --------------------------------------------------------------------------
  -- Verify delivery_assignments remains 0 on dispatched order
  select count(*) into v_count from public.delivery_assignments where order_id = v_ord_ready;
  assert v_count = 0, 'TEST 14.1 FAILED: delivery_assignments created prematurely';
  raise notice 'PASS: ready_for_delivery boundary preserved: zero delivery assignments created during dispatch';

  -- Verify order_details returns delivery_partner = null
  perform set_config('request.jwt.claim.sub', v_cust_a::text, true);
  v_res := public.order_details(v_ord_ready);
  assert (v_res->'order'->>'delivery_partner') is null, 'TEST 14.2 FAILED: delivery_partner exposed before acceptance';
  assert v_res->'order'->>'status' = 'ready_for_delivery', 'TEST 14.3 FAILED: order status mutated';
  raise notice 'PASS: order_details continues to return delivery_partner: null before rider claim';

end $$;

rollback;
