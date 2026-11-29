# MYOON — Checkout screen: UI/UX and backend audit (7 Nov 2026)

**Audit only.** No UI, Supabase, migration, payment, Orders or git changes.
Base: `97731e5` (Cart). Emulator captures: `docs/screenshots/myoon_checkout_audit/`
(01–09, Pixel 8). Phone not used.

## 1. Existing Checkout UI/UX (`checkout_screen.dart`, 993 lines)
- App bar "Checkout" + "Back to Cart"; long preview paragraph at the top.
- **Fulfillment:** Home Delivery / Store Pickup tiles ("Preview option").
- **Selected boutique:** name + address card; pickup adds a second card with the
  same address.
- **Delivery address:** inline form (name, 10-digit mobile, street, city, state,
  6-digit PIN) with validation, then "Choose Saved Address" → `/account/addresses?select=1`.
- **Order items:** "Fulfilling from …", photo, "Color: … · Size: …", "Qty × each",
  line total.
- **Payment:** Online Payment ("no payment details collected") / Cash on Delivery
  (delivery only, "availability unverified").
- **Order summary:** Items subtotal, Delivery/Pickup fee "Pending", optional
  tax/charges/discount rows, Total "Pending quote".
- **Footer:** "Preview only · no order or payment will be placed" + "Review Checkout
  Preview" (validates the draft, shows a snackbar).
- **States:** "This boutique cart changed" (cart missing/invalid); inline
  validation messages; no loading/skeleton state.

## 2. Working functionality
Store-scoped checkout (one store per checkout, route `/checkout/:storeId`, only
when that store is the active cart); exact paise subtotal from the Cart; quote
contract that refuses mismatched store/method/subtotal/currency and never shows a
total unless every charge is supplied; draft validation (fulfillment, address
rules, payment compatible with fulfillment, COD delivery-only); saved-address
picker (session address book: add/edit/delete/default); return to Cart keeps the
cart. Tests: Checkout 7, addresses 9, Cart→Checkout journeys pass.

## 3. Preview-only (not real)
- Capabilities: `PreviewCheckoutCapabilityRepository` enables delivery, pickup,
  online and COD for every store — no store data behind it.
- Quote: `checkoutQuoteProvider` always returns null → no fee, tax or total.
- Addresses: `MemoryAddressRepository` — session only, not persisted or synced.
- Payment: selection only; nothing collected or processed.
- "Review Checkout Preview" never creates an order; Orders, confirmation and
  tracking screens use labelled sample fixtures.
- **Live Cart cannot reach Checkout:** with `MYOON_CART_BACKEND` on, "Continue to
  Checkout" runs `cart_validate` and shows "Checkout is not connected" without
  navigating (no checkout intent in live mode). Only the preview cart opens it.
- No stock/price revalidation inside Checkout itself (Cart's validate step only).

## 4. UI/UX corrections recommended (not applied)
1. Align the app bar with Cart (surface, divider, 17 pt title) and use "Store",
   not "Boutique".
2. Replace the long notice + footer text with one small preview pill (as in Cart).
3. One store card: `StoreLogo`, name, address, approved `StoreOpenStatusBadge`
   (pickup adds hours, not a duplicate address).
4. Address: saved-address cards first (select, edit, add new) instead of a full
   inline form; form opens only for a new address.
5. Order items: reuse the approved Cart presentation (colour/size tags, original
   price and discount, item total).
6. Summary: subtotal-led, right-aligned values, "Delivery calculated at checkout"
   until a real quote; Total only with a real quote; rolling numbers when the
   quote arrives.
7. Payment: show only methods the store actually supports; explain unavailable
   ones; never pre-select.
8. Primary action: "Place Order" disabled with a clear reason until quote,
   address and payment are valid; preview builds keep the preview wording.
9. Skeleton while capabilities/quote load; calm error + retry; 200 ms transitions.
10. Pickup: store hours / open status; pickup instructions.

## 5. Backend and database gaps (hosted dev: 001–006 + 008)
Present: catalog, stores (address, location, hours), profiles, carts
(`cart_get`, `cart_mutate`, `cart_merge_guest`, `cart_validate`).
Missing:
- **Customer addresses** (owner-only, contains phone/PII).
- **Store fulfilment settings:** delivery/pickup enabled, service area/radius or
  PIN codes, COD allowed, preparation time.
- **Delivery fees / quotes:** fee rules, tax policy (GST inclusive or not),
  discounts; a server quote with id, expiry and subtotal fingerprint.
- **Revalidation at placement:** stock + price checked inside the order transaction.
- **Orders:** orders, order lines (price/variant/store snapshots), status history,
  per-store orders, cancellation.
- **Stock handling:** atomic decrement or short-lived reservation on placement.
- **Payments:** payment intents/attempts and webhook-verified status (gateway not
  chosen; needs approval).
- **Order tracking:** status events; rider/GPS is out of scope.

## 6. Reusable components
`CheckoutPricing` / `CheckoutQuote` (strict quote contract), `CheckoutDraft`
validation, `DeliveryAddress` rules, saved-address screens, Cart's `CartItemCard`
pieces, `CartOrderSummary` pattern, `AnimatedNumber`, `Skeleton`/`SkeletonSwitcher`,
`AppMotion`, `StoreLogo`, `StoreOpenStatusBadge`, Cart repository/idempotency
pattern (request UUID + payload hash), `cart_validate`.

## 7. Security and payment considerations
- Addresses and phone numbers are personal data: owner-only RLS, no logging,
  minimal fields, delete support.
- Totals, fees and stock are computed and verified server-side only; the app
  sends a quote id + idempotency key, never amounts.
- Order placement must be atomic and idempotent (retry-safe, no double orders or
  double stock decrement).
- Payments: hosted checkout/SDK from an approved gateway; no card data in the app
  or database; server-side signature-verified webhooks (Edge Function with secrets
  in Supabase, never in the app); amounts re-checked against the order.
- COD abuse limits and order-value caps; rate limits on quote/placement.
- Clear legal/tax decisions before showing a payable total.

## 8. Tests (7 Nov 2026)
`flutter analyze --no-pub`: no issues. Checkout 7, Cart navigation 1, Cart screen
17, addresses 9, Orders 68 — all passed. Pixel 8 `checkout_test` journey (2 tests)
passed with captures.

## 9. Screenshots
`docs/screenshots/myoon_checkout_audit/`: 01 initial, 02 fulfillment validation,
03 home delivery, 04 address, 05 payment, 06 summary, 07 preview feedback,
08 store pickup, 09 pickup payment.

## 10. Recommended stages (each needs approval)
1. **Checkout UI/UX** alignment with Cart (corrections above), preview kept honest.
2. **Live entry**: open Checkout from the live Cart after `cart_validate`, using
   server lines (no order yet).
3. **Addresses backend**: owner-only table + RPCs; persistent address book.
4. **Fulfilment + quote**: store fulfilment settings, fee/tax rules, `checkout_quote`
   RPC (expiry, fingerprint); real subtotal/fee/total.
5. **Order placement (COD first)**: atomic, idempotent `place_order` with stock
   decrement and order snapshots; Orders list/details on real data.
6. **Online payment**: gateway choice, hosted checkout, verified webhooks.
7. **Order status/tracking** on real events.

Owner decisions needed: payment gateway; COD policy; delivery fee model and
service areas; pickup support; GST/tax display; stock reservation vs decrement;
cancellation rules.
