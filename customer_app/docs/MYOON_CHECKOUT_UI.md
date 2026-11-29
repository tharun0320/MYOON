# MYOON — Checkout UI/UX improvements (7 Nov 2026)

**Frontend only.** No Supabase, migration, Orders, payment or order-creation
changes. Home, Search, Categories, Product Details and Cart are untouched.
Nothing committed. Status: **awaiting owner visual approval.**
Audit this builds on: [MYOON_CHECKOUT_AUDIT.md](MYOON_CHECKOUT_AUDIT.md).

## Files
| File | Change |
|---|---|
| `lib/features/checkout/presentation/screens/checkout_screen.dart` | Restructured in place (same route, providers and draft validation): Cart-style header, debug-only preview pill, sections, sticky Place Order bar, skeleton, error/retry |
| `lib/features/checkout/presentation/widgets/checkout_sections.dart` (new) | Selection cards, fulfilment selector, store card, Cart-style item lines, payment rows, subtotal-led summary, `CheckoutResize` |
| `lib/features/checkout/presentation/widgets/checkout_address_section.dart` (new) | Saved-address list + Add/Edit form |
| `lib/features/checkout/presentation/widgets/checkout_skeleton.dart` (new) | Checkout-shaped skeleton (shared `Skeleton`/`SkeletonBlock`) |
| `test/features/checkout/checkout_screen_test.dart` | Updated + 9 new tests (16 total) |
| `integration_test/checkout_test.dart` | Journey updated for the new UI (11 captures) |

Domain (`checkout_models.dart`), `checkout_draft_provider.dart`, address
repository/screens and all Cart widgets are unchanged.

## UI improvements
- **Header:** Cart style (surface, divider, 17 pt "Checkout", circular Turquoise
  back, tooltip "Back to Cart"). The long preview paragraph is gone; one compact
  pill shows only in debug builds ("Preview checkout · sample options").
- **Delivery method:** two compact rounded cards (Home Delivery / Store Pickup)
  with Turquoise icon chips, radio indicator, Blueberry Purple selected border
  and Lavender fill. Subtitle "Preview option" while capabilities are
  unverified; disabled options read "Unavailable" and cannot be selected.
- **Store:** one card: `StoreLogo`, name, address (once), `StoreOpenStatusBadge`
  only for demo/verified status (same rule as the Cart header). Store Pickup
  adds an inline note: "Collect from this store. Pickup times are not confirmed
  in this preview." (no duplicate address card). Frozen `StoreCard` untouched.
- **Items:** Cart visual language: 64×76 photo, brand, name, Color/Size tags
  (with swatch), unit price, struck original price and "% off" only when real
  catalog data supports it, Qty and Item total. Paise-based `Money` only.
- **Order summary:** prominent "Items subtotal (n items)" with `AnimatedNumber`;
  Delivery/Pickup fee and Taxes read "Calculated at checkout"; Total payable is
  shown (rolling number) only when `CheckoutPricing` has a complete matching
  quote, otherwise a calm note "Total payable appears once delivery fees and
  taxes are confirmed." Sample quotes keep "Sample quote · not a payable amount".
- **Payment:** Online Payment / Cash on Delivery rows ("Preview · no payment
  details collected", "Preview · home delivery only"). COD is never listed for
  pickup ("Cash on Delivery is not available for Store Pickup."). No provider.
- **Sticky action:** "Place Order", safe-area padded. Preview: validates the
  draft and shows feedback in the bar ("Checkout preview only — orders and
  payments are not connected yet."), labelled "Preview · no order or payment
  will be placed"; no order, payment, snackbar success or cart change. Live
  server cart (`cartRepositoryProvider.usingGuest == false`): disabled with
  "Ordering is not available yet · orders and payments are not connected".
  A device guest cart stays in labelled preview.
- Validation messages appear under the relevant section after an attempt.

## Address selection (Home Delivery)
- Saved addresses (this app session's `MemoryAddressRepository`) are listed
  first: name, address, phone, radio indicator, Turquoise Edit. Tapping selects
  (`chooseSavedAddress`); no automatic default is applied.
- "Add New Address" opens the form; it is also open directly when nothing is
  saved yet (typed values are used for this checkout even unsaved).
- Edit opens the same form prefilled; "Save changes" keeps its id and type.
- Save validates with the existing rules (name, `^[6-9]\d{9}$`, street, city,
  state, `^\d{6}$`, same messages), saves to the session address book and
  selects it. Cancel restores the previous selection.
- Copy says "Saved for this app session only · not verified"; nothing is
  persisted to Supabase.

## Skeleton and motion
- `CheckoutSkeleton` (fulfilment, store, address, item, summary shapes) via
  `SkeletonSwitcher` (200 ms fade) only while the cart is initially loading;
  load failure shows "Checkout could not load your cart" + Retry. No skeleton
  for inline changes.
- 200 ms `AppMotion` for selection cards and radios, saved-address selection,
  payment selection, address form expand/collapse, pickup note, summary total
  switch and rolling subtotal. Reduced motion: all instant
  (`CheckoutResize` avoids `AnimatedSize` with a zero duration, which asserts).
  Add to Cart / Buy Now animations untouched.

## Tests (7 Nov 2026)
| Check | Result |
|---|---|
| `flutter analyze --no-pub` | No issues |
| Checkout widget tests | 16 passed (pricing, header/items, pickup, delivery validation, saved addresses select/edit/add/cancel, quote total, live disabled, guest preview, skeleton, error/retry, fail-closed, back to Cart, capabilities, reduced motion, 2× text at 320×580 and 412×915 with keyboard + full scroll) |
| Full `flutter test --no-pub` | 914 passed, 0 failed (before the live-mode refinement + 1 test); afterwards Checkout + Cart + Addresses + Orders 196 passed |
| Pixel 8 emulator `integration_test/checkout_test.dart` | Passed (Cart → Checkout → back to Cart, cart unchanged) |
| Physical phone | Not used |

The first device run caught that the app's persistent **guest** cart opens
Checkout; "live" was corrected to mean the server cart and a test was added.

## Screenshots (Pixel 8 emulator)
`docs/screenshots/myoon_checkout_ui/`: 01 initial, 02 fulfilment validation,
03 home delivery (new-address form), 04 form filled, 05 saved address
selected, 06 new-address validation, 07 items + payment, 08 order summary,
09 preview feedback, 10 store pickup, 11 pickup payment. Skeleton, error and
2× text states are covered by widget tests (the preview cart never loads).

## Remaining backend dependencies
Customer addresses table/RPCs; store fulfilment settings (delivery/pickup,
service area, COD, pickup hours/instructions); quote RPC (fees, tax, expiry);
live Checkout entry from the server Cart; atomic `place_order` with stock
handling; payments; order status. See the audit's stages 2–7.

## UX questions for the owner
1. Keep "Place Order" enabled in preview builds (validation + honest preview
   message), or disable it everywhere until Orders exist?
2. New addresses default to type Home (not shown). Add a Home/Work/Other choice?
3. Should the first saved address be pre-selected when there is exactly one?
   (Currently never automatic, per the draft contract.)
4. Pickup: show store hours once verified hours exist?
