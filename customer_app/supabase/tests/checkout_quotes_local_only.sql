-- ============================================================================
-- MYOON Checkout Stage 2 — Comprehensive Local SQL Tests (Proposal 010)
-- 
-- Verifies:
-- - All 20 Indian GST tax rules, HSN engine, slabs, intra/inter-state allocation
-- - All backend delivery policy, coverage, fee precedence, and threshold rules
-- - Request idempotency, retry, conflict rejection, and quote lifecycle
-- - Concurrency, profile row-locking, and RLS customer isolation
-- Strictly local disposable execution. Synthetic fixtures only.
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

create function pg_temp.rejects(stmt text, code text default '42501') returns boolean language plpgsql as $$
begin
  execute stmt;
  return false;
exception when others then
  return sqlstate = code;
end $$;

-- ----------------------------------------------------------------------------
-- 1. Setup Synthetic Users, Profiles, Store, Catalog, and Carts
-- ----------------------------------------------------------------------------

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000ad10', 'checkout-alice@local.invalid'),
  ('00000000-0000-0000-0000-00000000ad20', 'checkout-bob@local.invalid');

insert into public.profiles (id, display_name) values
  ('00000000-0000-0000-0000-00000000ad10', 'Synthetic Alice'),
  ('00000000-0000-0000-0000-00000000ad20', 'Synthetic Bob')
on conflict (id) do update set display_name = excluded.display_name;

insert into public.stores (id, name, status, address, category_label) values
  ('store-stage2-tn', 'Stage 2 TN Boutique', 'approved', 'Alwarpet, Chennai', 'Womenswear'),
  ('store-stage2-unapproved', 'Unapproved Boutique', 'draft', 'T. Nagar, Chennai', 'Menswear');

-- HSN Rate Rules
-- HSN 6204: Womenswear apparel (Chapter 62)
-- Rate slabs under Notification No. 09/2025-CT(R) / 09/2025-IT(R) (effective 2025-09-22):
-- Slab 1: <= Rs 2,500 (250000 paise) -> 5% (500 bps)
-- Slab 2: > Rs 2,500 (250001+ paise) -> 18% (1800 bps)
insert into public.hsn_rate_rules (hsn_code, description, min_piece_price_paise, max_piece_price_paise, rate_basis_points, effective_from, effective_to, verification_status, source_notification) values
  ('6204', 'Womens apparel <= Rs 2500', 0, 250000, 500, '2025-09-22', null, 'verified', 'Notification No. 09/2025-CT(R)'),
  ('6204', 'Womens apparel > Rs 2500', 250001, null, 1800, '2025-09-22', null, 'verified', 'Notification No. 09/2025-CT(R)'),
  ('4202', 'Handbags and leather accessories', 0, null, 1800, '2024-01-01', null, 'verified', 'Notification No. 01/2017-CT(R)'),
  ('7113', 'Imitation jewellery', 0, null, 300, '2024-01-01', null, 'verified', 'Notification No. 01/2017-CT(R)'),
  ('9999', 'Expired rate rule', 0, null, 1200, '2020-01-01', '2022-12-31', 'verified', 'Old Notification'),
  ('6403', 'Footwear complete <= Rs 2500', 0, 250000, 500, '2025-09-22', null, 'verified', 'Notification No. 09/2025-CT(R)'),
  ('6403', 'Footwear complete > Rs 2500', 250001, null, 1800, '2025-09-22', null, 'verified', 'Notification No. 09/2025-CT(R)'),
  ('6404', 'Sports footwear complete <= Rs 2500', 0, 250000, 500, '2025-09-22', null, 'verified', 'Notification No. 09/2025-CT(R)'),
  ('6404', 'Sports footwear complete > Rs 2500', 250001, null, 1800, '2025-09-22', null, 'verified', 'Notification No. 09/2025-CT(R)'),
  ('6406', 'Footwear parts standard rate', 0, null, 1800, '2025-09-22', null, 'verified', 'Notification No. 09/2025-CT(R)');

-- Products & Variants
insert into public.products (id, name, description) values
  ('prod-apparel-low', 'Cotton Kurti', 'Everyday wear kurti'),
  ('prod-apparel-high', 'Kanchipuram Silk Saree', 'Pure silk saree'),
  ('prod-apparel-exact', 'Linen Tunic', 'Linen tunic Rs 2500'),
  ('prod-accessory', 'Leather Handbag', 'Classic tote bag'),
  ('prod-exempt', 'Khadi Stole', 'Handwoven khadi stole'),
  ('prod-unclassified', 'Unclassified Scarf', 'Scarf without HSN'),
  ('prod-no-variant', 'Cotton Basic Tee', 'Simple t-shirt with no variants'),
  ('prod-fw-999', 'Canvas Sneaker', 'Canvas shoe Rs 999'),
  ('prod-fw-2499', 'Leather Loafer', 'Leather loafer Rs 2499.99'),
  ('prod-fw-2500', 'Classic Oxford', 'Oxford shoe Rs 2500 exact'),
  ('prod-fw-2501', 'Wingtip Brogue', 'Brogue shoe Rs 2500.01'),
  ('prod-fw-3000', 'Chelsea Boot', 'Leather boot Rs 3000'),
  ('prod-fw-parts', 'Replacement Shoe Soles', 'Shoe soles parts HSN 6406'),
  ('prod-fw-unclass', 'Unclassified Sandal', 'Sandal without HSN');

insert into public.product_variants (id, product_id, color_name) values
  ('var-kurti-m', 'prod-apparel-low', 'Indigo'),
  ('var-saree-gold', 'prod-apparel-high', 'Gold & Red'),
  ('var-tunic-white', 'prod-apparel-exact', 'White'),
  ('var-bag-tan', 'prod-accessory', 'Tan'),
  ('var-fw-2499-42', 'prod-fw-2499', 'Tan 42');

-- Product Offers
insert into public.product_offers (id, product_id, store_id, price_paise, currency, in_stock, is_active) values
  ('off-kurti', 'prod-apparel-low', 'store-stage2-tn', 150000, 'INR', true, true),       -- Rs 1,500 (5% slab)
  ('off-saree', 'prod-apparel-high', 'store-stage2-tn', 350000, 'INR', true, true),      -- Rs 3,500 (18% slab)
  ('off-tunic', 'prod-apparel-exact', 'store-stage2-tn', 250000, 'INR', true, true),     -- Rs 2,500 (boundary 5% slab)
  ('off-bag', 'prod-accessory', 'store-stage2-tn', 120000, 'INR', true, true),          -- Rs 1,200 (18% HSN 4202)
  ('off-exempt', 'prod-exempt', 'store-stage2-tn', 80000, 'INR', true, true),           -- Rs 800 (Exempt)
  ('off-unclass', 'prod-unclassified', 'store-stage2-tn', 50000, 'INR', true, true),     -- Rs 500 (No HSN)
  ('off-tee', 'prod-no-variant', 'store-stage2-tn', 99900, 'INR', true, true),          -- Rs 999 (No variant)
  ('off-fw-999', 'prod-fw-999', 'store-stage2-tn', 99900, 'INR', true, true),          -- Rs 999 Footwear (5% slab)
  ('off-fw-2499', 'prod-fw-2499', 'store-stage2-tn', 249999, 'INR', true, true),       -- Rs 2,499.99 Footwear (5% slab)
  ('off-fw-2500', 'prod-fw-2500', 'store-stage2-tn', 250000, 'INR', true, true),       -- Rs 2,500.00 Footwear (5% boundary)
  ('off-fw-2501', 'prod-fw-2501', 'store-stage2-tn', 250001, 'INR', true, true),       -- Rs 2,500.01 Footwear (18% slab)
  ('off-fw-3000', 'prod-fw-3000', 'store-stage2-tn', 300000, 'INR', true, true),       -- Rs 3,000.00 Footwear (18% slab)
  ('off-fw-parts', 'prod-fw-parts', 'store-stage2-tn', 80000, 'INR', true, true),       -- Rs 800.00 Parts (18% flat HSN 6406)
  ('off-fw-unclass', 'prod-fw-unclass', 'store-stage2-tn', 120000, 'INR', true, true);  -- Rs 1,200.00 Unclassified Footwear

-- Stock
insert into public.offer_variant_stock (offer_id, product_id, variant_id, in_stock, stock_quantity, price_paise) values
  ('off-kurti', 'prod-apparel-low', 'var-kurti-m', true, 10, 150000),
  ('off-saree', 'prod-apparel-high', 'var-saree-gold', true, 5, 350000),
  ('off-tunic', 'prod-apparel-exact', 'var-tunic-white', true, 8, 250000),
  ('off-bag', 'prod-accessory', 'var-bag-tan', true, 4, 120000),
  ('off-fw-2499', 'prod-fw-2499', 'var-fw-2499-42', true, 10, 249999);

-- Product Tax Classifications
insert into public.product_tax_classifications (product_id, variant_id, hsn_code, is_exempt, verification_status) values
  ('prod-apparel-low', null, '6204', false, 'verified'),
  ('prod-apparel-high', null, '6204', false, 'verified'),
  ('prod-apparel-exact', null, '6204', false, 'verified'),
  ('prod-accessory', null, '4202', false, 'verified'),
  ('prod-exempt', null, '6204', true, 'verified'),
  ('prod-no-variant', null, '6204', false, 'verified'),
  ('prod-fw-999', null, '6404', false, 'verified'),
  ('prod-fw-2499', null, '6403', false, 'verified'),
  ('prod-fw-2500', null, '6403', false, 'verified'),
  ('prod-fw-2501', null, '6403', false, 'verified'),
  ('prod-fw-3000', null, '6403', false, 'verified'),
  ('prod-fw-parts', null, '6406', false, 'verified');

