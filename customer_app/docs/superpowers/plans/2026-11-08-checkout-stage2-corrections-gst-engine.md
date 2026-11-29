# MYOON — Checkout Stage 2 Corrections & HSN/GST Engine Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

---

## 1. Plan Overview & Objectives

Bring local Checkout Stage 2 (Proposal 010) into complete conformance with Architecture v2.0 (`docs/MYOON_CHECKOUT_STAGE2_ARCHITECTURE.md`) and implement an Indian GST calculation engine for fashion e-commerce.

### Key Invariants:
1. **HOME DELIVERY ONLY:** Store Pickup is completely prohibited across DB schemas, RPC functions, Dart models, and UI.
2. **LOCAL ONLY:** 0 mutations to hosted Supabase `wearnow-customer-dev` (`lwjkngivfhgkliqiucwv`). Zero versioned migrations in `supabase/migrations/` (Proposal 010 remains unversioned in `supabase/proposals/010_checkout_quotes.sql`).
3. **DO NOT TOUCH:** Proposal 007 (`supabase/proposals/007_review_helpful_votes.sql`) or unrelated working tree files (ProductCard distance experiment, screenshots).
4. **NO UNAPPROVED DEFAULTS:** Every silent fallback (0% tax, default 6204 HSN, free delivery, auto-enabled delivery) is removed; missing configuration blocks `READY`.
5. **HSN-BASED GST ENGINE:** Verified HSN rules, sale-value slabs (Chapters 61 & 62: <= ₹2,500/piece -> 5%, > ₹2,500/piece -> 18%), per-piece evaluation, intra-state (CGST + SGST) vs inter-state (IGST), exact integer paise arithmetic, deterministic rounding.
6. **REQUEST IDEMPOTENCY & INVALIDATION:** Mandatory client `request_id`, canonical dependency fingerprinting, identical retry without TTL renewal, complete invalidation on cart/catalog/address/policy/tax drift.
7. **SECURE RPC CHAIN:** Public `SECURITY INVOKER` wrappers calling private `SECURITY DEFINER` entry functions with explicit `auth.uid()` derivation and row-level locking.

---

## 2. File Structure & Responsibilities

| File | Responsibility |
|---|---|
| `supabase/proposals/010_checkout_quotes.sql` | Corrected, complete Proposal 010 DDL, tables, constraints, RLS, helper functions, tax engine, and RPCs (`checkout_quote`, `checkout_quote_status`). |
| `supabase/tests/checkout_quotes_local_only.sql` | Comprehensive SQL functional, security, tax, delivery, and lifecycle test suite (covers all 20 tax scenarios + backend tests). |
| `supabase/tests/checkout_quotes_rollback_local_only.sql` | Complete teardown / rollback test ensuring atomic cleanup of all Proposal 010 objects. |
| `supabase/tests/checkout_quotes_run_local_only.ps1` | Automated test runner orchestrating disposable Docker PostgreSQL 17 execution. |
| `lib/features/checkout/domain/checkout_quote_models.dart` | Updated domain models supporting request UUID, 16 quote states, CGST/SGST/IGST breakdown, HSN line items, and affected items. |
| `lib/features/checkout/data/checkout_quote_repository.dart` | Updated abstract repository contract with mandatory `requestId`. |
| `lib/features/checkout/data/supabase_checkout_quote_repository.dart` | Implemented Supabase RPC calls with `requestId` generation, retry semantics, and robust deserialization. |
| `lib/features/checkout/presentation/providers/checkout_quote_provider.dart` | Riverpod family controller managing request generation, async lifecycle, and invalidation. |
| `lib/features/checkout/presentation/widgets/checkout_quote_banner.dart` | UI status banner handling all Architecture v2.0 non-READY states with recovery CTAs. |
| `lib/features/checkout/presentation/screens/checkout_screen.dart` | Preserved checkout UI with server quote banners and strictly disabled Place Order CTA. |
| `test/features/checkout/checkout_quote_backend_test.dart` | Unit tests for domain models, HSN/GST breakdown, request idempotency, and repository. |
| `test/features/checkout/checkout_quote_ui_test.dart` | Widget tests for banner rendering across all quote states, zero pickup guarantee, and disabled Place Order. |
| `docs/MYOON_CHECKOUT_STAGE2_LOCAL_IMPLEMENTATION.md` | Comprehensive 17-section implementation, tax verification, and compliance audit report. |

---

## 3. Tasks Breakdown

