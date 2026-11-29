# MYOON — Checkout Stage 2 Final Android Emulator Acceptance

**Date:** 2026-11-08 (Verified at 23:01 IST)  
**Repository:** `C:/Users/Tharun/customer_app`  
**Working Branch:** `main` (Baseline HEAD: `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e`)  
**Target Device:** Google Pixel 8 Android Emulator (`WearNow_Pixel_8_API_36`, `emulator-5554`, Android 16 API 36, $1080 \times 2400$, density 2.625)  
**Primary Reference:** [`docs/MYOON_CHECKOUT_STAGE2_CONTRACT_FIXES_LOCAL.md`](file:///c:/Users/Tharun/customer_app/docs/MYOON_CHECKOUT_STAGE2_CONTRACT_FIXES_LOCAL.md)  
**Final Assessment:** **CONDITIONAL PASS** (Local Android emulator & deterministic contract fixes PASS; Hosted Proposal 010 deployment is NOT TESTED)

---

## 1. Executive Summary & Verification Scope

This report documents the final read-only Android emulator acceptance review of the corrected Checkout Stage 2 implementation for MYOON following local contract fixes F1–F6.

### Summary of Executed Verification:
1. **Fresh Emulator Acceptance:** The latest debug APK (`build/app/outputs/flutter-apk/app-debug.apk` incorporating F1–F5 contract fixes) was installed onto `emulator-5554`. The complete customer journey (`Home → Product Details → Cart → Address → Checkout`) was interactively navigated and verified with live screen captures.
2. **Fresh Automated Flutter Test Evidence:** Ran `flutter test --no-pub`. **1,047 / 1,047 tests passed** (100% green in 2m 18s).
3. **Fresh Flutter Static Analysis:** Ran `flutter analyze --no-pub`. **0 warnings, 0 errors** (clean in 13.8s).
4. **Fresh PostgreSQL Local Concurrency & Security Suite:** Executed `supabase/tests/checkout_quotes_run_local_only.ps1` against a disposable PostgreSQL 17 Docker container. **650 assertions passed, 0 failed** (209 behavior/security, 209 rollback-restoration replay, 4 rollback, 41 concurrency, 82 Cart regressions, 105 Address regressions). Container cleanly disposed.
5. **No Code Mutations / Preserved Tree:** Zero implementation changes were made during this audit. No Git commits, stashes, resets, or hosted Supabase modifications occurred.

---

## 2. Phase 1: Repository & Baseline Inspection

- **Git Status:** 12 tracked modifications (documentation, distance formatter experiment, checkout providers/widgets) and untracked contract test suites/reports preserved cleanly. Zero staged files.
- **Hosted Supabase Status:** Confirmed **zero deployment of Proposal 010** on hosted Supabase `wearnow-customer-dev` (`lwjkngivfhgkliqiucwv`). Staging and production instances remain pristine.
- **Operating Modes:**
  - **Offline Preview Mode (Default):** Guest session, local in-memory/persisted cart, preview checkout with sample address book, zero network mutations.
  - **Live Authenticated Mode (Guarded):** Enabled when `cartRepositoryProvider.usingGuest == false` or `checkoutQuoteBackendEnabledProvider == true`. Evaluates server-side quotes and permanently disables the Place Order button.

---

## 3. Phase 2: Android Emulator Customer Journey

The complete customer journey was verified on the Pixel 8 Android emulator (`WearNow_Pixel_8_API_36`):

```mermaid
flowchart TD
    A["01-03: Fresh Launch & Home\n(Amethyst Collection, Nearby Boutiques)"] --> B["04-05: Home Scrolled\n(New Arrivals Feed)"]
    B --> C["06-07: Product Details\n(Handloom Linen Nehru Jacket, ₹2,899, Size S)"]
    C --> D["08: Add to Cart\n(Live SnackBar & Cart Badge '1')"]
    D --> E["09: Cart Screen\n(Amethyst Design House, ₹2,899 Subtotal)"]
    E --> F["10: Checkout Initial\n(Home Delivery Only, Store Info, Address Form)"]
    F --> G["15: Place Order without Address\n(Inline Red Errors & Top Warning Banner)"]
    G --> H["16-18: Address Validation\n(Phone Validation '12345' -> Inline Regex Error)"]
    H --> I["20-22: Complete Address Fields\n(Priya Raman, 9876543210, Chennai 600086)"]
    I --> J["23: Address Saved\n(Card Collapsed, Radio Selected)"]
    J --> K["24: Payment Selection\n(Cash on Delivery Radio Selected)"]
    K --> L["25: Place Order Preview Action\n(Disclaimer Banner, Zero Network Mutations)"]
    L --> M["Navigation & State Preservation\n(Android BACK Key Returns to Cart Intact)"]
    M --> N["Empty Cart Experience\n(Trash Icon -> 'Your cart is empty', Undo SnackBar)"]
```

### Detailed Inspection Points:
1. **Store-Specific Carts:** Cart and Checkout are strictly scoped to *Amethyst Design House*. Items from different boutiques are isolated into distinct store carts.
2. **Selected-Address Identity (Fix F5):** The address section carries explicit UUID identity (`savedAddressId`) rather than brittle text matching. When saved, the form collapses into a selectable card with active radio indicator and "+ Add New Address" option.
3. **Checkout Loading & Error Handling:** Initial checkout transitions cleanly from a skeleton placeholder. Missing address or missing payment triggers immediate inline field outlines and top warning banners.
4. **GST-Inclusive Pricing Presentation:** All catalog prices in Chennai boutiques are GST-inclusive.
5. **Delivery Fee & Delivery GST Presentation (Fix F1):** In preview mode, delivery fees and taxes are displayed as *"Calculated at checkout"*. Delivery tax is treated as informational and included within delivery fees, not added twice.
6. **Authoritative Payable Total:** In the preview environment without a live server quote, `pricing.total` is `null`. The summary card strictly hides the total payable, displaying *"Total payable appears once delivery fees and taxes are confirmed."* This guarantees that unconfirmed or stale payable amounts are never shown to the customer.
7. **Quote Expiry & Invalidation (Fix F3/F4):** Audited via deterministic tests and UI mapping: expired quotes display an informational banner with an active "Refresh Quote" button.
8. **Navigation & Android Back Behavior:** Pressing the Android BACK key pops back from Checkout to Cart, preserving store ID, selected variants, quantities, and subtotal minor units.
9. **Screen Layout, Overflow & Scrolling:** Tested on Pixel 8 ($1080 \times 2400$, density 2.625). Handled soft numeric keypad transitions, full vertical scrolling, and multi-line address fields with **zero RenderFlex overflows**.

---

## 4. Phase 3: Review of Corrected Scenarios (F1–F5) & ₹2,600 Payable Example

### 4.1 The Corrected ₹2,600 Payable Example
In the previous implementation (Finding F1), included delivery tax (1,525 paise on a ₹100 delivery charge) was treated as an additive charge on top of delivery fees, incorrectly yielding 261,525 paise (₹2,615.25).

The corrected implementation in Proposal 010 and Flutter domain models reconciles:
$$\begin{aligned}
\text{Merchandise Subtotal (Inclusive 5\% GST)} &= \text{₹2,500.00 (250,000 paise)} \\
\text{Delivery Fee (Inclusive 18\% GST)} &= \text{₹100.00 (10,000 paise)} \\
\text{Included Goods Tax (Informational)} &= \text{₹119.05 (11,905 paise)} \\
\text{Included Delivery Tax (Informational)} &= \text{₹15.25 (1,525 paise)} \\
\text{Total Tax (Informational)} &= \text{₹134.30 (13,430 paise)} \\
\mathbf{\text{Authoritative Total Payable}} &= \mathbf{\text{₹2,600.00 (260,000 paise)}}
\end{aligned}$$

- **Deterministic Test Verification:** Verified in `test/features/checkout/checkout_quote_contract_test.dart` and `test/features/checkout/checkout_quote_controller_test.dart`. When replaying the real PostgreSQL response (`test/features/checkout/fixtures/postgres_ready_saved.json`), the parser, controller, and UI assert `expect(find.text('₹2,600'), findsOneWidget)` and `expect(find.text('₹2,615.25'), findsNothing)`.
- **Live Emulator Behavior:** In the live offline preview mode, because Proposal 010 is not deployed on hosted Supabase, the app does not invent or hardcode a fake ₹2,600 value. It displays *"Calculated at checkout"* and hides the total payable until authoritative server quotes are enabled.

### 4.2 F1–F5 Contract Fixes Verification Summary
- **F1 (Delivery Tax Double Counting):** Delivery tax is strictly informational. Authoritative server total (260,000 paise) governs.
- **F2 (Permissive READY):** Strict validation enforces contract version 1, valid UUIDs, store/request/address binding, `CURRENT` lifecycle, non-negative integer pricing, and valid timestamps.
- **F3 (Incomplete Lifecycle):** Monotonic private revision epochs invalidate quotes when cart or address changes. Controller clears invalid data and handles resume/refresh.
- **F4 (Unsafe Request Replay):** SHA-256 canonical fingerprinting binds request ID to payload. Altered replays return `REQUEST_CONFLICT`.
- **F5 (Ambiguous Address Identity):** Explicit `savedAddressId` UUID tracking ensures address selection and edits bind to verified identities without default substitution.

---

## 5. Phase 4: Audit of All 16 Quote States

The 16 states declared in `public.checkout_quotes` and `enum CheckoutQuoteStatus` are categorized across SQL-returned, exception-mapped, and client-side states:

| # | `CheckoutQuoteStatus` Wire Status | Handling Layer | UI Banner / Presentation | Total Payable Display |
|---|---|---|---|---|
| 1 | `READY` | SQL Return | Hidden (Quote confirmed) | **Displays authoritative total (₹2,600)** |
| 2 | `ADDRESS_REQUIRED` | SQL Return | Inline address form | **Hidden** (Subtotal shown; fees pending) |
| 3 | `CART_EMPTY` | SQL Return | Warning banner + "Review Cart" button | **Hidden** |
| 4 | `DELIVERY_UNAVAILABLE` | SQL Return | Error banner: *"This boutique does not deliver to selected PIN"* | **Hidden** (Blocks checkout) |
| 5 | `DELIVERY_POLICY_UNAVAILABLE` | SQL Return | Warning banner: *"Delivery details pending"* | **Hidden** |
| 6 | `MINIMUM_ORDER_NOT_MET` | SQL Return | Warning banner: *"Add more items to qualify"* | **Hidden** |
| 7 | `STOCK_CHANGED` | SQL Return | Error banner: *"Stock updates"* + "Review Cart" button | **Hidden** |
| 8 | `PRICE_CHANGED` | SQL Return | Warning banner: *"Catalog prices updated"* + "Review Cart" | **Hidden** |
| 9 | `TAX_CONFIGURATION_INCOMPLETE` | SQL Return | Warning banner: *"Tax details not available"* | **Hidden** (Blocks missing GST) |
| 10 | `QUOTE_EXPIRED` | SQL Return | Info banner: *"Quote Expired"* + "Refresh Quote" button | **Hidden** (Requires recalculation) |
| 11 | `QUOTE_INVALIDATED` | SQL Return | Warning banner: *"Checkout details changed"* + "Refresh Quote" | **Hidden** |
| 12 | `QUOTE_UNAVAILABLE` | SQL Return | Warning banner: *"Unable to confirm quote"* | **Hidden** |
| 13 | `REQUEST_CONFLICT` | SQL Return | Warning banner: *"Request conflict. Please retry."* | **Hidden** |
| 14 | `CHARGES_CONFIGURATION_INCOMPLETE` | Constraint Alternative | Warning banner: *"Delivery charges configuration incomplete"* | **Hidden** |
| 15 | `RETRYABLE_CONFLICT` | Exception Mapping | Transient DB lock/serialization failure mapped to retryable banner | **Hidden** |
| 16 | `UNAUTHORIZED` | Exception Mapping | Permission error `42501` / 401 mapped to session expiry banner | **Hidden** |

**Critical Invariant:** For every non-`READY` status, `toCheckoutQuote()` returns `null`. The total payable is **never displayed stale**.

---

## 6. Phase 5: Place Order Safety & Boundary Audit

1. **Live Place Order Disabled at Framework Level:**
   `onPressed: live || busy ? null : onPressed` ensures that when connected to a live cart, the button is rendered disabled with a lock icon.
2. **Offline Preview Isolation:**
   Tapping Place Order in preview mode executes in-memory draft validation only, displaying the informational banner *"Checkout preview only — orders and payments are not connected yet."* Zero network or database operations occur.
3. **Release Build Tree-Shaking:**
   `_PreviewIndicator` is enclosed in `if (kDebugMode)` and tree-shaken from release builds.
4. **Debug Indicators Not Authorization Controls:**
   Authorization is enforced by backend RLS, `auth.uid()` derivation, immutable proposal constraints, and button disabled states.

---

## 7. Phase 6: Unexercised Scenarios (NOT TESTED)

As mandated by Task 10, scenarios that require live hosted Supabase deployment cannot be exercised because Proposal 010 is not deployed to `wearnow-customer-dev` (`lwjkngivfhgkliqiucwv`):

| Scenario | Reason Not Exercised | Status |
|---|---|---|
| Real network latency and roundtrip RPC execution against hosted Supabase | Proposal 010 is not deployed on `lwjkngivfhgkliqiucwv` | **NOT TESTED** |
| Hosted PostgREST JWT authentication and live session token expiry | Hosted RPCs do not exist | **NOT TESTED** |
| Multi-device live concurrent cart/quote races over internet connections | Hosted database has no quote schema | **NOT TESTED** |
| Real dynamic quote countdown against live NTP-synchronized server clocks | Evaluated via local unit/widget clocks only | **NOT TESTED** |
| Real payment gateway redirect and order persistence | Stage 3 has not been started | **NOT TESTED** |

---

## 8. Screen Capture Inventory (`docs/screenshots/myoon_checkout_stage2_emulator/`)

The following fresh screen captures were taken directly from the Pixel 8 Android emulator:

| Capture File | Inspected Screen / Interaction | Key Verification Points |
|---|---|---|
| [`01_app_fresh_launch.png`](file:///c:/Users/Tharun/customer_app/docs/screenshots/myoon_checkout_stage2_emulator/01_app_fresh_launch.png) | Welcome / Auth Gate | Brand typography, preview exploration entry point |
| [`02_home_screen.png`](file:///c:/Users/Tharun/customer_app/docs/screenshots/myoon_checkout_stage2_emulator/02_home_screen.png) | Home Screen Shimmer | Clean skeleton transition during data initialization |
| [`03_home_screen_populated.png`](file:///c:/Users/Tharun/customer_app/docs/screenshots/myoon_checkout_stage2_emulator/03_home_screen_populated.png) | Home Screen Populated | Chennai Boutique Edit hero, categories, nearby stores |
| [`04_home_scrolled.png`](file:///c:/Users/Tharun/customer_app/docs/screenshots/myoon_checkout_stage2_emulator/04_home_scrolled.png) | Home Screen Scrolled | Store cards with distance chips and open status |
| [`05_home_new_arrivals.png`](file:///c:/Users/Tharun/customer_app/docs/screenshots/myoon_checkout_stage2_emulator/05_home_new_arrivals.png) | New Arrivals Catalog | Boutique products: Nehru Jacket, Kanjivaram Kurta, Dupatta |
| [`06_product_details_jacket.png`](file:///c:/Users/Tharun/customer_app/docs/screenshots/myoon_checkout_stage2_emulator/06_product_details_jacket.png) | Product Details Loading | Product Details route transition |
| [`07_product_details_loaded.png`](file:///c:/Users/Tharun/customer_app/docs/screenshots/myoon_checkout_stage2_emulator/07_product_details_loaded.png) | Product Details Loaded | Nehru Jacket (₹2,899, Size S), Amethyst Design House card |
| [`08_added_to_cart.png`](file:///c:/Users/Tharun/customer_app/docs/screenshots/myoon_checkout_stage2_emulator/08_added_to_cart.png) | Add to Cart Action | SnackBar *"Added to cart. No stock reserved."*, Cart badge = 1 |
| [`09_cart_screen.png`](file:///c:/Users/Tharun/customer_app/docs/screenshots/myoon_checkout_stage2_emulator/09_cart_screen.png) | Cart Screen | Store-scoped cart, item card, subtotal ₹2,899 |
| [`10_checkout_initial.png`](file:///c:/Users/Tharun/customer_app/docs/screenshots/myoon_checkout_stage2_emulator/10_checkout_initial.png) | Checkout Screen Initial | Home Delivery Only (0 pickup references), Address form |
| [`15_place_order_tapped.png`](file:///c:/Users/Tharun/customer_app/docs/screenshots/myoon_checkout_stage2_emulator/15_place_order_tapped.png) | Address Validation Errors | Inline red outlines, top banner *"Complete delivery address"* |
| [`18_phone_validation_error.png`](file:///c:/Users/Tharun/customer_app/docs/screenshots/myoon_checkout_stage2_emulator/18_phone_validation_error.png) | Phone Regex Validation | Number pad, error *"Enter a valid 10-digit mobile number"* |
| [`21_scrolled_address_form.png`](file:///c:/Users/Tharun/customer_app/docs/screenshots/myoon_checkout_stage2_emulator/21_scrolled_address_form.png) | Address Form Scrolled | City, State, PIN code fields, tag selectors `[Home][Work]` |
| [`22_all_fields_completed.png`](file:///c:/Users/Tharun/customer_app/docs/screenshots/myoon_checkout_stage2_emulator/22_all_fields_completed.png) | Valid Address Populated | Form populated with Priya Raman, Chennai, 600086 |
| [`23_address_saved_card.png`](file:///c:/Users/Tharun/customer_app/docs/screenshots/myoon_checkout_stage2_emulator/23_address_saved_card.png) | Saved Address Card | Form collapsed into saved address card with selection radio |
| [`24_payment_cod_selected.png`](file:///c:/Users/Tharun/customer_app/docs/screenshots/myoon_checkout_stage2_emulator/24_payment_cod_selected.png) | Payment Selected | Cash on Delivery radio checked; payment error cleared |
| [`25_preview_disclaimer_active.png`](file:///c:/Users/Tharun/customer_app/docs/screenshots/myoon_checkout_stage2_emulator/25_preview_disclaimer_active.png) | Preview Action Feedback | Top banner *"Checkout preview only — orders not connected"* |

---

## 9. Final Acceptance Assessment

### Assessment: **CONDITIONAL PASS**

- **Local Android Emulator Experience:** **PASS**. The interactive customer journey is smooth, responsive, free of visual regressions, enforces Home Delivery Only, preserves back navigation, validates addresses strictly, and isolates store carts.
- **Contract Fixes (F1–F5):** **PASS**. Reconciled delivery tax, verified authoritative total (260,000 paise / ₹2,600), fixed UUID address tracking, added monotonic revision epochs, and passed all 80 contract tests and 16 controller tests.
- **Regression Verification:** **PASS**. Full Flutter test suite (1,047 tests), analyzer (0 issues), and local SQL suite (650 assertions) are 100% green.
- **Condition for Full Hosted Sign-Off:** Proposal 010 remains undeployed on hosted Supabase `lwjkngivfhgkliqiucwv`. Live end-to-end hosted network RPC calls, multi-device PostgREST concurrency, and Stage 3 order placement remain **NOT TESTED** pending owner authorization.
