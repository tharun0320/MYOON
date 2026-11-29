# MYOON — Checkout Stage 2 Gate C Synthetic Fixture & Acceptance Specification

**Document Date:** 9 November 2026  
**Repository:** `C:\Users\Tharun\customer_app`  
**Target Environment:** Supabase Development Backend `wearnow-customer-dev` (`lwjkngivfhgkliqiucwv`, `ap-south-1`)  
**Proposal Reference:** `supabase/proposals/010_checkout_quotes.sql` (SHA-256: `1C70454E856BC80F03FF4A9C8667BBED8D208F764ED91BE75CD3C8E44C81F41D`)  
**Status:** DRAFT SPECIFICATION — READ-ONLY / LOCAL VERIFICATION ONLY (DO NOT EXECUTE ON HOSTED DATABASE)

---

## 1. Executive Summary & Objective

Predeployment Gate C governs the creation of synthetic test fixtures and the execution of authenticated acceptance tests for Checkout Stage 2 quotes. In previous assessments (`MYOON_CHECKOUT_STAGE2_PREDEPLOY_GATES.md`), Gate C was held (**FAIL AS WRITTEN / HOLD**) due to critical gaps in the illustrative B4 test snippets:
1. **Broken Foreign-Key Dependencies:** Classification inserts targeted non-existent products and omitted required offers, variant stock, and cart entities.
2. **Absence of User Identity Isolation:** Snippets lacked an authenticated identity contract and risked colliding with or mutating existing customer data.
3. **Flawed Statutory Provenance:** Apparel tax thresholds cited obsolete 2017 notifications and 2024 dates instead of current 2025 CBIC notifications.
4. **Discovery Exposure:** Approved fixture stores risked polluting customer Home/Search discovery surfaces without a lifecycle isolation and retirement plan.

This specification provides the **reconciled, dependency-ordered synthetic fixture manifest** and **acceptance test plan** required to achieve Gate C readiness, using synthetic data only.

---

## 2. Gate C Blocker Analysis & Corrections

### 2.1 Foreign-Key Dependencies & Catalog Relationship Order

In the original B4 snippet F, rows were inserted into `public.product_tax_classifications` for `prod-apparel-low`, `prod-apparel-high`, `prod-accessory`, and `prod-exempt`. Because `product_tax_classifications.product_id` enforces a foreign key constraint to `public.products(id)`, executing snippet F directly results in a PostgreSQL foreign-key violation.

Furthermore, a checkout quote cannot reach `READY` status from a tax classification alone:
- `checkout_private.quote_owned` queries `customer_carts` and `cart_lines` for the current user and target store.
- It validates that each cart line joins to `product_offers` where `is_active = true` and `in_stock = true`.
- For items with variants, it verifies stock availability in `offer_variant_stock`.
- It requires an active delivery address in `customer_addresses` with a valid destination PIN code matching `store_serviceable_pincodes`.

**Correction:**  
The synthetic fixture manifest is strictly ordered by foreign key dependencies:
$$\text{Store} \longrightarrow \begin{cases} \text{Tax Profile} \\ \text{Delivery Policy} \longrightarrow \text{Delivery Zone} \longrightarrow \text{Serviceable PINs} \end{cases}$$
$$\text{HSN Rules} \longrightarrow \text{Products} \longrightarrow \text{Variants} \longrightarrow \text{Offers} \longrightarrow \text{Variant Stock} \longrightarrow \text{Tax Classifications}$$
$$\text{Customer Address} \longrightarrow \text{Store-Scoped Customer Cart} \longrightarrow \text{Cart Lines} \longrightarrow \text{Quote Request}$$

### 2.2 Statutory HSN & GSTIN Provenance Reconciliation

