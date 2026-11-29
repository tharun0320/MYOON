# Cart — WN_UI frontend implementation

26 October 2026. Debug-only, local development preview.

## Inspection and recoverable checkpoint

Read `AGENTS.md`, the latest Wishlist report, product catalog completion report,
and existing Store Details documentation. Inspected the actual Wishlist state,
all existing Cart badges/actions, Home, Search, Categories, Nearby Products,
Nearby Stores, Store Details, Product Details, product selection, variants,
ProductRepository, Money, GoRouter and release access guards. Verified the
pre-change baseline: **300 tests passed**, including Wishlist and locked-card
goldens. No assumed Cart screen or functioning commerce API existed: the old
cart provider could only hold an independently assigned summary count.

Checkpoint: `backups/cart_before/working-copy.tar` plus `working-tree.patch`
and `status.txt`. The archive preserves the existing uncommitted work and assets,
excluding Git internals, generated build files, earlier backups and logs.
Only `customer_app` was edited. WN_UI remained read-only;
WearNow-Development was not used.

## WN_UI source and native layout

Inspected:

- `src/screens/CartScreen.jsx`: white header, Your Cart/count, back, empty state,
  store sections, compact product rows, price summary and purple checkout CTA.
- `src/components/ui/QuantitySelector.jsx`: plus/minus and disabled boundaries.
- `src/components/ui/CartButton.jsx`: shared orange quantity badge.
- `src/components/ui/PrimaryButton.jsx`: purple primary action and rounded corners.
- `src/context/AppContext.jsx`: add/remove/update behavior and grouping.
- `src/components/shell/AppShell.jsx`: existing Cart destination.

There is **no CartDrawer** in the actual source. Flutter implements one native
Cart screen. It retains the #FAFAFA surface, white 16 dp rounded line cards,
84×104 dp images with 14 dp corners, compact slate text, Plus Jakarta Sans,
purple controls, orange badges and large purple checkout action. Quantity
buttons have explicit 48 dp targets. Rows grow with content, images have a
compact accessible error fallback, and larger text wraps without fixed row
heights. The empty state follows WN_UI's cart icon, heading and shopping action.

Necessary business adaptations: WN_UI's boutique overview becomes selectable
saved-store chips. Only the chosen store's section, subtotal and checkout CTA
are active; switching retains other stores and per-store scroll positions.
The source's aggregate checkout, sample $12 delivery fee, hardcoded distance
and open status were not copied. Relevant location data comes from the shared
store record and uses the existing Indian metric formatter. No new production
business records or photographs were introduced.

## Files and architecture

New feature files:

- `lib/features/cart/domain/cart_models.dart`
- `lib/features/cart/domain/cart_preview_policy.dart`
- `lib/features/cart/presentation/cart_navigation.dart`
- `lib/features/cart/presentation/screens/cart_screen.dart`
- `lib/features/cart/presentation/widgets/cart_line_row.dart`

The existing `presentation/providers/cart_controller.dart` is upgraded in place.
It remains the **only cart state source**. No widget owns a second item list,
quantity map, store selection or badge count.

- `CartOptions`: current Product Details size/color/variant input.
- `CartSelection`: value identity `(storeId, productId, variantId)`; no name-based
  grouping or ambiguous concatenated IDs.
- `CartLine`: canonical ProductDetails/ProductVariant references, positive local
  quantity and optional review issue. The catalog and store records are not copied
  into an independent catalog.
- `StoreCart`: immutable projection of lines sharing exactly one stable store ID.
- `CartSummary`: actual quantity/line count and a **store-only** preview subtotal.
- `CartState`: immutable line map, active store and pending-operation state.
- `CartCheckoutIntent`: immutable single-store lines/subtotal for a future typed
  Checkout input. It creates no route, authenticated session or backend resource.

Badge quantity derives from actual saved line quantities across stores; it can
no longer be assigned independently. Store carts are projections of the same
line map. The existing `cart` summary accessor remains a read-only compatibility
projection for existing consumers. All operations serialize, preventing rapid
adds from exceeding a finite variant limit or resurrecting a removed line.

## Variant integration and truthful availability

