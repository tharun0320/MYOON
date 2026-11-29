# MYOON — Checkout Stage 2 B4 Configuration & Architecture Decision Review

Assessment date: 9 November 2026. Repository: `C:/Users/Tharun/customer_app`.  
Baseline HEAD: `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e`.  
Proposal 010 SQL SHA-256: `1C70454E856BC80F03FF4A9C8667BBED8D208F764ED91BE75CD3C8E44C81F41D`.

---

## 1. Executive Recommendation

### Current Status
Blockers **B1, B2, and B3** are resolved and verified in local isolation:
- **B1 (Delivery Policy Safety):** Active policies with incomplete coverage (`POLICY_NOT_READY` or non-allowlist modes) fail closed via database CHECK constraint (`store_delivery_policies_active_coverage_check`) and runtime guards in [`checkout_private.quote_owned`](../supabase/proposals/010_checkout_quotes.sql).
- **B2 (Configuration Access Permissions):** Public and customer direct `SELECT` grants and permissive `USING (true)` RLS policies on all six delivery and tax configuration tables were revoked. Tables are private default-deny, evaluated solely by privileged `SECURITY DEFINER` quote routines. Authenticated owner `SELECT` on quotes and quote lines is preserved.
- **B3 (Private Function Permissions):** Default `PUBLIC` and `anon` execution privileges on `checkout_private` entry routines and public wrappers were explicitly revoked; execution is granted strictly to `authenticated`.
- **Harness & Rehearsal:** The local PostgreSQL 17.11 harness and hosted-baseline rehearsal both pass **830 assertions** (299 behavior/security, 299 post-rollback recovery, 4 rollback, 41 concurrency across 7 two-session lock races, 82 Cart regressions, and 105 Address regressions). Focused Flutter tests pass **157/157** with **0 analyzer issues**.

### Core Recommendation
1. **Approve Proposal 010 SQL for Hosted Migration:** The SQL schema, permissions, and functions are mathematically sound, fail-closed, and architecturally aligned for hosted deployment to development backend `wearnow-customer-dev` (`lwjkngivfhgkliqiucwv`).
2. **Authorize Synthetic-Only Dev Configuration (Zero Merchant Data):** Do not seed real merchant names, actual GSTINs, unverified tax percentages, or real-world delivery charges. Use an explicitly labelled, isolated synthetic store (`store-stage2-tn`) and test fixtures for hosted development verification.
3. **Keep Live Integration Gates Disabled:** Flags `MYOON_CHECKOUT_QUOTE_BACKEND` and `WEARNOW_NEW_DEV_AUTH_APPROVED` remain default `false`. Live Place Order remains disabled for all statuses.
4. **Defer Enterprise Multi-Tenant Optimizations to Stage 3:** Global configuration revision epoch, automated background quote purging, and dynamic surcharge models can remain deferred for single-store development testing, but must be scheduled as pre-production deliverables before merchant launch.

---

## 2. Existing Implementation Versus Architecture

A point-by-point comparison between [MYOON_CHECKOUT_STAGE2_ARCHITECTURE.md](MYOON_CHECKOUT_STAGE2_ARCHITECTURE.md) and the current SQL proposal [010_checkout_quotes.sql](../supabase/proposals/010_checkout_quotes.sql):

