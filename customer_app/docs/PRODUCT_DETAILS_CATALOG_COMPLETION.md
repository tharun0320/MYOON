# Product Details — shared catalog completion

Date: 26 October 2026. Scope: debug frontend catalog enrichment and Product Details. Stop for owner visual approval before Store Details.

## Cause and architecture

Home and Search share six `prod-chennai-*` identities through `HomeRepository`. `PreviewSearchRepository` adapts those same records. Previously `PreviewProductRepository` returned only the listing, store and one image for those IDs. Sizes, colors, variants, descriptions and written reviews were absent. Only `prod-preview-*` and the historical `prod-1` alias entered the separate scenario fixture source. Consequently the UI correctly displayed missing metadata during ordinary navigation.

`CatalogProductDetailsFixtures.enrich` now wraps the existing listing, rather than constructing another catalog. Product identity, store, currency, base price and aggregate rating remain in `HomePreviewFixtures`. Typed options, variant `Money`, stock states, descriptions and separate `sampleReviews` are supplied to Product Details by its repository. Unknown IDs still return null; arbitrary supplied catalog products without enrichment retain their honest missing-data behavior. Screens contain no product-ID conditionals. Existing isolated fixtures and all original test cases are retained.

The normal card image for `prod-chennai-01` was changed centrally to the actual red kurta sample. This corrects its former saree photograph and keeps Home, Search and the initial Product Details image consistent. Shared media rendering gained local-asset support. Home layout, authentication, routes, wishlist and navigation designs were retained.

## Audit of every normal catalog product

All six already had demo brand/category/store, INR base price, optional original price, and a preview aggregate rating/count. None had supplier variant records, exact SKU galleries, descriptions, materials, care, dimensions or written reviews. No real supplier or customer data has been added.

| ID | Name and category | Store ID | Base / original INR | Prior photograph and asset finding |
| --- | --- | --- | --- | --- |
| prod-chennai-01 | Pure Raw Silk Kanjivaram Kurta; Womenswear / Festive Wear | store-nungam-02 | 3,499 / 4,999 | Unsplash 1610030469983-98e550d6193c actually depicts a purple saree; replaced by licensed red kurta sample |
| prod-chennai-02 | Handloom Linen Nehru Jacket; Menswear / Ethnic Jackets | store-alwarpet-03 | 2,899 / 3,899 | Unsplash 1594938298603-c8148c4dae35 depicts a blue checked suit, not an exact Nehru jacket; retained as explicitly illustrative |
| prod-chennai-03 | Zari Border Tissue Banarasi Dupatta; Accessories & Bags / Dupattas | store-tnagar-01 | 1,850 / 2,400 | Unsplash 1583391733956-3750e0ff4e8b depicts a pale embroidered dupatta with border; cannot verify weave/origin/material |
| prod-chennai-04 | Classic Embroidered Silk Saree; Womenswear / Sarees | store-annanagar-04 | 6,200 / 7,500 | Unsplash 1617627143750-d86bc21e42bb depicts a red saree; exact SKU/specifications unverified |
| prod-chennai-05 | Handcrafted Kolhapuri Leather Sliders; Footwear & Sneakers / Sandals | store-alwarpet-03 | 1,450 / none | Unsplash 1549298916-b41d501d3772 depicts a brown sneaker, not Kolhapuri sliders; mismatch explicitly disclosed in description |
| prod-chennai-06 | Relaxed Indigo Cotton Shacket; Streetwear & Urban / Overcoats | store-nungam-02 | 2,199 / 2,999 | Unsplash 1576995853123-5a10305d93c0 depicts hanging jeans, not a shacket; exact shacket photography missing |

All original remote images were downloaded into the ignored verification artifact directory and visually inspected. Shared product names and IDs were preserved. Existing mismatched images for 02, 05 and 06 are limitations, not newly verified product photographs; there are no fabricated color mappings for them.

## WN_UI reference audit

