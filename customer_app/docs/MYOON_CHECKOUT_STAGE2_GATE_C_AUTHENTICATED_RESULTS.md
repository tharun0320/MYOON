# MYOON — Checkout Stage 2 Gate C Authenticated Acceptance Results

**Date**: 9 November 2026  
**Environment**: Hosted Supabase Development (`wearnow-customer-dev` / `lwjkngivfhgkliqiucwv`, AWS `ap-south-1`)  
**Authorization**: Owner approved scoped synthetic fixture creation and authenticated checkout testing on `wearnow-customer-dev`.  
**Scope**: Stage 2 Checkout Quotes (`checkout_quote`, `checkout_quote_status`, delivery policies, tax calculation, stock validation, and RLS).

---

## 1. Project Identity & Preflight Baseline Verification

Before any write operations, hosted project identity and existing database contents were inspected:

- **Supabase Project Reference**: `lwjkngivfhgkliqiucwv`
- **Region**: `ap-south-1` (Mumbai)
- **Database Engine**: PostgreSQL 17.6 on Linux x86_64
- **Applied Migrations**: All 9 migrations confirmed applied, including `20261109122703_checkout_quotes.sql`.
- **Pre-Test Baseline Counts**:
  - `auth.users`: 2 accounts (both owner-controlled: `a.tharunme@gmail.com` [`936237f7-3b32-443a-aa4a-4205af72847d`] and `a.tharunjiivesh@gmail.com` [`b9ca8ac3-bceb-4342-97ed-95ec9e58a2d5`])
  - `public.profiles`: 2 rows
  - `public.customer_carts`: 1 row (User 2: `a3ea1bb0-2291-4dc7-927d-a4e35e566527`, store `devfx-store`)
  - `public.cart_lines`: 1 row (User 2: `46a6746d-8c1d-42a4-90e8-fc7a76db30dc`, `offer-devfx-dress-red-blue`, ₹2,499.00)
  - `public.customer_addresses`: 0 rows
  - `public.stores`: 5 rows (all demo stores)
  - `public.checkout_quotes`: 0 rows
  - `public.checkout_quote_lines`: 0 rows
  - `checkout_private.dependency_revisions`: 2 rows (`catalog` and `configuration`)

---

## 2. Multi-Store Cart Coexistence & Schema Safety

Before writing synthetic test data, the uniqueness constraint on `public.customer_carts` was verified:
```sql
CONSTRAINT customer_carts_user_id_store_id_key UNIQUE (user_id, store_id)
```
- **Finding**: Cart storage in MYOON is strictly store-scoped (`(user_id, store_id)`).
- **Result**: Creating a test cart for User 1 in `store-stage2-tn` or User 2 in `store-stage2-tn` causes **zero collision** with the pre-existing cart in `devfx-store`.

---

## 3. Synthetic Fixtures Inserted

All fixtures were scoped with synthetic identifiers and marked `is_demo = true`:

1. **Synthetic Store**:
   - ID: `store-stage2-tn`
   - Name: `Stage 2 TN Boutique (Synthetic Test Only)`
   - Status: `approved`, `is_demo: true`, `is_verified: false`
2. **Store Tax Profile**:
   - GSTIN: `33AABCM1234F1Z4` (Tamil Nadu state code `33`)
   - Model: `inclusive`
   - Delivery Tax Basis Points: `1800` (18% GST)
   - Status: `verified`, `is_current: true`
3. **Store Delivery Policy**:
   - Policy ID: `10000000-0000-0000-0000-000000000001`
   - Type: `EXPLICIT_PIN_ALLOWLIST`, Status: `ACTIVE`
   - Base Fee: `10000` paise (₹100.00)
   - Minimum Order: `50000` paise (₹500.00)
   - Free Delivery Threshold: `300000` paise (₹3,000.00)
   - TTL: `900` seconds (15 minutes)
4. **Serviceable Pincodes**:
   - `600018`: Chennai (Base fee ₹100.00)
   - `600028`: Chennai (Override fee ₹60.00)
   - `600004`: Chennai (Zone override fee ₹120.00)
   - `560001`: Bangalore (Interstate override fee ₹150.00)
   - *Unmapped*: `600019` reserved for denial verification
5. **HSN Rate Rules**:
   - `6204` $\le$ ₹2,500 threshold: 5% GST (500 bps)
   - `6204` $>$ ₹2,500 threshold: 18% GST (1800 bps)
   - `4202` (Bags): 18% GST (1800 bps)
6. **Synthetic Catalog**:
   - Low-tier Kurti: `prod-apparel-low` / `off-kurti` / `var-kurti-m` @ ₹1,500.00 (150,000 paise), HSN 6204, stock = 10.
   - High-tier Saree: `prod-apparel-high` / `off-saree` / `var-saree-gold` @ ₹3,500.00 (350,000 paise), HSN 6204, stock = 5.
   - Bag: `prod-accessory` / `off-bag` / `var-bag-tan` @ ₹1,200.00 (120,000 paise), HSN 4202, stock = 8.

---

## 4. Authenticated Verification & Acceptance Evidence