| Architectural Requirement | Implementation in Proposal 010 (Checksum `1C7045...`) | Status / Delta |
|---|---|---|
| **Fulfilment Restriction** | Home Delivery only. Store pickup completely rejected in validation and schema. | **Aligned.** Returns `fulfillment: 'homeDelivery'`. |
| **Fail-Closed Policy State** | `status = 'ACTIVE'` requires `coverage_mode = 'EXPLICIT_PIN_ALLOWLIST'`. Incomplete/suspended modes block READY. | **Aligned.** Named check constraint + runtime fail-closed guard return `DELIVERY_POLICY_UNAVAILABLE` or `DELIVERY_UNAVAILABLE`. |
| **Fee Precedence** | PIN override > Zone override > Store base fee. Null fee blocks READY (`DELIVERY_FEE_UNCONFIGURED`). | **Aligned.** Precedence enforced in SQL; explicit 0 marked `EXPLICIT_ZERO`; threshold waiver marked `THRESHOLD_WAIVER`. |
| **Minimum Order & Free Threshold** | Nonnegative thresholds evaluated against merchandise subtotal $S$ before added tax and fee. | **Aligned.** Shortfall calculated and returned on `MINIMUM_ORDER_NOT_MET`. |
| **Indian GST Engine** | Distinguishes GSTIN (seller) vs HSN (product). Verifies GSTIN format and Luhn mod-36 checksum. | **Aligned.** [`checkout_private.validate_gstin`](../supabase/proposals/010_checkout_quotes.sql) implements full statutory check. |
| **HSN Rate Slabs** | Effective-dated rate rules with per-piece sale value slabs (e.g. apparel/footwear $\le$ ₹2,500 at 5%, $>$ ₹2,500 at 18%). | **Aligned.** [`checkout_private.resolve_hsn_rate`](../supabase/proposals/010_checkout_quotes.sql) evaluates date and per-piece unit price. |
| **State Tax Allocation** | Intra-state splits into CGST + SGST (deterministic odd-paisa remainder to CGST); inter-state to IGST. | **Aligned.** Evaluated via `seller_state_code` vs `destination_state_code`. |
| **Delivery Service Tax** | Evaluated via `delivery_tax_rate_basis_points` in store profile; intra/inter split matches goods. | **Aligned.** Reconciled with integer arithmetic. |
| **Price Model (Inclusive vs Exclusive)** | Supports `inclusive`, `exclusive`, and `exempt`. Exemption overrides profile model to zero tax. | **Aligned.** Tax formulas match statutory minor-unit arithmetic; inclusive tax remains informational. |
| **No Invented Charges / Discounts** | `other_charges_paise = 0`, `discount_paise = 0`. No hidden platform or COD charges. | **Aligned.** Fields hardcoded to zero; non-zero adjustments require future schema models. |
| **Delivery Estimate** | Returns destination postal code only. No invented transit windows, courier names, or ETA dates. | **Aligned.** Payload returns `{"postal_code": "..."}` only. |
| **Request Idempotency & Retries** | Required client UUID `p_request_id`; canonical SHA-256 fingerprint binding input and revisions. | **Aligned.** Identical retry returns cached quote; changed input/state returns `REQUEST_CONFLICT`. |
| **Monotonic Invalidation** | Monotonic revisions across Cart, Address, Catalog, Policy, and Tax triggers. | **Aligned.** 14 triggers write to `checkout_private.dependency_revisions`. |
| **Concurrency & Locks** | Profile row `FOR UPDATE` lock + ordered revision `FOR SHARE` locks serialize requests. | **Aligned.** Verified with 7 real local two-session blocking races. |
| **Permissions & Isolation** | Public wrappers INVOKER; private entry DEFINER; config tables private; quotes owner-only. | **Aligned.** Hardened under B2 and B3. |
| **Immutable Configuration Publication** | Architecture calls for append-only published policy versions and immutable activation transitions. | **Gap / Partial.** Proposal has `revision` and `is_current` unique index, but lacks a trigger prohibiting updates to existing revision rows. |
| **Revision Granularity** | Architecture suggests store-scoped invalidation epochs. | **Gap / Partial.** Current implementation uses global `('configuration', '*')` and `('catalog', '*')` epochs. |
| **Quote Issuance Limits** | Architecture specifies sliding-window rate limiting per authenticated user. | **Gap / Deferred.** One CURRENT quote per store is enforced, but arbitrary request generation is not bounded. |
| **Quote Retention & Purge** | Architecture requires scheduled purge of expired snapshots. | **Gap / Deferred.** Expiry is evaluated lazily; no automated deletion mechanism exists. |

---

## 3. Minimum Development Configuration Contract

To test one synthetic store (`store-stage2-tn`) safely in the hosted development environment without real merchant data or legal assumptions, the following exact configuration contract must be seeded:

### A. Synthetic Store Entity
```sql
insert into public.stores (id, name, status, address, category_label)
values ('store-stage2-tn', 'Stage 2 TN Boutique (Synthetic Test)', 'approved', 'Alwarpet, Chennai', 'Womenswear');
```

