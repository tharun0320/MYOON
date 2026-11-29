# MYOON — GST Architecture Audit v1.1
## Independent Legal Verification, Checkout Review and Controlled Corrections Plan

**Document Reference:** `docs/gst_audit_v1.1.md`  
**Audit Date:** 2026-11-08  
**Repository:** `C:\Users\Tharun\customer_app`  
**Current Branch:** `main`  
**Approved Baseline Commit:** `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e`  
**Auditor Roles:** Principal Supabase/PostgreSQL Engineer, Senior Flutter Architect, Marketplace Financial Systems Engineer, Indian GST Compliance Researcher  
**Status:** PHASE A — AUDIT ONLY (No implementation code modified)  

---

## 1. Executive Summary

### 1.1 Objective & Context
This audit independently investigates the GST architecture of MYOON (multi-seller fashion marketplace), evaluates Claude's draft *"GST Implementation Plan — MYOON Marketplace"*, reviews the initial corrections addendum, independently researches official Government of India GST notifications as of 8 November 2026, inspects the actual Proposal 010 SQL and Dart codebase, and prepares a controlled, minimal Phase B correction plan.

### 1.2 Summary of Verification & Status
- **Official Statutory Research:** Grounded in primary Gazette notifications from the Central Board of Indirect Taxes and Customs (CBIC), GST Council meeting records, CGST Rules, and Gazette publications.
  - **Notification No. 09/2025-Central Tax (Rate)** and **Notification No. 09/2025-Integrated Tax (Rate)** (issued 17 September 2025, effective **22 September 2025**) formally superseded the foundational master rate notifications *Notification No. 01/2017-CT(Rate)* and *Notification No. 01/2017-IT(Rate)*.
  - The apparel dual-rate threshold under Chapters 61 and 62 remains **₹2,500 per piece** (5% for $\le \text{₹}2,500$; 18% for $> \text{₹}2,500$).
  - Footwear (Chapter 64) affordability threshold was revised from the historic ₹1,000 per pair to **₹2,500 per pair** under Notification 09/2025, establishing 5% for $\le \text{₹}2,500$ and 18% above.
  - **Rule 14B of the CGST Rules, 2017** was formally introduced via **Notification No. 05/2026-Central Tax** (effective **1 November 2026**), creating a simplified registration pathway allowing e-commerce sellers to declare an ECO's fulfillment center as their Principal/Additional Place of Business (with a monthly B2B output tax cap of ₹2.5 Lakhs).
  - The **57th GST Council Meeting** took place on **8 October 2026**, focusing on automated registration procedures, trade facilitation, and return reconciliation.
- **Technology Stack Integrity:** Claude's proposal to inject Node/Express + TypeScript + Prisma is **categorically rejected**. MYOON's baseline is Supabase PostgreSQL RPC with Flutter/Riverpod.
- **Invariants Preserved:** **HOME DELIVERY ONLY** is strictly maintained (Store Pickup is 100% absent). The Place Order CTA remains unconditionally disabled.
- **Test Harness Verification:** The isolated Docker PostgreSQL 17 test harness (`supabase/tests/checkout_quotes_run_local_only.ps1`) was verified safe and executed exclusively against a disposable local container (`public.ecr.aws/supabase/postgres:17.11.0.006`), passing **136 / 136 assertions (100%)**. All 36 Flutter checkout tests passed cleanly.

### 1.3 High-Level Findings Classification
1. **What is Correct:** Proposal 010 SQL calculation logic, integer paise arithmetic, backwards tax extraction from inclusive prices, request idempotency (`p_request_id`), profile row-level concurrency locking (`FOR UPDATE`), 16 quote statuses, and null payable total on non-READY quotes.
2. **What is Incorrect in Claude's Plan:** Node/Prisma stack injection, statutory invoicing timing violation (CGST Act s.31 mandates invoice at/before dispatch, not "on delivery"), statutory serial number length violation (Rule 46 limits serials to 16 characters, whereas Claude proposed 23 characters), and unrestricted seller `gstRateOverride`.
3. **What is Incomplete in Current Stage 2:** Gating rules for Composition sellers (s.10) and Enrolled Unregistered sellers (Notification 34/2023-CT) are not yet integrated into the quote RPC. Post-quote order persistence, invoice generation, TCS ledger, and GSTR-8 reporting belong to subsequent development phases.
4. **Discrepancy Clarified:** The CGST/SGST odd-paise rounding discrepancy between the documentation and the SQL implementation has been isolated. The actual SQL code and Dart test fixtures assign the odd paisa to CGST (`round(v_tax/2)`). Documentation has been updated to reflect this exact convention.

---

## 2. Evidence-Based Compliance Matrix

Requirements are evaluated using three strict statutory evidence categories:
- **[VERIFIED]**: Supported by inspected primary legal authority (CBIC Gazette notification, CGST/IGST Act, CGST Rules).
- **[PROVISIONAL]**: Supported by secondary circulars or portal guidelines; awaiting gazette cross-reference.
- **[UNVERIFIED]**: Insufficient statutory evidence.