### Task 1: Complete Gap Audit & SQL Schema Redesign (Proposal 010)
- [ ] Document gap audit compliance matrix comparing existing SQL against Architecture v2.0.
- [ ] Rewrite `supabase/proposals/010_checkout_quotes.sql` tables:
  - `store_delivery_policies`: versioned policies with `revision`, `status` (`UNCONFIGURED`, `ACTIVE`, `SUSPENDED`), `is_current boolean`, remove invented default days and auto-enabled flags.
  - `store_delivery_zones`: zone codes, enabled flag, fee overrides, destination jurisdiction.
  - `store_serviceable_pincodes`: exact PIN mapping, zone reference, override fee, verified destination jurisdiction.
  - `store_tax_profiles`: store tax identity, `gstin`, `seller_state_code`, `gst_registered`, `tax_invoice_eligible`, `verification_status`, `delivery_tax_rate_basis_points`, `tax_model` (`inclusive`, `exclusive`, `exempt`).
  - `hsn_rate_rules`: HSN classification rules, `hsn_code`, `description`, `min_piece_price_paise`, `max_piece_price_paise`, `rate_basis_points`, `effective_from`, `effective_to`, `verification_status`, `source_notification`.
  - `product_tax_classifications`: maps product/offer to `hsn_code`, optional variant override, `is_exempt`, `verification_status`.
  - `checkout_quotes`: immutable quote snapshots, `request_id`, `canonical_fingerprint`, full integer monetary breakdown (`subtotal_paise`, `delivery_fee_paise`, `tax_included_in_subtotal_paise`, `added_tax_paise`, `cgst_paise`, `sgst_paise`, `igst_paise`, `delivery_tax_paise`, `total_payable_paise`), `status` (16 v2.0 states).
  - `checkout_quote_lines`: line snapshots with `hsn_code`, `unit_price_paise`, `quantity`, `tax_rate_basis_points`, `taxable_value_paise`, `tax_paise`, `cgst_paise`, `sgst_paise`, `igst_paise`.

### Task 2: Implement Secure Call Chain & HSN Tax Engine in SQL
- [ ] Implement GSTIN format and checksum validator `checkout_private.validate_gstin(text)`.
- [ ] Implement `checkout_private.lock_owner()`.
- [ ] Implement `checkout_private.resolve_hsn_tax_rule(...)`:
  - Evaluates per-piece unit price against `hsn_rate_rules` for the line's HSN code.
  - Slabs for Chapters 61/62: <= ₹2,500/piece -> 5% (500 bps), > ₹2,500/piece -> 18% (1800 bps).
  - Other goods (accessories, bags, jewellery) use their source-backed HSN rate.
  - Unverified HSN or missing rule throws/blocks with `TAX_CONFIGURATION_INCOMPLETE`.
- [ ] Implement `checkout_private.calculate_line_tax(...)`:
  - Inclusive extraction: `taxable = round(line_total * 10000 / (10000 + rate))`, `tax = line_total - taxable`.
  - Exclusive addition: `taxable = line_total`, `tax = round(line_total * rate / 10000)`.
  - Exempt: `tax = 0`.
  - Intra-state (seller state = destination state): `cgst = round(tax / 2)`, `sgst = tax - cgst`, `igst = 0`.
  - Inter-state (seller state != destination state): `igst = tax`, `cgst = 0`, `sgst = 0`.
  - Unknown destination jurisdiction: blocks with `TAX_CONFIGURATION_INCOMPLETE`.
- [ ] Implement delivery coverage & fee engine:
  - Validates active store & active delivery policy version.
  - Checks exact PIN mapping.
  - Precedence: PIN override > Zone override > Base fee.
  - Free delivery threshold waiver (`THRESHOLD_WAIVER`).
- [ ] Implement `checkout_private.quote_owned(...)` (`SECURITY DEFINER`):
  - Validates `p_request_id` (mandatory UUID).
  - Takes profile row lock.
  - Checks idempotency: if request_id matches existing quote:
    - Same fingerprint -> returns existing quote (no TTL extension).
    - Different fingerprint -> returns `REQUEST_CONFLICT`.
  - Evaluates cart, stock, price, coverage, tax, delivery fee, totals.
  - On non-READY: returns typed reason code with `payable_total_paise = null` (no stale total).
  - On READY: persists quote & lines, marks prior quotes `SUPERSEDED`, returns full structured payload.
- [ ] Implement `checkout_private.status_owned(...)` (`SECURITY DEFINER`):
  - Checks expiry, revalidates stock/price/cart/policy/tax drift.
  - If drift detected, marks `QUOTE_INVALIDATED` or `STOCK_CHANGED` / `PRICE_CHANGED`.
- [ ] Implement public wrappers:
  - `public.checkout_quote(p_store_id text, p_address_id uuid, p_request_id uuid)` (`SECURITY INVOKER`).
  - `public.checkout_quote_status(p_quote_id uuid)` (`SECURITY INVOKER`).