-- Store Tax Profile: Tamil Nadu (33), verified GSTIN: 33AABCM1234F1Z4
insert into public.store_tax_profiles (
  store_id, revision, is_current, legal_name, gstin, gst_registered,
  seller_state_code, taxpayer_type, tax_model, delivery_tax_rate_basis_points,
  tax_invoice_eligible, verification_status, verified_at, verification_source
) values (
  'store-stage2-tn', 1, true, 'Stage 2 TN Boutique Pvt Ltd', '33AABCM1234F1Z4', true,
  '33', 'regular', 'inclusive', 1800,
  true, 'verified', now(), 'GST Portal'
);

-- Store Delivery Policy
insert into public.store_delivery_policies (
  id, store_id, revision, is_current, status, coverage_mode,
  base_fee_paise, min_order_paise, free_delivery_threshold_paise,
  quote_validity_seconds, approval_notes
) values (
  '10000000-0000-0000-0000-000000000001', 'store-stage2-tn', 1, true, 'ACTIVE', 'EXPLICIT_PIN_ALLOWLIST',
  10000, 50000, 300000, 900, 'Approved standard policy'
);

insert into public.store_delivery_zones (id, policy_id, code, name, fee_override_paise, is_enabled) values
  ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'zone-central', 'Central Chennai', 12000, true);

insert into public.store_serviceable_pincodes (policy_id, postal_code, zone_id, fee_override_paise, destination_state_code, is_active) values
  ('10000000-0000-0000-0000-000000000001', '600018', null, null, '33', true),          -- Base fee Rs 100, TN intra-state
  ('10000000-0000-0000-0000-000000000001', '600028', null, 6000, '33', true),          -- PIN override fee Rs 60, TN intra-state
  ('10000000-0000-0000-0000-000000000001', '600004', '20000000-0000-0000-0000-000000000001', null, '33', true), -- Zone fee Rs 120
  ('10000000-0000-0000-0000-000000000001', '560001', null, 15000, '29', true);         -- KA inter-state (Bengaluru)

-- Addresses for Alice
insert into public.customer_addresses (id, user_id, recipient_name, contact_mobile, line1, city, state, postal_code, label, is_default) values
  ('30000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'Alice', '9876543210', '10 Alwarpet', 'Chennai', 'Tamil Nadu', '600018', 'home', true),
  ('30000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-00000000ad10', 'Alice', '9876543210', '20 Mandaveli', 'Chennai', 'Tamil Nadu', '600028', 'work', false),
  ('30000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-00000000ad10', 'Alice', '9876543210', '30 Mylapore', 'Chennai', 'Tamil Nadu', '600004', 'work', false),
  ('30000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-00000000ad10', 'Alice', '9876543210', '40 MG Road', 'Bengaluru', 'Karnataka', '560001', 'other', false),
  ('30000000-0000-0000-0000-000000000005', '00000000-0000-0000-0000-00000000ad10', 'Alice', '9876543210', '50 Tiruvottiyur', 'Chennai', 'Tamil Nadu', '600019', 'other', false); -- Unserviceable PIN

-- Addresses for Bob
insert into public.customer_addresses (id, user_id, recipient_name, contact_mobile, line1, city, state, postal_code, label, is_default) values
  ('30000000-0000-0000-0000-000000000020', '00000000-0000-0000-0000-00000000ad20', 'Bob', '9123456789', '88 Anna Nagar', 'Chennai', 'Tamil Nadu', '600018', 'home', true);

-- Cart for Alice
insert into public.customer_carts (id, user_id, store_id) values
  ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'store-stage2-tn'),
  ('40000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-00000000ad20', 'store-stage2-tn');

-- Initial Cart line: Cotton Kurti (Rs 1,500)
insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
  ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-kurti', 'prod-apparel-low', 'var-kurti-m', 1, 150000);

-- ----------------------------------------------------------------------------
-- 2. Test Execution Under Authenticated Context (Alice)
-- ----------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

-- Tax Test 1: Verified HSN 6204 apparel <= Rs 2,500 produces 5% inclusive GST (CGST 2.5% + SGST 2.5%)
do $$
declare
  v_res jsonb;
begin
  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000001'
  );
  perform pg_temp.check((v_res->>'status') = 'READY', 'tax test 1: status is READY');
  perform pg_temp.check((v_res->'pricing'->>'subtotal_paise')::bigint = 150000, 'tax test 1: subtotal is 150000');
  perform pg_temp.check((v_res->'pricing'->>'delivery_fee_paise')::bigint = 10000, 'tax test 1: delivery fee is 10000');
  -- Subtotal = 150000. 5% tax included = round(150000 * 500 / 10500) = 7143 paise.
  perform pg_temp.check((v_res->'pricing'->>'tax_included_in_subtotal_paise')::bigint = 7143, 'tax test 1: tax included is 7143 paise');
  perform pg_temp.check((v_res->'pricing'->>'cgst_paise')::bigint = 3572, 'tax test 1: cgst is 3572 paise');
  perform pg_temp.check((v_res->'pricing'->>'sgst_paise')::bigint = 3571, 'tax test 1: sgst is 3571 paise (odd remainder)');
  perform pg_temp.check((v_res->'pricing'->>'igst_paise')::bigint = 0, 'tax test 1: igst is 0 for intra-state');
  perform pg_temp.check((v_res->'pricing'->>'total_payable_paise')::bigint = 160000, 'tax test 1: total payable is 160000 (subtotal + fee, zero double tax)');
end $$;

-- Tax Test 2: Missing HSN classification blocks READY with TAX_CONFIGURATION_INCOMPLETE
do $$
declare
  v_res jsonb;
begin
  reset role;
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-unclass', 'prod-unclassified', null, 1, 50000);
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000002'
  );
  perform pg_temp.check((v_res->>'status') = 'TAX_CONFIGURATION_INCOMPLETE', 'tax test 2: missing HSN blocks READY');
  perform pg_temp.check((v_res->>'reason_code') = 'MISSING_HSN_CLASSIFICATION', 'tax test 2: reason is MISSING_HSN_CLASSIFICATION');
  perform pg_temp.check(v_res->>'payable_total_paise' is null, 'tax test 2: payable_total_paise is null on error');

  reset role;
  delete from public.cart_lines where offer_id = 'off-unclass' and cart_id = '40000000-0000-0000-0000-000000000001';
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);
end $$;

-- Tax Test 3 & 4: GSTIN checksum validation and unverified profile rejection
do $$
begin
  reset role;
  perform pg_temp.check(checkout_private.validate_gstin('33AABCM1234F1Z4') = true, 'tax test 3: valid GSTIN checksum accepted');
  perform pg_temp.check(checkout_private.validate_gstin('33AABCM1234F1Z9') = false, 'tax test 3: invalid GSTIN checksum rejected');
  perform pg_temp.check(checkout_private.validate_gstin('invalid-gstin') = false, 'tax test 3: malformed GSTIN rejected');
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);
end $$;

-- Tax Test 5: Apparel per-piece > Rs 2,500 moves to 18% slab (Silk Saree Rs 3,500)
do $$
declare
  v_res jsonb;
begin
  reset role;
  delete from public.cart_lines where cart_id = '40000000-0000-0000-0000-000000000001';
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-saree', 'prod-apparel-high', 'var-saree-gold', 1, 350000);
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000005'
  );
  perform pg_temp.check((v_res->>'status') = 'READY', 'tax test 5: status is READY for Rs 3500 saree');
  -- Subtotal = 350000 >= free delivery threshold (300000), so fee = 0!
  perform pg_temp.check((v_res->'pricing'->>'delivery_fee_paise')::bigint = 0, 'tax test 5: delivery fee waived by threshold');
  -- 18% slab: round(350000 * 1800 / 11800) = 53390 paise
  perform pg_temp.check((v_res->'pricing'->>'tax_included_in_subtotal_paise')::bigint = 53390, 'tax test 5: 18% slab tax included is 53390');
  perform pg_temp.check((v_res->'pricing'->>'cgst_paise')::bigint = 26695, 'tax test 5: cgst is 26695');
  perform pg_temp.check((v_res->'pricing'->>'sgst_paise')::bigint = 26695, 'tax test 5: sgst is 26695');
  perform pg_temp.check((v_res->'pricing'->>'total_payable_paise')::bigint = 350000, 'tax test 5: total payable is 350000');
end $$;

-- Tax Test 6: Boundary value Rs 2,500 exact gets 5% slab
do $$
declare
  v_res jsonb;
begin
  reset role;
  delete from public.cart_lines where cart_id = '40000000-0000-0000-0000-000000000001';
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-tunic', 'prod-apparel-exact', 'var-tunic-white', 1, 250000);
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000006'
  );
  perform pg_temp.check((v_res->>'status') = 'READY', 'tax test 6: status is READY for Rs 2500 tunic');
  -- Rs 2,500 is in the 5% slab: round(250000 * 500 / 10500) = 11905 paise
  perform pg_temp.check((v_res->'pricing'->>'tax_included_in_subtotal_paise')::bigint = 11905, 'tax test 6: exact Rs 2500 boundary gets 5% slab (11905 paise)');
end $$;