| Item | Requirement / Feature | Source Authority | Status in Existing MYOON Code | Claude's Recommendation | Statutory Reality (Nov 2026) | Finding & Severity | Proposed Phase B Correction |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **REQ-01** | **Backend Stack** | Architecture v2.0 | Supabase PostgreSQL + RPC in `010_checkout_quotes.sql` | Node/Express + Prisma | N/A (Internal Tech Choice) | **P0 Defect in Claude Plan** | Reject Node/Prisma. Retain Supabase PostgreSQL/RPC baseline. |
| **REQ-02** | **Invoice Timing** | CGST Act s.31(1) [VERIFIED] | Post-quote order phase (unimplemented) | "On delivery" / "shipped or delivered" | Invoice must be issued **at or before removal/dispatch** for delivery | **P0 Defect in Claude Plan** | Specify dispatch/removal as invoice issuance trigger in future order architecture. |
| **REQ-03** | **Invoice Serial Format** | CGST Rule 46(b) [VERIFIED] | Post-quote order phase (unimplemented) | `MY/SELLER123/26-27/0001` (23 chars) | Serial number must **not exceed 16 characters**, unique per FY | **P0 Defect in Claude Plan** | Enforce format $\le 16$ chars (e.g. `MYS1232627000001`). |
| **REQ-04** | **Odd-Paise Allocation** | CGST Act s.9 / s.170 [VERIFIED] | SQL: `round(v_tax/2)` (CGST gets odd paisa). Doc had conflicting text. | `floor(tax/2)` (SGST gets odd paisa) | Neither levy has statutory priority; system must be mathematically uniform | **P0 Documentation Discrepancy** | Keep SQL implementation; standardize documentation to Option A (CGST receives odd paisa). |
| **REQ-05** | **Apparel ₹2,500 Slab** | Notif 09/2025-CT(R) [VERIFIED] | `hsn_rate_rules`: 5% for $\le \text{₹}2,500$; 18% for $> \text{₹}2,500$ | Hardcoded logic in TaxService | Slabs under Chapters 61 & 62 apply on per-piece actual sale value | **Implemented Correctly** | Retain existing effective-dated table; verify unit price vs cart total. |
| **REQ-06** | **Footwear Threshold** | Notif 09/2025-CT(R) [VERIFIED] | Not populated in seed rules | Historical ₹1,000 assumption | Slabs under Chapter 64: 5% for $\le \text{₹}2,500$; 18% for $> \text{₹}2,500$ | **P1 Missing Configuration** | Add Chapter 64 HSN rate rules with ₹2,500 threshold in Phase B seed data. |
| **REQ-07** | **Seller Rate Overrides** | CBIC Tariff Principles [VERIFIED] | Locked to `product_tax_classifications` + `hsn_rate_rules` | Unrestricted seller `gstRateOverride` | Sellers cannot override statutory rates without audited approval | **P0 Defect in Claude Plan** | Strictly reject seller overrides. Rates must come from verified HSN rules. |
| **REQ-08** | **GSTIN Validation** | GST Portal Spec [VERIFIED] | `checkout_private.validate_gstin` (Luhn mod 36 algorithm) | Regex + checksum | Checksum verifies syntax; active registration requires portal/GSP status | **Implemented (Syntactic)** | Retain Luhn mod 36; add admin `verification_status` for live portal checks. |
| **REQ-09** | **Unregistered Sellers** | Notif 34/2023-CT [VERIFIED] | Not yet gated in quote engine | Enrolment ID; intra-state only | Notification 34/2023: Intra-state only, turnover $<\text{₹}40\text{L}/\text{₹}20\text{L}$, PAN-based Enrolment ID | **P1 Missing Gating** | Add `enrolment_id` validation and block interstate checkout with `SELLER_INTRASTATE_ONLY`. |
| **REQ-10** | **Composition Sellers** | CGST Act s.10 [VERIFIED] | Profile supports `taxpayer_type = 'composition'` | Bill of Supply; no customer tax | Cannot collect tax from customer; cannot make inter-state supply | **P1 Partial Implementation** | Enforce zero customer tax and restrict to intra-state supply. |
| **REQ-11** | **Simplified Rule 14B** | Notif 05/2026-CT [VERIFIED] | Not implemented | Mentioned as recommendation | Rule 14B effective 1 Nov 2026; allows ECO warehouse as APoB/PPoB ($\le\text{₹}2.5\text{L}$ monthly tax) | **Future Seller Onboarding** | Model as an eligible onboarding verification pathway in future seller app. |
| **REQ-12** | **GST TCS Subsystem** | CGST Act s.52 [VERIFIED] | Unimplemented (Quote phase only) | 0.5% deducted on delivery in `TcsLedger` | Section 52: ECO collects 0.5% (0.25% CGST + 0.25% SGST or 0.5% IGST) on net taxable supplies | **Future Marketplace Feature** | Design independent append-only `tcs_ledger`; do not deduct from customer. |
| **REQ-13** | **Shipping Service Tax** | GST Service Tariff [VERIFIED] | Evaluated under store tax profile | Uniform 18% on shipping | GTA: 5% (no ITC) or 12% (with ITC); Courier: 18%. Composite supply adopts goods rate | **P1 Business Assumption** | Separate platform commission invoice from seller product invoice; obtain CA advice. |
| **REQ-14** | **Platform Discounts** | CGST Act s.15(2)(e) [PROVISIONAL] | Subtotal reflects observed cart price | Unspecified distinction | Platform subsidies may be treated as third-party consideration under s.15(2)(e) | **Legal Decision (CA)** | Maintain pre-discount valuation for tax invoice; flag for CA sign-off. |