### B. Store Tax Profile (Synthetic Intra-State Baseline)
*Note: Uses synthetic legal name and a mathematically valid synthetic GSTIN (`33AABCM1234F1Z4`) that passes Luhn mod-36 validation.*
```sql
insert into public.store_tax_profiles (
  store_id, revision, is_current, legal_name, trade_name, gstin, gst_registered,
  seller_state_code, taxpayer_type, tax_model, delivery_tax_rate_basis_points,
  tax_invoice_eligible, verification_status, verified_at, verification_source
) values (
  'store-stage2-tn', 1, true,
  'Stage 2 TN Boutique Pvt Ltd (Synthetic)',
  'Stage 2 TN Boutique',
  '33AABCM1234F1Z4',
  true,
  '33',                 -- Tamil Nadu
  'regular',
  'inclusive',          -- Display prices include GST
  1800,                 -- 18% GST on delivery fee
  true,
  'verified',
  now(),
  'Synthetic Development Fixture'
);
```

### C. Store Delivery Policy (Compliant with B1)
*Note: Must strictly pair `status = 'ACTIVE'` with `coverage_mode = 'EXPLICIT_PIN_ALLOWLIST'`.*
```sql
insert into public.store_delivery_policies (
  id, store_id, revision, is_current, status, coverage_mode,
  base_fee_paise, min_order_paise, free_delivery_threshold_paise,
  quote_validity_seconds, approval_notes
) values (
  '10000000-0000-0000-0000-000000000001',
  'store-stage2-tn', 1, true,
  'ACTIVE',
  'EXPLICIT_PIN_ALLOWLIST',
  10000,                -- ₹100.00 base delivery fee
  50000,                -- ₹500.00 minimum order requirement
  300000,               -- ₹3,000.00 free delivery threshold
  900,                  -- 15 minutes TTL
  'Synthetic test policy authorized for dev testing only'
);
```

### D. Delivery Zones and Serviceable PIN Codes
```sql
-- Optional zone override
insert into public.store_delivery_zones (id, policy_id, code, name, fee_override_paise, is_enabled)
values ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'zone-central', 'Central Chennai', 12000, true);

-- PIN mappings covering intra-state, inter-state, overrides, and unserviceable boundary
insert into public.store_serviceable_pincodes (policy_id, postal_code, zone_id, fee_override_paise, destination_state_code, is_active) values
  ('10000000-0000-0000-0000-000000000001', '600018', null, null, '33', true),          -- Intra-state (TN), Base fee (₹100)
  ('10000000-0000-0000-0000-000000000001', '600028', null, 6000, '33', true),          -- Intra-state (TN), PIN override (₹60)
  ('10000000-0000-0000-0000-000000000001', '600004', '20000000-0000-0000-0000-000000000001', null, '33', true), -- Intra-state (TN), Zone fee (₹120)
  ('10000000-0000-0000-0000-000000000001', '560001', null, 15000, '29', true);         -- Inter-state (KA - Bengaluru), Override (₹150)
-- Unmapped PIN (e.g. '600019') is omitted to verify DELIVERY_UNAVAILABLE / COVERAGE_UNAVAILABLE
```

### E. Standard Statutory HSN Rate Rules (Synthetic Test Catalog Rules)
```sql
insert into public.hsn_rate_rules (hsn_code, description, min_piece_price_paise, max_piece_price_paise, rate_basis_points, effective_from, verification_status, source_notification) values
  ('6204', 'Womenswear apparel <= Rs 2,500', 0, 250000, 500, '2024-01-01', 'verified', 'Notification No. 01/2017-CT(R)'),
  ('6204', 'Womenswear apparel > Rs 2,500', 250001, null, 1800, '2024-01-01', 'verified', 'Notification No. 01/2017-CT(R)'),
  ('4202', 'Handbags & leather goods', 0, null, 1800, '2024-01-01', 'verified', 'Notification No. 01/2017-CT(R)'),
  ('6403', 'Footwear complete <= Rs 2,500', 0, 250000, 500, '2025-09-22', 'verified', 'Notification No. 09/2025-CT(R)'),
  ('6403', 'Footwear complete > Rs 2,500', 250001, null, 1800, '2025-09-22', 'verified', 'Notification No. 09/2025-CT(R)');
```

### F. Product Classifications for Synthetic Test Products
```sql
insert into public.product_tax_classifications (product_id, variant_id, hsn_code, is_exempt, verification_status) values
  ('prod-apparel-low', null, '6204', false, 'verified'),
  ('prod-apparel-high', null, '6204', false, 'verified'),
  ('prod-accessory', null, '4202', false, 'verified'),
  ('prod-exempt', null, '6204', true, 'verified');
```

