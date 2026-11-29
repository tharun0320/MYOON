# Order Details — WN_UI source and implementation

## Supported layout established before implementation

WN_UI has no standalone Order Details component or route. The inspected sources
are `C:/Users/Tharun/WN_UI/src/screens/OrderTrackingScreen.jsx`,
`OrdersScreen.jsx`, `CheckoutScreen.jsx`, `CartScreen.jsx`,
`components/ui/OrderCard.jsx`, `PageHeader.jsx`, `WearNowImage.jsx`,
`hooks/useScrollBackVisibility.js`, and `data/mockData.js` (`MOCK_ORDERS`).

The existing tracking body provides a floating circular back control and title
pill, a white sheet with 28 px top corners, boutique/status/ETA row, compact
courier row, and a vertical timeline with purple completed dots, orange current
dot and muted upcoming dots. Its map, rider-position interpolation and route
nodes are live-tracking presentation and are excluded from this milestone.

The consistent detail layout will use that header and white sheet, retain
supplied order identity/status/boutique information, and add read-only historical
item rows and an Order Summary using the existing Checkout and Cart typography,
spacing, borders and pricing presentation. Fulfillment and payment fields will
show only supplied data or explicit unavailable text. No new shopping card
design or live-tracking screen is introduced.

The tracking source contains fixed example times rather than actual record
events. Those exact example events may be attached only to the explicitly
labeled active debug fixture. They will not be synthesized from a status for
other records. The upcoming estimated Delivered step remains upcoming, not a
completed event. My Orders remains the shared data source.

## Flutter implementation and navigation

`OrderDetailsScreen` uses a stable `/orders/:orderId` route above the existing
stateful tab shell. `?preview=sample` selects the same debug data mode as My
Orders; it never carries products, addresses or customer data in the URL. The
existing release/profile shopping access guard already protects this route.

My Orders card bodies now open Details; their visual designs are unchanged.
`WnOrderCard.onOpen` is distinct from its existing Reorder/Track action, and the
active-card wrapper has a separate accessible detail tap. Reorder and courier
controls retain their prior safe feedback. Back pops to the mounted Orders page
with its selected filter, tab indicator and scroll position. A direct detail
link has a safe Orders fallback. Unknown IDs show Order not found, loading is
visible, and repository errors have a retry action.

`orderDetailsProvider` resolves the exact `OrderListEntry` instance from
`ordersEntriesProvider`. It uses the existing `OrdersRepository` and cached list,
not another Orders state system. Optional address, payment method, historical
charges and supplied event snapshots were added to the existing shared model.
Historical item snapshots support both stored unit prices and an explicit
stored line price; otherwise line amounts derive only from that historical unit
price and quantity. The current product repository is never used for Details.

`OrderDetailsAmounts` is a read-only integer Money projection. It sums historical
line snapshots, validates currency/range, and preserves the supplied recorded
order total. It never fills in an unknown fee with zero or treats a subtotal as a
new payable quote. A recorded sample total remains labeled as a sample amount;
an absent charge breakdown is explicitly identified. Payment status is separate
from order/fulfillment status and is never inferred from Delivered.

New presentation components are `OrderDetailsContent`, `OrderDetailsItems`,
`OrderDetailsSummary` and `OrderEventsTimeline`, with small private identity,
fulfillment, payment and courier sections. Images reuse `OrderSnapshotImage` and
the original supplied WN_UI URLs. ProductCard, StoreCard, filter sheets, Cart
cards/summary, Checkout, the My Orders design and bottom-navigation implementation
were not redesigned.

## Provenance and preview limits

The current regular repository still has no customer order records. Visual
verification explicitly opts into the existing WN_UI mock orders. Each Details
preview says **DEVELOPMENT PREVIEW · SAMPLE ORDER** and identifies the source as
historical sample data. The existing source IDs, dates, boutique names, variants,
quantities and USD prices are retained; no new order ID or customer was generated.

Only the active `WN-89241` sample has the exact example timeline from
`OrderTrackingScreen.jsx`: 10:15, 10:17, 10:22, 10:28 and an upcoming estimated
10:45. These are isolated fixture snapshots, not live events. The past sample
has no supplied event list, so it shows No order events supplied rather than
reusing those example times. Its Delivered status does not imply payment was
completed. Neither source mock supplies a recipient address, payment method,
payment status or charge breakdown; the screen identifies those missing fields.
Store address is never substituted for a missing home-delivery address.

The view makes no order, payment, inventory, reservation, courier, notification,
GPS or delivery-service mutations. Supplied courier snapshots may be displayed;
call/message controls only explain that contact is unavailable. No live map,
rider position, tracking refresh or separate Tracking screen is implemented.

## Necessary adaptations from the source

- No standalone detail source exists, so the supported tracking body is composed
  with existing Checkout item rows and Cart summary styling as documented above.
- The floating pill is titled Order Details, with the supplied reference/date
  in the body. The circular Back control stays visible for accessible navigation
  rather than hiding with the source's scrolling-map header.
- The white panel retains 28 dp top corners and 24 dp content spacing. The map
  overlap and decorative drag handle are omitted for this static detail view.
- Touch controls are at least 48 dp. Text rows stack/wrap for narrow layouts and
  large text; the timeline uses only supplied event labels/states/times.
- The source's orange current-event pulse respects reduced-motion settings.
- Missing fields use neutral unavailable text instead of source fallbacks that
  would fabricate customer, payment or event information.

## Verification

The My Orders dependency was inspected in code and had a baseline of **421**
passing Flutter tests. Twenty new tests cover record identity and single shared
fetch, historical unit/explicit line prices, variants and quantities, boutique
and order identity, delivery/pickup, separate payment status, missing optional
data, sample-event provenance, release access, loading/error/retry/not-found
states, card navigation, back/filter/scroll preservation, unchanged separate
carts/auth, and 320/412/800 dp layouts at 1×/2×/3× text.

`dart format`, `flutter analyze` and all **441 Flutter tests** pass. The Android
journey is `integration_test/order_details_test.dart` with
`test_driver/order_details_driver.dart` on WearNow_Pixel_8_API_36
(`emulator-5554`). It opens My Orders and selects the existing active/past cards
through normal taps, verifies Details and back state, checks missing IDs and
sample event presentation, and exercises 1.5× text without changing Cart or auth.

The Android integration journey passed on that device. Normal and large-text
captures were inspected against the WN_UI component styling. After verification,
the regular `lib/main.dart` debug app was rebuilt and launched; it is left on
My Orders with the repository's truthful empty state, outside the test harness.

Captures are saved in `docs/screenshots/order_details/`:

- `01_details_header_boutique.png`
- `02_historical_products.png`
- `03_fulfillment_payment.png`
- `04_recorded_summary.png`
- `05_sample_timeline.png`
- `06_past_order_details.png`
- `07_order_not_found.png`
- `08_details_large_text.png`
- `09_timeline_large_text.png`
- `10_normal_app_orders.png`

The checkpoint SHA-256 audit confirms existing library changes are limited to
the Orders models, fixture, providers, minimal card navigation callbacks and
router. All other existing library files, including locked components and
completed shopping/authentication screens, retain their checkpoint hashes.
The changed-file list is `artifacts/order_details_changed_existing_lib.txt`;
verification logs are `artifacts/order_details_{format,analyze,all_tests,emulator,normal_launch}.log`.

The pre-edit recoverable source copies, Git status and library hash manifest are
in `backups/order_details_before/`. Future backend integration can replace the
read-only repository source with authenticated historical order records and
authoritative event/charge snapshots; no UI calculation should consult current
catalog prices or invent missing order data.