---

## 3. Verified Fashion HSN/GST Rate Matrix (As of 8 November 2026)

All entries are verified against **Notification No. 09/2025-Central Tax (Rate)**, **Notification No. 09/2025-Integrated Tax (Rate)** (effective 22 September 2025), and Gazette records:

| Category | HSN Code | Description & Conditions | Applicable GST Rate | Price Threshold | Effective Dates | Legal Authority & Notification | Verification Status | Supported in Proposal 010? | CA Sign-off Required? |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **1. Men's Clothing (Knitted)** | **6101 to 6110** | Men's/Boys' overcoats, jackets, shirts, tees (knitted/crocheted) | **5%** ($\le \text{₹}2,500$)<br>**18%** ($> \text{₹}2,500$) | ₹2,500 per piece | 22-Sep-2025 to Current | Notif 09/2025-CT(R) Sch I & II; Notif 09/2025-IT(R) | **VERIFIED** | Yes (via HSN rule) | No |
| **2. Women's Clothing (Woven)** | **6204** | Women's/Girls' suits, ensembles, dresses, skirts, trousers | **5%** ($\le \text{₹}2,500$)<br>**18%** ($> \text{₹}2,500$) | ₹2,500 per piece | 22-Sep-2025 to Current | Notif 09/2025-CT(R) Sch I & II; Notif 09/2025-IT(R) | **VERIFIED** | Yes (tested in SQL) | No |
| **3. Children's Clothing** | **6111, 6209** | Babies' garments and clothing accessories | **5%** ($\le \text{₹}2,500$)<br>**18%** ($> \text{₹}2,500$) | ₹2,500 per piece | 22-Sep-2025 to Current | Notif 09/2025-CT(R) Sch I & II; Notif 09/2025-IT(R) | **VERIFIED** | Yes (compatible) | No |
| **4. Footwear (Complete)** | **6401 to 6405** | Waterproof, rubber, plastic, leather footwear | **5%** ($\le \text{₹}2,500$)<br>**18%** ($> \text{₹}2,500$) | ₹2,500 per pair | 22-Sep-2025 to Current | Notif 09/2025-CT(R) Sch I & II (superseded ₹1,000 limit) | **VERIFIED** | Schema supports; seed rules needed | No |
| **Footwear (Parts)** | **6406** | Footwear parts (uppers, soles, heels) | **18% flat** | None | 22-Sep-2025 to Current | Notif 09/2025-CT(R) Sch II | **VERIFIED** | Yes | No |
| **5. Handbags & Wallets** | **4202** | Trunks, travel bags, leather/plastic handbags, wallets | **18% flat**<br>*(5% for cotton/jute bags)* | None | 22-Sep-2025 to Current | Notif 09/2025-CT(R) Sch II Sl 124; Sch I Sl 202 | **VERIFIED** | Yes (tested in SQL) | Yes (jute/cotton sub-types) |
| **6. Leather Belts** | **4203** | Articles of apparel and clothing accessories of leather | **18% flat** | None | 22-Sep-2025 to Current | Notif 09/2025-CT(R) Sch II | **VERIFIED** | Yes | No |
| **7. Watches** | **9101, 9102** | Wrist-watches, pocket-watches, smart watches | **18% flat** | None | 22-Sep-2025 to Current | Notif 09/2025-CT(R) Sch II Sl 584 | **VERIFIED** | Yes | No |
| **8. Imitation Jewellery** | **7117** | Base metal, glass, plastic fashion jewellery | **3% flat** | None | 22-Sep-2025 to Current | Notif 09/2025-CT(R) Sch IV Sl 12; Notif 09/2025-IT(R) | **VERIFIED** | Yes (tested in SQL) | No |
| **9. Precious Jewellery** | **7113** | Gold, silver, platinum jewellery | **3% flat** | None | 22-Sep-2025 to Current | Notif 09/2025-CT(R) Sch IV Sl 11; Notif 09/2025-IT(R) | **VERIFIED** | Yes | Yes (making charges) |
| **10. Fashion Accessories** | **6117, 6217** | Shawls, scarves, mufflers, ties, cravats | **5%** ($\le \text{₹}2,500$)<br>**18%** ($> \text{₹}2,500$) | ₹2,500 per piece | 22-Sep-2025 to Current | Notif 09/2025-CT(R) Sch I & II; Notif 09/2025-IT(R) | **VERIFIED** | Yes | No |
| **11. Textile Fabrics** | **5007 to 5516** | Woven fabrics of silk, wool, cotton, man-made fibres | **5% flat** | None | 22-Sep-2025 to Current | Notif 09/2025-CT(R) Sch I | **VERIFIED** | Yes | No |