#### A. HSN 6204 (Womenswear Apparel) & HSN 6403 (Footwear)
- **Prior Flaw:** B4 cited Notification No. 01/2017-CT(R) dated `2024-01-01` for the ₹2,500 rate split (5% $\le$ ₹2,500; 18% $>$ ₹2,500). Notification 01/2017 originally established a ₹1,000 threshold at 5% / 12%.
- **Correct Statutory Authority:** Ministry of Finance Notification No. 09/2025-Central Tax (Rate) and Notification No. 09/2025-Integrated Tax (Rate), dated 17 September 2025 and effective **22 September 2025**, established the ₹2,500 threshold:
  - Value $\le$ ₹2,500: 5% (500 basis points)
  - Value $>$ ₹2,500: 18% (1800 basis points)
  - For footwear (HSN 6403/6404), the threshold applies per pair; test unit prices represent single pairs.
- **Correction:** `effective_from` is set to `2025-09-22` with `source_notification = 'Notification No. 09/2025-CT(R)'`.

#### B. HSN 4202 (Handbags & Accessories)
- Falls under standard 18% GST (1800 basis points) under Schedule III, Entry 124 of Notification No. 01/2017-CT(R).

#### C. Exemption Handling
- The B4 snippet included `prod-exempt` (`is_exempt = true`). In statutory GST, garment exemptions require specific notification backing (e.g. unbranded handloom khadi certified by KVIC).
- **Correction:** `prod-exempt` is **omitted** from the minimal hosted smoke test. It is retained only in offline unit test suites (`checkout_quotes_local_only.sql`) as a technical arithmetic branch check.

#### D. GSTIN Provenance
- The identifier `33AABCM1234F1Z4` is mathematically valid under the Indian GSTIN format:
  - State code: `33` (Tamil Nadu)
  - PAN structure: `AABCM1234F` (synthetic entity)
  - Entity code: `1`
  - Default check character: `Z`
  - Mod-36 checksum: `4` (verified via `checkout_private.validate_gstin`)
- **Correction:** The legal name explicitly states `(Synthetic Test Exception)`. The documentation and test metadata certify this as an **offline mathematical test exception**, not an assigned or verified merchant taxpayer.

### 2.3 User Identity & Customer Data Isolation

1. **Hosted Development Target (`lwjkngivfhgkliqiucwv`):**
   - The hosted development database currently contains **1 real customer Cart**, **0 addresses**, and real development `auth.users` records.
   - **Strict Guardrail:** Under no circumstances will tests fabricate synthetic `auth.users` rows, switch physical phone credentials, or mutate the existing customer Cart.
2. **Local / Offline Docker Isolation:**
   - Synthetic user UUID `00000000-0000-0000-0000-00000000ad99` is used exclusively in offline disposable PostgreSQL containers.
3. **Hosted Dev Gate C Execution (When Separately Authorized):**
   - Acceptance tests must bind to an *already authorized development authenticated session* (the developer test account).
   - The test Cart is strictly bound to `store-stage2-tn`. The existing customer Cart belongs to a different store and remains untouched.

### 2.4 Catalog Discovery Isolation & Controlled Lifecycle

1. **Discovery Contamination Risk:**
   - Any store with `status = 'approved'` and active products is indexed by Home Screen sections and Search RPCs.
2. **Safeguards During Test Window:**
   - Store metadata: `is_demo = true` and `name = 'Stage 2 TN Boutique (Synthetic Test Only)'`.
   - Category: `category_label = 'Womenswear'`.
   - Bounded duration: Acceptance tests run within an authorized, quiet development maintenance window.
3. **Controlled Retirement / Deactivation Lifecycle:**
   - Deleting store/policy records is prohibited because quote records retain foreign keys (`checkout_quotes.store_id`, `policy_id`, `tax_profile_id`).
   - Upon test completion, the fixture entities are retired via soft-deactivation:
     ```sql
     update public.stores set status = 'suspended' where id = 'store-stage2-tn';
     update public.store_delivery_policies set status = 'SUSPENDED', is_current = false where id = '10000000-0000-0000-0000-000000000001';
     update public.product_offers set is_active = false where store_id = 'store-stage2-tn';
     ```
   - Test Cart lines and test delivery addresses are purged through standard authenticated client APIs, preserving historical quote snapshots.

---

