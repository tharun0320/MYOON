# MYOON — Cart screen: UI/UX and backend audit (7 Nov 2026)

**Audit only.** No Cart, database, hosted or production changes; no packages;
nothing committed. Base: `490b9ce` (Product Details frozen).
Screens: Pixel 8 emulator, preview build — `docs/screenshots/myoon_cart_audit/`
(`complete_layout/01…09`, `journey/01…09`). Phone not used (not needed).

## 1. Existing Cart UI/UX (`lib/features/cart`, ~2.1k lines)
- **App bar:** back, "Your Cart", "N items".
- **Session notice:** "Local demo carts · saved for this app session only…".
- **Multi-store:** carts grouped per boutique; "Your Boutiques" switcher (2+ stores,
  radio cards, "View all" sheet); store header (logo fallback, name, distance,
  Open Now/Closed, "Empty store cart" trash with confirm dialog).
- **Item card** (`CartItemCard`): 80×96 thumbnail (tap → Product Details),
  brand, name (2 lines), "Color · Size", per-line remove (48 dp), unit price,
  quantity stepper (− disabled at 1, + disabled at stock limit), issue text +
  "Refresh item"; reflows for narrow widths / large text.
- **Order Summary:** Subtotal, Delivery fee "Pending", optional other
  charges/discount rows, Total "Pending quote" (no fee is ever invented).
- **Sticky CTA:** "Checkout for {store} only" + "Continue to Checkout" →
  re-verifies lines, opens the existing checkout *preview*.
- **States:** empty ("Your cart is empty" + Continue Shopping), linear loader
  while verifying, snackbar after every action.
- **Entry points:** header cart buttons with badge (`cartTotalQuantityProvider`),
  Product Details Add to Cart.

## 2. Already implemented (works today, preview builds)
Store-scoped carts and switching; merge key = store + product + variant
(identical selection increments, different variants stay separate lines);
size/color attached to each line; quantity 1…stock limit; serialised
operations; price-change detection (blocks adding, flags line, Refresh accepts
the new price); re-resolution of every line before checkout; remove, empty
store cart (confirm), per-store subtotal in integer paise; accessibility
labels (quantity, remove, line total in semantics), 48 dp targets, large-text
layouts. Tests: 76 Cart tests.

## 3. UI/UX corrections recommended (not applied)
1. **Two identical trash icons** (store-level "Empty store cart" and per-line
   remove) sit close together — make store-level an explicit text action/menu.
2. **Store status** uses `AppColors.success` text, not the approved
   `StoreOpenStatusBadge` colors (open/closed/unknown); store logo not shown
   (fallback icon) though `StoreLogo` exists.
3. **Line total missing** on cards (only in semantics); show it when qty > 1.
4. **Original price/discount** not shown (Product Details shows ₹4,999 → ₹3,499).
5. **"Pending quote"** is the largest text in the summary; lead with Subtotal
   and explain that delivery is calculated at checkout.
6. **Developer copy** ("Local demo carts…", "Demo quantity limit is 3",
   "Preview price changed") → customer copy once persistent.
7. **Snackbar on every quantity change** is noisy; keep for errors/removals,
   add Undo for removal.
8. **Out-of-stock / changed items** use error-red text; align with Product
   Details' muted sold-out language and add "Only N left" when stock is low.
9. **Boutique switcher** takes ~40% of the first screen with 2 stores; consider a
   compact chip row.
10. **Checkout button disabled** state gives no reason (e.g. "Review 1 item").
11. **Empty state:** large blank band between notice and illustration.

## 4. Local-cart limitations (simulated today)
- In-memory only (`CartController` state) — lost on restart; no account sync;
  guest and signed-in identical.
- `CartPreviewPolicy` accepts only debug builds + explicitly demo details →
  **live products (MYOON_PRODUCT_BACKEND) and release builds cannot add**.
- Stock limit = fixture `stockQuantity`; unknown stock is refused; nothing reserved.
- Prices come from the client's product fetch; no server-verified total.
- `ProductDetails` does not keep the offer id returned by `get_product_details`
  (`offer.id`) — needed for a server cart line.
- Products without options have no variant id (policy refuses them).
- Delivery quote is never supplied (always "Pending").