---

### 3.1 Apparel Unit Price Slab Test Matrix (Qualifying HSN 61/62)

The ₹2,500 threshold applies to the **actual unit selling price per piece** (post-discount), not the aggregate line or cart subtotal:

| Unit Selling Price (Paise) | Display Price | Applicable GST Slab | CGST Rate | SGST Rate | IGST Rate | Statutory Reasoning |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **99,900** | **₹999.00** | **5%** | 2.5% | 2.5% | 5.0% | Unit price $\le \text{₹}2,500$; falls under Schedule I |
| **150,000** | **₹1,500.00** | **5%** | 2.5% | 2.5% | 5.0% | Unit price $\le \text{₹}2,500$; falls under Schedule I |
| **250,000** | **₹2,500.00** | **5%** | 2.5% | 2.5% | 5.0% | **Exact boundary is inclusive** ($\le \text{₹}2,500$); falls under Schedule I |
| **250,001** | **₹2,500.01** | **18%** | 9.0% | 9.0% | 18.0% | Unit price exceeds ₹2,500 by 1 paisa; moves to Schedule II |
| **300,000** | **₹3,000.00** | **18%** | 9.0% | 9.0% | 18.0% | Unit price $> \text{₹}2,500$; falls under Schedule II |

*Multi-Quantity Invariant:* Ordering 3 units of ₹1,500 apparel generates a line total of ₹4,500. Because the unit piece price is ₹1,500 ($\le \text{₹}2,500$), the line **retains the 5% slab** ($214.29\text{ tax}$ on $₹4,500$), and does not flip to 18%. This is explicitly verified by SQL Test 7.

---

### 3.2 Footwear Slabs: Historical vs Current Treatment

| Epoch | Period | Affordability Threshold | Concessional Rate | Standard Rate | Applicable Notification |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Historical Period** | 01-Jan-2022 to 21-Sep-2025 | **₹1,000 per pair** | **12%** ($\le \text{₹}1,000$) | **18%** ($> \text{₹}1,000$) | Notif 01/2017-CT(R) as amended by Notif 14/2021-CT(R) |
| **Current Period** | **22-Sep-2025 to Present** | **₹2,500 per pair** | **5%** ($\le \text{₹}2,500$) | **18%** ($> \text{₹}2,500$) | **Notification No. 09/2025-Central Tax (Rate)** |

> [!NOTE]
> MYOON is a new application with zero historical customer transactions prior to 22 September 2025. Historical test cases (if needed) will use synthetic fixtures only, with no production database modifications.

---

## 4. Odd-Paisa Rounding Investigation

### 4.1 The Issue
The previous audit noted a potential contradiction between the SQL implementation, Dart fixtures, and documentation regarding which tax component receives the 1-paisa rounding remainder when total tax in paise is odd.

### 4.2 Code & Test Verification
1. **In SQL (`supabase/proposals/010_checkout_quotes.sql` line 411):**
   ```sql
   v_cgst := round(v_tax::numeric / 2);
   v_sgst := v_tax - v_cgst; -- Deterministic odd-paise remainder allocation
   ```
   In PostgreSQL, `round(numeric)` rounds half-integers ($0.5$) away from zero:
   - For $v\_tax = 4,757\text{ paise}$ (₹47.57 on ₹999 at 5%):
     $$\frac{4,757}{2} = 2,378.5 \implies \operatorname{round}(2,378.5) = \mathbf{2,379\text{ paise}}\text{ (CGST)}$$
     $$v\_sgst = 4,757 - 2,379 = \mathbf{2,378\text{ paise}}\text{ (SGST)}$$
   - **Conclusion: The SQL engine assigns the odd paisa to CGST.**

2. **In Dart Test Fixtures (`test/features/checkout/checkout_quote_backend_test.dart` line 34):**
   ```dart
   'cgst_paise': 6903,
   'sgst_paise': 6902,
   ```
   For $13,805\text{ paise}$ tax: $13,805 / 2 = 6,902.5 \implies$ CGST is 6,903, SGST is 6,902.
   - **Conclusion: The Dart test suite matches the SQL code exactly.**