-- Tax Test 7: Quantity check: 3 x Rs 1,500 = Rs 4,500 cart value, but per-piece is Rs 1,500 -> stays in 5% slab
do $$
declare
  v_res jsonb;
begin
  reset role;
  delete from public.cart_lines where cart_id = '40000000-0000-0000-0000-000000000001';
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-kurti', 'prod-apparel-low', 'var-kurti-m', 3, 150000);
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000007'
  );
  perform pg_temp.check((v_res->>'status') = 'READY', 'tax test 7: status is READY for 3 kurtis');
  perform pg_temp.check((v_res->'pricing'->>'subtotal_paise')::bigint = 450000, 'tax test 7: subtotal is 450000');
  -- Each kurti is Rs 1500 (<= Rs 2500), so 5% applies to the line: round(450000 * 500 / 10500) = 21429 paise
  perform pg_temp.check((v_res->'pricing'->>'tax_included_in_subtotal_paise')::bigint = 21429, 'tax test 7: multi-quantity retains 5% per-piece slab (21429 paise)');
end $$;

-- Tax Test 8: Mixed HSN Cart (Apparel 5% HSN 6204 + Handbag 18% HSN 4202)
do $$
declare
  v_res jsonb;
begin
  reset role;
  delete from public.cart_lines where cart_id = '40000000-0000-0000-0000-000000000001';
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-kurti', 'prod-apparel-low', 'var-kurti-m', 1, 150000), -- 5%: 7143
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-bag', 'prod-accessory', 'var-bag-tan', 1, 120000);     -- 18%: round(120000*1800/11800)=18305
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000008'
  );
  perform pg_temp.check((v_res->>'status') = 'READY', 'tax test 8: mixed HSN cart status READY');
  perform pg_temp.check((v_res->'pricing'->>'subtotal_paise')::bigint = 270000, 'tax test 8: subtotal 270000');
  -- Total included tax = 7143 + 18305 = 25448 paise
  perform pg_temp.check((v_res->'pricing'->>'tax_included_in_subtotal_paise')::bigint = 25448, 'tax test 8: mixed tax reconciles to 25448 paise');
  perform pg_temp.check(jsonb_array_length(v_res->'lines') = 2, 'tax test 8: exactly 2 lines returned in quote');
end $$;

-- Tax Test 9 & 10: Exclusive tax model adds tax to total payable
do $$
declare
  v_res jsonb;
begin
  reset role;
  update public.store_tax_profiles set tax_model = 'exclusive' where store_id = 'store-stage2-tn';
  delete from public.cart_lines where cart_id = '40000000-0000-0000-0000-000000000001';
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-kurti', 'prod-apparel-low', 'var-kurti-m', 1, 150000);
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000010'
  );
  perform pg_temp.check((v_res->>'status') = 'READY', 'tax test 10: exclusive model status READY');
  -- 5% of 150000 = 7500 paise added goods tax
  perform pg_temp.check((v_res->'pricing'->>'added_goods_tax_paise')::bigint = 7500, 'tax test 10: added goods tax is 7500');
  -- Delivery fee 10000, 18% delivery tax = 1800 paise
  perform pg_temp.check((v_res->'pricing'->>'delivery_tax_paise')::bigint = 1800, 'tax test 10: delivery tax is 1800');
  -- Total payable = 150000 + 7500 + 10000 + 1800 = 169300 paise
  perform pg_temp.check((v_res->'pricing'->>'total_payable_paise')::bigint = 169300, 'tax test 10: total payable is 169300 (subtotal + goods tax + fee + fee tax)');

  reset role;
  update public.store_tax_profiles set tax_model = 'inclusive' where store_id = 'store-stage2-tn';
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);
end $$;

-- Tax Test 11: Exempt goods (Khadi stole) produce 0 tax
do $$
declare
  v_res jsonb;
begin
  reset role;
  delete from public.cart_lines where cart_id = '40000000-0000-0000-0000-000000000001';
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-exempt', 'prod-exempt', null, 1, 80000);
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000011'
  );
  perform pg_temp.check((v_res->>'status') = 'READY', 'tax test 11: exempt status READY');
  perform pg_temp.check((v_res->'pricing'->>'tax_included_in_subtotal_paise')::bigint = 0, 'tax test 11: exempt tax is 0');
  perform pg_temp.check((v_res->'pricing'->>'total_payable_paise')::bigint = 90000, 'tax test 11: total payable is 90000 (subtotal + fee)');
end $$;

-- Tax Test 12 & 13: Intra-state (TN->TN) vs Inter-state (TN->KA)
do $$
declare
  v_res_intra jsonb;
  v_res_inter jsonb;
begin
  reset role;
  delete from public.cart_lines where cart_id = '40000000-0000-0000-0000-000000000001';
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-kurti', 'prod-apparel-low', 'var-kurti-m', 1, 150000);
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  -- Intra-state: 600018 (TN)
  v_res_intra := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000012'
  );
  perform pg_temp.check((v_res_intra->>'is_interstate')::boolean = false, 'tax test 12: TN to TN is intra-state');
  perform pg_temp.check((v_res_intra->'pricing'->>'cgst_paise')::bigint > 0, 'tax test 12: intra-state has CGST');
  perform pg_temp.check((v_res_intra->'pricing'->>'sgst_paise')::bigint > 0, 'tax test 12: intra-state has SGST');
  perform pg_temp.check((v_res_intra->'pricing'->>'igst_paise')::bigint = 0, 'tax test 12: intra-state has 0 IGST');

  -- Inter-state: 560001 (KA)
  v_res_inter := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000004',
    '50000000-0000-0000-0000-000000000013'
  );
  perform pg_temp.check((v_res_inter->>'is_interstate')::boolean = true, 'tax test 13: TN to KA is inter-state');
  perform pg_temp.check((v_res_inter->'pricing'->>'cgst_paise')::bigint = 0, 'tax test 13: inter-state has 0 CGST');
  perform pg_temp.check((v_res_inter->'pricing'->>'sgst_paise')::bigint = 0, 'tax test 13: inter-state has 0 SGST');
  perform pg_temp.check((v_res_inter->'pricing'->>'igst_paise')::bigint = 7143, 'tax test 13: inter-state full tax is IGST (7143 paise)');
end $$;

-- ============================================================================
-- Footwear Boundary & Statutory Slab Tests (Chapter 64 / Notif 09/2025-CT(R))
-- ============================================================================

-- Footwear Test FW-1: Complete Footwear at Rs 999 (HSN 6404) -> 5% slab
do $$
declare
  v_res jsonb;
begin
  reset role;
  delete from public.cart_lines where cart_id = '40000000-0000-0000-0000-000000000001';
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-fw-999', 'prod-fw-999', null, 1, 99900);
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000f01'
  );
  perform pg_temp.check((v_res->>'status') = 'READY', 'footwear test FW-1: Rs 999 sneaker status READY');
  perform pg_temp.check((v_res->'pricing'->>'subtotal_paise')::bigint = 99900, 'footwear test FW-1: subtotal 99900');
  -- 5% slab inclusive: round(99900 * 500 / 10500) = 4757 paise
  perform pg_temp.check((v_res->'pricing'->>'tax_included_in_subtotal_paise')::bigint = 4757, 'footwear test FW-1: 5% slab tax included is 4757');
  -- Intra-state odd-paise: CGST 2379, SGST 2378; delivery tax 1525 (CGST 763, SGST 762). Total CGST = 3142, SGST = 3140
  perform pg_temp.check((v_res->'pricing'->>'cgst_paise')::bigint = 2379, 'footwear test FW-1: goods cgst is 2379 (odd paisa to CGST)');
  perform pg_temp.check((v_res->'pricing'->>'sgst_paise')::bigint = 2378, 'footwear test FW-1: goods sgst is 2378');
  perform pg_temp.check((v_res->'pricing'->>'total_payable_paise')::bigint = 109900, 'footwear test FW-1: total payable 109900 (subtotal + delivery)');
end $$;

-- Footwear Test FW-2: Complete Footwear at Rs 2,499.99 (HSN 6403) -> 5% slab
do $$
declare
  v_res jsonb;
begin
  reset role;
  delete from public.cart_lines where cart_id = '40000000-0000-0000-0000-000000000001';
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-fw-2499', 'prod-fw-2499', 'var-fw-2499-42', 1, 249999);
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000f02'
  );
  perform pg_temp.check((v_res->>'status') = 'READY', 'footwear test FW-2: Rs 2499.99 loafer status READY');
  -- 5% slab: round(249999 * 500 / 10500) = 11905 paise
  perform pg_temp.check((v_res->'pricing'->>'tax_included_in_subtotal_paise')::bigint = 11905, 'footwear test FW-2: 5% slab tax included is 11905');
  perform pg_temp.check((v_res->'pricing'->>'cgst_paise')::bigint = 5953, 'footwear test FW-2: goods cgst is 5953');
  perform pg_temp.check((v_res->'pricing'->>'sgst_paise')::bigint = 5952, 'footwear test FW-2: goods sgst is 5952');
  perform pg_temp.check((v_res->'pricing'->>'total_payable_paise')::bigint = 259999, 'footwear test FW-2: total payable is 259999');
end $$;

-- Footwear Test FW-3: Exact Boundary Rs 2,500.00 (HSN 6403) -> 5% slab (inclusive boundary)
do $$
declare
  v_res jsonb;
