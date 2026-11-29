# Cart boutique switcher refinement

The read-only Cart reference is `C:/Users/Tharun/WN_UI/src/screens/CartScreen.jsx`
(`Multi-Store Summary`). It supplies the white 16 px rounded card, subtle border,
navy text and Cart spacing. The owner requested larger selectable rows than
WN_UI's compact text list, so the new rows use the existing Cart theme tokens.

`CartBoutiqueSwitcher` in `lib/features/cart/presentation/widgets/` receives
the current `List<StoreCart>`, selected store ID, busy state and selection
callback. It owns no cart data. `CartScreen` renders it inside the existing
20 dp margins only while at least two store carts exist. The same
`cartControllerProvider.selectStore` action changes the selected store. Item
quantities, variants, saved lines, scroll positions, selected-store subtotal
and single-store checkout scope stay in the established Riverpod state.

The white 16 dp outer card has a **Your Boutiques** heading with a store icon
and a right-aligned, derived boutique/item count. Each full-width row has a
store icon, complete repository boutique name, derived quantity count and a
selection indicator. The selected row uses the centralized lavender, purple
and border tokens; others use neutral colors. Rows are at least 64 dp high
and wrap long names. On narrow displays or at large text scale, the header
count moves to a right-aligned second line. The widget is hidden for a single
store, preserving the normal WN_UI Cart composition.

No Cart domain/controller, item card, summary, header, sticky Checkout button,
other screen, ProductCard, StoreCard or filter sheet was changed. No backend,
checkout or payment integration was introduced. The WN_UI reference was read
only. A recoverable source and SHA-256 manifest before the change are in
`backups/cart_switcher_before/`.

Verification covers one and multiple stores, selected row styling and touch
size, dynamic counts, switching with quantity/subtotal preservation, long names,
and 280/320/412/800 dp widths at 1×/2×/3× text. The existing full cart
journey also exercises store switching, back navigation and the one-store
checkout boundary.

`dart format` changed no files, `flutter analyze` found no issues, and all
**369** Flutter tests passed. This includes the previous 354-test suite and
15 new switcher/composition cases. The library hash check in
`artifacts/cart_switcher_changed_existing.txt` lists CartScreen as the sole
modified existing library file; the switcher is a new dedicated widget.

Pixel 8 screenshots are in `docs/screenshots/cart_switcher/`:
`00_before.png` is the compact prior component; `06_two_saved_store_carts.png`
shows the new highlighted boutique after the automated two-store journey, and
`10_normal_app_selected.png` shows the regular app with two separate store
carts and Amethyst selected.

The Android integration journey passed on WearNow_Pixel_8_API_36
(`emulator-5554`). The new capture was opened and visually compared with
`00_before.png`: both boutique names, item counts and the selected border are
clear, while the Cart item, summary and sticky Checkout button retain their
existing appearance. The integration screenshot shows Amethyst selected with
its own ₹2,899 subtotal and Moksha's three items retained in the other cart.
In the regular app, switching to Moksha showed only its Red/M kurta and ₹3,499
subtotal; switching back restored the Amethyst jacket and ₹2,899 subtotal.