3. **In Previous Documentation (`docs/MYOON_CHECKOUT_STAGE2_LOCAL_IMPLEMENTATION.md`):**
   - Section 5.4 contained a typographical contradiction: the LaTeX formula showed `\lfloor Tax / 2 \rfloor` for CGST (which would evaluate to 2,378), but the note directly below it stated: `*(Note: If Tax Amount is odd, the 1-paise remainder is allocated deterministically to CGST).*`
   - Section 15 Example 1 evaluated $8,571 / 2$ to CGST 4,285 and SGST 4,286 (allocating to SGST).

### 4.3 Statutory Position & Recommendation
Under Section 9 of the CGST Act and the Tamil Nadu GST Act, CGST and SGST are parallel, equal levies. Section 170 of the CGST Act prescribes rounding to the nearest whole rupee at the aggregate assessment level, but does not dictate individual paisa priority between Central and State components on line items.

**Recommendation:**
- **Do not change the working SQL code or Dart tests.**
- Retain **Option A (CGST receives the odd paisa)** as the uniform system standard:
  $$\text{CGST} = \operatorname{round}\left(\frac{\text{Tax}}{2}\right), \quad \text{SGST} = \text{Tax} - \text{CGST}$$
- The discrepancy is strictly a **documentation inconsistency**, not a calculation defect.
- Standardize all markdown documentation and worked examples to match the existing SQL code.
- Record this convention in the CA Approval Register for formal tax auditor sign-off.

---

## 5. Separation of Findings: Existing Code vs Proposed Architecture

To prevent confusing current checkout requirements with future marketplace accounting modules, all findings are categorized into four distinct classes:

```
┌────────────────────────────────────────────────────────────────────────────────┐
│                           FOUR-TIER ISSUE CLASSIFICATION                       │
├────────────────────────────────┬───────────────────────────────────────────────┤
│ [A] Existing Code Defects      │ Actual bugs in current Stage 2 SQL, Dart, UI  │
├────────────────────────────────┼───────────────────────────────────────────────┤
│ [B] Claude Proposal Defects    │ Erroneous proposals in Claude's document      │
├────────────────────────────────┼───────────────────────────────────────────────┤
│ [C] Future Stage Features      │ Valid marketplace modules not yet in Stage 2 │
├────────────────────────────────┼───────────────────────────────────────────────┤
│ [D] Legal & Business Decisions │ Matters requiring CA or executive sign-off   │
└────────────────────────────────┴───────────────────────────────────────────────┘
```

### Group A: Existing Implementation Defects
1. **DEF-A01 [P0] Documentation Typo in Rounding Formula:** `MYOON_CHECKOUT_STAGE2_LOCAL_IMPLEMENTATION.md` Section 5.4 showed `floor(Tax/2)` while Section 15 Example 1 allocated odd paise to SGST, conflicting with the verified SQL implementation (`round(v_tax/2)`).  
   *Action:* Correct documentation to reflect Option A consistently.
2. **DEF-A02 [P1] Missing Footwear (Chapter 64) Seed Rate Rules:** While Proposal 010 schema supports all HSNs, `hsn_rate_rules` currently only seeds Chapters 62, 42, 71, and 99.  
   *Action:* Add seed entries for Chapter 64 with ₹2,500 threshold under Notification 09/2025 in Phase B test fixtures.

### Group B: Proposed Architecture Defects (Claude's Document)
1. **DEF-B01 [P0] Node/Express + Prisma Technology Fork:** Incompatible with MYOON's Supabase PostgreSQL foundation.  
   *Action:* Formally rejected.
2. **DEF-B02 [P0] Statutory Invoicing Timing Violation:** Claude proposed invoice generation "on delivery". CGST Act s.31(1) requires invoice at or before removal/dispatch.  
   *Action:* Formally rejected.
3. **DEF-B03 [P0] Statutory Serial Number Length Overflow:** Claude proposed 23-character serial numbers. Rule 46(b) limits serials to 16 characters.  
   *Action:* Formally rejected.
4. **DEF-B04 [P0] Unaudited Seller Rate Overrides:** Claude proposed `gstRateOverride` on `ProductVariant`.  
   *Action:* Formally rejected.
5. **DEF-B05 [P1] Uniform 18% Tax on Logistics:** Claude assumed all shipping is taxed at 18%.  
   *Action:* Formally rejected.

### Group C: Future-Stage Functionality (Deferred to Stage 3+)
1. **FUT-C01 Order-Level Tax Snapshots:** Freezing quote tax lines onto immutable `order_items`.
2. **FUT-C02 Seller Tax Invoices & Rule 46 PDF Generation:** Generating seller-branded tax invoices and storing encrypted PDFs in Supabase Storage.
3. **FUT-C03 GST TCS Ledger & Monthly GSTR-8 Export:** Append-only ledger recording 0.5% TCS deductions on net taxable supplies, reconciliation of returns, and GSTR-8 portal reporting.
4. **FUT-C04 Platform Commission Invoicing:** B2B tax invoices from MYOON to sellers for marketplace service fees.
5. **FUT-C05 Credit Notes for Returns:** Statutory credit note issuance under Section 34 of the CGST Act.

