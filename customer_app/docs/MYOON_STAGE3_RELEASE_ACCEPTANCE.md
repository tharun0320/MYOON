# MYOON Customer App — Stage 3: Release Acceptance on a Physical Device

12 November 2026 (Claude). Device: owner's vivo V2117, Android 13, wireless adb.
Build: **release** APK (`flutter build apk --release`, non-debuggable, debug-keystore signing
as configured in `android/app/build.gradle`), final SHA-256 prefix `fa0739d7f611c433`, 76.0 MB,
installed with `adb install -r` so the existing session was kept.

No hosted schema, data-admin, Orders SQL, payment, Cashfree or Auth configuration was
changed. Place Order was never executed. Nothing committed.

## 1. Pass/fail checklist

"Agent" = performed and observed by Claude through guarded adb input (MYOON focused and no
active call checked before every input). "Owner" = performed by the owner; Claude verified
the resulting state where noted.

| # | Flow | Result | By | Evidence |
|---|---|---|---|---|
| 1 | Release launch with existing session | PASS | Agent | `01_launch` |
| 2 | Home (live), demo labels | PASS | Agent | `01_launch` |
| 3 | Categories → Women results | PASS | Agent | `03`, `04` |
| 4 | Search "silk", filter sheet, Price low→high | PASS (₹1,850 → ₹3,499 → ₹3,500 → ₹6,200) | Agent | `09`, `10` |
| 5 | Product Details (`MYOON_PRODUCT_BACKEND`), color-first sizes, sold-out size disabled, Buy Now locked | PASS | Agent | `05` |
| 6 | Add to Cart → live server cart, multi-store cart, remove | PASS | Agent | `06`, `07` |
| 7 | Wishlist add/remove ("session only · no account sync") | PASS | Agent | `14` |
| 8 | Store Details by ID (search result and Nearby) | PASS after fix (provenance copy) | Agent | `11` (before), `18` (after) |
| 9 | Nearby Stores (6 live) | PASS | Agent | `12` |
| 10 | Nearby Products (12 live) | PASS | Agent | `13` |
| 11 | Saved Addresses: add (TEST ONLY), list, delete; owner default kept | PASS | Agent | text dump (no capture of owner address) |
| 12 | Checkout quote READY + GST (devfx-store, PIN 600018) | PASS: ₹2,499 + ₹100 delivery; included GST ₹134.25 (CGST ₹67.13 + SGST ₹67.12); total ₹2,599. Math verified (5% incl. on ₹2,499 = ₹119.00; 18% incl. on ₹100 = ₹15.25) | Agent | `20` |
| 13 | Checkout out-of-coverage (devfx-store, owner PIN 600001) | PASS: "Delivery Unavailable", no prices | Agent | `19` |
| 14 | Checkout for demo store without delivery policy (Kalanikethan) | Correct server status "Delivery Details Pending" (data gap, see §6) | Agent | text dump |
| 15 | Place Order locked / "Ordering is not available yet" | PASS (never tapped) | Agent | `08`, `20` |
| 16 | Profile view; display name change → save → restart → revert | PASS | Agent | `16`, text dumps |
| 17 | Orders: empty state with `MYOON_ORDERS_BACKEND` off | PASS (before and after re-login) | Agent | `02` |
| 18 | Cold restart: session, cart and tabs restored | PASS | Agent | text dumps |
| 19 | Logout → Login screen; stays signed out after restart | PASS | Agent | `21` |
| 20 | Email/password sign-in | PASS (owner-reported) | Owner | Claude then saw Account = expected email, cart restored, Orders empty |
| 21 | Google sign-in | PASS (owner-reported) | Owner | as above; Claude did not observe which method was used last |
| 22 | Shopping location (release) | **Not usable**: no areas in release (by design, debug-only); see §6 | Agent | `17` |
| 23 | Crash/log check after every phase | PASS: crash buffer empty; 0 `FATAL EXCEPTION` / `E/flutter` / `UnsupportedError` | Agent | logcat |

Account switching to a *different* account was not performed (the owner re-signed into the
same account). Cross-account isolation remains covered by automated tests only.

## 2. Screenshots

`docs/screenshots/stage3_release_phone/` (01–21). `16_edit_profile.png` shows the owner's
name and email; keep phone captures out of any public commit. One accidental capture of
the owner's in-progress address form was deleted immediately.

## 3. Release build configuration assessment

