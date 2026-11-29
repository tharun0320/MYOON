# MYOON — Cart UI/UX, rolling numbers and skeleton loading (7 Nov 2026)

**Frontend only; approved by the owner on 7 Nov 2026 (chat: "Approve Cart UI").** No Supabase, migration, production
or package changes; frozen Home / Search / Categories / Product Details,
ProductCard / StoreCard and the Add to Cart / Buy Now animations untouched.
Nothing committed. Audit: [MYOON_CART_AUDIT.md](MYOON_CART_AUDIT.md).

## 1. Files
New (reusable): `lib/core/theme/app_motion.dart`, `lib/core/widgets/animated_number.dart`,
`lib/core/widgets/feedback/skeleton.dart`.
New (Cart): `lib/features/cart/presentation/widgets/cart_skeleton.dart`.
Changed (Cart only): `domain/cart_models.dart`, `presentation/providers/cart_controller.dart`,
`presentation/screens/cart_screen.dart`, widgets `cart_boutique_switcher.dart`,
`cart_item_card.dart`, `cart_line_row.dart`, `cart_order_summary.dart`,
`cart_quantity_stepper.dart`, `cart_store_header.dart`.
Tests: new `test/core/widgets/animated_number_test.dart`, `test/core/widgets/skeleton_test.dart`,
`test/features/cart/cart_loading_states_test.dart`; updated Cart screen,
switcher, summary, store-header tests and `test/support/cart_journey.dart`.

## 2. Cart UI changes
- **Your Stores:** compact single row of store pills (logo, name, rolling item
  count; ≥48 dp; selection animates 200 ms); horizontally scrolls for any number
  of stores; replaces the tall boutique cards and "View all" sheet.
- **Store header:** real `StoreLogo` (storefront fallback) and the app-wide
  `StoreOpenStatusBadge` (only for trusted status). "Clear store cart" moved to a
  "Store cart options" (⋮) menu with confirmation — no second trash icon.
- **Item card:** "Color · Red" (with swatch) and "Size · M" tags; unit price with
  the real original price and discount (`ProductCardData.discountPercent`,
  integer maths, never invented); rolling "Item total"; "Only N left" only from
  trusted stock (≤3); calm Slate review notice + Refresh instead of error red;
  small Slate trash; remove shows "Item removed · Undo" (restores the same line
  at its position).
- **Order Summary:** "Subtotal (N items)" is the headline (rolling); "Delivery —
  Calculated at checkout"; a Total row only when a real quote exists. No
  "Pending quote", no invented fee or payable total.
- **Checkout bar:** unchanged behaviour; a clear note when unavailable
  ("Checking your cart…", "Review 1 item above to continue."), "Checkout for X
  only" with several stores; disabled button in muted tones.
- **Preview indicator:** one small "Preview cart · this app session only" pill
  (debug builds) replaces the long notice; quantity changes no longer raise
  snackbars (errors and removals still do).
- **Empty / error / loading:** empty state centred (no blank band); new load-error
  state with "Try again"; Cart-shaped skeleton for initial loading.

## 3. AnimatedNumber (native `.contentTransition(.numericText())`)
Only the characters that differ (right-aligned so place values line up) slide
vertically and cross-fade — up when the value grows, down when it shrinks. The
final `Text` always sizes the layout (no jump) and stays in the semantics tree;
at rest it is a plain `Text`. Integer values only (paise / counts), Indian rupee
formatting from `Money`. Unchanged text never animates; reduced motion swaps
instantly; rapid updates settle on the latest value. Used for: quantity,
per-store counts, cart item count (app bar, "Your Stores"), item totals, store
subtotal and summary amounts. Unconfirmed amounts are never shown.

## 4. Skeleton loading (native `.redacted(reason: .placeholder)`)
`Skeleton` + `SkeletonBlock` (Soft Lavender at 38% on Pearl White cards, real
radii) + `SkeletonSwitcher` (200 ms cross-fade). Calm opacity pulse (1100 ms each
way, 0.55↔1.0) — no shimmer; static with reduced motion; announced once as
"Loading your cart". `CartSkeleton` mirrors the header, two item cards and the
summary, top-anchored, flexible on narrow screens. Shown while
`CartState.isInitializing` (set by the future persistent cart; the session preview
cart is ready instantly). Inline quantity updates keep content and dim only that
line's number (`CartState.pending`).

## 5. Durations
200 ms `easeInOutCubic` (`AppMotion.standard`): number roll, store-pill
selection, skeleton→content fade, pending dim, checkout-note size, review-dim.
Skeleton pulse 1100 ms half-period. Reduced motion: 0 ms / static.
Approved Add to Cart (1100+700 ms) and Buy Now (360 ms) unchanged.

## 6. Tests (7 Nov 2026)
`flutter analyze --no-pub`: no issues. Full `flutter test --no-pub`: **890
passed, 0 failed**. Cart 87 · AnimatedNumber 7 · Skeleton 5 · Products 105 ·
Home 67 · Search 104 · Categories 40 · Checkout 7. Covered: rolling quantity /
subtotal, rupee formatting, direction, rapid updates, unchanged values, reduced
motion, skeleton loading and fade, top placement, empty, error/retry, remove +
Undo (incl. no duplicate), multi-store switching, 320 dp and 2×/3× text, no
RenderFlex overflow, Product Details Add to Cart regression.
Defects found and fixed during testing: store pill tap target 45→48 dp; item
total row overflow on narrow cards; skeleton overflow at 320 dp; skeleton
vertically centred (now top-anchored); store-count row overflow at 2× text.

## 7. Emulator evidence (Pixel 8)
`docs/screenshots/myoon_cart_ui/`: 01 skeleton, 02 empty, 03 two stores + items,
04 after quantity +1, 05 summary, 06 store menu, 07 removed + Undo, 08 switched
store, 09 2× text, 10 load error; `cart_ui_recording.mp4` (≈1.8 MB, captured
before the final skeleton-position and count-spacing fixes). Phone not used: its
live-backend build cannot add live products to the preview cart, and the
emulator covers the flows.

## 8. Backend limitations (unchanged)
Session-only in-memory cart; debug + demo data only; live products refused;
no persistence, account sync, reservation, server price or delivery quote.
Proposed backend decisions are recorded in the audit (not enforced).

## 9. Reuse candidates (approval needed before touching frozen screens)
AnimatedNumber: shared header cart badge (`CartButton`, used on Home/Product
Details), Wishlist count, Product Details price on variant change, Order totals.
Skeleton: Home sections, Search results, Categories grid, Product Details
(today `ShimmerBox`), Store Details, Orders.

## Note
`StoreOpenStatusBadge` shows the approved status colours from the separate,
still-uncommitted store-status-colour change; the Cart compiles against both
versions, but that change should be committed before or with Cart.
