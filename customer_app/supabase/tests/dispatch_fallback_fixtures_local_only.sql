-- MYOON Step 7C Test Fixtures: Local only
-- Sets up baseline users, boutique, delivery zones, dispatch config, and test orders.

\set ON_ERROR_STOP 1

do $$
declare
  -- Users
  v_cust_a uuid := 'c1000000-0000-0000-0000-000000000001';
  v_seller_1 uuid := 'e1000000-0000-0000-0000-000000000001';
  v_admin_1 uuid := 'ad000000-0000-0000-0000-000000000001';

  -- Riders
  v_rider_1 uuid := 'd1000000-0000-0000-0000-000000000001'; -- ~500m (Wave 1)
  v_rider_2 uuid := 'd1000000-0000-0000-0000-000000000002'; -- ~1.05km (Wave 1)
  v_rider_3 uuid := 'd1000000-0000-0000-0000-000000000003'; -- ~1.6km (Wave 1)
  v_rider_4 uuid := 'd1000000-0000-0000-0000-000000000004'; -- ~2.15km (Wave 1)
  v_rider_5 uuid := 'd1000000-0000-0000-0000-000000000005'; -- ~2.7km (Wave 1)
  v_rider_6 uuid := 'd1000000-0000-0000-0000-000000000006'; -- ~4.37km (Wave 2 only!)
  v_rider_far uuid := 'd1000000-0000-0000-0000-000000000099'; -- ~12km (Outside Wave 2!)

  -- Stores
  v_store_1 uuid := '51000000-0000-0000-0000-000000000001'; -- Central Store (Panagal Park)
  v_store_remote uuid := '51000000-0000-0000-0000-000000000002'; -- Remote Store (Empty Wave Store)

  -- Zones
  v_zone_central uuid := 'ba000000-0000-0000-0000-000000000001';
