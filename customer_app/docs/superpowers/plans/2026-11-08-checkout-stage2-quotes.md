# Checkout Stage 2 (Proposal 010: Delivery Coverage & Quote Engine) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement Checkout Stage 2 locally: Proposal 010 database schema, server-authoritative checkout quote RPCs (`public.checkout_quote`, `public.checkout_quote_status`), store delivery coverage and pricing policies, Indian GST tax treatment, quote lifecycle with concurrency and revision safety, and Flutter Riverpod integration behind a disabled-by-default feature flag.

**Architecture:** A security-definer PostgreSQL quote engine running in `checkout_private` that validates authenticated customer carts and addresses, checks store delivery zones and PIN codes, calculates delivery fees and tax components, persists immutable quote snapshots in `public.checkout_quotes`, and returns a sealed quote state machine (`READY`, `DELIVERY_UNAVAILABLE`, `STOCK_CHANGED`, `PRICE_CHANGED`, etc.). A typed Flutter quote repository and Riverpod notifier watch cart and address changes, fetching and presenting server-authoritative quotes without breaking existing UI or enabling Place Order.

**Tech Stack:** PostgreSQL 17 (Supabase), PL/pgSQL, Row Level Security, Flutter 3.x, Dart 3.x, Riverpod 3.x, Docker (for local disposable test database).

