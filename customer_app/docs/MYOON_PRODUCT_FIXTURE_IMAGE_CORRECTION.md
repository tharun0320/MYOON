# Product Details fixture image correction proposal

7 November 2026. **Owner approved and the three-reference correction is now
applied to development and device-verified.** See
[execution report](MYOON_PRODUCT_FIXTURE_IMAGES_LIVE.md). The preparation and
proposed procedure below are retained as the decision/rollback record.

## Finding

Read-only Supabase checks confirmed project `lwjkngivfhgkliqiucwv` is
`wearnow-customer-dev`. Product `devfx-dress-red-blue` is named
`DEV FIXTURE Midi Dress`, is_demo true, is_featured false, with its offer in
`devfx-store`. Its images remain the originals listed below.

The existing Pixel 8 [Red screenshot](../artifacts/product_fixtures_emulator/screenshots/01_dress_default_s_red.png)
and [Blue screenshot](../artifacts/product_fixtures_emulator/screenshots/02_dress_s_blue_price.png)
show two different kurta outfits. The source pages confirm these garment types.
The Blue photograph looks aqua-blue.

A bounded search of Pexels, Unsplash and retail examples did **not** establish
a licensed, visually verified same-style Red/Blue midi-dress pair. No final
replacement URLs were selected in that initial search. The owner subsequently
approved an edited fixture pair; see the prepared candidates below.

## Sources and alternatives