Product Details keeps its original selectors, shopping footer and validation.
The Add to Cart action passes stable product ID and current selections to the
shared controller. The controller fetches the current product through the
existing injectable **ProductRepository interface**, then resolves and validates
the exact variant again. Caller prices, store names and stock assumptions are
not accepted. The existing ProductSelectionController remains responsible only
for the selection UI; it does not own or mutate a second cart.

Local saving requires all of:

1. A debug build and explicitly demo/seed product plus demo ProductDetails.
2. A matching, nonblank product/store/variant identity and required choices.
3. An explicitly AVAILABLE variant with a positive, supplied finite quantity.
4. A valid INR Money quote, with variant price preferred over listing price.

Sold-out, missing, unknown-stock, non-demo and invalid-price options are rejected.
The existing fixture limits are used as supplied; normal catalog demo examples
have limit 3. This is not a reservation or supplier-confirmed inventory. A visible
footer and Cart notice label the local, session-only demo boundary.

Different sizes/colors have distinct variant IDs and separate lines. Repeating
the same selection increments its existing line up to the fixture limit. The
selected variant's image, size, color and effective price remain attached to the
saved line. Buy Now remains an honest unavailable-checkout action and adds nothing.

Quantity changes and checkout-preview requests re-resolve the catalog. Deleted,
sold-out, invalid or failed lookups retain removable lines with a review message
and prevent a subtotal/checkout quote for that store. Price changes require an
explicit **Refresh item** to accept the new preview price. Changed limits do not
silently grant stock or change quantities. Remove/reselect remains available
when an existing quantity no longer fits. Emptying a store requires confirmation
and keeps every other store cart.

## Exact prices and checkout boundary

All line totals use `Money.multiply(quantity)` in integer minor units. Store
subtotals sum those integers with commerce range checks, and `Money.formatMinor`
provides INR presentation. Variant-specific Aqua Blue pricing is retained:
Red/M ₹3,499 × 2 plus Aqua Blue/M ₹3,599 = **₹10,597**, with no extra fees.
Fractional-rupee tests verify ₹123.45 × 3 = ₹370.35 exactly.

The summary says **Preview subtotal**, includes only that store's items, and
explains that fees/taxes are unquoted. There is no fabricated delivery charge,
discount, platform fee, payable grand total or cross-store price quote.

Each saved store has its own checkout action when selected. Tapping it validates
only that store, preserves the active store context, builds a typed preview input,
and shows **Checkout unavailable** with the store and preview subtotal. The
feedback explicitly states that no order/payment was created and carts are kept.
No Checkout screen, order status, payment method, pickup, delivery or COD service
was implemented.

## State and persistence

No existing local disk persistence facility was present. This stage deliberately
keeps carts **in memory for this app session**, consistent with Wishlist, without
adding a storage package, platform path or unsupported restart guarantee. The UI
states this on Cart and Product Details. App restart clears these preview carts;
they are not account-synchronized. No credentials or customer data are stored.
This persistence choice is covered by independent ProviderContainer session tests.

Future persistence should use an abstract CartStorage/CartRepository adapter behind
the same notifier, save versioned non-sensitive IDs/options/quantities only, and
re-resolve catalog prices/stock on restore. Never trust persisted prices or treat
restored guest lines as inventory reservations. Inject the adapter for tests;
keep shared product resolution through ProductRepository.

## Navigation and protected designs

`/cart` is a GoRouter subpage outside the existing five-tab shell and is included
in the debug shopping route guard. Existing Home, Categories, Nearby Stores,
Store Details and Product Details header buttons open this same screen. Search
and Nearby Products have no existing header Cart action, so no header redesign
was introduced. Their Product Details pages reach the shared Cart normally.
There is no sixth tab. Back pops its source; direct entry falls back to Home.
Pushed pages preserve source scroll/selection. Cart keeps a scroll controller per
saved store, without keeping a second copy of store contents.

Minimal integration changes: Home header callback/count semantics; shared
CartButton navigation; Categories callback in GoRouter; Store Details cart
callback; Product Details Add/Cart callbacks, count badge and truthful footer
copy. Isolated widget previews without GoRouter retain their existing safe
unavailable-navigation feedback. These fallbacks are not used by the app router.
Product Details' count badge explicitly preserves the accessible cart name and
quantity; native UI inspection confirms **Shopping cart preview, 2 items** rather
than announcing only the badge number. The normal journey includes this semantic
regression check.