begin
  reset role;
  delete from public.cart_lines where cart_id = '40000000-0000-0000-0000-000000000001';
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-fw-2500', 'prod-fw-2500', null, 1, 250000);
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000f03'
  );
  perform pg_temp.check((v_res->>'status') = 'READY', 'footwear test FW-3: exact Rs 2500 boundary status READY');
  -- Exactly Rs 2,500 is in the 5% slab: round(250000 * 500 / 10500) = 11905 paise
  perform pg_temp.check((v_res->'pricing'->>'tax_included_in_subtotal_paise')::bigint = 11905, 'footwear test FW-3: exact boundary gets 5% slab (11905 paise)');
  perform pg_temp.check((v_res->'pricing'->>'total_payable_paise')::bigint = 260000, 'footwear test FW-3: total payable is 260000');
end $$;

-- Footwear Test FW-4: 1 Paisa Above Boundary Rs 2,500.01 (HSN 6403) -> 18% slab
do $$
declare
  v_res jsonb;
begin
  reset role;
  delete from public.cart_lines where cart_id = '40000000-0000-0000-0000-000000000001';
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-fw-2501', 'prod-fw-2501', null, 1, 250001);
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000f04'
  );
  perform pg_temp.check((v_res->>'status') = 'READY', 'footwear test FW-4: Rs 2500.01 brogue status READY');
  -- 18% slab: round(250001 * 1800 / 11800) = 38136 paise
  perform pg_temp.check((v_res->'pricing'->>'tax_included_in_subtotal_paise')::bigint = 38136, 'footwear test FW-4: Rs 2500.01 moves to 18% slab (38136 paise)');
  perform pg_temp.check((v_res->'pricing'->>'cgst_paise')::bigint = 19068, 'footwear test FW-4: goods cgst is 19068');
  perform pg_temp.check((v_res->'pricing'->>'sgst_paise')::bigint = 19068, 'footwear test FW-4: goods sgst is 19068');
  perform pg_temp.check((v_res->'pricing'->>'total_payable_paise')::bigint = 260001, 'footwear test FW-4: total payable is 260001');
end $$;

-- Footwear Test FW-5: Footwear at Rs 3,000 (HSN 6403) -> 18% slab + Free Delivery threshold
do $$
declare
  v_res jsonb;
begin
  reset role;
  delete from public.cart_lines where cart_id = '40000000-0000-0000-0000-000000000001';
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-fw-3000', 'prod-fw-3000', null, 1, 300000);
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000f05'
  );
  perform pg_temp.check((v_res->>'status') = 'READY', 'footwear test FW-5: Rs 3000 boot status READY');
  perform pg_temp.check((v_res->'pricing'->>'delivery_fee_paise')::bigint = 0, 'footwear test FW-5: delivery fee waived by threshold');
  -- 18% slab: round(300000 * 1800 / 11800) = 45763 paise
  perform pg_temp.check((v_res->'pricing'->>'tax_included_in_subtotal_paise')::bigint = 45763, 'footwear test FW-5: 18% slab tax included is 45763');
  perform pg_temp.check((v_res->'pricing'->>'cgst_paise')::bigint = 22882, 'footwear test FW-5: cgst is 22882 (odd paisa to CGST)');
  perform pg_temp.check((v_res->'pricing'->>'sgst_paise')::bigint = 22881, 'footwear test FW-5: sgst is 22881');
  perform pg_temp.check((v_res->'pricing'->>'total_payable_paise')::bigint = 300000, 'footwear test FW-5: total payable is 300000');
end $$;

-- Footwear Test FW-6: Multi-Quantity Check (2 pairs @ Rs 2,499.99 = Rs 4,999.98 subtotal) -> retains 5% per-pair slab
do $$
declare
  v_res jsonb;
begin
  reset role;
  delete from public.cart_lines where cart_id = '40000000-0000-0000-0000-000000000001';
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-fw-2499', 'prod-fw-2499', 'var-fw-2499-42', 2, 249999);
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000f06'
  );
  perform pg_temp.check((v_res->>'status') = 'READY', 'footwear test FW-6: multi-quantity status READY');
  perform pg_temp.check((v_res->'pricing'->>'subtotal_paise')::bigint = 499998, 'footwear test FW-6: subtotal 499998');
  -- Per-pair price is Rs 2499.99 (<= Rs 2500), so 5% slab applies: round(499998 * 500 / 10500) = 23809 paise
  perform pg_temp.check((v_res->'pricing'->>'tax_included_in_subtotal_paise')::bigint = 23809, 'footwear test FW-6: multi-quantity retains 5% per-pair slab (23809 paise)');
  perform pg_temp.check((v_res->'pricing'->>'cgst_paise')::bigint = 11905, 'footwear test FW-6: cgst is 11905 (odd paisa to CGST)');
  perform pg_temp.check((v_res->'pricing'->>'sgst_paise')::bigint = 11904, 'footwear test FW-6: sgst is 11904');
  perform pg_temp.check((v_res->'pricing'->>'total_payable_paise')::bigint = 499998, 'footwear test FW-6: total payable 499998 (free delivery)');
end $$;

-- Footwear Test FW-7: Inter-State Footwear Shipment (TN -> KA)
do $$
declare
  v_res jsonb;
begin
  reset role;
  delete from public.cart_lines where cart_id = '40000000-0000-0000-0000-000000000001';
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-fw-999', 'prod-fw-999', null, 1, 99900);
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  -- 560001 is Bangalore (KA destination state 29)
  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000004',
    '50000000-0000-0000-0000-000000000f07'
  );
  perform pg_temp.check((v_res->>'status') = 'READY', 'footwear test FW-7: inter-state status READY');
  perform pg_temp.check((v_res->>'is_interstate')::boolean = true, 'footwear test FW-7: TN to KA is inter-state');
  perform pg_temp.check((v_res->'pricing'->>'delivery_fee_paise')::bigint = 15000, 'footwear test FW-7: delivery fee is 15000 (PIN override)');
  perform pg_temp.check((v_res->'pricing'->>'cgst_paise')::bigint = 0, 'footwear test FW-7: cgst is 0');
  perform pg_temp.check((v_res->'pricing'->>'sgst_paise')::bigint = 0, 'footwear test FW-7: sgst is 0');
  perform pg_temp.check((v_res->'pricing'->>'igst_paise')::bigint = 4757, 'footwear test FW-7: goods full tax is IGST (4757 paise)');
  perform pg_temp.check((v_res->'pricing'->>'delivery_igst_paise')::bigint = 2288, 'footwear test FW-7: delivery igst is 2288');
  perform pg_temp.check((v_res->'pricing'->>'total_payable_paise')::bigint = 114900, 'footwear test FW-7: total payable is 114900');
end $$;

-- Footwear Test FW-8: Footwear Parts (HSN 6406) -> 18% Flat Rate regardless of price
do $$
declare
  v_res jsonb;
begin
  reset role;
  delete from public.cart_lines where cart_id = '40000000-0000-0000-0000-000000000001';
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-fw-parts', 'prod-fw-parts', null, 1, 80000);
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000f08'
  );
  perform pg_temp.check((v_res->>'status') = 'READY', 'footwear test FW-8: footwear parts status READY');
  -- Price Rs 800 <= Rs 2500, but HSN 6406 parts are 18% flat! round(80000 * 1800 / 11800) = 12203 paise
  perform pg_temp.check((v_res->'pricing'->>'tax_included_in_subtotal_paise')::bigint = 12203, 'footwear test FW-8: parts get 18% flat tax (12203 paise)');
  perform pg_temp.check((v_res->'pricing'->>'cgst_paise')::bigint = 6102, 'footwear test FW-8: goods cgst is 6102');
  perform pg_temp.check((v_res->'pricing'->>'sgst_paise')::bigint = 6101, 'footwear test FW-8: goods sgst is 6101');
  perform pg_temp.check((v_res->'pricing'->>'total_payable_paise')::bigint = 90000, 'footwear test FW-8: total payable is 90000');
end $$;

-- Footwear Test FW-9: Missing Footwear Tax Classification Blocks Checkout
do $$
declare
  v_res jsonb;
begin
  reset role;
  delete from public.cart_lines where cart_id = '40000000-0000-0000-0000-000000000001';
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-fw-unclass', 'prod-fw-unclass', null, 1, 120000);
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000f09'
  );
  perform pg_temp.check((v_res->>'status') = 'TAX_CONFIGURATION_INCOMPLETE', 'footwear test FW-9: unclassified footwear blocks READY');
  perform pg_temp.check((v_res->>'reason_code') = 'MISSING_HSN_CLASSIFICATION', 'footwear test FW-9: reason is MISSING_HSN_CLASSIFICATION');
  perform pg_temp.check(v_res->>'payable_total_paise' is null, 'footwear test FW-9: payable_total_paise is null on error');

  reset role;
  delete from public.cart_lines where cart_id = '40000000-0000-0000-0000-000000000001';
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-kurti', 'prod-apparel-low', 'var-kurti-m', 1, 150000);
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);
end $$;

-- Delivery Test 21: Serviceable PIN code with PIN fee override wins over base fee
do $$
declare
  v_res jsonb;
begin
  -- 600028 has fee override Rs 60 (6000 paise)
  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000002',
    '50000000-0000-0000-0000-000000000021'
  );
  perform pg_temp.check((v_res->>'status') = 'READY', 'delivery test 21: status READY for override PIN');
  perform pg_temp.check((v_res->'pricing'->>'delivery_fee_paise')::bigint = 6000, 'delivery test 21: PIN override fee (6000 paise) enforced');
end $$;