begin
  -- 1. Insert Auth Users
  insert into auth.users (id, email) values
    (v_cust_a, 'customer.7c@example.com'),
    (v_seller_1, 'seller.7c@example.com'),
    (v_admin_1, 'admin.7c@example.com'),
    (v_rider_1, 'rider.1@example.com'),
    (v_rider_2, 'rider.2@example.com'),
    (v_rider_3, 'rider.3@example.com'),
    (v_rider_4, 'rider.4@example.com'),
    (v_rider_5, 'rider.5@example.com'),
    (v_rider_6, 'rider.6@example.com'),
    (v_rider_far, 'rider.far@example.com')
  on conflict (id) do nothing;

  -- 2. Customer Profiles
  insert into public.profiles (id, display_name) values
    (v_cust_a, 'Customer A')
  on conflict (id) do nothing;

  -- 3. Admin User
  insert into public.admin_users (user_id, is_active, role) values
    (v_admin_1, true, 'super_admin')
  on conflict (user_id) do update set is_active = true;

  -- 4. Delivery Partners
  insert into public.delivery_partners (id, user_id, full_name, phone_number, vehicle_type, is_active, is_verified) values
    (gen_random_uuid(), v_rider_1, 'Rider One', '+919876543201', 'scooter', true, true),
    (gen_random_uuid(), v_rider_2, 'Rider Two', '+919876543202', 'motorcycle', true, true),
    (gen_random_uuid(), v_rider_3, 'Rider Three', '+919876543203', 'motorcycle', true, true),
    (gen_random_uuid(), v_rider_4, 'Rider Four', '+919876543204', 'electric_vehicle', true, true),
    (gen_random_uuid(), v_rider_5, 'Rider Five', '+919876543205', 'scooter', true, true),
    (gen_random_uuid(), v_rider_6, 'Rider Six', '+919876543206', 'motorcycle', true, true),
    (gen_random_uuid(), v_rider_far, 'Rider Far', '+919876543299', 'motorcycle', true, true)
  on conflict (user_id) do update set is_active = true, is_verified = true;

  -- 5. Delivery Zones
  -- Central Zone covers T. Nagar and surrounding neighborhoods (lat 13.0350 to 13.0900)
  insert into public.delivery_zones (id, zone_code, name, city, boundary, center, is_active)
  values (
    v_zone_central,
    'CHN_CENTRAL',
    'Chennai Central Zone',
    'Chennai',
    extensions.st_geogfromtext('POLYGON((80.2000 13.0350, 80.2800 13.0350, 80.2800 13.1500, 80.2000 13.1500, 80.2000 13.0350))'),
    extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0405), 4326)::extensions.geography,
    true
  ) on conflict (zone_code) do update set is_active = true;

  -- 6. Stores with Verified Locations
  -- Store 1: Panagal Park, T. Nagar (13.0405 N, 80.2337 E)
  insert into public.stores (id, name, address, location, location_verified, status) values
    (v_store_1, 'T. Nagar Silks', '12 Panagal Park, T. Nagar, Chennai',
     extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0405), 4326)::extensions.geography,
     true, 'approved')
  on conflict (id) do update set
    location = extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0405), 4326)::extensions.geography,
    location_verified = true,
    status = 'approved';

  -- Store Remote: In north area where no riders are within 3km, but Rider 6 is at ~4.5km
  insert into public.stores (id, name, address, location, location_verified, status) values
    (v_store_remote, 'North Boutique', '50 Anna Salai, Chennai',
     extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.1200), 4326)::extensions.geography,
     true, 'approved')
  on conflict (id) do update set
    location = extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.1200), 4326)::extensions.geography,
    location_verified = true,
    status = 'approved';

  insert into public.store_staff (user_id, store_id, role, is_active) values
    (v_seller_1, v_store_1, 'manager', true),
    (v_seller_1, v_store_remote, 'manager', true)
  on conflict (user_id, store_id) do nothing;

  -- 7. Dispatch Config (30s TTL, 60s freshness, 3km Wave 1, 6km Wave 2)
  insert into public.delivery_dispatch_config (
    id, wave_1_radius_meters, wave_2_radius_meters, max_riders_per_wave, min_riders_per_wave, offer_ttl_seconds, location_freshness_seconds
  ) values (
    'default', 3000, 6000, 5, 3, 30, 60
  ) on conflict (id) do update set
    wave_1_radius_meters = 3000,
    wave_2_radius_meters = 6000,
    offer_ttl_seconds = 30,
    location_freshness_seconds = 60;

  -- 8. Rider Presence Fixtures (Collinear along longitude 80.2337)
  -- Rider 1: ~498m North of Store 1 (lat 13.0450)
  insert into public.rider_presence (user_id, location, is_online, last_seen_at)
  values (v_rider_1, extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0450), 4326)::extensions.geography, true, clock_timestamp())
  on conflict (user_id) do update set location = excluded.location, is_online = true, last_seen_at = clock_timestamp();

  -- Rider 2: ~1051m North of Store 1 (lat 13.0500)
  insert into public.rider_presence (user_id, location, is_online, last_seen_at)
  values (v_rider_2, extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0500), 4326)::extensions.geography, true, clock_timestamp())
  on conflict (user_id) do update set location = excluded.location, is_online = true, last_seen_at = clock_timestamp();

  -- Rider 3: ~1604m North of Store 1 (lat 13.0550)
  insert into public.rider_presence (user_id, location, is_online, last_seen_at)
  values (v_rider_3, extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0550), 4326)::extensions.geography, true, clock_timestamp())
  on conflict (user_id) do update set location = excluded.location, is_online = true, last_seen_at = clock_timestamp();

  -- Rider 4: ~2157m North of Store 1 (lat 13.0600)
  insert into public.rider_presence (user_id, location, is_online, last_seen_at)
  values (v_rider_4, extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0600), 4326)::extensions.geography, true, clock_timestamp())
  on conflict (user_id) do update set location = excluded.location, is_online = true, last_seen_at = clock_timestamp();

  -- Rider 5: ~2710m North of Store 1 (lat 13.0650)
  insert into public.rider_presence (user_id, location, is_online, last_seen_at)
  values (v_rider_5, extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0650), 4326)::extensions.geography, true, clock_timestamp())
  on conflict (user_id) do update set location = excluded.location, is_online = true, last_seen_at = clock_timestamp();

  -- Rider 6: ~4370m North of Store 1 (lat 13.0800) -> Wave 2 only for Store 1!
  insert into public.rider_presence (user_id, location, is_online, last_seen_at)
  values (v_rider_6, extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.0800), 4326)::extensions.geography, true, clock_timestamp())
  on conflict (user_id) do update set location = excluded.location, is_online = true, last_seen_at = clock_timestamp();

  -- Rider Far: ~12km North of Store 1 (lat 13.1500) -> Outside 6km Wave 2!
  insert into public.rider_presence (user_id, location, is_online, last_seen_at)
  values (v_rider_far, extensions.st_setsrid(extensions.st_makepoint(80.2337, 13.1500), 4326)::extensions.geography, true, clock_timestamp())
  on conflict (user_id) do update set location = excluded.location, is_online = true, last_seen_at = clock_timestamp();

  -- 9. Customer Address
  insert into public.customer_addresses (id, user_id, recipient_name, contact_mobile, line1, city, state, postal_code)
  values ('c1111111-0000-0000-0000-000000000001', v_cust_a, 'Customer A', '9876543210', '12 Usman Road', 'Chennai', 'Tamil Nadu', '600017')
  on conflict (id) do nothing;
end $$;
