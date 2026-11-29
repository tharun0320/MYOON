# Product Details approved fixture images — live development verification

7 November 2026. Owner approved hosting and the image-only fixture correction.
**Image correction verified on Pixel 8 and vivo V2117; owner review pending.**
Product Details is not marked fully complete or frozen. Catalog data is demo
data and these are explicitly edited development-fixture photographs.

## Hosted changes

Target confirmed through Supabase project metadata and the existing ignored
development configuration: `wearnow-customer-dev`, ref `lwjkngivfhgkliqiucwv`.
Migration `20261106175528` (006) already exists. Six migrations remain present;
no migration, proposal 007, optional index or production change was executed.

Bucket `dev-fixture-images` was created in the preceding authorized attempt
and reused after inspection: public read, PNG only, 5 MiB maximum. Storage
objects/buckets have RLS enabled. There are no Storage customer write policies.
Uploads used the authenticated development administrator Dashboard; no new
customer privileges or access keys were created. Public reading does not grant
customers object listing, uploading, replacing or deleting rights.

| Object path | Actual public URL | Bytes | SHA-256 |
| --- | --- | ---: | --- |
| `product-details/devfx-midi-dress-red-edited-v1.png` | [Red PNG](https://lwjkngivfhgkliqiucwv.supabase.co/storage/v1/object/public/dev-fixture-images/product-details/devfx-midi-dress-red-edited-v1.png) | 2102191 | `F544614F6B40ABAFDABED33ADAE27292107BC1BDF48C46B8ABD0994B30338E5D` |
| `product-details/devfx-midi-dress-blue-edited-v1.png` | [Blue PNG](https://lwjkngivfhgkliqiucwv.supabase.co/storage/v1/object/public/dev-fixture-images/product-details/devfx-midi-dress-blue-edited-v1.png) | 2001724 | `A2396CE60D200493629D8F5782637D582633AC125C3E2C97061470A63549674D` |

Both URLs were obtained from rendered Supabase file previews. Unauthenticated
downloads returned HTTP 200, image/png, and exactly matched the approved local
SHA-256 hashes. Both files remain 1024 x 1536. No image was regenerated,
modified or overwritten. The Dashboard also created its empty folder marker.
Source/license and editing prompts remain in the
[preparation record](../artifacts/product_fixture_image_proposal/README.md).

One guarded transaction changed exactly three fixture rows:

| Table | ID | Fields |
| --- | --- | --- |
| products | `devfx-dress-red-blue` | image_url → approved Red URL |
| product_images | `c1728b9f-88c8-4dba-a54f-eb039f4d9ace` | url → Red; accurate edited-fixture alt_text |
| product_images | `b0eb5761-b93f-49aa-8192-2fb742f9535c` | url → Blue; accurate edited-fixture alt_text |

The transaction locked targeted rows, checked the exact saved baseline and demo
store/product identity, enforced affected-row counts, and compared RPC data and
catalog/security fingerprints before commit. The initial attempt aborted on a
JSON expression precedence error; a read confirmed the old URL remained. The
expression was corrected and the guarded transaction then committed. No partial
write was retained from the aborted attempt.

Final integrity comparison after phone testing matched all ten fingerprints:
non-image product fields, non-image gallery fields, offers, variants, stock,
size guides, stores, policies, RLS/grants, and public function definitions/ACLs.
The original six merchant-labelled demo products and other fixture photos were
preserved. Normal automatic product update timestamps are excluded from the
non-image product fingerprint. No reviews were inserted; the RPC returns zero.

| Size/color | Quantity | Price / original, INR |
| --- | ---: | --- |
| S/Red | 3 | 2499 / 2999 |
| M/Red | 2 | 2499 / 2999 |
| L/Red | 0 | 2499 / 2999 |
| S/Blue | 4 | 2599 / 3099 |
| M/Blue | 0 | 2499 / 2999 |
| L/Blue | 1 | 2499 / 2999 |

## Executed checks

| Check | Fresh result |
| --- | --- |
| Approved source + two edited file hashes | 3 matched |
| Public hosted image download/hash/MIME checks | 2 passed, 0 failed |
| Hosted catalog/Storage/security SQL checks | 16 passed, 0 failed |
| SQL roles anon and authenticated | 2 role checks passed: each has objects/buckets RLS active, zero visible object metadata rows, usable public Product Details RPC |
| Final catalog/security fingerprints | 10 matched, 0 mismatches |
| `flutter analyze --no-pub` | Clean |
| `flutter test --no-pub test/features/products test/features/home test/features/search test/features/categories test/core/widgets/animated_add_to_cart_button_test.dart` | 325 passed, 0 failed |
| Pixel 8 live fixture integration journey | 1 scenario passed, 0 failed; runner's +2 includes tearDownAll |
| Normal ARM64 development APK | Built and installed with adb install -r; no uninstall/data clear |
| Physical vivo V2117 | Manual image/variant/navigation/lower-section journey verified; limitations below |

The emulator used the approved config with Home, Search and Product Details
flags true, mounted the actual Product Details screen with the live Supabase
repository, and used bounded IO/render/capture and runner timeouts. It checked
S/Red default, Red → Blue → Red decoded images, first-page gallery state,
variant prices, disabled sold-out combinations, empty reviews, unavailable
checkout, store information, descriptions/attributes, no-options tote, sourced
kurta chart and live Home/Search/six-category repository regressions. Twelve
screenshots were saved and the main color/lower-section images inspected.
This focused emulator harness does not exercise the full authenticated router;
the physical phone used normal application navigation.

On the physical phone, the device was unlocked on its launcher before install.
MYOON was launched and its foreground verified before every subsequent input
and capture. A guarded helper refused an initial capture while startup focus
was null. No input/capture was sent until MYOON gained focus. Existing login
returned to Home, without signing in again. Search suggestions → dress result
→ Product Details displayed the actual hosted images. No personal app input
or captures were performed.

Phone verification: default S/Red; Blue image and S/Blue price; L/Blue with
disabled Red (tapping Red kept L/Blue); selecting M returned to Red with Blue
disabled; actual Red image restored; dress Size Guide opens honestly without
a supplied chart; expanded fabric/care/fit; real category-derived tag chips;
Dresses opens one matching Search result; Back restores details/scroll state;
no reviews/Helpful fiction; View Store opens the fixture store with its three
products; Back returns correctly; gallery full-screen disclosure is visible.
Sticky purchase actions and screen layout remained intact. Final phone state
is Product Details S/Red, ready for owner inspection.

Buy Now stayed disabled/Coming soon and did not navigate. Add to Cart was
pressed, but the live adapter does not opt into preview-cart eligibility; the
cart stayed empty. Its existing policy requires details.isDemoData, while live
ProductDetails retains that false default. No successful add animation or live
cart capability is claimed. No order, payment, reservation or hosted stock
change occurred. This task did not change that restriction.

## Evidence and remaining scope

Evidence root: [artifacts/product_details_hosted_images](../artifacts/product_details_hosted_images/).
Includes before/after snapshots, applied transaction SQL, guarded rollback SQL,
hosted checks, final integrity comparison, upload verification, analyzer/tests,
build/integration logs, Storage screenshot and emulator/phone screenshots.
Navigation/loading captures are intermediate evidence; approved color captures
are `01_dress_red.png`, `04_dress_blue.png`, and `22_final_s_red.png` under phone.
Attributes, reviews/actions, store, tags and guide are captured separately.

No image-correction blocker remains. Final owner review is pending. Dress chart
data remains unpopulated; the sourced chart was verified on the existing kurta
fixture in the emulator. Store photo/hours remain absent fixture data. Store
Details still uses the existing Home-backed adapter. Live cart/checkout,
orders/payments, published-review voting and real merchant catalog acceptance
remain separate work. This is development-fixture verification only.

Rollback if needed: inspect
[rollback_image_references.sql](../artifacts/product_details_hosted_images/rollback_image_references.sql),
reconfirm the same dev project and current expected replacement values, then
execute its scoped transaction to restore the three original image fields/alt
texts from before.json. It aborts on drift, preserves rows and leaves Storage
objects intact. Recheck fingerprints, RPC URLs and devices afterward. Rollback
was prepared but not executed because the correction passed verification.

Only verification tests/drivers and documentation were edited locally for this
task. Existing unrelated app changes were preserved. No commit or push.
