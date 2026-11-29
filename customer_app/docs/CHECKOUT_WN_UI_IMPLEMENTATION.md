# Checkout frontend implementation

## Source and design mapping

The read-only source is `C:/Users/Tharun/WN_UI/src/screens/CheckoutScreen.jsx`,
with visual tokens from `src/design-system/tokens.js` and Cart spacing from
`src/screens/CartScreen.jsx`. WN_UI supplies the centered Checkout header,
fulfillment selector, address card, compact order list, payment tiles, total
area and sticky purple action. It does not provide a checkout progress bar or
local address validation. Its fixed US-dollar delivery fee, US contact/address,
30/15-minute promises and payment success navigation were not carried over.

The Flutter screen uses the established purple, lavender, white, slate and
orange tokens and Plus Jakarta Sans. It adds readable product thumbnails,
store-scoped variants and prices, a full order breakdown, typed local address
validation, accessibility semantics, and truthful preview notices. ProductCard,
StoreCard, shared Filter Sheet, Cart item card, Cart Order Summary, boutique
switcher and Cart checkout button styling were left intact.

## Architecture and navigation

`lib/features/checkout/domain/checkout_models.dart` defines typed fulfillment,
payment, address, capabilities and quote/pricing contracts. Pricing uses the
shared `Money` minor units and only yields a total for a complete quote that
matches the current boutique, fulfillment and subtotal. An unknown charge
keeps the total in a **Pending quote** state. Sample quotes must be marked as
samples. No quote is supplied in the normal preview app.

`data/checkout_capability_repository.dart` supplies demonstration eligibility
for the UI. It explicitly reports unverified service availability. Both
fulfillment controls are preview choices because store-specific capabilities
are not yet in the catalog. Online Payment is a selection preview; Cash on
Delivery appears only for Home Delivery. Pay at store is not presented as an
available method. The repository contract can later accept authoritative
store capabilities without changing the screen's selection rules.

`presentation/providers/checkout_draft_provider.dart` owns a local, auto-disposed
Riverpod draft keyed by boutique ID. It validates fulfillment, a six-field
delivery address and payment eligibility, then returns a non-transactional
preview message. Address data is never written to Cart, URLs, storage or a
network service. The current Cart controller remains the sole product/quantity
state system.

Cart's existing `previewCheckout(storeId)` still refreshes and validates the
selected store's lines. A successful preview check opens
`/checkout/:storeId`; only the stable store ID is in the route. Checkout reads
the live selected Cart store. Empty, missing, switched or stale carts show a
review state and cannot act. Back returns to Cart with all boutique carts and
quantities intact. Release builds keep `/checkout` behind the existing debug
preview navigation restriction. No bottom-navigation tab was added.

## Frontend-only boundary

The sticky **Review Checkout Preview** action never places an order, charges a
payment method, books delivery, reserves stock, creates an order ID, clears a
cart or navigates to success. Payment card details are neither requested nor
stored. A real checkout later needs authenticated addresses, authoritative
store fulfillment/payment eligibility, server-priced and expiring quotes,
inventory checks, payment tokenization, idempotent order submission and clear
error/retry handling. Those services are deliberately absent.

## Verification

The new Checkout widget and pricing tests cover store isolation, product IDs,
variants, exact prices, delivery/pickup switching, local address validation,
conditional payment options, missing capabilities, complete/mismatched quotes,
missing/switched carts, preview-only feedback, 320/412 dp large-text layout and
keyboard interaction. Existing Cart navigation tests now exercise the new
screen and return path. `dart format` and `flutter analyze` pass, and the full
`flutter test` suite passes **383 tests**.

Android screenshots from the normal debug journey are saved under
`docs/screenshots/checkout/`: `01_checkout_initial.png`,
`02_validation_fulfillment.png`, `03_home_delivery.png`,
`04_delivery_address.png`, `05_payment_selection.png`,
`06_order_review_summary.png`, `07_preview_feedback.png`,
`08_store_pickup.png`, `09_pickup_payment.png`, and
`10_normal_app_review.png`. The Pixel 8 integration test verifies a real
Home → Product Details → Cart → Checkout path, fulfillment/address/payment
choices, pending pricing and unchanged Cart state after Back. The debug app is
left on Checkout with Store Pickup selected for visual review.

The pre-edit checkpoint is in `backups/checkout_before/`, including source
copies, a Git status snapshot and SHA-256 hashes of the existing library.

## Delivery address visual refinement

The address form now has a sentence-case heading with the brand orange pin,
helper text, and a soft lavender local-preview notice. Its six stacked fields
retain their original order, keys, Riverpod callbacks and validation. They use
16 dp corners, consistent padding, floating labels, softer hints and purple
focus borders. Only the address section in `checkout_screen.dart` changed.

Formatting, analysis and all 383 Flutter tests passed after this refinement.
On WearNow_Pixel_8_API_36, the normal app was opened through Product Details
and Cart. The whole form and focused-field/keyboard layout were inspected;
captures are `docs/screenshots/checkout_address/01_address_form.png` and
`02_focus_keyboard.png`. The normal app remains on the delivery address form.
The source checkpoint and hash manifest are in `backups/checkout_address_before/`.
