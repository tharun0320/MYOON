# Product Details — WN_UI implementation

Implemented 26 October 2026 in `customer_app`. Product Details is a native Flutter feature built from WN_UI's design. Authentication, Home, Search, Categories and the original five-tab navigation retain their existing visual implementations. Stylist AI is untouched. No Cart, Checkout, Store Details or payment screen was added.

## Checkpoint and source boundaries

The recoverable pre-change working copy is `backups/pre_product_details_20261025/`. It includes sources, tests, integration tests, assets, documentation, dependency manifests, Git status and SHA-256 hashes. It preserves the uncommitted Categories work that was already present. The baseline run passed **175 tests** before Product Details changes (`artifacts/product_details/baseline_tests.txt`).

Only `C:\Users\Tharun\customer_app` was modified. WN_UI was read-only. WearNow-Development was not used as the Product Details design reference. SHA-256 evidence for the inspected WN_UI files is in `artifacts/product_details/wn_source_manifest.json`; preservation results are in `preservation_audit.json` in the same directory.

## Actual WN_UI references and component mapping

The source root is `C:\Users\Tharun\WN_UI\src\`.

| Inspected source | Flutter destination under `lib/features/products/` | Treatment |
| --- | --- | --- |
| `screens/ProductDetailsScreen.jsx` | `presentation/screens/product_details_screen.dart` | Gallery → summary → configuration → boutique → description/reviews; fixed shopping footer |
| `components/ui/WearNowProductGallery.jsx` | `presentation/widgets/product_gallery.dart` | Swipeable supplied images, position counter, animated position marks |
| `components/ui/WearNowProductLightbox.jsx`, `WearNowProductMedia.jsx` | `product_gallery.dart`, `product_photo.dart` in `presentation/widgets/` | Full-screen image view, native pinch/pan, image proportions and error recovery |
| `components/ui/WearNowProductSummary.jsx`, `PriceDisplay.jsx`, discount presentation | `presentation/widgets/product_information.dart` | Brand, title, precise price, valid original price and discount, existing preview rating |
| `components/ui/WearNowProductConfiguration.jsx` | `presentation/widgets/product_variant_selectors.dart` | Supplied size/color options, unavailable and selected states; no invented options or quantity |
| `components/ui/WearNowStoreAvailability.jsx` | `ProductBoutiqueCard` in `product_information.dart` | Lavender store card, map icon, existing store identity/address; no live availability claim |
| `components/ui/WearNowProductDescription.jsx`, `WearNowProductReviews.jsx` | `ProductDescription` in `product_information.dart` | Description/care, expansion, attribute chips and honest absent-review state |
| `components/ui/WearNowProductCTA.jsx` | `presentation/widgets/product_shopping_actions.dart` | Sticky lavender Add to Cart and purple Buy Now; explicit unavailable preview behavior |
| `components/ui/ProductCard.jsx`, `WearNowProductDetailsSheet.jsx` | Existing shared Flutter ProductCard and root route | Inspected for context; existing cards were not restyled and no extra sheet implementation was copied |
| `data/mockData.js`, `design-system/tokens.js` | Shared catalog adapter; `presentation/widgets/product_details_style.dart` | Design vocabulary retained; WN_UI's separate product list was not imported |

Supporting media, review and sheet components were inspected as supporting excerpts, rather than imported wholesale. These are design references, not copied React code.

## Design retained and deliberate improvements

The interface retains the white surface, purple `#5B21B6` identity, orange discount accents, Plus Jakarta Sans, image-first hierarchy, circular gallery controls, right-aligned image counter, 16-pixel information insets, uppercase brand, 21-pixel title, 24-pixel price, lavender boutique card, rounded size/color controls and paired shopping actions. Boutique styling uses `#FAF5FF`, `#E9D5FF`, a 16-pixel radius and orange map icon. Buttons retain the source's 14-pixel corners and 48-pixel minimum height.

Mobile improvements are limited to Product Details:

- Back and utility controls remain accessible in a pinned toolbar when scrolling. Their touch targets are at least 48 pixels, while the icons remain visually compact.
- Gallery height follows the real decoded image ratio, capped at 60% of the viewport. `BoxFit.contain` avoids cropping; full-screen viewing provides closer inspection and native zoom up to 4×. Network decoding is bounded to the viewport's pixel width, up to 1,600 pixels.
- Supplied multiple images use native horizontal paging and animated position marks. Source-like 200 ms description/indicator animation becomes zero duration when reduced motion is requested.
- Loading, retryable image/repository errors, absent media, and unknown IDs have explicit states. An unknown ID never falls back to a different product.
- Text wraps and actions stack on narrow screens with larger text. The fixed footer participates in Scaffold layout, and SafeArea leaves Android gesture-navigation clearance; scrolling content is not hidden underneath it.
- Controls have tooltips/semantics, image descriptions, selected/disabled semantics, and live selection feedback. Copy shares a local product path through the clipboard with truthful confirmation; it does not pretend to publish a public product URL.
- The dark full-screen viewer requests light Android system icons so the status bar remains readable against its black surface. This was corrected during emulator screenshot review and covered by the gallery test.

