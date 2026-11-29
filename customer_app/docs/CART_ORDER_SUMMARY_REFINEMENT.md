# Cart Order Summary refinement

## Visual reference and scope

Read-only reference: `C:/Users/Tharun/WN_UI/src/screens/CartScreen.jsx`,
the **Price Breakdown Card**. No screenshot attachment was available with this
request, so a direct comparison to the owner's screenshot could not be made.
The implementation follows the source component's white surface, #E2E8F0 border,
16 dp radius/padding, 12 dp row gaps, #F1F5F9 divider, and typography:
15/700 heading, 13/500 subtotal, 12/500 delivery value, 16/700 Total label,
18/800 Total value. It inherits bundled Plus Jakarta Sans.

Values align right with tabular figures. Labels wrap; narrow layouts and large
text stack each label/value pair without truncation. The delivery amount uses
the existing #10B981 semantic success token only when supplied.

Only the existing CartScreen summary was replaced. Item rows, store switcher,
quantity controls, sticky Checkout button, navigation and cart state are intact.
The complete pre-change library hash manifest and CartScreen snapshot are under
`backups/cart_order_summary_before/`. The manifest comparison confirms that
CartScreen is the only modified existing library file; ProductCard, StoreCard,
shared filter sheets and all other screens retain their original bytes.

## Data contract

- `lib/features/cart/domain/cart_order_totals.dart`: `CartDeliveryQuote` carries
  store ID, quoted subtotal, typed delivery method, delivery fee, tax, other
  charges and discount as existing Money values. Null means unknown; zero must
  be explicit. A future checkout must additionally validate expiry, address and
  delivery selection when obtaining real quotes.
- `CartOrderTotals.forStore` derives the subtotal from the existing StoreCart
  lines. It accepts only matching store/subtotal/currency quotes. It rejects
  invalid amounts, negative totals and integer overflow. Total uses integer
  minor units: subtotal + delivery + tax + other charges - discount. Any unknown
  required amount leaves Total pending. Review-state items invalidate pricing.
- `lib/features/cart/presentation/widgets/cart_order_summary.dart` renders this
  immutable projection without calculating charges. Supplied nonzero tax,
  other charges and discounts receive their own explanatory rows.
- `CartScreen` supplies no quote because the current repository offers no
  delivery pricing. It displays **Delivery fee / Pending** and an always-present
  **Total / Pending quote**. Same-Day Local Delivery appears only for that typed
  supplied method. No widget invents a delivery offer or zero fee.

Known quotes in unit/widget tests are explicit test data only. There is no
runtime delivery fixture, duplicate cart state, backend, booking, payment,
checkout success or change to the existing checkout-unavailable feedback.

## Verification

- `dart format lib test integration_test test_driver`: clean.
- `flutter analyze`: no issues.
- `flutter test`: **350 passed**, including all 329 existing tests and 21 new
  summary tests in `test/features/cart/cart_order_summary_test.dart`.
- Coverage includes selected-store line sums; known, absent, partial and zero
  charges; exact fractional amounts; discounts; Indian currency grouping;
  wrong-store/stale/mixed-currency quotes; invalid/overflow totals; review-state
  items; right alignment; card styling; and 280/320/412 dp widths at 1x/2x/3x text.
- Android journey runs the existing `integration_test/cart_test.dart` against
  WearNow_Pixel_8_API_36 (`emulator-5554`) with the dedicated screenshot output
  driver `test_driver/cart_order_summary_driver.dart`: **passed** after the final
  spacing adjustment (1:29, including teardown).

The final `03_quantity_and_price_summary.png` was opened and inspected. It shows
the selected store subtotal of ₹6,998, Pending delivery, the pale divider, and
Total / Pending quote on one line at the device's normal text size. Its layout,
spacing and colors were checked against WN_UI's Price Breakdown Card source;
comparison against the owner's screenshot remains unavailable without that
attachment. The other journey captures preserve multiple variants, separate
store carts and the existing checkout-unavailable boundary.

Logs: `artifacts/cart_order_summary_*.log`.
Screenshots: `docs/screenshots/cart_order_summary/`.
The normal application uses pending charges; no demo delivery fee is presented
as an actual offer.

The normal `lib/main.dart` app was relaunched after integration testing. The
manual Login preview → Home → Jacket → Size M → Add to Cart → Cart journey was
verified and left open on Cart. `10_normal_app_summary_review.png` captures its
₹2,899 subtotal and pending charges with no transient snackbar.
