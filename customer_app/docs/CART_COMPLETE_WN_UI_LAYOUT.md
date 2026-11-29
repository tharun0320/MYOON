# Complete Cart composition — WN_UI

## Reference and checkpoint

Read-only design source: `C:/Users/Tharun/WN_UI/src/screens/CartScreen.jsx`,
specifically Store Header, Items list and Price Breakdown Card. The pasted
request attachment contains text only; no owner screenshot image was available.
The captures below can therefore be compared with the implementation source,
but an exact comparison to the owner's screenshot remains pending that image.

Recoverable pre-edit Cart sources, Cart tests and complete library SHA-256
manifest: `backups/cart_complete_layout_before/`. The existing baseline passed
all 350 tests before editing.

## Composition and changes

| Element | Flutter implementation |
| --- | --- |
| Page and card alignment | #FAFAFA page, 20 dp card margins |
| Boutique identity | 32 dp neutral store icon, 10 dp name gap; 15/700 navy name, 11/600 metadata; 4 dp reference inset |
| Location and status | Orange 10 dp pin, actual formatted m/km distance, conditional separator; green Open Now only for supplied demo/verified open status |
| Header to item | 12 dp |
| Item card | White, #E2E8F0 border, 16 dp radius, 12 dp padding, faint source shadow |
| Thumbnail | 80 × 96 dp as requested; 14 dp radius; selected variant's image |
| Item typography | Uppercase 10/800 muted brand, 14/600 name, 11 dp muted color/size, effective 15/700 unit price |
| Item actions | Trash at top right; unit price bottom left; quantity bottom right |
| Quantity | Neutral rounded pill with 16 dp purple icons; 48 dp non-overlapping touch targets, visually compact 36 dp background |
| Item to item | 12 dp |
| Last item to summary | 24 dp |
| Order Summary | Existing reusable 16 dp rounded card, 16 dp padding, aligned amounts, pale divider, prominent Total |

`CartStoreHeader` is a new reusable Cart widget replacing the inline header.
It uses the canonical store record associated with the selected store's lines.
Closed records display Closed; unknown/unsourced records omit the status.
No store name, distance or opening claim is hardcoded.

The existing `CartItemCard` now uses an 80 × 96 thumbnail and compact metadata.
The dedicated `CartQuantityStepper` keeps native 48 dp touch targets without
making the visible pill oversized. Effective unit price is the sole visible
item amount, matching WN_UI. Its live accessibility label retains both unit and
line totals; the Order Summary subtotal shows the sum of all selected-store
line totals. The three existing amount expectations were updated to assert
this accessible information; no behavioral test was removed or disabled.

Natural height supports long labels and large text. Narrow layouts move the
price/actions beneath the image/metadata row; larger text can stack price and
stepper. The image stays compact. All content scrolls above the existing sticky
Checkout area. Error/refresh states remain available.

## Preserved behavior and intentional differences

- Same shared Riverpod cart, canonical variant IDs, images, effective prices,
  quantity limits, removal, shared badges and per-store scroll preservation.
- Separate saved store carts and existing switcher appear only when needed.
  Checkout remains scoped to the selected store and unavailable.
- INR uses the existing Money formatter and integer minor units. Quantity 3 of
  the Red/M kurta has subtotal ₹10,497; variant-specific Blue/M remains ₹3,599.
- No delivery quote is supplied by the current repository. Delivery is Pending
  and Total is Pending quote. No fabricated $12/₹12 charge or delivery offer.
  The prior typed quote/total contract and green-known-fee behavior are intact.
- The session-only preview notice, empty-store action and store-specific
  checkout notice remain functional, although these are additional frontend
  preview/cart-scope details compared with the WN_UI source.
- ProductCard, StoreCard, shared filter sheets, other screens, bottom navigation,
  all Cart domain/controller files, and Order Summary itself are unchanged.
  `artifacts/cart_complete_changed_existing.txt` lists the only two modified
  existing library files: CartScreen and CartItemCard.
- No backend, booking, Checkout screen, payment or order success was added.
  WN_UI and WearNow-Development were not modified.

## Verification and captures

- `dart format lib test integration_test test_driver`: 224 files, zero changes.
- `flutter analyze`: no issues.
- `flutter test`: **354 passed**, preserving all 350 existing tests plus four
  new composition/status tests.
- Extended Pixel 8 integration journey: **passed**, including quantity 3,
  variants, store switching, product navigation and checkout-unavailable flow.
  Completed in 1:28, including teardown.

Tests include the existing Cart journeys, variant pricing, quantity/removal,
store switching, subtotal arithmetic and pending totals; new checks verify the
composed margins/gaps, thumbnail size, compact card height, 48 dp controls and
no collision with sticky Checkout. Header tests cover supplied open, closed,
unknown and unsourced status. Existing small-screen/large-text tests remain.

The extended normal frontend journey adds a temporary quantity-3 step, checks
₹10,497, captures it, and returns to quantity 2 before continuing its original
two-variant/two-store navigation and checkout-boundary checks. This optional
test-only path does not inject catalog data or alter the default app journey.

Android target: WearNow_Pixel_8_API_36 / emulator-5554.

Captures in `docs/screenshots/cart_complete_layout/`:

1. `02_one_product_variant.png`: quantity 1, boutique, item, summary, sticky CTA.
2. `03b_quantity_three.png`: quantity 3 and ₹10,497 selected-store subtotal.
3. `04_multiple_variants_same_store.png`: two selected variants in one store.
4. `06_two_saved_store_carts.png`: different active store and retained switcher.
5. `07_switched_store_cart.png`: switching back preserves the first cart.
6. Remaining captures preserve empty states and checkout-unavailable feedback.

Verification logs: `artifacts/cart_complete_*.log`.

Captures 02, 03b, 04 and 06 were opened for visual inspection. Quantity 3 shows
₹10,497; multiple variants show the independent ₹3,499/₹3,599 unit amounts and
₹10,597 store subtotal. The different-store capture shows Amethyst's separate
₹2,899 subtotal, with its remote photo still in the honest loading state.
All compositions preserve aligned cards and clear the sticky CTA.

After testing, the normal `lib/main.dart` app was relaunched. The manual Login
preview → Home → Jacket → Size M → Add to Cart → Cart journey was verified.
`10_normal_app_complete_cart.png` provides an additional different-store
composition with the remote product photo loaded. The emulator is left on this
normal Cart screen for visual approval.