### Intentional differences required by the current data

The WN_UI fixtures use different product identities from the shared Chennai catalog. Their fallback S/M/L sizes, black color, wool care text, 4.9/84 rating, written reviews, verified-purchase claims, default distance and availability were **not** attached to unrelated products. No delivery estimate, return policy, quantity or inventory was invented. The store card says **BOUTIQUE STORE** rather than claiming availability. Ratings that already exist in the shared demo catalog are labeled preview; written reviews are explicitly absent.

The current catalog supplies **one photo per product**, no variants and no description/fabric-care metadata. The running app therefore shows **1/1**, explains the absent attributes and does not display fabricated selectors. Multi-image paging, variant selection and Read More are verified using isolated test inputs only. Existing catalog photos can be general fashion imagery: this feature preserves their URLs and identity rather than replacing them with a new product dataset.

## Data, models and state

`domain/repositories/product_repository.dart` defines `ProductRepository.getById`. `data/repositories/preview_product_repository.dart` adapts the existing `HomeRepository`, which already supplies the Search preview catalog. Categories passes its existing category query into Search. Product Details resolves that same catalog by stable product ID; there is no independent list of Product Details products.

`domain/models/product_details.dart` wraps the existing `ProductCardData` / `ProductModel` with optional matching store metadata, images, description, fabric care and typed `ProductVariant` values. Variants belonging to a different product are excluded. It does not duplicate the application's product model. The matching store ID remains available for future commerce contracts.

Prices use the existing `ProductCardData.fromCatalog` decimal adapter and `Money` minor-unit representation. Detail display and product cards share the exact conversion, original-price validation and integer discount calculation. A supplied variant can carry a typed Money quote. No floating-point final-price arithmetic was introduced.

Riverpod providers live in `presentation/providers/product_providers.dart`. The family selection controller in `product_selection_controller.dart` owns size/color compatibility, unavailable-option rejection and action feedback. Widgets do not access services directly. A future backend can replace the repository provider without replacing the screen.

## Cart, wishlist and authentication boundaries

Wishlist uses the existing `wishlistProvider` and its existing toggle method. Opening a saved product from another screen reflects the same state. Nothing is persisted as authentication.

The existing cart exposes only a quantity summary, without a product/store/variant line-item contract. Incrementing that quantity would falsely claim a successful add and lose the required boutique identity. Product Details therefore makes **no cart mutation**. The footer is visibly labeled “Preview actions · cart and checkout unavailable”; actions give validation or unavailable feedback and never show “Added,” purchase success or a fake checkout. Unavailable products/options disable shopping buttons. Unknown stock stays unknown.

Future cart integration must preserve separate saved carts per store and allow only one store per checkout. This task adds no placeholder cart, checkout, payment integration or fake production content.

The existing Login and debug-only Home preview entry are unchanged. Product routes are denied outside debug builds by the same fail-closed navigation policy; the preview repository independently refuses non-debug access. There is no fake session, auth bypass, Firebase, Supabase, inventory API or payment connection.

## Navigation and preservation

`lib/app/routes.dart` adds root routes `/product/:id` and `/product` (missing-ID state). Only the encoded stable ID appears in URLs. Home and Search receive product-opening callbacks; their existing product cards and visual trees are retained. Product Details opens above the shell, and popping it keeps the source page and scroll position. Categories → existing Search query → Product Details works through the same callback. The five-tab shell is unchanged by this task.

The preservation audit identifies only six changed pre-existing files: routes, the release navigation guard, Home's callback wiring, Search's callback wiring, Search result callback forwarding, and `test/app_test.dart`. No pre-existing files were removed. Auth, Categories, shared card rendering, the bottom bar, assets, `pubspec.yaml` and `pubspec.lock` match the checkpoint.

One baseline routing test previously treated `/product/example` as an unknown route. Since product routes now have their own required not-found screen, that unknown-route case now uses `/unsupported/example`. The test still checks unknown-route recovery; all 175 baseline tests remain present. New tests separately verify product not-found behavior.

## Verification and screenshots