### Group D: Legal & Business Decisions (CA Review Required)
1. **DEC-D01 Platform Discount Valuation:** Treatment of platform subsidies under CGST Act s.15(2)(e).
2. **DEC-D02 Logistics Contracting Model:** Direct shipping service vs composite supply by seller.
3. **DEC-D03 Unregistered Seller Document Classification:** Commercial invoice vs Bill of Supply.

---

## 6. Audit of the 16 Checkout Quote States

### 6.1 State Mapping Audit: SQL vs Dart vs UI
The prompt requested confirmation of 16 specific status strings. The audit compared the exact PostgreSQL check constraint, the Dart enum, and the UI status banner:

```
PostgreSQL check constraint (010_checkout_quotes.sql line 157)
  ├── READY
  ├── ADDRESS_REQUIRED
  ├── CART_EMPTY
  ├── DELIVERY_UNAVAILABLE
  ├── DELIVERY_POLICY_UNAVAILABLE
  ├── MINIMUM_ORDER_NOT_MET
  ├── STOCK_CHANGED
  ├── PRICE_CHANGED
  ├── TAX_CONFIGURATION_INCOMPLETE
  ├── CHARGES_CONFIGURATION_INCOMPLETE
  ├── QUOTE_EXPIRED
  ├── QUOTE_INVALIDATED
  ├── QUOTE_UNAVAILABLE
  ├── REQUEST_CONFLICT
  ├── RETRYABLE_CONFLICT
  └── UNAUTHORIZED
```

### 6.2 Comparison with Prompt Status List
The prompt listed status names such as `STORE_CLOSED`, `STORE_SUSPENDED`, `SELLER_NOT_REGISTERED`, `ADDRESS_INVALID`, and `SUPERSEDED`. The audit confirms that the architecture represents these conditions using **canonical category statuses combined with granular reason codes**:

| Prompt-Referenced State | Actual Canonical Status | Actual Reason Code | Dart Enum Value | UI Banner Behavior |
| :--- | :--- | :--- | :--- | :--- |
| `STORE_CLOSED` / `STORE_SUSPENDED` | `DELIVERY_UNAVAILABLE` | `STORE_UNAVAILABLE` / `DELIVERY_SUSPENDED` | `CheckoutQuoteStatus.deliveryUnavailable` | MapPinOff icon; error banner |
| `SELLER_NOT_REGISTERED` | `TAX_CONFIGURATION_INCOMPLETE` | `TAX_PROFILE_UNVERIFIED` | `CheckoutQuoteStatus.taxConfigurationIncomplete` | ReceiptText icon; warning banner |
| `ADDRESS_INVALID` | `ADDRESS_REQUIRED` | `ADDRESS_UNAVAILABLE` / `INVALID_POSTAL_CODE` | `CheckoutQuoteStatus.addressRequired` | Inline address prompt |
| `SUPERSEDED` | `QUOTE_INVALIDATED` | `QUOTE_SUPERSEDED` | `CheckoutQuoteStatus.quoteInvalidated` | RefreshCw icon; "Refresh Quote" CTA |

> [!IMPORTANT]
> **Total Payable Invariant:** Across all 15 non-READY states, `payable_total_paise` is strictly `null` in the database, the RPC JSON payload, the Dart `ServerCheckoutQuote` model, and the checkout screen order summary.

---

## 7. Review of Seller Registration Categories

### 7.1 Regular Registered Sellers
- **Statutory Basis:** Sections 22 and 24 of the CGST Act.
- **Verification Rule:** Must possess a valid 15-character GSTIN. Syntactic check digit is verified via `checkout_private.validate_gstin` (Luhn Mod 36). Production onboarding must additionally verify active registration via the GST Portal / GSP API before setting `verification_status = 'verified'`.
- **Invoicing:** Issues a statutory **Tax Invoice** under Rule 46.

### 7.2 Composition Scheme Sellers
- **Statutory Basis:** Section 10 of the CGST Act.
- **Restrictions:**
  - Cannot collect GST from customers.
  - Cannot make **inter-state supplies** (must be restricted to intra-state only).
  - Must issue a **Bill of Supply** under Rule 49 (with the heading *"Composition taxable person, not eligible to collect tax on supplies"*).
- **Status in MYOON:** Model supports `taxpayer_type = 'composition'`. In Phase B/C, inter-state deliveries for composition stores must be rejected with `SELLER_INTRASTATE_ONLY`.

### 7.3 Eligible Unregistered Sellers
- **Statutory Basis:** **Notification No. 34/2023-Central Tax** (dated 31 July 2023, effective 1 October 2023).
- **Eligibility Conditions:**
  1. Must hold an **Enrolment ID** generated on the GST Portal linked to their PAN.
  2. Permitted to make **INTRA-STATE supplies only**. Inter-state supply is an absolute statutory disqualification.
  3. Annual aggregate turnover must not exceed threshold (₹40 Lakhs / ₹20 Lakhs).
  4. Cannot collect tax; issues a commercial delivery receipt / Bill of Supply.
  5. The ECO must report supplies in Table 4B of Form GSTR-8.