Checkpoint byte comparisons confirm unchanged ProductCard, StoreCard, shared
filter components, both approved filter sheets, Wishlist provider, original
bottom navigation, pubspec and lockfile. No dependency was added.

## Tests and emulator evidence

New unit, widget and navigation tests cover the requested cart rules, required
choices, exact IDs/images/prices, variant separation, concurrent adds, quantity
limits, removal, shared count, store switching, clear confirmation, one-store
checkout contracts, stale prices/stock/deletion, retryable catalog failures,
session isolation, back/scroll preservation and responsive 320/412/800 dp layouts
at 1×/2× text. Existing locked-card golden tests remain unchanged.

The prior Product Details test for a fully configured demo variant now asserts a
local addition with no-stock-reservation feedback and count 1, replacing its
obsolete not-implemented/count-0 expectation. Its no-backend purpose and every
other existing test remain. No test was removed or disabled.

Validation: **329 tests passed** (300 baseline plus 29 new Cart cases), with no
analysis issues. The 29 Cart cases also pass after the final thumbnail loading
polish. Formatting checks all 214 Dart files with no changes. No golden was
regenerated. Logs and checkpoint byte comparisons are in ignored
`artifacts/cart_*` files.

The normal frontend journey passed on **WearNow_Pixel_8_API_36 / emulator-5554**
using `main.dart`, Login's existing debug Home gate and the normal repositories.
It opens Cart empty from Home; adds Red/M through Product Details; increases
quantity and checks ₹6,998; adds Aqua Blue/M as a separate line; checks ₹10,597;
tests Checkout unavailable without mutations; adds the jacket from a second Home
card; switches separate store carts; checks Product Details/back scroll; removes
the jacket while keeping Moksha; confirms empty-store removal; verifies the
empty state; and confirms Buy Now still adds nothing and auth remains absent.
No cart state, synthetic product or route was injected into this journey.

Unedited Pixel 8 Flutter-surface captures (system bars outside this mechanism):

- [Empty Cart](screenshots/cart/01_empty_cart.png)
- [One product with selected variant](screenshots/cart/02_one_product_variant.png)
- [Quantity and preview price summary](screenshots/cart/03_quantity_and_price_summary.png)
- [Multiple variant lines](screenshots/cart/04_multiple_variants_same_store.png)
- [Checkout unavailable](screenshots/cart/05_checkout_unavailable.png)
- [Two saved store carts](screenshots/cart/06_two_saved_store_carts.png)
- [Switching the selected store](screenshots/cart/07_switched_store_cart.png)
- [Other store contents kept after removal](screenshots/cart/08_other_store_cart_preserved.png)
- [Empty after removal](screenshots/cart/09_empty_after_removal.png)

Capture-only waiting dismisses transient snackbars so the item controls and
summary remain visible; the live app still shows truthful local action feedback.

The normal debug app was rebuilt from `lib/main.dart` after integration testing.
Using Android taps, entered Home, opened the actual kurta card, chose Red/M and
added it; returned to Home, opened the jacket, chose M and added it to a separate
store cart. The final accessibility fix was hot-reloaded without restarting or
injecting state. Native inspection confirms two saved store carts, count 2,
selected Amethyst subtotal ₹2,899 and its correct size. Tapping Checkout showed
only Amethyst's preview amount and the unavailable/no-order notice; dismissing it
left both store carts intact. The app is left on Cart for visual approval.

- [Normal app: two saved store carts](screenshots/cart/10_normal_app_two_store_review.png)
- [Normal app: Checkout unavailable](screenshots/cart/11_normal_app_checkout_unavailable.png)

These two captures include native Android system bars. All captures were opened
and visually inspected. After the semantic fix, all 70 Cart/Product tests and the
normal journey regression passed; analysis and formatting are clean. The full
329-test suite passed with the final Cart behavior and thumbnail handling.

## Future backend requirements

Introduce authenticated CartRepository/CartStorage adapters, explicit guest-merge
and account-switch policies, server-side quote/inventory validation, idempotent
mutations, offline/conflict handling and versioned restore semantics. Resolve
delivery/pickup, taxes/fees, promotions, online payment/COD and fulfillment only
when authorized. Future Checkout must consume one store intent, request a fresh
authoritative quote and recheck every variant. Local demo state never authorizes
payment, purchase, inventory reservation or order completion.