## 3. Minimal Dependency-Ordered Synthetic Fixture Manifest

The following SQL defines the exact minimal synthetic fixture set required for one intra-state `READY` quote and denial verification.

```sql
-- ============================================================================
-- GATE C MINIMAL SYNTHETIC ACCEPTANCE FIXTURE MANIFEST
-- Target: wearnow-customer-dev (lwjkngivfhgkliqiucwv)
-- Dependency Order: Store -> Tax Profile -> Policy -> Zones -> PINs -> HSN -> Catalog
-- ============================================================================

-- 1. Synthetic Store Entity (Demo Flagged)
insert into public.stores (
  id, name, status, address, category_label, is_demo, is_verified
) values (
  'store-stage2-tn',
  'Stage 2 TN Boutique (Synthetic Test Only)',
  'approved',
  'Alwarpet, Chennai',
  'Womenswear',
  true,
  false
);

-- 2. Store Tax Profile (Tamil Nadu 33, Inclusive Tax Model, 18% Delivery Tax)
insert into public.store_tax_profiles (
  store_id, revision, is_current, legal_name, trade_name, gstin, gst_registered,
  seller_state_code, taxpayer_type, tax_model, delivery_tax_rate_basis_points,
  tax_invoice_eligible, verification_status, verified_at, verification_source
) values (
  'store-stage2-tn',
  1,
  true,
  'Stage 2 TN Boutique Pvt Ltd (Synthetic Test Exception)',
  'Stage 2 TN Boutique',
  '33AABCM1234F1Z4',
  true,
  '33',                 -- Tamil Nadu
  'regular',
  'inclusive',          -- Retail price includes GST
  1800,                 -- 18% GST on delivery service
  true,
  'verified',
  now(),
  'Synthetic Development Fixture'
);

-- 3. Store Delivery Policy (B1-Compliant ACTIVE + EXPLICIT_PIN_ALLOWLIST)
insert into public.store_delivery_policies (
  id, store_id, revision, is_current, status, coverage_mode,
  base_fee_paise, min_order_paise, free_delivery_threshold_paise,
  quote_validity_seconds, approval_notes
) values (
  '10000000-0000-0000-0000-000000000001',
  'store-stage2-tn',
  1,
  true,
  'ACTIVE',
  'EXPLICIT_PIN_ALLOWLIST',
  10000,                -- ₹100.00 base delivery fee
  50000,                -- ₹500.00 minimum order requirement
  300000,               -- ₹3,000.00 free delivery threshold
  900,                  -- 15 minutes TTL
  'Synthetic test policy authorized for dev testing only'
);

-- 4. Delivery Zone (Central Chennai Override)
insert into public.store_delivery_zones (
  id, policy_id, code, name, fee_override_paise, is_enabled
) values (
  '20000000-0000-0000-0000-000000000001',
  '10000000-0000-0000-0000-000000000001',
  'zone-central',
  'Central Chennai',
  12000,                -- ₹120.00 zone fee
  true
);

-- 5. Serviceable PIN Codes (Intra-State, Inter-State, Overrides, Denial Boundary)
insert into public.store_serviceable_pincodes (
  policy_id, postal_code, zone_id, fee_override_paise, destination_state_code, is_active
) values
  ('10000000-0000-0000-0000-000000000001', '600018', null, null, '33', true),          -- Intra-state TN, Base Fee ₹100
  ('10000000-0000-0000-0000-000000000001', '600028', null, 6000, '33', true),          -- Intra-state TN, PIN Override ₹60
  ('10000000-0000-0000-0000-000000000001', '600004', '20000000-0000-0000-0000-000000000001', null, '33', true), -- Intra-state TN, Zone Fee ₹120
  ('10000000-0000-0000-0000-000000000001', '560001', null, 15000, '29', true);         -- Inter-state KA, Override ₹150
-- Note: '600019' is intentionally unmapped to test DELIVERY_UNAVAILABLE

-- 6. Statutory HSN Rate Rules (Reconciled with Notification 09/2025-CT(R))
insert into public.hsn_rate_rules (
  hsn_code, description, min_piece_price_paise, max_piece_price_paise,
  rate_basis_points, effective_from, effective_to, verification_status, source_notification
) values
  ('6204', 'Womenswear apparel <= Rs 2,500', 0, 250000, 500, '2025-09-22', null, 'verified', 'Notification No. 09/2025-CT(R)'),
  ('6204', 'Womenswear apparel > Rs 2,500', 250001, null, 1800, '2025-09-22', null, 'verified', 'Notification No. 09/2025-CT(R)'),
  ('4202', 'Handbags & leather goods', 0, null, 1800, '2024-01-01', null, 'verified', 'Notification No. 01/2017-CT(R)');

-- 7. Synthetic Catalog Entities (Resolves Foreign Keys)
insert into public.products (id, name, description) values
  ('prod-apparel-low', 'Cotton Kurti (Synthetic)', 'Everyday wear cotton kurti <= Rs 2500'),
  ('prod-apparel-high', 'Kanchipuram Silk Saree (Synthetic)', 'Pure silk saree > Rs 2500'),
  ('prod-accessory', 'Leather Handbag (Synthetic)', 'Classic shoulder bag');

insert into public.product_variants (id, product_id, color_name) values
  ('var-kurti-m', 'prod-apparel-low', 'Indigo'),
  ('var-saree-gold', 'prod-apparel-high', 'Gold & Red'),
  ('var-bag-tan', 'prod-accessory', 'Tan');

insert into public.product_offers (
  id, product_id, store_id, price_paise, currency, in_stock, is_active
) values
  ('off-kurti', 'prod-apparel-low', 'store-stage2-tn', 150000, 'INR', true, true),   -- ₹1,500.00 (5% slab)
  ('off-saree', 'prod-apparel-high', 'store-stage2-tn', 350000, 'INR', true, true),  -- ₹3,500.00 (18% slab)
  ('off-bag', 'prod-accessory', 'store-stage2-tn', 120000, 'INR', true, true);      -- ₹1,200.00 (18% flat)

insert into public.offer_variant_stock (
  offer_id, product_id, variant_id, in_stock, stock_quantity, price_paise
) values
  ('off-kurti', 'prod-apparel-low', 'var-kurti-m', true, 10, 150000),
  ('off-saree', 'prod-apparel-high', 'var-saree-gold', true, 5, 350000),
  ('off-bag', 'prod-accessory', 'var-bag-tan', true, 4, 120000);

-- 8. Product Tax Classifications (Safe FK Target)
insert into public.product_tax_classifications (
  product_id, variant_id, hsn_code, is_exempt, verification_status
) values
  ('prod-apparel-low', null, '6204', false, 'verified'),
  ('prod-apparel-high', null, '6204', false, 'verified'),
  ('prod-accessory', null, '4202', false, 'verified');
```