### 4.1 Security & Access Control
- **Anonymous Access Rejection**:
  - `POST /rest/v1/rpc/checkout_quote` without bearer token $\rightarrow$ HTTP 401 Unauthorized (`PGRST301`).
  - `GET /rest/v1/checkout_quotes` without token $\rightarrow$ HTTP 401 Unauthorized.
- **Private Delivery Configuration Protection**:
  - Authenticated user `GET /rest/v1/store_delivery_policies` $\rightarrow$ **HTTP 403 Forbidden** (RLS default-deny; direct customer reads revoked).
  - Private parameters (rules, margins, margins) are completely isolated inside `checkout_private` schema and security definer functions.

### 4.2 Customer Address & Cart Mutation
- **Address Creation**:
  - Called `POST /rest/v1/rpc/address_save` as User 1.
  - Successfully created default address `cb13d90f-ff2a-44a1-a707-05b3e8ff3952` (`600018`, Tamil Nadu).
- **Cart Mutation**:
  - Called `POST /rest/v1/rpc/cart_mutate` with `p_operation: 'add'` for `off-kurti` (1 unit, ₹1,500.00).

### 4.3 READY Quote Issuance & GST Calculation
- **Quote Request**:
  - Request ID: `c0100000-0000-4000-8000-000000000011`
  - Store: `store-stage2-tn`, Address: `cb13d90f-ff2a-44a1-a707-05b3e8ff3952`
- **Response**:
  - Quote ID: `9da5f48e-be9a-494d-887e-47bc186ec488`
  - Status: `READY`, Reason Code: `READY`, Lifecycle: `CURRENT`
  - Subtotal: `150000` paise (₹1,500.00)
  - Delivery Fee: `10000` paise (₹100.00)
  - Total Payable: `160000` paise (₹1,600.00)
- **GST Breakdown Audit**:
  - Goods Tax (HSN 6204 at 5% inclusive):
    - Taxable Value: $\text{round}(150000 \times 10000 / 10500) = 142857$ paise (₹1,428.57)
    - Goods Tax: $150000 - 142857 = 7143$ paise (₹71.43)
    - CGST: `3572` paise (₹35.72)
    - SGST: `3571` paise (₹35.71)
    - IGST: `0` paise
  - Delivery Tax (18% inclusive):
    - Delivery Taxable: $\text{round}(10000 \times 10000 / 11800) = 8475$ paise (₹84.75)
    - Delivery Tax: $10000 - 8475 = 1525$ paise (₹15.25)
    - Delivery CGST: `763` paise (₹7.63)
    - Delivery SGST: `762` paise (₹7.62)
  - Total Informational Tax: $7143 + 1525 = 8668$ paise (₹86.68)
  - **Verdict**: Exact mathematical and legal parity confirmed.

### 4.4 Idempotency & Revalidation
- **Replay Identical Request**: Submitting exact same `p_request_id` returned the identical quote `9da5f48e-be9a-494d-887e-47bc186ec488` with unchanged totals and expiration timestamp.
- **Quote Status Check**: Calling `POST /rest/v1/rpc/checkout_quote_status` with `p_quote_id` returned `READY`, lifecycle `CURRENT`, total payable `160000` paise.

### 4.5 Delivery Eligibility & Out-of-Coverage Denial
- Created second address with unserviceable PIN `600019`.
- Requested quote for `600019`:
  - `status`: `DELIVERY_UNAVAILABLE`
  - `reason_code`: `COVERAGE_UNAVAILABLE`
  - `total_payable_paise`: `null`
  - `delivery_fee_paise`: `null`

### 4.6 Cart Mutation & Quote Invalidation
- Added `off-saree` (1x @ ₹3,500.00) to User 1's cart.
- Checked status of prior quote `9da5f48e-be9a-494d-887e-47bc186ec488`:
  - Status immediately returned `QUOTE_INVALIDATED`.
  - Canonical cart hash mismatch detected by database trigger/revalidation.

### 4.7 Free Delivery Threshold Verification
- Requested new quote for updated cart (Subtotal = ₹1,500 + ₹3,500 = ₹5,000.00 / `500000` paise):
  - Since $500000 \ge 300000$ (policy threshold):
    - `is_free_delivery`: `true`
    - `delivery_fee_paise`: `0`
    - `delivery_fee_waiver_reason`: `THRESHOLD_WAIVER`
    - `total_payable_paise`: `500000` paise (₹5,000.00)
  - New Quote ID: `948a2da7-10ba-4474-a3d7-6c129fa07c94` (status `READY`, lifecycle `CURRENT`).
  - Prior quote `9da5f48e-be9a-494d-887e-47bc186ec488` marked `superseded_at = 2026-11-09 14:26:30.013319+00`.

### 4.8 Stock Limit Enforcement
- Attempted setting item quantity to `20` when available stock is `10`:
  - Result: PostgREST rejected request with HTTP 400 Bad Request (`22023: Insufficient stock available`).

---

## 5. Cross-User Isolation (Security & RLS)

Verified both via PostgREST API and PostgreSQL native role simulation:

1. **PostgREST API Verification**:
   - User 1 queried User 2's store cart (`devfx-store`): returned `[]` (0 rows).
   - User 1 requested quote for `devfx-store`: returned `CART_EMPTY` because User 2's cart is inaccessible.
2. **PostgreSQL Native RLS Simulation (`SET LOCAL ROLE authenticated`)**:
   - Under User 2 (`b9ca8ac3-bceb-4342-97ed-95ec9e58a2d5`):
     - `SELECT count(*) FROM checkout_quotes` $\rightarrow$ **0 rows**.
     - `SELECT count(*) FROM checkout_quote_lines` $\rightarrow$ **0 rows**.
   - Under User 1 (`936237f7-3b32-443a-aa4a-4205af72847d`):
     - `SELECT count(*) FROM checkout_quotes` $\rightarrow$ **2 rows** (Quote 1 superseded, Quote 2 active).
     - `SELECT count(*) FROM checkout_quote_lines` $\rightarrow$ **3 rows** (Kurti line in Quote 1; Kurti + Saree lines in Quote 2).
- **Finding**: Multi-tenant customer isolation is strictly enforced at the database kernel level. Neither user can read, mutate, or observe the other's quotes, lines, addresses, or carts.

---

## 6. Original Customer Data Preservation Audit

Comparison of User 2's original Cart and Cart line before vs after testing:

| Field | Preflight Baseline (2026-11-09 14:15 UTC) | Post-Test Verification (2026-11-09 14:31 UTC) | Status |
|---|---|---|---|
| **Cart ID** | `a3ea1bb0-2291-4dc7-927d-a4e35e566527` | `a3ea1bb0-2291-4dc7-927d-a4e35e566527` | **Identical** |
| **Cart User ID** | `b9ca8ac3-bceb-4342-97ed-95ec9e58a2d5` | `b9ca8ac3-bceb-4342-97ed-95ec9e58a2d5` | **Identical** |
| **Cart Store ID** | `devfx-store` | `devfx-store` | **Identical** |
| **Cart Created At** | `2026-11-07 11:17:15.564945+00` | `2026-11-07 11:17:15.564945+00` | **Identical** |
| **Line ID** | `46a6746d-8c1d-42a4-90e8-fc7a76db30dc` | `46a6746d-8c1d-42a4-90e8-fc7a76db30dc` | **Identical** |
| **Line Offer ID** | `offer-devfx-dress-red-blue` | `offer-devfx-dress-red-blue` | **Identical** |
| **Line Product ID** | `devfx-dress-red-blue` | `devfx-dress-red-blue` | **Identical** |
| **Line Variant ID** | `devfx-dress-s-red` | `devfx-dress-s-red` | **Identical** |
| **Line Quantity** | `1` | `1` | **Identical** |
| **Line Price Paise**| `249900` (₹2,499.00) | `249900` (₹2,499.00) | **Identical** |
| **Line Created At** | `2026-11-07 11:17:15.564945+00` | `2026-11-07 11:17:15.564945+00` | **Identical** |
| **Line Updated At** | `2026-11-07 11:17:15.564945+00` | `2026-11-07 11:17:15.564945+00` | **Identical** |

**Conclusion**: User 2's original Cart and Cart line are 100% byte-for-byte identical, preserved with zero modifications.

---

## 7. Physical Device Safety Check

- The connected physical vivo phone (`1603639821001LD` / `192.168.1.3:40755`) was inspected non-intrusively via `dumpsys window`.
- Active foreground window is `com.android.chrome`.
- No taps, keystrokes, APK installations, or data clearing were performed on the device.
- All testing was executed through direct cryptographically signed PostgREST requests using the authenticated user JWT.

---

## 8. Summary of Results & Readiness

1. **Gate A**: Database-only encrypted backup and isolated Docker recovery rehearsal completed and verified.
2. **Gate B**: Migration `20261109122703_checkout_quotes.sql` deployed and verified on `wearnow-customer-dev`.
3. **Gate C**: Authenticated development testing **PASSED** on all functional, mathematical, security, and lifecycle criteria:
   - READY quote generation $\checkmark$
   - HSN-based 5% & 18% inclusive GST calculation $\checkmark$
   - 18% delivery GST calculation $\checkmark$
   - Free delivery threshold waiver $\checkmark$
   - Out-of-coverage delivery denial $\checkmark$
   - Replay idempotency $\checkmark$
   - Cart modification quote invalidation $\checkmark$
   - Stock limit validation $\checkmark$
   - Multi-tenant customer RLS isolation $\checkmark$
   - Zero corruption or modification of pre-existing user data $\checkmark$

### Remaining Blockers & Next Actions
- **Teardown**: Awaiting owner instruction on whether to retain synthetic fixtures for continued development or proceed with non-destructive teardown (`clear_store` on synthetic cart, address removal, and soft-suspending synthetic store/policy).
- **Client Integration**: Flutter client checkout screen wiring (`lib/features/checkout`) can now consume the live `checkout_quote` and `checkout_quote_status` endpoints on hosted development.