**Spec:** [`docs/MYOON_CHECKOUT_STAGE2_ARCHITECTURE.md`](file:///C:/Users/Tharun/customer_app/docs/MYOON_CHECKOUT_STAGE2_ARCHITECTURE.md)

## Global Constraints

- **Home Delivery Only:** Store Pickup is strictly forbidden across all database schemas, RPC contracts, domain models, and UI flows.
- **Zero Production or Hosted Mutations:** All changes are local. No migrations applied to hosted Supabase `wearnow-customer-dev`; no versioned migration file created under `supabase/migrations/` yet.
- **No Inventory Reservation:** Generating a quote does not reserve stock or create an order.
- **No Trusted Client Financials:** Zero client-supplied prices, totals, fees, or tax rates are accepted.
- **Default-OFF Feature Flag:** Flutter quote backend integration is guarded by `bool.fromEnvironment('MYOON_CHECKOUT_QUOTE_BACKEND') && bool.fromEnvironment('WEARNOW_NEW_DEV_AUTH_APPROVED')`.
- **Preserve Unrelated Work:** ProductCard distance experiment, unapproved Proposal 007, private screenshots, and test APKs remain untouched in the working directory.

## Review Focus

1. **Unserviceable PIN Codes:** Recipient PIN code not mapped in store delivery policy must produce `DELIVERY_UNAVAILABLE` and keep Checkout Total Payable in a pending/disabled state.
2. **Missing Delivery or Tax Configuration:** Store with missing delivery policy or tax profile must return `DELIVERY_POLICY_UNAVAILABLE` or `TAX_CONFIGURATION_INCOMPLETE` without ever defaulting fees to zero or crashing.
3. **Double Taxation Prevention:** Tax-inclusive retail pricing (Indian MRP) must compute tax as a component of subtotal and charge ₹0 additional tax, preventing double taxation.
4. **Catalog Discrepancy Invalidation:** Stale cart price or variant stock depletion between cart add and quote evaluation must return `PRICE_CHANGED` or `STOCK_CHANGED` and block `READY`.
5. **Quote Tampering & Cross-Customer Isolation:** A user requesting a quote for another customer's cart or address must be rejected with 403 Forbidden.

---

### Task 1: Baseline Architecture & Proposal 010 SQL Schema Definition

**Files:**
- Create: `supabase/proposals/010_checkout_quotes.sql`

**Interfaces:**
- Produces:
  - Tables: `store_delivery_policies`, `store_delivery_zones`, `store_serviceable_pincodes`, `store_tax_profiles`, `product_tax_classifications`, `checkout_quotes`, `checkout_quote_lines`
  - Types / Constants: Sealed quote statuses (`READY`, `ADDRESS_REQUIRED`, `DELIVERY_UNAVAILABLE`, `MINIMUM_ORDER_NOT_MET`, `STOCK_CHANGED`, `PRICE_CHANGED`, `DELIVERY_POLICY_UNAVAILABLE`, `TAX_CONFIGURATION_INCOMPLETE`, `QUOTE_EXPIRED`)
  - Schema: `checkout_private` with usage granted only to `authenticated`

- [ ] **Step 1: Write Proposal 010 SQL DDL in `supabase/proposals/010_checkout_quotes.sql`**
  - Define `store_delivery_policies` with `store_id`, `is_delivery_enabled`, `min_order_paise`, `free_delivery_threshold_paise`, `default_delivery_fee_paise`, `estimated_days_min`, `estimated_days_max`, `policy_version`.
  - Define `store_delivery_zones` with `store_id`, `name`, `delivery_fee_paise`, `is_active`.
  - Define `store_serviceable_pincodes` with `(store_id, postal_code)`, `zone_id`, `delivery_fee_override_paise`, `is_active`.
  - Define `store_tax_profiles` with `store_id`, `tax_model ('inclusive', 'exclusive', 'exempt')`, `default_tax_rate_basis_points`, `delivery_tax_rate_basis_points`, `gstin`.
  - Define `product_tax_classifications` with `product_id`, `hsn_code`, `tax_rate_basis_points`, `is_exempt`.
  - Define `checkout_quotes` with `id`, `request_id`, `user_id`, `store_id`, `address_id`, `postal_code`, `status`, `cart_fingerprint`, `subtotal_paise`, `fulfillment_fee_paise`, `tax_paise`, `other_charges_paise`, `discount_paise`, `total_payable_paise`, `quote_payload`, `expires_at`, `superseded_at`.
  - Define `checkout_quote_lines` with `quote_id`, `product_id`, `variant_id`, `offer_id`, `quantity`, `unit_price_paise`, `line_total_paise`, `tax_rate_basis_points`, `tax_paise`.
  - Configure RLS policies: Customer SELECT own quotes (`auth.uid() = user_id`); revoke all client DML; store policies readable by authenticated/anon; quote creation exclusively via security definer RPC.

---

### Task 2: Secure Server-Side Quote RPCs in Proposal 010

**Files:**
- Modify: `supabase/proposals/010_checkout_quotes.sql`

**Interfaces:**
- Produces:
  - Function: `public.checkout_quote(p_store_id text, p_address_id uuid, p_request_id uuid default null) returns jsonb`
  - Function: `public.checkout_quote_status(p_quote_id uuid) returns jsonb`
  - Internal Helpers: `checkout_private.lock_owner()`, `checkout_private.evaluate_delivery()`, `checkout_private.evaluate_tax()`

- [ ] **Step 1: Implement `checkout_private.lock_owner()` and quote calculation logic in `supabase/proposals/010_checkout_quotes.sql`**
  - Lock profile row: `perform 1 from public.profiles where id = auth.uid() for update`.
  - Validate address ownership and Indian 6-digit postal code.
  - Fetch active store cart lines and compute cart fingerprint.
  - Revalidate all item offers via `product_offers` and `offer_variant_stock`: detect inactive offers, out of stock, quantity exceeding stock, or price changes.
  - Evaluate store delivery coverage against `store_delivery_policies` and `store_serviceable_pincodes`:
    - Check delivery enabled.
    - Check postal code serviceability.
    - Evaluate minimum order gate (`min_order_paise`).
    - Resolve delivery fee (override vs zone vs default) and free delivery threshold.
  - Evaluate tax profile against `store_tax_profiles`:
    - Support `'inclusive'` (MRP mode: calculate included tax component, 0 additional tax).
    - Support `'exclusive'` (add-on tax).
    - Support `'exempt'` (0 tax).
  - Persist snapshot into `checkout_quotes` and `checkout_quote_lines`.
  - Invalidate prior quotes for `(user_id, store_id)` by marking `superseded_at = clock_timestamp()`.
  - Support idempotency on `(user_id, p_request_id)`.
  - Implement `public.checkout_quote_status(p_quote_id uuid)` to recheck expiry and catalog changes.

---

### Task 3: Local Disposable Docker SQL & Security Test Suite

**Files:**
- Create: `supabase/tests/checkout_quotes_local_only.sql`
- Create: `supabase/tests/checkout_quotes_rollback_local_only.sql`
- Create: `supabase/tests/checkout_quotes_run_local_only.ps1`

**Interfaces:**
- Consumes: `supabase/migrations/001-006, 008, 009`, `supabase/proposals/010_checkout_quotes.sql`
- Produces: Complete automated test runner executing 30+ test cases in disposable Docker PostgreSQL 17 container.

- [ ] **Step 1: Write `supabase/tests/checkout_quotes_local_only.sql`**
  - Seed synthetic test stores, products, variants, delivery policies, zones, PIN mappings, and tax profiles.
  - Create synthetic test users (Alice and Bob) with addresses and carts.
  - Test Case 1: Anonymous call rejected.
  - Test Case 2: Customer isolation (Bob cannot quote Alice's cart/address).
  - Test Case 3: Serviceable PIN code returns `READY` with configured fee.
  - Test Case 4: Unserviceable PIN code returns `DELIVERY_UNAVAILABLE`.
  - Test Case 5: Unconfigured store returns `DELIVERY_POLICY_UNAVAILABLE`.
  - Test Case 6: Suspended delivery returns `DELIVERY_UNAVAILABLE`.
  - Test Case 7: Subtotal exceeding threshold returns `fulfillment_fee_paise = 0`.
  - Test Case 8: Subtotal below minimum order returns `MINIMUM_ORDER_NOT_MET`.
  - Test Case 9: Tax-inclusive pricing correctly computes included tax without double-charging.
  - Test Case 10: Missing tax configuration returns `TAX_CONFIGURATION_INCOMPLETE`.
  - Test Case 11: Price change in catalog returns `PRICE_CHANGED`.
  - Test Case 12: Stock depletion returns `STOCK_CHANGED`.
  - Test Case 13: Quote expiration after validity window.
  - Test Case 14: Idempotent request replay returns same quote without duplicate insert.
  - Test Case 15: New quote supersedes prior quote.
- [ ] **Step 2: Write `supabase/tests/checkout_quotes_rollback_local_only.sql`**
  - Drop all Proposal 010 objects and verify schema cleanly returns to Migration 009 state.
- [ ] **Step 3: Write and execute `supabase/tests/checkout_quotes_run_local_only.ps1`**
  - Start disposable container `public.ecr.aws/supabase/postgres:17.11.0.006`.
  - Replay migrations 001–006, 008, 009, then proposal 010.
  - Execute test suite, concurrency race tests, rollback test, and recovery test.
  - Stop container cleanly.

---

### Task 4: Flutter Quote Domain Models and Repository

**Files:**
- Create: `lib/features/checkout/domain/checkout_quote_models.dart`
- Create: `lib/features/checkout/data/checkout_quote_repository.dart`
- Create: `lib/features/checkout/data/supabase_checkout_quote_repository.dart`
- Test: `test/features/checkout/checkout_quote_backend_test.dart`

**Interfaces:**
- Produces:
  - `CheckoutQuoteStatus` enum: `ready`, `addressRequired`, `deliveryUnavailable`, `minimumOrderNotMet`, `stockChanged`, `priceChanged`, `deliveryPolicyUnavailable`, `taxConfigurationIncomplete`, `quoteExpired`, `unknown`
  - `ServerCheckoutQuote` domain model with pricing, items, delivery estimate, and expiry
  - `CheckoutQuoteRepository` abstract interface and `SupabaseCheckoutQuoteRepository` implementation
  - Feature flag: `CheckoutQuoteBackendConfig.enabled`

- [ ] **Step 1: Write failing unit test in `test/features/checkout/checkout_quote_backend_test.dart`**
  - Test JSON deserialization of all quote states (`READY`, `DELIVERY_UNAVAILABLE`, `STOCK_CHANGED`, etc.).
  - Test integer paise mapping to `Money`.
  - Test conversion to legacy `CheckoutQuote` for `CheckoutPricing.forCart`.
- [ ] **Step 2: Run test to verify it fails**
  - Run: `flutter test test/features/checkout/checkout_quote_backend_test.dart`
- [ ] **Step 3: Implement domain models and repositories**
  - Implement `lib/features/checkout/domain/checkout_quote_models.dart`.
  - Implement `lib/features/checkout/data/checkout_quote_repository.dart`.
  - Implement `lib/features/checkout/data/supabase_checkout_quote_repository.dart`.
- [ ] **Step 4: Run test to verify it passes**
  - Run: `flutter test test/features/checkout/checkout_quote_backend_test.dart`

---

### Task 5: Flutter Riverpod State Management & Checkout UI Integration

**Files:**
- Create: `lib/features/checkout/presentation/providers/checkout_quote_provider.dart`
- Modify: `lib/features/checkout/presentation/screens/checkout_screen.dart`
- Modify: `lib/features/checkout/presentation/widgets/checkout_sections.dart`
- Modify: `lib/features/checkout/presentation/widgets/checkout_address_section.dart`
- Test: `test/features/checkout/checkout_quote_ui_test.dart`

**Interfaces:**
- Produces:
  - `checkoutQuoteControllerProvider.family<CheckoutQuoteState, String>`
  - Reactive quote fetching when address or cart subtotal changes
  - Inline error banners for unserviceable PIN codes and minimum order shortfalls
  - Expired quote banner with "Refresh Quote" action
  - Disabled Place Order maintained across all states

- [ ] **Step 1: Write failing widget test in `test/features/checkout/checkout_quote_ui_test.dart`**
  - Test UI rendering in `READY` state with live fee and total.
  - Test UI rendering in `DELIVERY_UNAVAILABLE` state with warning banner.
  - Test UI rendering in `QUOTE_EXPIRED` state with refresh button.
  - Test that Place Order button remains disabled.
- [ ] **Step 2: Run test to verify it fails**
  - Run: `flutter test test/features/checkout/checkout_quote_ui_test.dart`
- [ ] **Step 3: Implement provider and UI wiring**
  - Implement `checkout_quote_provider.dart` watching `cartControllerProvider` and `checkoutDraftProvider.address`.
  - Update `CheckoutScreen` and `CheckoutSummary` to consume the server quote when enabled.
- [ ] **Step 4: Run test to verify it passes**
  - Run: `flutter test test/features/checkout/checkout_quote_ui_test.dart`

---

### Task 6: Full Verification, Regression & Security Review

**Files:**
- Test: All Flutter unit and widget tests
- Test: Full SQL test suite in Docker
- Test: Cart, Address, and Store regression suites

- [ ] **Step 1: Run `flutter analyze --no-pub`**
- [ ] **Step 2: Run full Flutter test suite (`flutter test --no-pub`)**
- [ ] **Step 3: Run SQL security suite in Docker (`customer_addresses_run_local_only.ps1` and `checkout_quotes_run_local_only.ps1`)**
- [ ] **Step 4: Verify release build (`flutter build apk --release`)**

---

### Task 7: Final Architecture Implementation Report

**Files:**
- Create: `docs/MYOON_CHECKOUT_STAGE2_LOCAL_IMPLEMENTATION.md`

- [ ] **Step 1: Compile comprehensive Stage 2 implementation report covering all 17 sections specified in prompt.**
- [ ] **Step 2: Verify zero hosted mutations, zero commits/pushes, zero phone interactions.**