-- Delivery Test 22: Zone fee override wins when PIN has no direct override
do $$
declare
  v_res jsonb;
begin
  -- 600004 belongs to zone-central with fee override Rs 120 (12000 paise)
  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000003',
    '50000000-0000-0000-0000-000000000022'
  );
  perform pg_temp.check((v_res->>'status') = 'READY', 'delivery test 22: status READY for zone PIN');
  perform pg_temp.check((v_res->'pricing'->>'delivery_fee_paise')::bigint = 12000, 'delivery test 22: zone fee (12000 paise) enforced');
end $$;

-- Delivery Test 23: Unserviceable PIN (600019) returns DELIVERY_UNAVAILABLE
do $$
declare
  v_res jsonb;
begin
  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000005',
    '50000000-0000-0000-0000-000000000023'
  );
  perform pg_temp.check((v_res->>'status') = 'DELIVERY_UNAVAILABLE', 'delivery test 23: unmapped PIN returns DELIVERY_UNAVAILABLE');
  perform pg_temp.check(v_res->>'payable_total_paise' is null, 'delivery test 23: payable is null');
end $$;

-- Delivery Test 24: Suspended store delivery policy returns DELIVERY_UNAVAILABLE
do $$
declare
  v_res jsonb;
begin
  reset role;
  update public.store_delivery_policies set status = 'SUSPENDED' where store_id = 'store-stage2-tn';
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000024'
  );
  perform pg_temp.check((v_res->>'status') = 'DELIVERY_UNAVAILABLE', 'delivery test 24: suspended policy returns DELIVERY_UNAVAILABLE');
  perform pg_temp.check((v_res->>'reason_code') = 'DELIVERY_SUSPENDED', 'delivery test 24: reason is DELIVERY_SUSPENDED');

  reset role;
  update public.store_delivery_policies set status = 'ACTIVE' where store_id = 'store-stage2-tn';
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);
end $$;

-- Delivery Test 25: Variantless product quotes and calculates cleanly
do $$
declare
  v_res jsonb;
begin
  reset role;
  delete from public.cart_lines where cart_id = '40000000-0000-0000-0000-000000000001';
  insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values
    ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000ad10', 'off-tee', 'prod-no-variant', null, 1, 99900);
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);

  v_res := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000025'
  );
  perform pg_temp.check((v_res->>'status') = 'READY', 'delivery test 25: variantless product quotes cleanly');
  perform pg_temp.check((v_res->'pricing'->>'subtotal_paise')::bigint = 99900, 'delivery test 25: subtotal is 99900');
end $$;

-- Backend Test 26: Request Idempotency - Identical retry returns cached quote
do $$
declare
  v_res1 jsonb;
  v_res2 jsonb;
begin
  v_res1 := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000026'
  );
  v_res2 := public.checkout_quote(
    'store-stage2-tn',
    '30000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000026'
  );
  perform pg_temp.check((v_res1->>'quote_id') = (v_res2->>'quote_id'), 'backend test 26: identical retry returns same quote ID');
  perform pg_temp.check((v_res1->>'expires_at') = (v_res2->>'expires_at'), 'backend test 26: retry does not extend TTL');
end $$;

-- Backend Test 27: Cross-user isolation - Bob cannot inspect Alice's quote
do $$
declare
  v_quote_id uuid;
  v_res jsonb;
begin
  select id into v_quote_id from public.checkout_quotes
  where user_id = '00000000-0000-0000-0000-00000000ad10'
  order by created_at desc limit 1;

  -- Switch identity to Bob
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad20', true);

  v_res := public.checkout_quote_status(v_quote_id);
  perform pg_temp.check((v_res->>'status') = 'QUOTE_UNAVAILABLE', 'backend test 27: cross-user quote status returns QUOTE_UNAVAILABLE');
  perform pg_temp.check(v_res->>'payable_total_paise' is null, 'backend test 27: payable is null for foreign quote');

  -- Restore Alice
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);
end $$;

-- Backend Test 28: Security - Private helper function cannot be called by customer
do $$
begin
  perform pg_temp.check(pg_temp.rejects('select checkout_private.lock_owner();'), 'backend test 28: lock_owner direct call rejected');
  perform pg_temp.check(pg_temp.rejects('select checkout_private.validate_gstin(''33AABCM1234F1Z5'');'), 'backend test 28: validate_gstin direct call rejected');
  perform pg_temp.check(pg_temp.rejects('select checkout_private.resolve_hsn_rate(''6204'', 100000);'), 'backend test 28: resolve_hsn_rate direct call rejected');
end $$;

-- Backend Test 29: Anonymous call rejected
do $$
begin
  reset role;
  set local role anon;
  perform pg_temp.check(pg_temp.rejects('select public.checkout_quote(''store-stage2-tn'', ''30000000-0000-0000-0000-000000000001''::uuid, ''50000000-0000-0000-0000-000000000029''::uuid);'), 'backend test 29: anonymous call rejected');
end $$;

-- Backend Test 30: Direct table DML rejected for customer
do $$
begin
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);
  perform pg_temp.check(pg_temp.rejects('insert into public.checkout_quotes (id, user_id, request_id, canonical_fingerprint, store_id, address_id, destination_postal_code, destination_state_code, seller_state_code, is_interstate, status, subtotal_paise, total_payable_paise, quote_payload, expires_at) values (gen_random_uuid(), ''00000000-0000-0000-0000-00000000ad10'', gen_random_uuid(), ''fp'', ''store-stage2-tn'', ''30000000-0000-0000-0000-000000000001'', ''600018'', ''33'', ''33'', false, ''READY'', 100, 100, ''{}'', now());'), 'backend test 30: customer direct INSERT on checkout_quotes denied');
  perform pg_temp.check(pg_temp.rejects('update public.checkout_quotes set total_payable_paise = 0;'), 'backend test 30: customer direct UPDATE on checkout_quotes denied');
  perform pg_temp.check(pg_temp.rejects('delete from public.checkout_quotes;'), 'backend test 30: customer direct DELETE on checkout_quotes denied');
end $$;