### G. Total Payable Reconciliation Formula
For inclusive tax model, the server calculates and verifies:
$$S = \sum (\text{quantity} \times \text{unit\_price\_paise})$$
$$\text{taxable\_value} = \text{round}\left(\frac{\text{line\_total} \times 10000}{10000 + \text{rate\_bps}}\right)$$
$$\text{tax\_paise} = \text{line\_total} - \text{taxable\_value}$$
$$\text{total\_payable\_paise} = S + F$$
Where $F$ is the resolved delivery fee (or ₹0 if subtotal $S \ge ₹3,000$). Included tax amounts ($\text{CGST} + \text{SGST} = \text{goods\_tax}$, plus delivery tax within $F$) are returned purely as informational metadata and are **never** added a second time to `total_payable_paise`.

---

## 4. Architecture Gap Review (Seven Focus Areas)

### 1. Immutable Configuration Publication
- **Current implementation:** Tables have `revision bigint` and `is_current boolean` with unique index `(store_id) where is_current`. However, raw SQL allows in-place `UPDATE` of active rows. Trigger `checkout_revision_store_delivery_policies` increments the global configuration epoch on update, which invalidates active quotes, but does not enforce an append-only publication discipline.
- **Risk:** Inadvertent in-place updates change the parameters of already-issued quotes, obscuring historical tax provenance and breaking deterministic quote auditing.
- **Blocks Hosted Dev Testing:** **NO.** Dev testing uses static, controlled synthetic fixtures.
- **Blocks Production:** **YES.** Production tax audits and consumer protection require strict immutability of historical policy and tax profile versions.
- **Smallest Recommended Future Correction:** Add a trigger before update on configuration tables preventing modifications to any columns other than `is_current` and `approval_notes`, forcing operators to insert a new revision row and flip `is_current`.
- **Required Approval:** Database Architect.

### 2. Global vs Store-Specific Configuration Revisions
- **Current implementation:** `checkout_private.dependency_revisions` maintains global rows `('configuration', '*')` and `('catalog', '*')`. Modifying a policy or product in Store A bumps the global revision, which causes quotes for Store B to return `QUOTE_INVALIDATED` on status checks.
- **Risk:** High invalidation churn across unrelated stores in a multi-store marketplace; high-concurrency lock contention on the single `('configuration', '*')` row.
- **Blocks Hosted Dev Testing:** **NO.** Isolated dev testing operates on a single synthetic store with isolated test requests.
- **Blocks Production:** **YES.** Production marketplace scalability requires store-scoped invalidation boundaries.
- **Smallest Recommended Future Correction:** Partition the revision scope: `('configuration', p_store_id)` and `('catalog', p_store_id)`. Fingerprint function locks and aggregates only the store-specific revision and the user's cart/address revisions.
- **Required Approval:** Database Architect.

### 3. Quote Issuance Limits and Abuse Protection
- **Current implementation:** Enforces one CURRENT quote per `(user_id, store_id)` and idempotency on `(user_id, request_id)`. However, an authenticated client can issue an unbounded number of distinct `request_id`s, accumulating rows in `checkout_quotes` and `checkout_quote_lines`.
- **Risk:** Storage exhaustion, table bloat, and compute denial-of-service from automated script loops.
- **Blocks Hosted Dev Testing:** **NO.** Tests run in a controlled runner with bounded request iterations.
- **Blocks Production:** **YES.** A compromised or malicious client session could flood the quote tables.
- **Smallest Recommended Future Correction:** In `checkout_private.quote_owned`, check:
  ```sql
  if (select count(*) from public.checkout_quotes where user_id = v_user and created_at > now() - interval '15 minutes') > 20 then
    raise exception 'Quote issuance limit exceeded. Please retry later.' using errcode = 'P0001';
  end if;
  ```
- **Required Approval:** Security Lead / System Architect.

### 4. Quote and Request Retention and Purge Policy
- **Current implementation:** Stored quotes remain in PostgreSQL indefinitely. Expiry is strictly evaluated lazily upon access (`expires_at <= clock_timestamp()`).
- **Risk:** Indefinite retention of customer quote snapshots, line records, and destination postal codes without a retention boundary.
- **Blocks Hosted Dev Testing:** **NO.** Dev fixtures are cleaned up deterministically by synthetic test scripts.
- **Blocks Production:** **YES.** Data retention regulations, privacy principles, and database performance require a bounded retention period (e.g. 30–90 days).
- **Smallest Recommended Future Correction:** Provide an administrative maintenance function `checkout_private.purge_expired_quotes(p_older_than interval default interval '30 days')` executed via Supabase pg_cron or scheduled cloud worker.
- **Required Approval:** Compliance / Privacy Lead & Operations.