---

## 4. Expected Acceptance Calculations & Assertions

### Scenario 1: Baseline READY Quote (Intra-State Chennai)
- **Cart Contents:** 1x Cotton Kurti (`prod-apparel-low`), Unit Price = ₹1,500.00 (150,000 paise).
- **Destination Address:** Postal Code `600018` (Alwarpet, TN).
- **Subtotal ($S$):** 150,000 paise.
- **Minimum Order Check:** $150,000 \ge 50,000$ (Pass).
- **Free Delivery Check:** $150,000 < 300,000 \implies$ Delivery fee $F = 10,000$ paise (₹100.00).
- **Merchandise Tax Calculation (Inclusive 5%):**
  $$\text{Taxable Value} = \text{round}\left(\frac{150000 \times 10000}{10000 + 500}\right) = \text{round}(142857.14) = 142857 \text{ paise}$$
  $$\text{Goods Tax} = 150000 - 142857 = 7143 \text{ paise}$$
  $$\text{CGST} = \lceil 7143 / 2 \rceil = 3572 \text{ paise}, \quad \text{SGST} = 3571 \text{ paise}, \quad \text{IGST} = 0$$
- **Delivery Tax Calculation (Inclusive 18% on ₹100 fee):**
  $$\text{Delivery Taxable} = \text{round}\left(\frac{10000 \times 10000}{10000 + 1800}\right) = \text{round}(8474.58) = 8475 \text{ paise}$$
  $$\text{Delivery Tax} = 10000 - 8475 = 1525 \text{ paise}$$
  $$\text{Delivery CGST} = 763 \text{ paise}, \quad \text{Delivery SGST} = 762 \text{ paise}, \quad \text{Delivery IGST} = 0$$