## 5. Reusable components
`CartItemCard`, `CartQuantityStepper`, `CartStoreHeader`, `CartBoutiqueSwitcher`,
`CartOrderSummary`, `CartOrderTotals`/`CartSummary`, `CartSelection` (merge key),
`Money` (paise), `StoreLogo`, `StoreOpenStatusBadge`, `CartButton` badge,
`AnimatedAddToCartButton` (succeeds only on a real change), and the
`CartPreviewPolicy` rule set (to mirror server-side).

## 6. Supabase schema gaps (hosted dev, read-only check)
13 public tables, all RLS-enabled, no customer write grants; **no cart tables
or cart RPCs**. Available for a cart: `product_offers` (id, product, store,
price_paise, in_stock, is_active), `offer_variant_stock` (in_stock,
stock_quantity — nullable = unknown, optional variant price),
`product_variants` (is_active), `stores.status`, `auth.users`/`profiles`.
Gaps: cart/cart_item storage, ownership, write RPCs, server-side validation and
revalidation, a rule for option-less products (offer-level stock has no
quantity), a rule for unknown quantity, line/quantity caps.

## 7. Proposed future Cart architecture (for approval; not built)
- **Tables:** `carts(id, user_id default auth.uid(), store_id, created/updated,
  unique(user_id, store_id))` — matches today's store-scoped carts;
  `cart_items(id, cart_id, offer_id, product_id, variant_id null,
  quantity 1..max, seen_unit_price_paise, created/updated)` with composite FKs to
  `product_offers(id, product_id)` / `product_variants(id, product_id)` and a
  unique index on `(cart_id, offer_id, coalesce(variant_id,''))` for merging.
- **Writes only via RPCs** (no direct insert/update grants):
  `cart_add_item(offer, variant, qty)` (validates visible offer/approved store/
  active variant/in stock/qty ≤ stock; merges), `cart_set_quantity`,
  `cart_remove_item`, `cart_clear_store`.
- **Read:** `get_cart()` joins current price/stock and returns per line
  `price_changed`, `out_of_stock`, `exceeds_stock`, `unavailable`; totals
  computed in SQL from current prices (the stored price is only for change
  detection, never authority).
- **Pre-checkout:** `cart_validate(store_id)` revalidates stock and price; no
  reservation until the Orders stage.
- **Flutter:** `CartRepository` (preview + Supabase), the same `CartController`
  as the single source of truth fed by server lines; keep the offer id in
  `ProductDetails`; existing widgets reused.
- **Owner decisions needed:** guest carts (sign-in at Add to Cart vs local
  guest cart merged on sign-in); unknown-quantity policy; option-less product
  stock; max quantity per line / lines per cart.

### Proposed backend decisions (owner review pending, 7 Nov 2026 — not enforced)
1. Guest cart stored locally on the device and merged into the account cart
   after sign-in (server merge respects stock and line limits).
2. Unknown stock (`stock_quantity` null) is not treated as confirmed
   purchasable inventory.
3. Products without variants use verified offer-level availability
   (`product_offers.in_stock`, active offer, approved store).
4. Initial limits: 10 units per line and 50 lines per cart.

## 8. Security considerations
Owner-only RLS on carts/items (`user_id = auth.uid()`), no anon access; RPCs
with `search_path=''`, explicit `auth.uid()` checks, execute revoked from
PUBLIC; product/store visibility enforced (suspended stores, inactive offers);
prices and totals never accepted from the client; integer quantity bounds and
caps against abuse; idempotent merge via unique index; cross-user access tests
(user A cannot read/modify B's cart); no PII in cart rows.

## 9. Test results (7 Nov 2026)
`flutter analyze --no-pub`: no issues · `test/features/cart`: 76 passed ·
`cart_navigation_test` 1 · `cart_entry_points_test` 1 ·
`product_details_add_to_cart_test` 4 · `live_product_details_screen_test` 2 ·
`live_variant_fixtures_test` 15 — all passed. Emulator: `cart_test` and
`cart_complete_layout_test` passed (captures above).

## 10. Screenshots
`docs/screenshots/myoon_cart_audit/complete_layout/` — 01 empty, 02 one
variant, 03/03b quantity & summary, 04 two variants same store, 05 checkout
preview, 06 two store carts, 07 switched, 08 other cart preserved, 09 empty
after removal (`journey/` repeats the normal journey).