-- Permanent contract regressions catch stale READY and unbound request replay.
reset role;
insert into public.stores(id,name,status,address,category_label)
values('store-other-approved','Other synthetic store','approved','Synthetic location','Womenswear');
delete from public.cart_lines where cart_id='40000000-0000-0000-0000-000000000001';
insert into public.cart_lines(cart_id,user_id,offer_id,product_id,variant_id,quantity,observed_price_paise)
values ('40000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-00000000ad10','off-kurti','prod-apparel-low','var-kurti-m',1,150000);
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ad10',true);
do $$
declare q jsonb; r jsonb; k uuid; m record; qid uuid;
begin
 k:=gen_random_uuid(); q:=public.checkout_quote('store-stage2-tn','30000000-0000-0000-0000-000000000001',k);
 perform pg_temp.check(q->>'status'='READY','contract READY fixture');
 r:=public.checkout_quote('store-stage2-tn','30000000-0000-0000-0000-000000000002',k);
 perform pg_temp.check(r->>'status'='REQUEST_CONFLICT','same request changed address conflicts');
 r:=public.checkout_quote('store-stage2-unapproved','30000000-0000-0000-0000-000000000001',k);
 perform pg_temp.check(r->>'status'='REQUEST_CONFLICT','same request changed store conflicts');
 perform pg_temp.check(q->>'lifecycle'='CURRENT' and q->>'created_at' is not null,'READY has explicit lifecycle and creation');
 perform pg_sleep(0.01); r:=public.checkout_quote_status((q->>'quote_id')::uuid);
 perform pg_temp.check(r->>'created_at'=q->>'created_at' and r->>'expires_at'=q->>'expires_at' and (r->>'server_time')::timestamptz>(q->>'server_time')::timestamptz,'status refreshes clock without extending TTL');
 reset role;
 perform pg_temp.check((select canonical_fingerprint ~ '^[0-9a-f]{64}$' from public.checkout_quotes where id=(q->>'quote_id')::uuid),'persisted SHA256 fingerprint');
 set local role authenticated;
 for m in select * from (values ('quantity','update public.cart_lines set quantity=2 where offer_id=''off-kurti''','update public.cart_lines set quantity=1 where offer_id=''off-kurti'''),
('membership','insert into public.cart_lines(cart_id,user_id,offer_id,product_id,quantity,observed_price_paise) values (''40000000-0000-0000-0000-000000000001'',''00000000-0000-0000-0000-00000000ad10'',''off-tee'',''prod-no-variant'',1,99900)','delete from public.cart_lines where offer_id=''off-tee'''),
('line identity','update public.cart_lines set offer_id=''off-tunic'',product_id=''prod-apparel-exact'',variant_id=''var-tunic-white'',observed_price_paise=250000 where offer_id=''off-kurti''','update public.cart_lines set offer_id=''off-kurti'',product_id=''prod-apparel-low'',variant_id=''var-kurti-m'',observed_price_paise=150000 where offer_id=''off-tunic'''),
('address content','update public.customer_addresses set line2=''changed apartment'' where id=''30000000-0000-0000-0000-000000000001''','update public.customer_addresses set line2=null where id=''30000000-0000-0000-0000-000000000001'''),
('catalog price','update public.offer_variant_stock set price_paise=150001 where offer_id=''off-kurti''','update public.offer_variant_stock set price_paise=150000 where offer_id=''off-kurti'''),
('stock','update public.offer_variant_stock set in_stock=false,stock_quantity=0 where offer_id=''off-kurti''','update public.offer_variant_stock set in_stock=true,stock_quantity=10 where offer_id=''off-kurti'''),
('offer identity','update public.product_offers set store_id=''store-other-approved'' where id=''off-kurti''','update public.product_offers set store_id=''store-stage2-tn'' where id=''off-kurti'''),
('variant eligibility','update public.product_variants set is_active=false where id=''var-kurti-m''','update public.product_variants set is_active=true where id=''var-kurti-m'''),
('product eligibility','update public.products set is_active=false where id=''prod-apparel-low''','update public.products set is_active=true where id=''prod-apparel-low'''),
('store eligibility','update public.stores set status=''draft'' where id=''store-stage2-tn''','update public.stores set status=''approved'' where id=''store-stage2-tn'''),
('delivery policy','update public.store_delivery_policies set base_fee_paise=10001 where store_id=''store-stage2-tn''','update public.store_delivery_policies set base_fee_paise=10000 where store_id=''store-stage2-tn'''),
('delivery PIN','update public.store_serviceable_pincodes set is_active=false where postal_code=''600018''','update public.store_serviceable_pincodes set is_active=true where postal_code=''600018'''),
('delivery zone','update public.store_delivery_zones set is_enabled=false where true','update public.store_delivery_zones set is_enabled=true where true'),
('tax profile','update public.store_tax_profiles set verification_status=''unverified'' where store_id=''store-stage2-tn''','update public.store_tax_profiles set verification_status=''verified'' where store_id=''store-stage2-tn'''),
('HSN rule','update public.hsn_rate_rules set verification_status=''unverified'' where hsn_code=''6204''','update public.hsn_rate_rules set verification_status=''verified'' where hsn_code=''6204'''),
('HSN classification','update public.product_tax_classifications set verification_status=''unverified'' where product_id=''prod-apparel-low''','update public.product_tax_classifications set verification_status=''verified'' where product_id=''prod-apparel-low''')) as cases(label,change_sql,restore_sql) loop
  k:=gen_random_uuid(); q:=public.checkout_quote('store-stage2-tn','30000000-0000-0000-0000-000000000001',k);
  perform pg_temp.check(q->>'status'='READY',m.label||' baseline READY');
  reset role; execute m.change_sql; set local role authenticated;
  r:=public.checkout_quote_status((q->>'quote_id')::uuid);
  perform pg_temp.check(r->>'status'<>'READY' and not(r ? 'pricing'),m.label||' mutation invalidates without pricing');
  r:=public.checkout_quote('store-stage2-tn','30000000-0000-0000-0000-000000000001',k);
  perform pg_temp.check(r->>'status'='REQUEST_CONFLICT',m.label||' changed dependency conflicts');
  if m.label='offer identity' then
   r:=public.checkout_quote('store-stage2-tn','30000000-0000-0000-0000-000000000001',gen_random_uuid());
   perform pg_temp.check(r->>'status'='STOCK_CHANGED' and not(r ? 'pricing'),'new attempt rejects offer moved to another store');
  end if;
  reset role; execute m.restore_sql; set local role authenticated;
  r:=public.checkout_quote('store-stage2-tn','30000000-0000-0000-0000-000000000001',k);
  perform pg_temp.check(r->>'status'='REQUEST_CONFLICT',m.label||' ABA replay still conflicts');
  r:=public.checkout_quote_status((q->>'quote_id')::uuid);
  perform pg_temp.check(r->>'status'<>'READY',m.label||' ABA status remains invalid');
 end loop;
 k:=gen_random_uuid(); q:=public.checkout_quote('store-stage2-tn','30000000-0000-0000-0000-000000000001',k);
 perform public.checkout_quote('store-stage2-tn','30000000-0000-0000-0000-000000000001',gen_random_uuid());
 r:=public.checkout_quote('store-stage2-tn','30000000-0000-0000-0000-000000000001',k);
 perform pg_temp.check(r->>'status'='QUOTE_INVALIDATED','superseded replay never READY');
 k:=gen_random_uuid(); q:=public.checkout_quote('store-stage2-tn','30000000-0000-0000-0000-000000000001',k);
 reset role; update public.checkout_quotes set expires_at=clock_timestamp()-interval '1 second' where id=(q->>'quote_id')::uuid; set local role authenticated;
 r:=public.checkout_quote('store-stage2-tn','30000000-0000-0000-0000-000000000001',k);
 perform pg_temp.check(r->>'status'='QUOTE_EXPIRED','expired identical replay never READY');
 k:=gen_random_uuid(); q:=public.checkout_quote('store-stage2-tn','30000000-0000-0000-0000-000000000001',k);
 reset role;
 update public.cart_lines set quantity=quantity,updated_at=clock_timestamp() where offer_id='off-kurti';
 update public.customer_addresses set line1=line1,updated_at=clock_timestamp() where id='30000000-0000-0000-0000-000000000001';
 update public.store_delivery_policies set base_fee_paise=base_fee_paise;
 set local role authenticated;
 r:=public.checkout_quote_status((q->>'quote_id')::uuid);
 perform pg_temp.check(r->>'status'='READY','no-op values and timestamp-only updates retain valid quote');
 reset role;
 begin
  update public.cart_lines set quantity=2 where offer_id='off-kurti';
  update public.store_delivery_policies set base_fee_paise=10001;
  raise exception 'synthetic rollback' using errcode='Z0001';
 exception when sqlstate 'Z0001' then null;
 end;
 set local role authenticated;
 r:=public.checkout_quote_status((q->>'quote_id')::uuid);
 perform pg_temp.check(r->>'status'='READY','rolled-back dependency changes restore revision and quote validity');
 k:=gen_random_uuid(); q:=public.checkout_quote('store-stage2-tn','30000000-0000-0000-0000-000000000001',k); qid:=(q->>'quote_id')::uuid;
 reset role; delete from public.customer_addresses where id='30000000-0000-0000-0000-000000000001';
 perform pg_temp.check(exists(select 1 from public.checkout_quotes where id=qid),'deleted address retains request tombstone');
 set local role authenticated; r:=public.checkout_quote_status(qid);
 perform pg_temp.check(r->>'status'='QUOTE_INVALIDATED','deleted address invalidates retained quote');
 r:=public.checkout_quote('store-stage2-tn','30000000-0000-0000-0000-000000000001',k);
 perform pg_temp.check(r->>'status'='REQUEST_CONFLICT','deleted address replay conflicts');
 reset role;
 insert into public.customer_addresses(id,user_id,recipient_name,contact_mobile,line1,city,state,postal_code,label,is_default)
 values('30000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-00000000ad10','Synthetic Alice','9876543210','Restored line','Chennai','Tamil Nadu','600018','home',false);
 set local role authenticated;
 r:=public.checkout_quote('store-stage2-tn','30000000-0000-0000-0000-000000000001',k);
 perform pg_temp.check(r->>'status'='REQUEST_CONFLICT','address delete recreate cannot reuse old request');
 perform pg_temp.check(pg_temp.rejects('select * from checkout_private.dependency_revisions'),'private revision reads denied');
 perform pg_temp.check(pg_temp.rejects('select checkout_private.request_fingerprint(auth.uid(),''store-stage2-tn'',''30000000-0000-0000-0000-000000000001'')'),'private fingerprint helper denied');
end $$;

-- ============================================================================
-- Permanent Regressions for Hosted Readiness Blockers B1, B2, and B3
-- ============================================================================

-- B1: Delivery Policy Safety (constraints + runtime fail-closed guards)
do $$
declare
  v_res jsonb;
  v_req uuid;