Read-only references: `C:/Users/Tharun/WN_UI/src/data/mockData.js`, `src/screens/ProductDetailsScreen.jsx`, and `public/images/`. WN_UI has unrelated `prod-1` through `prod-6` identities: wool blazer, denim jacket, sneakers, silk slip dress, hoodie and trousers. Its colors and gallery arrays are independent, not an explicit photograph-per-color mapping. Its supplied materials and reviews belong to those examples; transferring them to Chennai catalog products would misidentify the products. The six local category photos and AI look are not exact product/color assets. WN_UI review cards and right-aligned offer layout remain the visual reference. No WearNow-Development files were used for this task. Both old repositories remain unchanged.

## Product options and variant mapping

| Shared product | Schema | Simulated states and price |
| --- | --- | --- |
| 01 kurta | Red and Aqua Blue; S/M/L | Red S/M available, L sold out; Aqua Blue S sold out, M/L available. Red ₹3,499; Aqua Blue ₹3,599; original ₹4,999 |
| 02 jacket | S/M/L/XL; no color selector | S/M/L available; XL sold out; base price |
| 03 dupatta | Ivory color only; no size selector | Unknown stock, no quantity; base price |
| 04 saree | No configurable options | Unknown listing availability; explicit no-options notice; no fitted clothing sizing |
| 05 footwear | UK 6/7/8/9; no color selector | UK 6/7/8 available; UK 9 sold out; base price |
| 06 shacket | S/M/L; no color selector | All unknown; selecting a size never fabricates stock; base price |

Variant IDs use `{productId}-{color-slug-or-default}-{size-slug-or-one-size}`. Examples: `prod-chennai-01-red-m`, `prod-chennai-01-aqua-blue-l`, `prod-chennai-03-ivory-one-size`, `prod-chennai-05-default-uk-9`. Available examples have sample quantity 3, sold-out examples quantity 0, unknown examples null. These quantities are debug simulation, never authoritative inventory.

`ProductSelectionController` rejects unavailable sizes/colors, clears a size that becomes unavailable on color change and resets image state. The gallery is rebuilt for the selected color at page one. Sold-out buttons are disabled and explicitly say “Sold Out.” The orange badge remains to the right of the price row; discount is calculated from integer minor-unit `Money`. The shared card retains the base price while an explicitly selected variant may have a different price.

## Color photography and licensing

| Color | ARGB / asset | Source and matching limitation |
| --- | --- | --- |
| Red | #E52332; assets/images/products/kurta_red.jpg | [Abdullah khan, Pexels 13584942](https://www.pexels.com/photo/beautiful-woman-in-traditional-clothing-13584942/): actual red kurta, green dupatta |
| Aqua Blue | #61D6DD; assets/images/products/kurta_blue.jpg | [MK ., Pexels 22064213](https://www.pexels.com/photo/woman-in-embellished-blue-kurta-22064213/): actual aqua blue kurta |
| Ivory dupatta | #FAF8EE; existing product image | Pale dupatta illustration only; no alternate-color photo invented |