| Flag | Release value | Assessment |
|---|---|---|
| `WEARNOW_NEW_DEV_AUTH_APPROVED`, `SUPABASE_PROJECT_REF/URL/PUBLISHABLE_KEY`, `SUPABASE_GOOGLE_LINKING_REVIEWED`, `MYOON_SEARCH_BACKEND` | from `config/supabase.dev.local.json` (git-ignored) | approved dev project `lwjkngivfhgkliqiucwv` |
| `MYOON_HOME_BACKEND`, `MYOON_PRODUCT_BACKEND`, `MYOON_CART_BACKEND`, `MYOON_ADDRESS_BACKEND`, `MYOON_CHECKOUT_QUOTE_BACKEND` | `--dart-define=…=true` | required: without `MYOON_PRODUCT_BACKEND` the release Product Details path has no live repository |
| `MYOON_ORDERS_BACKEND` | **unset (false)** | correct; Orders shows the empty state and makes no request |
| `WEARNOW_DEV_OTP_SIMULATION`, `WEARNOW_DEV_FAILURE_CONTROLS`, `MYOON_PRODUCT_DETAILS_DEMO`, `MYOON_DELIVERY_*_PREVIEW`, `MYOON_PHONE_ADDRESS_READONLY`, `WEARNOW_STOCK_VISUAL_PREVIEW` | unset | each additionally gated by `kDebugMode` in source, so inert in release |
| `TERMS_URL`, `PRIVACY_URL`, `SUPPORT_EMAIL` | **unset** | launch gap: login legal line renders "agree to our | and |." |

APK scan (`libapp.so` + assets): only the `sb_publishable_` key is present; no `sb_secret_`
key (the single match is the Supabase SDK's prefix constant), no `service_role`, JWT,
Cashfree secret or `SUPABASE_SERVICE` strings.

Exact command:
```
flutter build apk --release --dart-define-from-file=config/supabase.dev.local.json --dart-define=MYOON_HOME_BACKEND=true --dart-define=MYOON_PRODUCT_BACKEND=true --dart-define=MYOON_CART_BACKEND=true --dart-define=MYOON_ADDRESS_BACKEND=true --dart-define=MYOON_CHECKOUT_QUOTE_BACKEND=true
```

## 4. Bugs found and fixes made

| # | Defect (found on device) | Fix | Files |
|---|---|---|---|
| 1 | Store Details footer always said "Frontend preview · sample store information, distances and status · no live inventory", including over live catalog data | Preview copy only when the preview adapter is in use; live demo stores show "Demonstration store · sample store information and status"; live non-demo stores show no disclaimer | `lib/features/stores/presentation/widgets/store_information.dart`, `lib/features/stores/presentation/screens/store_details_screen.dart` |
| 2 | Home cart button announced "· local preview" with the live cart | Label "Shopping Cart, N items" | `lib/features/home/presentation/widgets/home_header.dart` |
| 3 | Product Details cart button tooltip/label "Shopping cart preview" in release | Renamed "Shopping cart" (test finders updated) | `lib/features/products/presentation/screens/product_details_screen.dart`; `test/features/cart/cart_entry_points_test.dart`, `test/features/products/product_details_add_to_cart_test.dart`, `test/features/products/product_details_ui_corrections_test.dart`, `test/support/cart_journey.dart`, `integration_test/cart_scaling_test.dart`, `integration_test/checkout_test.dart` |

New focused test: `test/features/stores/release_copy_provenance_test.dart` (5 tests). Fixes 1–2
verified on the phone with the rebuilt APK; fix 3 is in the final installed APK and covered by
the 209 product/cart tests. No layout or approved design changed — copy/semantics only.

## 5. Automated results

| Check | Result |
|---|---|
| `flutter analyze` (final) | No issues |
| Full Flutter suite (final) | **1315/1315** (1310 + 5 new) |
| Product + Cart suites after fix 3 | 209/209 |
| Release APK builds | 3 builds, all succeeded |
| Device crash/log checks | clean throughout |

## 6. Remaining backend / product dependencies

1. **Delivery and tax configuration**: only `devfx-store` (PIN 600018) and the synthetic
   `store-stage2-tn` have current delivery policies and verified tax profiles. All four demo
   boutiques return "Delivery Details Pending" at checkout. Needs owner-approved store data.
2. **Shopping location in release**: `shoppingAreaOptionsProvider` is `kDebugMode`-only, so release
   users cannot set a location, Nearby is unsorted by distance, and the screen still says
   "Development preview · GPS is not connected". Needs a product decision (ship the approved area
   list, GPS, or hide the entry) — not changed here.
3. **Legal/support configuration**: `TERMS_URL`, `PRIVACY_URL`, `SUPPORT_EMAIL` unset.
4. **Catalog data quality**: "Kanchipuram Silk Saree (Synthetic)" has no photo and no brand.
5. **Wishlist** is session-only (honestly labelled); account sync not built.
6. **Orders** hosted deployment on HOLD (PostgREST 14.18); Proposal 023 local only; Place Order
   and Cashfree disabled (Stages 2A/2B).
7. **Store hours/status**: every demo store shows "Closed" (hours data), not verified as correct.
8. Release signing uses the debug keystore (pre-existing TODO in `build.gradle`).
9. Cross-account switch on a physical device not performed.

## 7. Customer App V1 frontend sign-off recommendation

**Recommend CONDITIONAL sign-off of the Customer App V1 frontend for development/internal
use.** Every customer flow in scope works in a real release build on a physical device, with no
crashes; the three preview-copy defects found are fixed and tested; Orders, Place Order and
payments stay safely disabled.

**Not yet sign-off for a public/customer launch** until: legal/support URLs are configured,
the shopping-location decision is made, real boutique delivery/tax data exists, release signing
is set up, and the Orders/payments stages (on HOLD) are completed separately.

**STOP** for owner review.