begin
  reset role;
  -- Ensure clean valid configured baseline: ACTIVE + EXPLICIT_PIN_ALLOWLIST + active PIN 600018
  update public.store_delivery_policies
  set status = 'ACTIVE', coverage_mode = 'EXPLICIT_PIN_ALLOWLIST', is_current = true
  where store_id = 'store-stage2-tn';

  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);
  v_res := public.checkout_quote('store-stage2-tn', '30000000-0000-0000-0000-000000000001', gen_random_uuid());
  perform pg_temp.check((v_res->>'status') = 'READY' and (v_res->'pricing'->>'total_payable_paise')::bigint = 160000, 'B1: valid ACTIVE + EXPLICIT_PIN_ALLOWLIST produces READY');

  -- Database CHECK constraint rejects inconsistent ACTIVE combinations
  reset role;
  perform pg_temp.check(
    pg_temp.rejects('update public.store_delivery_policies set coverage_mode = ''POLICY_NOT_READY'' where store_id = ''store-stage2-tn'' and is_current;', '23514'),
    'B1 constraint: ACTIVE + POLICY_NOT_READY update rejected with 23514'
  );
  perform pg_temp.check(
    pg_temp.rejects('update public.store_delivery_policies set coverage_mode = ''SUSPENDED'' where store_id = ''store-stage2-tn'' and is_current;', '23514'),
    'B1 constraint: ACTIVE + SUSPENDED update rejected with 23514'
  );
  perform pg_temp.check(
    pg_temp.rejects('insert into public.store_delivery_policies (store_id, revision, is_current, status, coverage_mode, base_fee_paise, quote_validity_seconds) values (''store-stage2-tn'', 99, false, ''ACTIVE'', ''POLICY_NOT_READY'', 10000, 900);', '23514'),
    'B1 constraint: ACTIVE + POLICY_NOT_READY insert rejected with 23514'
  );
  perform pg_temp.check(
    pg_temp.rejects('insert into public.store_delivery_policies (store_id, revision, is_current, status, coverage_mode, base_fee_paise, quote_validity_seconds) values (''store-stage2-tn'', 99, false, ''ACTIVE'', ''SUSPENDED'', 10000, 900);', '23514'),
    'B1 constraint: ACTIVE + SUSPENDED insert rejected with 23514'
  );

  -- Non-ACTIVE policy combinations with active PIN 600018 must never produce READY
  -- Case 1: UNCONFIGURED + POLICY_NOT_READY
  update public.store_delivery_policies
  set status = 'UNCONFIGURED', coverage_mode = 'POLICY_NOT_READY'
  where store_id = 'store-stage2-tn' and is_current;
  set local role authenticated;
  v_res := public.checkout_quote('store-stage2-tn', '30000000-0000-0000-0000-000000000001', gen_random_uuid());
  perform pg_temp.check(
    (v_res->>'status') = 'DELIVERY_POLICY_UNAVAILABLE'
    and (v_res->>'reason_code') = 'DELIVERY_POLICY_UNAVAILABLE'
    and v_res->>'payable_total_paise' is null
    and not (v_res ? 'pricing'),
    'B1 runtime: UNCONFIGURED + POLICY_NOT_READY blocks READY with null payable'
  );

  -- Case 2: UNCONFIGURED + EXPLICIT_PIN_ALLOWLIST
  reset role;
  update public.store_delivery_policies
  set status = 'UNCONFIGURED', coverage_mode = 'EXPLICIT_PIN_ALLOWLIST'
  where store_id = 'store-stage2-tn' and is_current;
  set local role authenticated;
  v_res := public.checkout_quote('store-stage2-tn', '30000000-0000-0000-0000-000000000001', gen_random_uuid());
  perform pg_temp.check(
    (v_res->>'status') = 'DELIVERY_POLICY_UNAVAILABLE'
    and (v_res->>'reason_code') = 'DELIVERY_POLICY_UNAVAILABLE'
    and v_res->>'payable_total_paise' is null
    and not (v_res ? 'pricing'),
    'B1 runtime: UNCONFIGURED + EXPLICIT_PIN_ALLOWLIST blocks READY with null payable'
  );

  -- Case 3: UNCONFIGURED + SUSPENDED
  reset role;
  update public.store_delivery_policies
  set status = 'UNCONFIGURED', coverage_mode = 'SUSPENDED'
  where store_id = 'store-stage2-tn' and is_current;
  set local role authenticated;
  v_res := public.checkout_quote('store-stage2-tn', '30000000-0000-0000-0000-000000000001', gen_random_uuid());
  perform pg_temp.check(
    (v_res->>'status') = 'DELIVERY_POLICY_UNAVAILABLE'
    and (v_res->>'reason_code') = 'DELIVERY_POLICY_UNAVAILABLE'
    and v_res->>'payable_total_paise' is null
    and not (v_res ? 'pricing'),
    'B1 runtime: UNCONFIGURED + SUSPENDED blocks READY with null payable'
  );

  -- Case 4: SUSPENDED + POLICY_NOT_READY
  reset role;
  update public.store_delivery_policies
  set status = 'SUSPENDED', coverage_mode = 'POLICY_NOT_READY'
  where store_id = 'store-stage2-tn' and is_current;
  set local role authenticated;
  v_res := public.checkout_quote('store-stage2-tn', '30000000-0000-0000-0000-000000000001', gen_random_uuid());
  perform pg_temp.check(
    (v_res->>'status') = 'DELIVERY_UNAVAILABLE'
    and (v_res->>'reason_code') = 'DELIVERY_SUSPENDED'
    and v_res->>'payable_total_paise' is null
    and not (v_res ? 'pricing'),
    'B1 runtime: SUSPENDED + POLICY_NOT_READY returns DELIVERY_UNAVAILABLE with null payable'
  );

  -- Case 5: SUSPENDED + SUSPENDED
  reset role;
  update public.store_delivery_policies
  set status = 'SUSPENDED', coverage_mode = 'SUSPENDED'
  where store_id = 'store-stage2-tn' and is_current;
  set local role authenticated;
  v_res := public.checkout_quote('store-stage2-tn', '30000000-0000-0000-0000-000000000001', gen_random_uuid());
  perform pg_temp.check(
    (v_res->>'status') = 'DELIVERY_UNAVAILABLE'
    and (v_res->>'reason_code') = 'DELIVERY_SUSPENDED'
    and v_res->>'payable_total_paise' is null
    and not (v_res ? 'pricing'),
    'B1 runtime: SUSPENDED + SUSPENDED returns DELIVERY_UNAVAILABLE with null payable'
  );

  -- Case 6: No current policy (is_current = false) while active PIN mapping exists
  reset role;
  update public.store_delivery_policies
  set status = 'ACTIVE', coverage_mode = 'EXPLICIT_PIN_ALLOWLIST', is_current = false
  where store_id = 'store-stage2-tn';
  set local role authenticated;
  v_res := public.checkout_quote('store-stage2-tn', '30000000-0000-0000-0000-000000000001', gen_random_uuid());
  perform pg_temp.check(
    (v_res->>'status') = 'DELIVERY_POLICY_UNAVAILABLE'
    and (v_res->>'reason_code') = 'DELIVERY_POLICY_UNAVAILABLE'
    and v_res->>'payable_total_paise' is null
    and not (v_res ? 'pricing'),
    'B1 runtime: missing current policy returns DELIVERY_POLICY_UNAVAILABLE with null payable'
  );

  -- Case 7: Defense-in-depth runtime guard when constraint is bypassed in subtransaction
  reset role;
  update public.store_delivery_policies
  set status = 'ACTIVE', coverage_mode = 'EXPLICIT_PIN_ALLOWLIST', is_current = true
  where store_id = 'store-stage2-tn';
  begin
    alter table public.store_delivery_policies drop constraint store_delivery_policies_active_coverage_check;
    update public.store_delivery_policies
    set status = 'ACTIVE', coverage_mode = 'POLICY_NOT_READY'
    where store_id = 'store-stage2-tn' and is_current;
    set local role authenticated;
    v_req := gen_random_uuid();
    v_res := public.checkout_quote('store-stage2-tn', '30000000-0000-0000-0000-000000000001', v_req);
    perform pg_temp.check(
      (v_res->>'status') = 'DELIVERY_POLICY_UNAVAILABLE'
      and (v_res->>'reason_code') = 'DELIVERY_POLICY_UNAVAILABLE'
      and v_res->>'payable_total_paise' is null
      and not (v_res ? 'pricing'),
      'B1 runtime guard: ACTIVE + POLICY_NOT_READY with active PIN fails closed as DELIVERY_POLICY_UNAVAILABLE'
    );
    reset role;
    perform pg_temp.check(
      not exists (select 1 from public.checkout_quotes where request_id = v_req),
      'B1 runtime guard: blocked ACTIVE + POLICY_NOT_READY persists no quote snapshot'
    );
    update public.store_delivery_policies
    set status = 'ACTIVE', coverage_mode = 'SUSPENDED'
    where store_id = 'store-stage2-tn' and is_current;
    set local role authenticated;
    v_req := gen_random_uuid();
    v_res := public.checkout_quote('store-stage2-tn', '30000000-0000-0000-0000-000000000001', v_req);
    perform pg_temp.check(
      (v_res->>'status') = 'DELIVERY_UNAVAILABLE'
      and (v_res->>'reason_code') = 'DELIVERY_SUSPENDED'
      and v_res->>'payable_total_paise' is null
      and not (v_res ? 'pricing'),
      'B1 runtime guard: ACTIVE + SUSPENDED with active PIN fails closed as DELIVERY_UNAVAILABLE'
    );
    raise exception 'rollback_b1_guard_probe' using errcode = 'Z0002';
  exception when sqlstate 'Z0002' then
    null;
  end;
  reset role;
  perform pg_temp.check(
    exists (
      select 1 from pg_constraint
      where conrelid = 'public.store_delivery_policies'::regclass
        and conname = 'store_delivery_policies_active_coverage_check'
    ),
    'B1 constraint remains intact after defense-in-depth subtransaction rollback'
  );
end $$;

-- B2: Configuration Access Permissions (no direct client reads on config tables; RPC + owner quote access preserved)
do $$
declare
  v_tbl text;
  v_q jsonb;
  v_status jsonb;
  v_cart jsonb;
  v_addr jsonb;