### 5. Additional Fees and Discount Handling
- **Current implementation:** Proposal 010 explicitly returns `other_charges_paise: 0` and `discount_paise: 0`. It does not support arbitrary surcharges, packaging fees, rain fees, or platform service fees.
- **Risk:** If business operations introduce unmodelled charges, the engine cannot express them, leading to financial discrepancies between quote and merchant settlement.
- **Blocks Hosted Dev Testing:** **NO.** Stage 2 Home Delivery scope explicitly excludes extra charges and discounts.
- **Blocks Production:** **NO (Conditional).** Production can launch with zero additional charges, provided the business explicitly confirms that no extra fees apply to launch stores.
- **Smallest Recommended Future Correction:** Add an `adjustment_state` column to `store_delivery_policies` constrained to `'NONE_VERIFIED'`, returning `CHARGES_CONFIGURATION_INCOMPLETE` if any unverified surcharge is detected.
- **Required Approval:** Commercial Director / Business Owner.

### 6. Conservative Quote Invalidation and Contention
- **Current implementation:** Profile row lock (`lock_owner()`) + revision `FOR SHARE` locks serialize requests. Any touch to catalog, stock, or cart bumps the revision and invalidates the quote.
- **Risk:** High cart/catalog churn may cause users to frequently see "Checkout details changed. Refresh the quote."
- **Blocks Hosted Dev Testing:** **NO.** Verified to work reliably under local concurrency tests.
- **Blocks Production:** **NO.** Failing safe on data changes is the correct financial behavior for launch. Optimization can be tuned post-launch.
- **Smallest Recommended Future Correction:** Retain conservative invalidation; isolate scopes by store (Item 2).
- **Required Approval:** Product Owner.

### 7. Statement Timeouts and Recoverable Failures
- **Current implementation:** PostgREST/Postgres statement timeouts are set (8s authenticated). Lock wait conflicts or statement cancellations raise PostgreSQL exceptions (`57014`, `40P01`) that surface as PostgREST HTTP 500 errors.
- **Risk:** Transient database lock delays cause ugly technical error banners instead of clean retry prompts.
- **Blocks Hosted Dev Testing:** **NO.** Single-client dev testing does not encounter lock contention timeouts.
- **Blocks Production:** **NO.** The client repository (`SupabaseCheckoutQuoteRepository`) already wraps raw transport exceptions into user-friendly `CheckoutQuoteFailure('Unable to confirm delivery quote. Please retry.')`.
- **Smallest Recommended Future Correction:** In the client repository, detect HTTP 504 / statement timeout error codes and tag them as transient retry candidates.
- **Required Approval:** Frontend Lead.

---

## 5. Risk & Approval Matrix

This matrix classifies every technical and business configuration item for Checkout Stage 2:

| Item / Finding | Classification | Blocking Scope | Required Approver | Disposition / Action |
|---|---|---|---|---|
| **B1 Delivery Safety** | Code fix applied & tested | Resolved locally | Tech Lead | Ready for hosted migration |
| **B2 Configuration Access** | Security fix applied & tested | Resolved locally | Tech Lead | Ready for hosted migration |
| **B3 Private Entry ACL** | Security fix applied & tested | Resolved locally | Tech Lead | Ready for hosted migration |
| **Hosted Schema Check** | Verification gate | Blocks Hosted Migration | DevOps / Tech Lead | Verify PostgREST exposed schema (`public` only; `checkout_private` hidden) |
| **Hosted Backup & Recovery** | Operational gate | Blocks Hosted Migration | Operations / Tech Lead | Confirm point-in-time recovery / snapshot before DDL application |
| **Synthetic Dev Fixture Set** | Test configuration | Blocks Hosted Dev Testing | Tech Lead | Seed synthetic store `store-stage2-tn`, fake valid GSTIN, synthetic PINs |
| **Real Merchant GSTIN & Identity** | Business / Statutory | **Blocks Production** | Merchant & Chartered Accountant (CA) | Real legal name, verified GSTIN, trade name, state jurisdiction |
| **Product HSN & Tax Rates** | Statutory tax classification | **Blocks Production** | Chartered Accountant (CA) | Confirmed 4-to-8 digit HSN codes, rate rules, notification sources |
| **Tax Inclusion in Catalog** | Commercial pricing model | **Blocks Production** | Business Owner & CA | Explicit confirmation that store prices are tax-inclusive |
| **Delivery Fee Schedule & PINs** | Commercial policy | **Blocks Production** | Business Owner & Operations | Store base fee, serviceable PIN allowlist, zone overrides |
| **Free Delivery Funding** | Commercial policy | **Blocks Production** | Business Owner & Finance | Confirm whether threshold waiver is platform-subsidized or merchant-funded |
| **Store-Scoped Revisions** | Architectural enhancement | **Blocks Production** | Database Architect | Partition `dependency_revisions` from global to store-scoped |
| **Immutable Policy Triggers** | Data integrity enhancement | **Blocks Production** | Database Architect | Add trigger preventing direct updates to historical revision rows |
| **Quote Issuance Rate Limiter** | Abuse protection | **Blocks Production** | Security Lead | Bounded quote creation window per user under profile lock |
| **Automated Quote Purge** | Retention / Maintenance | **Blocks Production** | Compliance / Operations | Scheduled pg_cron purge of quotes older than 30 days |
| **Address Retry Production Fix** | Bug fix (historical) | **Blocks Production** | Core Team | Fix Address Stage 1 delayed-create-after-delete retry limitation |

