# MYOON — Cart physical-phone acceptance (7 Nov 2026)

Device: vivo V2117 (`2116i`), owner's existing signed-in session preserved (no
sign-out, no data clear, no uninstall). Every input preceded by the safety gate
(no active call, MYOON focused) and located by accessibility label; screenshots
only with MYOON in the foreground; Account/Home screens not captured.
Evidence: `docs/screenshots/myoon_cart_phone/`.

## Configuration
Debug build with the approved dev config (`wearnow-customer-dev`) and
`MYOON_HOME_BACKEND`, `MYOON_SEARCH_BACKEND`, `MYOON_PRODUCT_BACKEND`,
`MYOON_CART_BACKEND` = true; installed in place (`adb install -r`, 12:53).
Hosted migration 008 = `20261107071409_cart`. No migrations applied in this run.

## Results
| Step | Result |
|---|---|
| Open fixture dress (Categories → Women) | S/Red default, ₹2,499, L disabled |
| Add to Cart | server row created (S/Red ×1, ₹2,499, `devfx-store`); badge 1; animation recorded (`02_add_to_cart_animation.mp4`) |
| Cart contents | "Cart synced · no stock reserved"; product, Red, S, store, ₹2,499 / ₹2,999 −17%, "Only 3 left", delivery "Calculated at checkout" |
| Quantity | 2 → 3 (one tap = one request); + disabled at stock 3; tapping disabled + sent nothing; 3 → 2 |
| Rolling numbers | quantity/item total/subtotal roll recorded (`05_quantity_rolling.mp4`); widget tests cover timing |
| Persistence | force-stop + relaunch: still signed in, Cart reloaded from DB at 2 (₹4,998); relaunch sent no writes |
| Remove + Undo | `remove` then `restore q=2` on the server; line back at quantity 2 |
| Checkout / Buy Now | unchanged (preview / "Coming soon"); no order or payment |

Note: four extra quantity changes (07:26:40–07:27:01 UTC) were the owner's own
taps during the test (confirmed); they were recorded faithfully and UI and DB
stayed consistent. Minor copy: live removal snackbar reads "Cart updated. No
stock reserved." (preview: "Item removed"); Undo works.

## Guest merge
Hosted server-level acceptance (rolled back, two real users): merge with an
existing server line, identical retry (no duplicate), whole-merge rejection on a
sold-out line, over-stock rejection, server price + change flag, no checkout
authorisation, other account sees nothing — all passed. **Device guest→account
merge remains pending**: it needs a separate isolated install and a test account,
which this session cannot create.

## Checks
`flutter analyze --no-pub` clean; Cart 103, Product Details 105, core widgets 53
tests passed; hosted grants/RLS/function modes verified after 008; catalog stock
unchanged.

## Test data (owner's account, dev fixtures only)
Recorded: 1 cart line (`offer-devfx-dress-red-blue` / `devfx-dress-s-red`, qty 2),
1 cart (`devfx-store`), 12 retry records. **Deleted with owner approval (7 Nov
2026)** in one guarded transaction that first verified exactly these rows for one
account (counts 1/1/12) and would have rolled back on any mismatch. Afterwards:
0 cart lines, 0 carts, 0 retry records; catalog stock unchanged. The app had no
unconfirmed cart request pending, so removing the retry records is safe.