| Source | Verification | Decision |
| --- | --- | --- |
| [Pexels 13584942, Abdullah khan](https://www.pexels.com/photo/beautiful-woman-in-traditional-clothing-13584942/) | Source page and [Pexels License](https://www.pexels.com/license/) checked; red kurta with green dupatta | Existing Red image; wrong garment |
| [Pexels 22064213, MK .](https://www.pexels.com/photo/woman-in-embellished-blue-kurta-22064213/) | Source page and Pexels License checked; embellished blue kurta | Existing Blue image; wrong garment and different design |
| [Unsplash 5F-NXD2VDbA, Fuu J](https://unsplash.com/photos/womens-red-sleeveless-midi-dress-5F-NXD2VDbA) | Page identifies a red sleeveless midi dress under the [Unsplash License](https://unsplash.com/license); matching Blue photograph unverified | Incomplete candidate; no substitution proposed |
| [This is Unfolded retail imagery](https://thisisunfolded.com/pages/our-prices) | Search surfaced a potential matching-style pair; reuse license unverified | Excluded from proposed assets |

Pexels permits app use and modification subject to its restrictions, including
no implied endorsement. Unsplash permits free use and modification subject to
its license. Neither establishes that unrelated garments represent one SKU.

Recommended alternative: owner-supplied or explicitly licensed photographs of
one midi-dress design in Red and Blue. Record rights/source/creator for both
files and visually compare length, neckline, sleeves, seams and silhouette.

Optional alternative requiring owner approval: create a clearly labeled
development-only edited color pair from a licensed midi-dress photograph whose
license permits modification. Disclose the edited colors, review both images,
and never present them as real merchant stock photography. The owner approved
preparing this alternative. Local editing is complete; upload and hosted
changes remain pending.

## Smallest correction after image approval

Use existing external HTTPS image references. New Storage resources require
separate approval. Change exactly three rows:

| Exact record | Fields | Current reference | Proposed reference |
| --- | --- | --- | --- |
| `products.id = devfx-dress-red-blue` | `image_url` | RED_OLD | Approved Red midi-dress URL, pending |
| `product_images.id = c1728b9f-88c8-4dba-a54f-eb039f4d9ace`, product `devfx-dress-red-blue`, Red, position 0 | `url`, `alt_text` | RED_OLD; `Sample garment photo, red (Pexels, Abdullah khan)` | Same approved Red URL; accurate garment/color/source alt text, pending |
| `product_images.id = b0eb5761-b93f-49aa-8192-2fb742f9535c`, product `devfx-dress-red-blue`, Blue, position 1 | `url`, `alt_text` | BLUE_OLD; `Sample garment photo, blue (Pexels, MK .)` | Approved Blue URL of the same dress style; accurate alt text, pending |

RED_OLD:

```text
https://images.pexels.com/photos/13584942/pexels-photo-13584942.jpeg?auto=compress&w=1200
```

BLUE_OLD:

```text
https://images.pexels.com/photos/22064213/pexels-photo-22064213.jpeg?auto=compress&w=1200
```

Do not replace URLs globally: other fixture products reuse BLUE_OLD.
Keep product IDs/title, descriptions, attributes, image IDs, colors and
positions. Variants need no changes. No merchant records, bundled app assets,
Flutter code, schema, policies, grants, migrations or indexes change.

Expected result: default S/Red and the discovery thumbnail show a Red midi
dress; choosing Blue shows the same style in Blue using existing gallery
mapping. Gallery framing, interactions and lower sections remain unchanged.

## Preserved hosted baseline

Offer `offer-devfx-dress-red-blue`: price 249900 paise, original 299900,
in_stock true. Null variant overrides retain existing base-price behavior.

| Variant ID | Stock | In stock | Price / original override, paise |
| --- | ---: | --- | --- |
| `devfx-dress-s-red` | 3 | true | null / null |
| `devfx-dress-m-red` | 2 | true | null / null |
| `devfx-dress-l-red` | 0 | false | null / null |
| `devfx-dress-s-blue` | 4 | true | 259900 / 309900 |
| `devfx-dress-m-blue` | 0 | false | null / null |
| `devfx-dress-l-blue` | 1 | true | null / null |

## Future approved execution and rollback

1. Obtain owner approval of the actual two images, final URLs, license evidence
   and exact data patch. This document grants no approval.
2. Reconfirm the named dev target. Save a fresh fixture-only snapshot of the
   three records, offer, variants/stock and Product Details RPC response.
3. Use one transaction that locks/checks the records, asserts demo product/store
   identity and exact old image values, and aborts on drift. Verify replacement
   URLs successfully decode before execution.
4. Update only the listed image fields; assert one product and two gallery rows
   affected. Compare prices/stock and non-image RPC fields before commit.
5. Failed assertions roll back the transaction. After commit, restore the old
   URLs and alt text recorded above by exact row IDs in a scoped transaction.
   Require current values to match the approved replacements; abort on drift.
   Recheck three affected rows, prices and stock. Do not use the seed's
   fixture-deletion cleanup for this image-only rollback.

## Verification after separate hosted approval

Run the bounded live Pixel 8 fixture journey. Capture default Red, selected
Blue and all lower sections; visually check the actual dress style and colors.
Recheck S default, unavailable L/Red and M/Blue, all prices/stock above, gallery
switching, descriptions and attributes. Verify the populated source-labeled
Size Guide on the existing sized-kurta fixture; the dress has no populated
chart, so preserve its honest unavailable state.

For phone testing, check device identity/unlock state and MYOON foreground
before inputs or screenshots. Stop interaction on personal/sensitive screens.
Preserve data and login, installing in place only if needed. Save clean
screenshots in a dedicated verification folder without personal notifications.

Initial proposal checks: hosted read-only project/fixture/stock inspection;
source and license research. No app tests or device journeys rerun because
these preparation tasks made no application/data changes. Prior evidence is in
[catalog verification](MYOON_PRODUCT_CATALOG_DATA.md).

## Owner-approved edited pair — prepared for visual approval

Source: [Fuu J, Unsplash photo 5F-NXD2VDbA](https://unsplash.com/photos/womens-red-sleeveless-midi-dress-5F-NXD2VDbA).
The source page explicitly identifies the free Unsplash License. The official
[license](https://unsplash.com/license), rechecked 7 November, permits copying,
modification and distribution. The downloaded original was visually inspected:
a sleeveless, gathered-waist red midi dress, worn by one walking model against
white architecture. No endorsement or actual merchant SKU is claimed.

Built-in image generation edited the photograph into a portrait Red candidate,
then edited that candidate into Blue. Visual review confirms the same design,
walking pose, scene, scarf and lighting across the pair. They are AI-assisted
edits, not claims of pixel-identical reproduction or real colorway photography.
Each 1024 x 1536 PNG has a visible footer saying EDITED DEVELOPMENT FIXTURE
and Not a real merchant product photograph.

| Red | Blue |
| --- | --- |
| ![Red edited development fixture](../artifacts/product_fixture_image_proposal/edited/devfx-midi-dress-red-edited-v1.png) | ![Blue edited development fixture](../artifacts/product_fixture_image_proposal/edited/devfx-midi-dress-blue-edited-v1.png) |

Local source, prompts and SHA-256 manifest:
[asset preparation record](../artifacts/product_fixture_image_proposal/README.md).

### Proposed hosted URLs — not live

A read-only query of storage.buckets returned no buckets. The following are
proposed names only. They require explicit approval to create a dev-only public
`dev-fixture-images` bucket and upload these two non-personal fixture files.
No bucket, object or remote URL was created or tested. Upload only approved
images; permit public reading without granting public upload/write access.
This hosting proposal introduces no migration or Flutter architecture change.

```text
https://lwjkngivfhgkliqiucwv.supabase.co/storage/v1/object/public/dev-fixture-images/product-details/devfx-midi-dress-red-edited-v1.png
https://lwjkngivfhgkliqiucwv.supabase.co/storage/v1/object/public/dev-fixture-images/product-details/devfx-midi-dress-blue-edited-v1.png
```

If these images and hosting are approved, use the Red URL for the two Red
references and Blue for the one Blue reference in the three-row table above.
Proposed alt texts: `Edited development fixture: red midi dress; source Fuu J / Unsplash; AI-assisted edit; not merchant photography`
and the equivalent text with blue. Preserve existing IDs, colors and positions.
The image-only rollback and price/stock checks above remain applicable.

Latest validation: both candidate PNGs decode at equal dimensions; visual
inspection completed; source/license verified through the web tool. Direct
HTML archival was blocked by the source site's browser check, so no HTML
snapshot is claimed. Documentation validator passed after these updates.
No phone/emulator test is claimed for unapplied candidate images.