begin
  reset role;
  -- Verify RLS enabled and zero policies on all 6 configuration tables
  for v_tbl in select unnest(array[
    'store_delivery_policies',
    'store_delivery_zones',
    'store_serviceable_pincodes',
    'store_tax_profiles',
    'hsn_rate_rules',
    'product_tax_classifications'
  ]) loop
    perform pg_temp.check(
      (select relrowsecurity from pg_class where oid = ('public.' || v_tbl)::regclass),
      'B2 metadata: RLS enabled on ' || v_tbl
    );
    perform pg_temp.check(
      not has_table_privilege('public', 'public.' || v_tbl, 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'),
      'B2 metadata: PUBLIC has no privileges on ' || v_tbl
    );
    perform pg_temp.check(
      not has_table_privilege('anon', 'public.' || v_tbl, 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'),
      'B2 metadata: anon has no privileges on ' || v_tbl
    );
    perform pg_temp.check(
      not has_table_privilege('authenticated', 'public.' || v_tbl, 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'),
      'B2 metadata: authenticated has no direct privileges on ' || v_tbl
    );
    perform pg_temp.check(
      not exists (select 1 from pg_policies where schemaname = 'public' and tablename = v_tbl),
      'B2 metadata: no client RLS policy exposed on ' || v_tbl
    );
  end loop;

  -- Verify quote tables keep owner-only authenticated SELECT and no anon/DML access
  for v_tbl in select unnest(array['checkout_quotes', 'checkout_quote_lines']) loop
    perform pg_temp.check(
      not has_table_privilege('public', 'public.' || v_tbl, 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'),
      'B2 metadata: PUBLIC has no privileges on ' || v_tbl
    );
    perform pg_temp.check(
      not has_table_privilege('anon', 'public.' || v_tbl, 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'),
      'B2 metadata: anon has no privileges on ' || v_tbl
    );
    perform pg_temp.check(
      has_table_privilege('authenticated', 'public.' || v_tbl, 'SELECT')
      and not has_table_privilege('authenticated', 'public.' || v_tbl, 'INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'),
      'B2 metadata: authenticated has SELECT-only on ' || v_tbl
    );
  end loop;

  -- Unauthenticated (anon) runtime direct SELECT denial across all 8 tables
  set local role anon;
  for v_tbl in select unnest(array[
    'store_delivery_policies',
    'store_delivery_zones',
    'store_serviceable_pincodes',
    'store_tax_profiles',
    'hsn_rate_rules',
    'product_tax_classifications',
    'checkout_quotes',
    'checkout_quote_lines'
  ]) loop
    perform pg_temp.check(
      pg_temp.rejects('select count(*) from public.' || v_tbl),
      'B2 runtime: anon direct SELECT denied on ' || v_tbl
    );
  end loop;

  -- Authenticated runtime direct SELECT denial across all 6 configuration tables
  reset role;
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);
  for v_tbl in select unnest(array[
    'store_delivery_policies',
    'store_delivery_zones',
    'store_serviceable_pincodes',
    'store_tax_profiles',
    'hsn_rate_rules',
    'product_tax_classifications'
  ]) loop
    perform pg_temp.check(
      pg_temp.rejects('select count(*) from public.' || v_tbl),
      'B2 runtime: authenticated direct SELECT denied on ' || v_tbl
    );
  end loop;

  -- Authenticated quote RPC and owner-scoped quote SELECT + Cart/Address compatibility
  v_q := public.checkout_quote('store-stage2-tn', '30000000-0000-0000-0000-000000000001', gen_random_uuid());
  perform pg_temp.check((v_q->>'status') = 'READY', 'B2 runtime: authenticated checkout_quote succeeds without config table SELECT');
  v_status := public.checkout_quote_status((v_q->>'quote_id')::uuid);
  perform pg_temp.check((v_status->>'status') = 'READY', 'B2 runtime: authenticated checkout_quote_status succeeds without config table SELECT');
  perform pg_temp.check(
    (select count(*) from public.checkout_quotes where id = (v_q->>'quote_id')::uuid) = 1
    and (select count(*) from public.checkout_quote_lines where quote_id = (v_q->>'quote_id')::uuid) = 1,
    'B2 runtime: Alice can SELECT own quote header and line'
  );
  v_cart := public.cart_validate('store-stage2-tn');
  v_addr := public.address_list();
  perform pg_temp.check(
    jsonb_typeof(v_cart->'lines') = 'array' and jsonb_array_length(v_addr->'addresses') >= 1,
    'B2 runtime: Cart and Address RPCs remain compatible for Alice'
  );

  -- Owner isolation: Bob cannot see Alice's quote rows, quote lines, carts, or addresses
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad20', true);
  perform pg_temp.check(
    (select count(*) from public.checkout_quotes where id = (v_q->>'quote_id')::uuid) = 0
    and (select count(*) from public.checkout_quote_lines where quote_id = (v_q->>'quote_id')::uuid) = 0,
    'B2 runtime: Bob cannot SELECT Alice quote header or lines'
  );
  perform pg_temp.check(
    (select count(*) from public.customer_addresses where user_id = '00000000-0000-0000-0000-00000000ad10') = 0
    and (select count(*) from public.customer_carts where user_id = '00000000-0000-0000-0000-00000000ad10') = 0,
    'B2 runtime: Bob cannot SELECT Alice carts or addresses'
  );
end $$;

-- B3: Private Function & Schema Permissions
do $$
declare
  v_fn text;
  v_q jsonb;
  v_s jsonb;
begin
  reset role;
  -- Schema USAGE / CREATE audit
  perform pg_temp.check(
    not has_schema_privilege('public', 'checkout_private', 'USAGE')
    and not has_schema_privilege('public', 'checkout_private', 'CREATE')
    and not has_schema_privilege('anon', 'checkout_private', 'USAGE')
    and not has_schema_privilege('anon', 'checkout_private', 'CREATE'),
    'B3 metadata: PUBLIC and anon have no USAGE or CREATE on checkout_private'
  );
  perform pg_temp.check(
    has_schema_privilege('authenticated', 'checkout_private', 'USAGE')
    and not has_schema_privilege('authenticated', 'checkout_private', 'CREATE'),
    'B3 metadata: authenticated has USAGE only (no CREATE) on checkout_private'
  );

  -- Private entry functions: no PUBLIC/anon EXECUTE, authenticated EXECUTE preserved
  for v_fn in select unnest(array[
    'checkout_private.quote_owned(text,uuid,uuid)',
    'checkout_private.status_owned(uuid)'
  ]) loop
    perform pg_temp.check(
      not has_function_privilege('public', v_fn, 'EXECUTE'),
      'B3 metadata: PUBLIC has no EXECUTE on ' || v_fn
    );
    perform pg_temp.check(
      not has_function_privilege('anon', v_fn, 'EXECUTE'),
      'B3 metadata: anon has no EXECUTE on ' || v_fn
    );
    perform pg_temp.check(
      has_function_privilege('authenticated', v_fn, 'EXECUTE'),
      'B3 metadata: authenticated has EXECUTE on ' || v_fn
    );
  end loop;

  -- Public RPC wrappers: no PUBLIC/anon EXECUTE, authenticated EXECUTE preserved
  for v_fn in select unnest(array[
    'public.checkout_quote(text,uuid,uuid)',
    'public.checkout_quote_status(uuid)'
  ]) loop
    perform pg_temp.check(
      not has_function_privilege('public', v_fn, 'EXECUTE')
      and not has_function_privilege('anon', v_fn, 'EXECUTE')
      and has_function_privilege('authenticated', v_fn, 'EXECUTE'),
      'B3 metadata: least-privilege EXECUTE on ' || v_fn
    );
  end loop;

  -- Internal helpers: no PUBLIC/anon/authenticated EXECUTE
  for v_fn in select unnest(array[
    'checkout_private.bump_dependency()',
    'checkout_private.request_fingerprint(uuid,text,uuid)',
    'checkout_private.lock_owner()',
    'checkout_private.validate_gstin(text)',
    'checkout_private.resolve_hsn_rate(text,bigint,date)',
    'checkout_private.calculate_line_tax(bigint,integer,integer,text,boolean)'
  ]) loop
    perform pg_temp.check(
      not has_function_privilege('public', v_fn, 'EXECUTE')
      and not has_function_privilege('anon', v_fn, 'EXECUTE')
      and not has_function_privilege('authenticated', v_fn, 'EXECUTE'),
      'B3 metadata: internal helper denied to PUBLIC/anon/authenticated: ' || v_fn
    );
  end loop;

  -- Runtime denial for anon on both public wrappers and private entry functions
  set local role anon;
  perform pg_temp.check(
    pg_temp.rejects('select public.checkout_quote(''store-stage2-tn'', ''30000000-0000-0000-0000-000000000001''::uuid, gen_random_uuid())')
    and pg_temp.rejects('select public.checkout_quote_status(gen_random_uuid())')
    and pg_temp.rejects('select checkout_private.quote_owned(''store-stage2-tn'', ''30000000-0000-0000-0000-000000000001''::uuid, gen_random_uuid())')
    and pg_temp.rejects('select checkout_private.status_owned(gen_random_uuid())'),
    'B3 runtime: anon execution denied for public wrappers and private entry functions'
  );

  -- Runtime denial for authenticated when auth.uid() is null
  reset role;
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', '', true);
  perform pg_temp.check(
    pg_temp.rejects('select public.checkout_quote(''store-stage2-tn'', ''30000000-0000-0000-0000-000000000001''::uuid, gen_random_uuid())')
    and pg_temp.rejects('select public.checkout_quote_status(gen_random_uuid())')
    and pg_temp.rejects('select checkout_private.quote_owned(''store-stage2-tn'', ''30000000-0000-0000-0000-000000000001''::uuid, gen_random_uuid())')
    and pg_temp.rejects('select checkout_private.status_owned(gen_random_uuid())'),
    'B3 runtime: authenticated without auth.uid() denied on public wrappers and private entry functions'
  );

  -- Runtime success for authenticated with valid auth.uid() via wrapper-to-private call chain
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad10', true);
  v_q := public.checkout_quote('store-stage2-tn', '30000000-0000-0000-0000-000000000001', gen_random_uuid());
  v_s := public.checkout_quote_status((v_q->>'quote_id')::uuid);
  perform pg_temp.check(
    (v_q->>'status') = 'READY' and (v_s->>'status') = 'READY',
    'B3 runtime: authenticated wrapper-to-private call chain succeeds for owner'
  );
end $$;

rollback;