| Check | Result | Evidence |
| --- | --- | --- |
| Pre-change baseline | 175 passing | `artifacts/product_details/baseline_tests.txt` |
| `dart format lib test integration_test` and no-change format check | Passed | `format.txt`, `format_check.txt` in the same evidence directory |
| `flutter analyze` | No issues found | `analyze.txt` |
| `flutter test` | **192 passing**: 175 baseline + 17 Product Details tests | `full_tests.txt` |
| `flutter test integration_test/product_details_test.dart -d emulator-5554` | **1 passing Android journey** | `android_test.txt` |

The new tests cover shared stable IDs/store/precise money, changing the shared catalog without duplicating data, absent and unavailable variants, variant validation, rendering, real supplied multi-image paging/full-screen viewing and system-icon contrast, shared wishlist, truthful shopping actions with unchanged cart/auth state, loading/error/retry/empty/not-found states, Home/Search/Categories journeys, Back/state/scroll preservation, release route denial and pinned actions without content overlap. A recovering asset-bundle test verifies that retry actually replaces a failed media load with a decoded image. Responsive cases include 320×568 at 100% and 200% text, 915×412 at 150%, and a 24-pixel Android bottom inset.

The Android journey runs the actual app entry point on **WearNow_Pixel_8_API_36 / emulator-5554**, at physical 1080×2400 and system font scale 1.0. It enters Home using the existing debug button, opens a real catalog card, checks identity/price, swipes the supplied single photo (still 1/1), opens/closes the image viewer, toggles the shared wishlist, checks honest Add to Cart feedback with quantity zero and no auth session, returns to the same Home state/offset, then opens the same product through Search, checks the same price/wishlist and returns to the same Search state. Variant selection is not applicable to this catalog; isolated widget/controller inputs exercise supplied variants.

The first Android attempt was interrupted while a separate Flutter run launched against the same emulator. The user stopped that run, and the rerun passed. The interrupted output is retained as `android_interrupted.txt`; no application-data reset or emulator wipe was used. Gradle printed a non-fatal JDK native-access warning; it did not prevent the build or passing device test.

Normal debug launch through `flutter run -d emulator-5554 -t lib/main.dart --debug --no-resident` succeeded (`normal_launch.txt`). The app remains running on Product Details for visual review. Its final process log is `normal_app_logcat.txt`; no unhandled exception or RenderFlex overflow was found in that capture. The emulator was not reset and application data was not cleared.

Full-screen, unedited **1080×2400** emulator captures from that normal application:

| Capture | Verification |
| --- | --- |
| [Home catalog](screenshots/product_details/00_home_catalog.png) | Existing card, image, title, ₹3,499 price and original bottom bar |
| [Initial Product Details](screenshots/product_details/01_initial.png) | Same product/photo/price, complete image proportions, summary and safe fixed actions |
| [Scrolled information](screenshots/product_details/02_information.png) | Pinned controls, boutique identity/address, absent variant/care notices, existing categories and honest review state |
| [Full-screen gallery](screenshots/product_details/03_gallery.png) | Actual single photo, 1-of-1 indicator, native zoom controls and readable white system icons |
| [Shopping actions and wishlist](screenshots/product_details/04_shopping_actions.png) | Saved heart, fixed buttons and truthful stock/cart/checkout feedback; no added item or purchase |

All captures were visually inspected. No clipping of information, overlapping fixed actions, broken image or overflow was observed on Pixel 8. Screenshot dimensions and SHA-256 values are in `artifacts/product_details/screenshot_manifest.json`. A selected-variant capture is **not applicable** because no product in this shared catalog supplies variants.

## Future backend requirements and known limits

- Supply a stable-ID product endpoint with matching boutique identity, exact minor-unit/currency quotes, actual gallery media, optional descriptions/care and authoritative variant/stock metadata.
- Provide consistent variant option dimensions, variant IDs and per-variant quote/availability. Mixed or stale server selections will need an explicit contract and refresh strategy.
- Introduce proper product/store/variant cart lines before enabling Add to Cart. Implement the separate-store cart and one-store checkout business rules before checkout.
- Supply real reviews/policies and public sharing/store routes only when those features are authorized. Currently Store Details and cart controls produce clear development notices.
- Wishlist is the existing in-memory frontend state. External catalog image loading depends on the existing image host; failed images expose retry and do not block Back or shopping notices.
- Existing catalog content needs editorial review: the first item is named “Pure Raw Silk Kanjivaram Kurta,” while its existing photo depicts a saree. Home and Product Details intentionally use that same supplied photo; changing catalog content was outside this task.
- No multi-image or selected-variant emulator screenshot is applicable to the current catalog. The full-screen viewer is captured using its actual single supplied photo; automated fixture tests cover additional gallery images and supplied selectors.