### Task 3: Local PostgreSQL Automated Test Suite (All 20 Tax Tests + Backend Tests)
- [ ] Create `supabase/tests/checkout_quotes_local_only.sql` covering:
  1. Verified HSN and effective-dated rule (apparel <= ₹2,500 -> 5%).
  2. Missing HSN blocks with `TAX_CONFIGURATION_INCOMPLETE`.
  3. Invalid GSTIN format rejection.
  4. Structurally valid unverified GSTIN rejection.
  5. Apparel per-piece ₹2,500 threshold (at ₹2,500 -> 5%, at ₹2,501 -> 18%).
  6. Below/equal/above boundary assertions.
  7. Quantity changes do not turn per-piece bands into whole-cart bands (3 x ₹1,500 = ₹4,500 still 5%).
  8. Mixed HSN cart (apparel 5% + accessory 18%) in single quote.
  9. Inclusive price tax extraction.
  10. Exclusive price tax addition.
  11. Exempt goods (0 tax).
  12. Intra-state CGST + SGST allocation (exact 50/50 split and odd paise rounding).
  13. Inter-state IGST allocation.
  14. Unknown/unverified destination jurisdiction blocks with `TAX_CONFIGURATION_INCOMPLETE`.
  15. Missing tax configuration blocks READY.
  16. Out-of-date effective tax rule blocks READY.
  17. Discounted sale-value boundary.
  18. Zero double-tax addition on inclusive prices.
  19. Exact integer paise arithmetic reconciliation (`total = subtotal + added_tax + fee`).
  20. Tax rule revision invalidates quotes.
  21. Delivery model: missing fee blocks, missing coverage blocks, explicit zero works, zone/PIN fee precedence, suspended delivery.
  22. Request idempotency: identical retry returns same quote; different fingerprint returns `REQUEST_CONFLICT`.
  23. Concurrency: overlapping sessions serialize via row lock without deadlocks.
- [ ] Update `supabase/tests/checkout_quotes_rollback_local_only.sql` for complete atomic teardown.
- [ ] Run `supabase/tests/checkout_quotes_run_local_only.ps1` in Docker PostgreSQL 17 and verify 100% pass.

### Task 4: Flutter Domain, Data & Provider Updates
- [ ] Update `lib/features/checkout/domain/checkout_quote_models.dart`:
  - Add `requestId` to `ServerCheckoutQuote`.
  - Add `GstBreakdown` (`cgstPaise`, `sgstPaise`, `igstPaise`, `taxIncludedInSubtotalPaise`, `addedTaxPaise`).
  - Add `HsnLineQuote` domain model.
  - Add all 16 enum values for `CheckoutQuoteStatus`.
- [ ] Update `lib/features/checkout/data/checkout_quote_repository.dart` and `supabase_checkout_quote_repository.dart`:
  - Pass `requestId` (generate per checkout attempt or reuse for retry).
  - Handle all 16 response states.
- [ ] Update `lib/features/checkout/presentation/providers/checkout_quote_provider.dart`:
  - Manage request ID lifecycle.
  - Clear payable state immediately on cart/address change.
- [ ] Update `lib/features/checkout/presentation/widgets/checkout_quote_banner.dart`:
  - Support banners for `TAX_CONFIGURATION_INCOMPLETE`, `DELIVERY_POLICY_UNAVAILABLE`, `QUOTE_INVALIDATED`, `REQUEST_CONFLICT`, etc.
- [ ] Update `lib/features/checkout/presentation/screens/checkout_screen.dart`:
  - Wire banner and ensure Place Order is unconditionally disabled.

### Task 5: Flutter Verification & Analyzer
- [ ] Update `test/features/checkout/checkout_quote_backend_test.dart` for new models, HSN rules, and idempotency.
- [ ] Update `test/features/checkout/checkout_quote_ui_test.dart` for all banner states and zero pickup guarantee.
- [ ] Run `flutter analyze --no-pub` (verify 0 issues).
- [ ] Run `flutter test --no-pub` (verify all tests pass).
- [ ] Run `flutter build apk --debug` (verify compilation).

### Task 6: Documentation & Completion Report
- [ ] Update `docs/MYOON_CHECKOUT_STAGE2_LOCAL_IMPLEMENTATION.md` with:
  - Requirement-by-requirement gap audit matrix.
  - Full GST/HSN architecture and regulatory references (CBIC notifications, GST Council).
  - Synthetic test calculation examples.
  - Concurrency, security, and verification test results.
- [ ] Present completion report and stop for owner review.