---

## 6. Specific Unresolved Questions

Before transitioning from hosted development testing to production merchant onboarding, the following business and statutory questions must be resolved:

1. **Tax Model Confirmation for Live Boutiques:**
   *Question:* Are the catalog prices entered by Chennai boutique merchants legally inclusive of GST in all cases, or will any merchant quote GST as an added surcharge?  
   *Current Safe Stance:* Model assumes `inclusive` based on Indian retail consumer norms, but the engine requires per-store verification (`store_tax_profiles.tax_model`) and fails closed if unverified.

2. **Delivery Service GST Treatment:**
   *Question:* Is the delivery fee subject to 18% GST under SAC 9968/9965 as an independent service provided by the platform, or is it treated as a composite supply matching the principal goods?  
   *Current Safe Stance:* Profile specifies an explicit `delivery_tax_rate_basis_points = 1800` (18%), separate from goods, avoiding composite supply assumptions.

3. **Free Delivery Threshold Commercial Responsibility:**
   *Question:* When a customer cart exceeds the free-delivery threshold (e.g. ₹3,000) and the ₹100 fee is waived, who bears the ₹100 cost—the merchant or Myoon?  
   *Current Safe Stance:* Evaluated strictly at presentation/quote level; settlement accounting is deferred to Stage 3 / payout systems.

4. **COD Availability and Surcharges:**
   *Question:* Will Cash on Delivery (COD) be supported at launch, and will it carry a collection surcharge?  
   *Current Safe Stance:* COD remains unverified and disabled for live Stage 2. No COD fee is assumed zero.

---

## 7. Proposed Next Engineering Task

### Task: Hosted Migration Preflight & Controlled Application of Proposal 010
**Scope:**
1. Perform read-only preflight on `wearnow-customer-dev` (`lwjkngivfhgkliqiucwv`):
   - Confirm current migration version is `20261107135333_customer_addresses` (009).
   - Confirm zero table/trigger collisions for `checkout_quotes`, `checkout_quote_lines`, and `store_delivery_*`.
   - Confirm Point-In-Time Recovery / database backup is available.
2. Apply the reviewed, hardened Proposal 010 (`1C70454E856BC80F03FF4A9C8667BBED8D208F764ED91BE75CD3C8E44C81F41D`) via the project's standard Supabase migration workflow in a single transactional migration: `supabase/migrations/<version>_checkout_quotes.sql`.
3. Verify post-migration security:
   - Check that `checkout_private` is not exposed in PostgREST.
   - Run role-simulation queries confirming direct `anon`/`authenticated` SELECT denial on the 6 configuration tables.
   - Verify all 14 `checkout_revision_%` triggers are active.
4. Seed the **Minimum Development Configuration Contract** (Section 3 above) using synthetic fixtures only.
5. Execute authenticated quote test scenarios for both intra-state (`600018`) and inter-state (`560001`), confirming `READY` status, exact paise reconciliation, and fail-closed denial on foreign addresses/carts.
6. Clean up synthetic quotes and fixtures, leaving existing customer cart and catalog data untouched.

**Action Required:** Owner approval of this decision review and authorization to proceed with the Hosted Migration Preflight task.