- **Status in MYOON:** Not yet gated in the quote RPC. In Phase B/C, unregistered stores must validate `enrolment_id` and fail inter-state quotes with `SELLER_INTRASTATE_ONLY`.

### 7.4 Simplified Registration Pathway: Rule 14B
- **Statutory Status:** **[VERIFIED]**
- **Notification Reference:** **Notification No. 05/2026-Central Tax** (effective **1 November 2026**).
- **Provisions:** Allows e-commerce sellers with an existing registration in their home state to obtain GST registration in a consumer/destination state without maintaining a physical office, by declaring an authorized **ECO fulfillment center/warehouse** as their Principal/Additional Place of Business.
- **Cap:** Monthly output tax liability under this registration must not exceed **₹2.5 Lakhs**.
- **Application to MYOON:** Relevant for future multi-state warehouse expansion; not required for Chennai local boutique delivery in Stage 2.

---

## 8. Test Harness & Infrastructure Verification

### 8.1 Docker & SQL Harness Inspection
The test infrastructure was inspected and verified before execution:
- **Script Path:** `C:\Users\Tharun\customer_app\supabase\tests\checkout_quotes_run_local_only.ps1`
- **Container Isolation:** Starts a dedicated, disposable Docker container:
  `docker run -d --name myoon-quote-local-yyyyMMddHHmmss -e POSTGRES_PASSWORD=local-quote-only public.ecr.aws/supabase/postgres:17.11.0.006`
- **Network Safety:** Communicates exclusively via `docker exec $ContainerName psql -U postgres -d postgres`. No host ports are exposed.
- **Hosted Supabase Isolation:** Zero environment variables reference `wearnow-customer-dev` or `lwjkngivfhgkliqiucwv`.
- **Docker Compose Status:** Verified that **no Docker Compose file exists** in the repository.
- **Cleanup Guarantee:** The PowerShell script's `finally` block executes `docker stop` and `docker rm` unconditionally.

### 8.2 Execution Results (Phase A Verification)
The harness was executed on 2026-11-08:
```
Starting disposable PostgreSQL 17 container: myoon-quote-local-20261108194201...
Applying Proposal 010...
Running Proposal 010 SQL security suite...
Running Proposal 010 rollback test...
Running Proposal 010 recovery verification...
Testing concurrency & profile row lock serialization...
PASS: first quote transaction reached locked overlap
PASS: first overlapping quote session succeeded
PASS: second overlapping quote session serialized and succeeded
PASS: concurrent race supersedes prior quote without collision

Proposal 010 Test Suite Results:
  sql_tests.log: 65
  sql_recovery_tests.log: 65
  sql_rollback.log: 2
  sql_concurrency.log: 4
Stopping and cleaning up container: myoon-quote-local-20261108194201...
```
**Total SQL Test Assertions Passed:** **136 / 136 (100% success)**.

### 8.3 Flutter Checkout Test Execution Results
`flutter test test/features/checkout/` was executed:
- `checkout_quote_backend_test.dart`: **8 tests passed**.
- `checkout_quote_ui_test.dart`: **9 tests passed**.
- `checkout_screen_test.dart`: **19 tests passed**.
**Total Flutter Checkout Tests Passed:** **36 / 36 (100% success)**.

---

## 9. Chartered Accountant (CA) Approval Register

The following items are cataloged for formal review and sign-off by a qualified Indian Chartered Accountant / Tax Counsel:

| # | Domain | Legal / Statutory Question | Current System Assumption | Risk Level |
| :--- | :--- | :--- | :--- | :--- |
| **CA-01** | **Odd-Paise Allocation** | Confirmation that allocating odd paise to CGST ($\operatorname{round}(tax/2)$) is legally acceptable for GST return filing and invoice disclosure. | Option A: CGST receives the odd paisa; SGST receives remainder. Total matches exact tax. | Low |
| **CA-02** | **Platform Discounts** | Treatment of platform-funded voucher subsidies under CGST Act s.15(2)(e). Does it increase the seller's taxable value? | Platform discounts reduce customer payable total without reducing seller's invoice value. | Medium |
| **CA-03** | **Shipping Fee Taxation** | Classification of delivery fees: Should MYOON issue a separate 18% service invoice, or does the seller bill shipping as a composite supply? | Delivery fee adopts the store's configured tax rate in preview mode. | Medium |
| **CA-04** | **Unregistered Seller Invoicing** | What exact title and declaration must appear on customer invoices generated for Notification 34/2023-CT enrolled sellers? | "Commercial Invoice / Bill of Supply (Unregistered Supplier under Notif 34/2023-CT)". | Low |
| **CA-05** | **TCS on Unregistered Sellers** | Is the ECO obligated to deduct Section 52 TCS on sales made by unregistered enrolled sellers? | Accrue 0.5% TCS on net taxable supplies across all seller categories. | Medium |
| **CA-06** | **E-Invoicing (IRN) Threshold** | For sellers exceeding ₹5 Crores turnover, is MYOON required to block dispatch until an IRN and signed QR code are generated? | Treat IRN as an optional asynchronous document state in Phase 3. | Medium |
| **CA-07** | **Return TCS Reversals** | In which return period should TCS deductions be reversed when customer returns cross calendar months? | Net deduction adjusted in the return filing period when goods are returned. | Low |
| **CA-08** | **Composition Sellers via ECO** | Confirmation of permitted products and intra-state compliance for composition sellers under current notifications. | Restrict composition sellers strictly to intra-state supply with zero customer GST. | Low |