The new photographs are downloadable and usable in apps under the [Pexels License](https://www.pexels.com/license/). Credits and limitations are also in `assets/images/products/ATTRIBUTION.md`. Neither image was recolored, tinted or generated. Aqua Blue is named for the visible turquoise/aqua garment rather than mislabeled royal blue or white. Ivory receives the light-color swatch outline.

**Asset limitation:** Red and Aqua Blue show different kurta designs, not two photographed colorways of the same Kanjivaram SKU. A visible repository-supplied notice says this on the actual screen. This is a licensed, color-matched development demonstration available from normal Home/Search cards. Exact multi-color SKU photography remains missing and must replace the sample mapping before a production catalog. No exact-SKU fidelity is claimed.

## Description and review provenance

All six descriptions and relevant attributes are newly authored **Sample** content in the enrichment file. Kurta, jacket, saree, dupatta, footwear and shacket have type-appropriate care text; no wool-blazer care was copied to unrelated items. Material, weave, origin, sizing measurements and fit are not supplier verified. Long descriptions use existing Read More/Read Less controls.

`reviews` stays empty for normal catalog products. The kurta has two separately stored `sampleReviews`, labeled SAMPLE in the section, author names and comments. Both have `verifiedPurchase: false`. No new verified-purchase badge is invented. The sample section explicitly distinguishes the existing preview aggregate (42) from two fictional written examples. The actual written-review empty state remains visible. Other normal products retain the empty state with their preview aggregate rating. Helpful toggles are local UI state, not votes submitted to a service.

## Verification and screenshots

Host tests: **216 passed** — the 209 existing cases retained, plus six shared-repository/selection tests and one normal-navigation widget journey. The earlier repository test's empty-metadata assertions were updated to the requested enrichment contract while retaining identity/store/base-money checks. Existing navigation tests predecode the new local photos. Static analysis: no issues. Formatting and full-suite logs are in `artifacts/catalog_completion/`.

Android verification: **passed on WearNow_Pixel_8_API_36 / emulator-5554 / Android 16 API 36**. The final driver reports “All tests passed” and produced all nine 1080×2400 PNGs. Its +2 count includes teardown; this is one end-to-end capture journey. The integration entry invokes normal `main.dart`, taps Login's Debug Home button, opens the actual first Home product, changes colors/sizes, then opens the dupatta and kurta through typed Search queries and result cards. It never navigates directly to a product route or overrides product repositories. Capture/test support is shared with the host navigation test. It checks selected price, disabled size callbacks, cleared invalid selection, actual gallery image references, badge geometry, sample review labels, dupatta rules, unknown stock, cart quantity zero and no authenticated user.

| Screenshot | Normal navigation evidence |
| --- | --- |
| [01 options](screenshots/product_catalog/01_normal_catalog_options.png) | Home kurta with Red/M selected |
| [02 Red photograph](screenshots/product_catalog/02_red_matching_photo.png) | Selected Red image |
| [03 Aqua Blue photograph](screenshots/product_catalog/03_aqua_blue_matching_photo.png) | Gallery changes to blue image |
| [04 sold out](screenshots/product_catalog/04_red_sold_out_L.png) | Red L disabled |
| [05 changing availability](screenshots/product_catalog/05_blue_size_availability.png) | Blue S disabled, M selected, L enabled |
| [06 no clothing sizes](screenshots/product_catalog/06_dupatta_no_size.png) | Search → Zari Border Tissue Banarasi Dupatta → Ivory; no fitted sizes |
| [07 description](screenshots/product_catalog/07_expanded_description.png) | Expanded sample description and care |
| [08 reviews](screenshots/product_catalog/08_sample_reviews_and_empty_state.png) | Fictional sample cards distinguished from real empty state |
| [09 offer](screenshots/product_catalog/09_offer_badge_right.png) | Orange offer on right, selected variant price on left |

Command: `flutter drive --driver=test_driver/catalog_product_driver.dart --target=integration_test/catalog_product_details_test.dart -d emulator-5554`. Captures are unedited Flutter-surface PNGs; Android system bars are outside this capture mechanism. Initial driver attempts exposed test waiting/IME timing assumptions; retained diagnostic logs distinguish those attempts from the final result. Repeating Home carousel/network loading frames are not used as a test completion condition; route state and expected result identities are asserted explicitly.

## Boundaries and handoff

Both `PreviewProductRepository.getById` and catalog enrichment reject non-debug access; existing release route guards remain covered by tests. No production session, backend, inventory, authentication, checkout, payment, review service or Store Details implementation was added. Existing wishlist remains shared. Shopping actions return honest selection/unknown-stock/unavailable-service feedback, with no cart mutation. Dependency versions and lockfile are unchanged; pubspec only registers the new image asset directory. Checkpoint: `backups/pre_catalog_completion_20261026/`.

All nine captures were opened and visually inspected. No new overflow was observed; the shopping footer stays separate from scrolling content. Screenshot 07 includes the transient honest checkout-unavailable snackbar from the tested action; the expanded description remains visible. The normal `lib/main.dart` debug app was restored after integration verification and the kurta was reopened manually through Login → Debug Home → Home card for review. Launch evidence: `artifacts/catalog_completion/manual_launch.txt`; native Android screen evidence: `artifacts/catalog_completion/manual_review.png`.

Only customer_app was modified. Stop here for owner visual approval. Store Details must not begin as part of this task.
