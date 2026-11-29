# Order Confirmation frontend

## WN_UI sources

Read-only sources inspected:

- `C:/Users/Tharun/WN_UI/src/screens/OrderSuccessScreen.jsx`
- `src/screens/CheckoutScreen.jsx` and `src/screens/PaymentScreen.jsx`
- `src/components/ui/SuccessState.jsx`
- `src/components/ui/PrimaryButton.jsx` and `SecondaryButton.jsx`
- `src/index.css` (`fadeInSlideUp`) and existing design tokens

OrderSuccessScreen supplies an 88 dp checkmark circle, centered 24 px heading,
20 px rounded fulfillment card, store/address icon blocks and two 56 dp stacked
actions. Its fallback order number, arrival estimate, dispatched claim and
simulated payment-success flow are not implemented in Flutter. There are no
special confirmation bitmap assets; Lucide icons provide the illustration.
The preview uses the existing purple/lavender palette with orange location and
store accents, white surfaces and bundled Plus Jakarta Sans.

## Components and display data

New files are confined to `lib/features/orders/`, plus minimal route and release
access additions. `OrderConfirmationScreen` composes reusable
`ConfirmationHeader`, `ConfirmationFulfillmentCard`, `ConfirmationItemsCard`,
`ConfirmationPaymentSummary` and `ConfirmationActions`. The item presentation
is a compact read-only list using the existing Checkout visual pattern.
Cart/Product/Store cards and the shared filter sheet were not edited.

`OrderConfirmationViewModel` contains only immutable display data. Its preview
constructor cannot supply an order reference, order date, order status,
fulfillment status or payment confirmation. `ConfirmedOrderRecord` is a future
read-only mapping contract for genuine server records; `fromRecord` requires a
supplied reference and copies only record-provided metadata. There is no real
order repository or write operation in this milestone.

`ConfirmationAmounts` sums the item quantities and unit prices with the existing
Money integer minor units. A quote must match boutique, fulfillment, currency and
subtotal. Only a genuine record with complete, non-sample supplied charges can
show a final total. Unknown charges remain **Pending quote**; sample charges,
when supplied for testing, remain explicitly preview amounts. Delivery and
pickup fees are never invented, including a zero pickup fee.

## Isolated development preview

The stable sample routes are:

- `/order-confirmation/preview/delivery`
- `/order-confirmation/preview/pickup`

They are intentionally independent of the Checkout action. Development and
integration tests can push these paths through `appRouterProvider`. No new
bottom tab, completed-screen button, or fake purchase workflow was added.
`navigationPreviewRedirect` denies the entire `/order-confirmation` prefix in
release/profile builds. The preview screen and fixture loader also enforce
`kDebugMode` before loading sample data.

The Riverpod FutureProvider reads the existing ProductRepository through the
isolated `order_confirmation_preview_fixture.dart`. It projects the shared demo
kurta, Red/M variant, actual fixture price and boutique identity; it does not
create another catalog, Cart or Checkout state system. The sample quantity and
clearly fictional delivery address exist only in that debug fixture. No order
ID, courier, readiness time, arrival estimate or payment receipt is generated.

The screen says **DEVELOPMENT PREVIEW**, **Order confirmation preview**, and
**No order has been placed and no payment has been processed**. Sample item and
payment sections retain their labeling. Home Delivery shows the supplied sample
address; Pickup shows the catalog boutique address without a readiness claim.
Missing addresses, prices and payment methods have explicit unavailable states.

View Orders displays honest unavailable feedback. Continue Shopping uses the
existing Home route and preserves Riverpod Cart state. The normal Checkout
review action still stops at its preview message. No orders, payments,
reservations, inventory deductions, notifications or delivery assignments occur.

## Verification and Android captures

The prior test baseline was 383 passing tests. Eighteen new tests cover rendering,
sample labels, stable store/product/variant IDs, quantities, exact Money values,
delivery/pickup, authoritative versus sample/unknown charges, missing data,
release/profile route protection, Checkout and multiple-cart preservation,
Continue Shopping, reduced motion and 320/412/800 dp layouts at 1×/2×/3× text.

`dart format`, `flutter analyze` and the full **401-test** Flutter suite pass.
The relevant Android journey is in `integration_test/order_confirmation_test.dart`
with `test_driver/order_confirmation_driver.dart`. It exercises Checkout's real
preview boundary before explicitly opening the isolated sample route, checks
saved state on return, verifies Continue Shopping, and captures normal and 2×
text on WearNow_Pixel_8_API_36 (`emulator-5554`).

Screenshots are stored in `docs/screenshots/order_confirmation/`:

- `01_confirmation_top_delivery.png`: illustration, heading, delivery preview
- `02_boutique_and_products.png`: boutique identity and variant/quantity details
- `03_payment_summary.png`: store-only pricing and pending total
- `04_confirmation_actions.png`: full phone viewport with stacked actions
- `05_store_pickup_top.png` and `06_pickup_summary.png`: pickup information
- `07_large_text_top.png` and `08_large_text_summary_actions.png`: 2× text
- `09_normal_app_restored.png`: regular application restored to Home

After integration verification the regular `lib/main.dart` application is restored.
The library hash audit in `artifacts/order_confirmation_changed_existing_lib.txt`
confirms only `lib/app/routes.dart` and the preview navigation access guard changed
among existing library files; the remaining implementation is in the new orders feature.
The checkpoint is `backups/order_confirmation_before/`, containing copies of the
existing route/access files, Git status and the library SHA-256 manifest.

## Future integration and limits

Real confirmation access requires a backend-confirmed order result and a
repository mapping its immutable record into this view model. Future work must
verify authentication and ownership, use authoritative charge/discount totals,
map actual payment and fulfillment statuses, and handle order lookup errors.
The current sample route must never serve as a successful submission result.
My Orders, live tracking and payment/order APIs remain outside this milestone.
The Android 2× text capture replaces the Home route before scaling the isolated
confirmation. Scaling an offstage Home shell exposed an existing 1 dp bottom-tab
overflow; that unrelated navigation implementation was preserved.