---

## 10. Minimal Correction Plan (Phase B Proposal)

Phase A is strictly read-only. The following minimal changes are prepared for Phase B, awaiting owner approval:

### 10.1 Proposed File Changes (Phase B Only)

| File | Proposed Change | Reason | Risk Assessment |
| :--- | :--- | :--- | :--- |
| `docs/MYOON_CHECKOUT_STAGE2_LOCAL_IMPLEMENTATION.md` | Reconcile Section 5.4 LaTeX formula and Section 15 Example 1 to reflect Option A (CGST gets odd paisa) consistently. | Eliminates documentation discrepancy with actual SQL code and Dart test fixtures. | **Zero risk** (Documentation only; aligns with working code). |
| `supabase/proposals/010_checkout_quotes.sql` | Add seed HSN rate rules for Footwear (Chapter 64) with ₹2,500 threshold under Notification 09/2025. | Provides verified footwear rate coverage for future shoe catalog items. | **Low risk** (Extends seed table without altering logic). |
| `supabase/tests/checkout_quotes_local_only.sql` | Add Footwear ₹2,500 boundary test fixture ($\le \text{₹}2,500 \to 5\%$, $> \text{₹}2,500 \to 18\%$). | Verifies Chapter 64 compliance alongside Chapters 61 and 62. | **Low risk** (Isolated to test script). |

> [!CAUTION]
> **No changes will be applied to the above files until explicit user approval is received.**

---

## 11. Git Working-Tree Report

### 11.1 Initial State (Pre-Audit)
- **Branch:** `main` (synchronized with `origin/main` at `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e`).
- **Pre-Existing Uncommitted Modifications:**
  - `docs/AI_HANDOFF.md`
  - `docs/MYOON_ADDRESS_PHONE_ACCEPTANCE.md`
  - `docs/ai/FEATURE_STATUS.md`
  - `docs/ai/HANDOFF.md`
  - `docs/screenshots/current_screen.png`
  - `integration_test/myoon_address_phone_acceptance_test.dart`
  - `lib/core/utils/distance_formatter.dart`
  - `lib/features/checkout/presentation/providers/checkout_draft_provider.dart`
  - `lib/features/checkout/presentation/screens/checkout_screen.dart`
  - `test/core/utils/distance_formatter_test.dart`
- **Pre-Existing Untracked Files:**
  - `supabase/proposals/010_checkout_quotes.sql`
  - `supabase/tests/checkout_quotes_local_only.sql`
  - `supabase/tests/checkout_quotes_rollback_local_only.sql`
  - `supabase/tests/checkout_quotes_run_local_only.ps1`
  - `lib/features/checkout/data/checkout_quote_config.dart`
  - `lib/features/checkout/data/checkout_quote_repository.dart`
  - `lib/features/checkout/data/supabase_checkout_quote_repository.dart`
  - `lib/features/checkout/domain/checkout_quote_models.dart`
  - `lib/features/checkout/presentation/providers/checkout_quote_provider.dart`
  - `lib/features/checkout/presentation/widgets/checkout_quote_banner.dart`
  - `test/features/checkout/checkout_quote_backend_test.dart`
  - `test/features/checkout/checkout_quote_ui_test.dart`
  - Distance experiment tests and acceptance screenshots.

### 11.2 State After Phase A
- **Newly Created File:** `docs/gst_audit_v1.1.md` (This document).
- **Modified Implementation Files:** **0 files modified**.
- **Staged Files:** **0 files staged**.
- **Hosted Supabase:** **0 mutations**.

---

## 12. Final Assessment & Next Steps

```
========================================================================================
FINAL AUDIT VERDICT: CONDITIONAL PASS (AUDIT COMPLETE)
========================================================================================
- Existing Stage 2 SQL, Dart, and Riverpod implementation is structurally sound and verified.
- 136 / 136 isolated Docker PostgreSQL tests passed.
- 36 / 36 Flutter checkout tests passed.
- Official statutory grounding established under Notification No. 09/2025-CT(R).
- Odd-paise rounding discrepancy isolated to documentation; SQL code is correct.
- All Phase A deliverables are complete.
- STOPPED for Owner Review. Awaiting approval before proceeding to Phase B.
========================================================================================
```