- **Total Payable:**
  $$\text{Total Payable} = S + F = 150000 + 10000 = 160000 \text{ paise (₹1,600.00)}$$
- **Total Informational Tax:** $7143 + 1525 = 8668$ paise (returned as informational metadata; not added again to payable).
- **Expected Quote Status:** `READY`.

### Scenario 2: Unserviceable Postal Code Denial
- **Destination Address:** Postal Code `600019` (Thiruvottiyur, TN).
- **Assertion:** `status = 'DELIVERY_UNAVAILABLE'`, `reason_code = 'DELIVERY_UNAVAILABLE'`. Total payable is `null`.

### Scenario 3: Minimum Order Shortfall Denial
- **Cart Contents:** Item priced at ₹400.00 ($40,000 < 50,000$ paise).
- **Assertion:** `status = 'MINIMUM_ORDER_NOT_MET'`, `reason_code = 'MINIMUM_ORDER_NOT_MET'`. Returns shortfall amount `10000` paise.

### Scenario 4: Inactive Delivery Policy Safety (B1 Guard Verification)
- **Mutation:** Update policy `status = 'SUSPENDED'`.
- **Assertion:** `status = 'DELIVERY_POLICY_UNAVAILABLE'`. Total payable is `null`.

---

## 5. Teardown & History Preservation Protocol

Upon completing Gate C acceptance testing, the following sequence preserves audit integrity while isolating discovery:

1. **Client Layer Cleanup:**
   - Call standard authenticated RPC `public.cart_clear('store-stage2-tn')`.
   - Delete the test customer address via `public.customer_addresses` API.
2. **Catalog & Policy Retirement (SQL Execution):**
   ```sql
   -- Retire store from discovery
   update public.stores set status = 'suspended' where id = 'store-stage2-tn';
   -- Deactivate policy
   update public.store_delivery_policies set status = 'SUSPENDED', is_current = false
   where id = '10000000-0000-0000-0000-000000000001';
   -- Deactivate offers
   update public.product_offers set is_active = false where store_id = 'store-stage2-tn';
   ```
3. **Audit History Retained:**
   - Rows in `public.checkout_quotes` and `public.checkout_quote_lines` are retained as immutable audit records.
   - Revision entries in `checkout_private.dependency_revisions` remain intact.
   - The existing customer Cart row remains untouched throughout the lifecycle.

---

## 6. Readiness Assessment Verdict

| Gate C Dimension | Prior Status | Current Specification Status | Resolution |
|---|---|---|---|
| **Foreign-Key Dependencies** | FAILED | **RESOLVED** | Full catalog entities (`products`, `variants`, `offers`, `stock`) defined in dependency order. |
| **Identity & Cart Isolation** | FAILED | **RESOLVED** | Uses authorized developer test session; strictly store-scoped; zero customer Cart mutations. |
| **Statutory HSN Provenance** | FAILED | **RESOLVED** | Reconciled to CBIC Notification 09/2025-CT(R) (effective 2025-09-22, ₹2,500 split). |
| **GSTIN Provenance** | FAILED | **RESOLVED** | Explicitly documented as synthetic arithmetic test exception; legal name clearly labeled. |
| **Discovery Containment** | FAILED | **RESOLVED** | `is_demo = true`, synthetic labeling, and documented soft-deactivation teardown protocol. |

**Gate C Status:** **SPECIFICATION COMPLETE & READY FOR PRE-MIGRATION REVIEW (HOLD EXECUTION UNTIL GATE B COMPLETION).**
