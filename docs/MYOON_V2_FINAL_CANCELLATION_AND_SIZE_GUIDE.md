# MYOON V2: final cancellation review and product size guide

Date: 2026-11-26. Scope: `seller_portal` (changed), `packages/contracts` (unchanged), `customer_app` (read only).

Status:
- **Part A (cancellation review): implemented and verified.** Sellers can no longer reject a customer's cancellation request.
- **Part B (size guide): approved by the owner (B3–B7) and implemented in fixture mode.** Shared contract added; no SQL, no Supabase change, Customer App unchanged. See B8.

---

## 0. Recovery backup

`docs/recovery/2026-11-26-final-cancellation-size-guide/`

| File | Contents |
|---|---|
| `snapshot.tar.gz` | 486 files: `seller_portal` (no `node_modules`/`dist*`/`test-results`), `packages/contracts`, root `package.json` and lock file, top-level `docs/*.md`, and read-only reference copies of `customer_app/supabase/proposals`, `customer_app/lib/features/products` and `customer_app/lib/features/orders` |
| `SHA256SUMS.txt` | per-file SHA-256 |
| `snapshot.tar.gz.sha256` | archive checksum `8209d4d1e0393bf1a97598ee94aa20454193b2995a051468e78b80ac36566f81` |
| `filelist.txt` | archived paths |
| `pre-edit/` | plain copies of every file this milestone changed, as they were before editing |

Restoration was tested by extracting the archive into an empty directory and running `sha256sum -c` against the manifest. All 486 files matched. No earlier archive was touched.

Restore: `tar -xzf snapshot.tar.gz -C C:\Users\Tharun\MYOON` (overwrites only the archived paths), or copy the `pre-edit/` files back.

---

# PART A: Customer cancellation review

## A1. Architecture audit (before the change)

| Layer | File | Finding |
|---|---|---|
| Shared contract | `packages/contracts/src/domain/seller-orders.ts:79` | `CANCELLATION_DECISIONS = ['approve','reject','escalate']`; RPC `order_cancellation_review` takes `p_decision` of that enum |
| Portal repository interface | `seller_portal/src/features/orders/domain/order-repository.ts` | `reviewCancellation(storeId, requestId, decision: CancellationDecision, notes)` accepted all three decisions |
| Query hook | `features/orders/order-queries.ts` `useReviewCancellation` | passed any `CancellationDecision` through |
| Order Details UI | `features/orders/presentation/OrderDetailPage.tsx` `CancellationRequestPanel` | **Rejection path 1:** a pending request showed *Approve and cancel order*, *Reject and keep order*, *Send to MYOON*. **Rejection path 2:** an escalated request showed *Approve* and *Reject*, with the copy "You can still approve or reject it" |
| Fixture repository | `src/fixtures/orders.ts` `reviewCancellation` | **Rejection path 3:** any caller passing `'reject'` wrote `status = 'rejected'` and a timeline event, then unblocked fulfilment (`mark_ready`) |
| Production repository | `src/app/not-configured-repositories.ts` | `reviewCancellation: refuse`. It already fails closed, and no real backend is connected |
| Order list | `OrderListPage` | No review actions; only shows that a request is open |
| SQL proposal 013 | `customer_app/supabase/proposals/013_order_cancellation.sql` | `orders_private.review_cancellation_request` accepts `approve`/`reject`/`escalate` from **any store staff or admin** (`v_actor_type := 'seller'` otherwise). **The server still lets sellers reject.** See A5 |

Separate workflow, **unchanged**: the seller's own *Cancel order* (`order_cancel_by_seller`, capability `orders.cancel_and_review`). It cancels for operational reasons with a reason shown to the customer, and marks any open request as approved. It does not reject a customer.

Fulfilment hold (existing and unchanged): while a request is `pending` or `escalated`, the fixture refuses `advance` (`CANCELLATION_PENDING`) and handover (`CANCELLATION_PENDING`), and `availableActions` omits `confirm/pack/mark_ready/acknowledge_handover`. Stock is restored only by approval (`applyCancellation`). A refund is queued only for collected online payments and is not processed in the portal.

## A2. What changed

1. **Portal-only decision type**, in `features/orders/domain/order-repository.ts`:
   `SELLER_CANCELLATION_DECISIONS = ['approve','escalate']`, `SellerCancellationDecision`.
   The repository interface, query hook and page accept only these two. The shared contract enum keeps `reject`, because it is an admin outcome and other applications (a future admin panel, SQL 013) still need it. **No shared contract change.**
2. **Repository guard (not just a hidden button).** The fixture `reviewCancellation` now refuses `'reject'`/`'rejected'` with `unauthorised` (SQLSTATE 42501), after the role check and **before** reading or changing any order. No status change, no event, fulfilment stays blocked. Unknown decisions are refused as `invalid`. The old reject branch was deleted.
3. **Order Details**:
   - Pending request: exactly **Approve and cancel order** and **Send to MYOON**, with the line "Approve the cancellation, or send it to the MYOON team if it needs review. Only MYOON can decline a customer's request."
   - Escalated request: **Approve and cancel order** only, with "The MYOON team is reviewing this request and will decide. You can still approve the cancellation."
   - Escalate dialog: says the order stays on hold ("it cannot move forward or be handed over"). It uses the existing optional review note (`p_review_notes`, max 500), now labelled **Why MYOON should review it**, with illustrative examples as a hint (already packed or ready for dispatch, eligibility unclear). No new reason model and no mandatory policy.
   - Button labels stayed the same as the approved V2 copy (*Approve and cancel order*, *Send to MYOON*).
4. **History preserved.** Earlier rejected requests (fixture order FX22) still show their status and note, with no actions.

Unchanged: approve eligibility (packing only, COD not collected), revision and idempotency behaviour, stock restore, refund queueing text, staff restriction ("An owner or manager decides cancellation requests."), store isolation (`not_found` for another store's request), no double escalation (`REQUEST_ALREADY_ESCALATED`).

## A3. Decision recorded for the owner

An **escalated** request still offers the seller *Approve and cancel order*. This is the existing behaviour, and it can only decide in the customer's favour. If the owner wants escalation to lock the seller out entirely, remove `'approve'` from the escalated branch in `CancellationRequestPanel` (one line) and add the same refusal in the repository.

## A4. Tests

- `src/fixtures/orders.test.ts`: seller `reject`/`rejected` refused as `unauthorised` with no state or event change and fulfilment still blocked; escalated requests cannot be rejected; unknown decision `invalid`; historical rejected request readable and closed; existing approve, escalate, double-escalate, staff, suspended and foreign-store tests kept (the "already decided" check now uses `escalate`).
- `src/features/orders/presentation/orders.test.tsx`: pending request shows exactly the two buttons, no *Reject*; escalate flow with reason note, order on hold; escalated shows approve only; historical rejected request shown without buttons; staff still restricted.
- `e2e/orders.spec.ts`: the "reject keeps the order" test was replaced by "two actions only; sending to MYOON keeps the order on hold".

## A5. Backend requirements (not implemented; no SQL changed)

Rule: **sellers may accept or escalate an eligible customer cancellation request. They may not reject one. Only MYOON (admin) resolves escalations.**

| Topic | Requirement |
|---|---|
| Server authorization | `review_cancellation_request` must raise 42501 when `v_actor_type = 'seller'` and the decision is `reject`. Keep `reject` for `is_admin()`. Escalation resolution (`escalated → approved/rejected`) must be admin-only |
| Eligibility | Unchanged from 013: approve only in `packing` (seller side), not after `ready_for_delivery`, not with collected COD |
| Fulfilment | Keep refusing advance and handover while a request is `pending` or `escalated`. **Gap:** there is no defined way to *resume* fulfilment after MYOON keeps the order. Admin rejection should return the order to its pre-request stage, and this needs an explicit, audited admin transition |
| Concurrency | Row-lock the order and request (013 already uses `for update`). Seller cancel, customer withdrawal, admin decision and seller approve must serialise. The second caller gets `REQUEST_ALREADY_DECIDED` |
| Refunds | Approval queues a refund only for collected online payments (existing). No refund on escalation. Admin approval follows the same refund queue |
| Customer notifications | Notify on escalation ("MYOON is reviewing"), approval and admin decision. Not built |
| Escalation resolution | Admin tool and RPC to approve or reject with a reason visible to the customer. Not built |
| Audit history | Every decision writes an `order_events` row with actor type, actor id and notes (013 does this). Escalation reason = seller notes |
| Response deadlines | Not defined. Proposed: seller SLA to act on a pending request, and an admin SLA on escalations, with auto-escalation when the seller SLA lapses. **Policy decision for the owner and legal review**; not invented here |

---

# PART B: Product size guide

## B1. Customer App size guide audit (read only)

| Item | Finding |
|---|---|
| UI | `customer_app/lib/features/products/presentation/widgets/product_size_guide.dart`: a turquoise *Size Guide* link (ruler icon) beside **Select Size**, shown only when the product has sizes. It opens a rounded bottom sheet titled `guide.title`, with a table (header row on lavender tint, size labels as rows), an optional note, and **"Source: …"**. With no usable guide it shows **"Size guide not available yet: The store has not shared measurements for this product…"** and never generic numbers |
| Model | `ProductSizeGuide { title, columns: List<String>, rows: List<List<String>>, note?, source? }`, one per product (`ProductDetails.sizeGuide`) |
| API | `get_product_details` (proposal **006**, *applied to dev 6 Nov 2026*) returns `sizeGuide: { title, columns, rows, note, source }` from table `public.product_size_guides` |
| Table | `product_size_guides(product_id PK → products, title 1–80, columns text[] 2–8, rows jsonb array 1–30, note ≤400, source 1–120 NOT NULL, updated_at)`. RLS: public read; **no write grants to sellers** (service role only) |
| Parser | `_sizeGuide` drops the guide unless `title` and `source` exist, and drops any row whose length ≠ number of columns |
| Data today | Demo fixture (`catalog_product_details_fixtures.dart`: "Demo body measurements · not an official brand chart") and a hosted dev fixture (`devfx-kurta-sized`, "MYOON development fixture") |
| Classification | **Product-specific**, backend-backed, **free-text** cells. Not hard-coded and not category-level. Units live inside column headers (e.g. `Chest (in)`). No machine-readable unit, basis (garment or body), size identity or revision |

Seller side today: **no size-guide field anywhere.** `ProductContentSchema` and `PRODUCT_CHANGE_FIELDS` have none, and there are no seller RPCs or fixtures.

**Compatibility assessment.** The display contract already exists and is good enough to show a seller chart. The seller **write** path does not exist. A structured seller chart can be converted into the existing `{title, columns, rows, note, source}` shape without any Customer App change:
- `columns = ['Size', 'Chest (in)', …]`
- `rows` = one row per current size, values formatted as text
- `note` = basis and how-to-measure line
- `source` = "Measured by <store name>" or "<brand> size chart"

The customer table cannot show missing cells, and its parser drops short rows. So publishing needs a complete chart, or "—" in optional columns.

Category mismatch to resolve: seller fixtures use 13 categories (Kurtas, Sarees, Dupattas, Co-ord sets, Shirts, Dresses, Bottoms, Stoles and scarves, Jackets, Tunics, Lehengas, Accessories, T-shirts). The customer demo seed uses broad groups (Womenswear, Menswear, Footwear & Sneakers, …). Templates must attach to the canonical seller category list. **There is no footwear category on the seller side, so no footwear template is proposed.**

## B2. Marketplace research

Verified from official pages (V) or third-party and seller-forum reports only (R). Policies were studied, not copied.

| Platform | Finding | Basis |
|---|---|---|
| Amazon | Brand-registered sellers create size charts with a self-serve tool (Catalog → *Add size charts*) for Apparel, Shoes, Sports and Outdoors. One chart per marketplace, brand, department and product type. Body measurements may be exact or a range (e.g. "Waist (inches): 29–31") | R: Amazon seller-forum announcement; Amazon *Apparel Size Standardization Seller Guide* (PDF) |
| Meesho | Suppliers must submit product dimensions where sizing is relevant. Category-specific bulk templates. Buyers see chest, waist and sleeve on the product page | V (supplier learning hub, dimensions); R (template details) |
| Flipkart | Custom size charts added per listing (Additional Info). QC after template upload. No official help page found | R (Fynd integration docs) |
| Myntra | Garment and body ("to-fit") measurements kept separate; inches except sarees; no half measurements; mandatory fields by category (topwear: across-shoulder, chest; bottomwear: waist, inseam, to-fit waist). Pursued a uniform chart because inconsistent charts drove returns | R (Fynd docs restating Myntra rules; Business Insider) |
| Shopify / sizing vendors | Body vs garment tables use the same measurement points; body charts suit most categories, garment charts suit tailored or oversized cuts; one product-level chart shown as a pop-up; keep charts consistent across products | V (Shopify help and retail guide); R (Measmerize, Kiwi Sizing) |

Takeaways for MYOON:
- Charts are seller- or brand-supplied per product (or per product type).
- Units and basis are labelled explicitly.
- Required fields vary by category.
- Charts go through the same QC or moderation as listings.
- Platforms never generate numbers for the seller.

Sources:
- https://sellercentral-europe.amazon.com/seller-forums/discussions/t/3162bafd-c609-43d9-b70b-9c7de75ddfa8
- https://images-na.ssl-images-amazon.com/images/G/01/rainier/help/defects/Apparel-Size-Standardization-Seller-Guide-US.pdf
- https://ecomclips.com/blog/how-to-apply-size-guide-on-amazon-add-size-chart-on-amazon/
- https://supplier.meesho.com/learning-hub/lessons/legal-methodology
- https://www.newsbytesapp.com/news/science/here-s-how-to-use-the-product-size-chart-on-meesho/story
- https://documentation.fynd.com/commerce/docs/openapi/listings-management/flipkart/sizing-flipkart
- https://documentation.fynd.com/commerce/docs/openapi/listings-management/myntra/sizing-myntra
- https://www.businessinsider.in/myntra-to-launch-uniform-size-chart/articleshow/51407395.cms
- https://www.shopify.com/retail/why-your-retail-store-needs-a-sizing-guide-and-how-to-create-one
- https://help.shopify.com/en/manual/custom-data/metafields/product-metafields
- https://help.measmerize.com/en/articles/13750569-mastering-the-size-chart-a-strategic-guide-to-body-vs-product-dimensions
- https://kiwisizing.com/blog/size-chart-metafield-in-shopify/

## B3. Proposed seller workflow and UI (for approval)

Location: **Add Product and Edit Product**, a *Size guide* section directly after the existing *Sizes and colours* (variant) section. **Product Details** gets a read-only preview in the same position. No new sidebar module.

Section contents (existing form controls, table style and focus treatment):
1. **Template**, from the product's category (read only, e.g. "Kurtas: chest, waist, shoulder, length, sleeve").
2. **Unit**: inches or centimetres (segmented control).
3. **Measured on**: *the garment, laid flat or as a circumference*, or *the body it is designed to fit* (radio).
4. **Table**: one row per size label **already on the product's variants** (deduplicated across colours), one column per template field, numeric inputs with a unit suffix. No pre-filled numbers.
5. **How to measure**: a short fixed line per field (e.g. "Chest: armpit to armpit across the front, doubled for circumference").
6. **Source**: "Measured by our store" or a brand chart name (required, because the Customer App needs it).
7. **Customer preview**: the same table the Customer App sheet renders: title, `Size | Chest (in) | …`, the note, and "Source: …".

Products without sizes (no `sizeLabel` on any variant) show *"Not applicable: this product has no sizes"*. For sarees, dupattas, stoles and accessories, the section offers **Dimensions** (single row) instead of a size table.

## B4. Category templates (proposed; required ★, optional ☆)

Only MYOON seller categories. Field keys are stable identifiers. Labels are display text.

| Category | Fields |
|---|---|
| Kurtas, Tunics | ★ chest, ★ length, ☆ waist, ☆ shoulder, ☆ sleeve_length |
| Shirts, T-shirts | ★ chest, ★ shoulder, ★ length, ☆ sleeve_length |
| Dresses | ★ bust, ★ waist, ★ length, ☆ hip |
| Jackets | ★ chest, ★ shoulder, ★ length, ☆ sleeve_length |
| Bottoms | ★ waist, ★ length, ☆ hip, ☆ inseam |
| Co-ord sets | top: ★ chest, ★ length; bottom: ★ waist, ★ length (one row per size) |
| Lehengas | ★ waist, ★ skirt_length, ☆ hip, ☆ blouse_bust |
| Sarees | Dimensions: ★ saree_length, ★ saree_width, ☆ blouse_piece_length |
| Dupattas, Stoles and scarves | Dimensions: ★ length, ★ width |
| Accessories | Dimensions optional (not applicable by default) |

Which fields are required is **for the owner to approve** before it becomes a publication rule.

## B5. Measurement integrity rules

- Values: positive decimals, at most 1 decimal place (Myntra-style whole or half numbers are too strict for cm), within field-specific bounds (e.g. 5–120 in / 12–305 cm) to catch typing errors.
- Unit stored per chart. Values are stored **in the unit the seller entered** (the authoritative value) and never re-rounded on save. Switching the unit in the editor **converts the numbers** (×2.54 or ÷2.54, shown to 1 decimal) from the stored originals each time, so repeated toggling does not add rounding error. The seller is shown "Converted from inches; check before saving".
- Basis stored per chart (`garment` | `body`). Garment fields declare `circumference` or `flat_width` (e.g. *chest, circumference* vs *across shoulder, flat*).
- Rows are keyed by the product's **size label** and must match the product's current size labels exactly. No duplicates, no extra labels, no invented mappings (no "XL = 42").
- A chart belongs to one product (`product_id`). Store ownership is checked through the product's `owner_store_id` on every write. No copying between products or stores except an explicit "copy from another of my products" action (optional, later).
- Missing values: drafts may be incomplete. Publishing needs every required field for every size. Optional empty cells show "—".

## B6. Variant synchronisation

- Rows are derived from the variants' distinct size labels when the editor opens and whenever variants change.
- **Size added:** a new empty row, marked "Needs measurements".
- **Size removed:** its measurements are **kept but hidden** under "Removed sizes (not shown to customers)", with *Restore* and *Discard*. Nothing is silently deleted. Removed rows are never published.
- **Size renamed:** treated as remove plus add, and the seller can "Move measurements from S" to keep the values.
- Colours share the product's chart (the Customer App supports one chart per product). If a colour has different sizing, it should be a separate product. Per-colour charts are **not** proposed.

## B7. Cross-app contract (approved; implemented in `packages/contracts`)

```ts
// packages/contracts: proposed
SizeGuideUnit = 'in' | 'cm'
SizeGuideBasis = 'garment' | 'body'
SizeGuideTemplateId = 'kurta' | 'shirt' | 'dress' | 'jacket' | 'bottom' | 'coord' | 'lehenga' | 'saree' | 'flat' | 'none'
SizeGuide = {
  status: 'not_applicable' | 'chart' | 'dimensions'
  templateId: SizeGuideTemplateId
  unit: SizeGuideUnit
  basis: SizeGuideBasis
  fields: readonly string[]          // template field keys, in display order
  rows: { sizeLabel: string | null; values: Record<string, number | null> }[]  // sizeLabel null for dimensions
  hiddenRows: same shape             // removed sizes, never published
  source: string                     // 1–120, required to publish
  note: string | null                // ≤ 400
}
ProductContent.sizeGuide: SizeGuide | null
PRODUCT_CHANGE_FIELDS += 'sizeGuide'
```

Database and API (future proposal, after 006):
- Add `unit`, `basis`, `template_id`, `structured jsonb`, `revision int`, `approved_revision int` and `owner_store_id` checks to `product_size_guides`, or a new `product_size_guide_revisions` table.
- `get_product_details` keeps returning the **existing** `{title, columns, rows, note, source}` shape, built from the **approved** revision, so the Customer App needs no change.
- Seller writes go through the existing product save or change-request RPC (027). No direct table grants.

Moderation and versioning:
- New products: the chart is part of the content submitted for review.
- Approved products: a chart change is a change request with field `sizeGuide`. Customers keep seeing the approved chart until MYOON approves.
- Drafts may be incomplete. Submitting for review needs a complete chart for categories with sizes.
- **Existing products are not unpublished.** A migration plan, such as a banner that asks sellers to add charts by a date, needs separate approval.

Purchase-time record: order items already snapshot `size_label` and `color_name` (011). Add `size_guide_revision` to the order item so support can show the chart the customer saw.

Customer App integration (later, separate approval): none is required for display. Optional improvements: show the basis ("Garment measurements") and unit, and highlight the selected size row.

Fail closed: in production builds the size-guide save goes through the same not-configured repository and refuses. Fixtures are opt-in only (`--mode fixtures`), as today.

## B8. Implementation (after owner approval, 2026-11-26)

Contract: `packages/contracts/src/domain/size-guide.ts` (new), wired into `product-management.ts`.
- Templates: `SIZE_GUIDE_TEMPLATES` (kurta, shirt, dress, jacket, bottom, coord, lehenga, saree, flat). Each has stable field keys, required flags, a measurement kind (circumference, across or length) and a how-to line.
- `SizeGuideSchema` { status `not_applicable` | `chart`, templateId, unit `in` | `cm`, basis `garment` | `body`, rows, hiddenRows, source, note }.
  - Values are positive and have at most one decimal place. Range: 0.5–400 in or 1–1000 cm.
  - Deviations from the B7 sketch: dimensions are a `chart` whose template has a `dimensions` layout (no separate status), and the field list comes from the template, not stored per chart.
- `CategoryOption.sizeGuideTemplateId` (proposed `categories.size_guide_template`) lets the server decide which template applies. Accessories have none.
- `ProductContent.sizeGuide` (defaults to null). `PRODUCT_CHANGE_FIELDS` gains `sizeGuide`, and `changedContentFields` reports it.
- Helpers:
  - `productSizeLabels` (sizes shared across colours)
  - `syncSizeGuideRows`
  - `convertMeasurement` and `formatMeasurement`
  - `measurementIssue`
  - `sizeGuideStructureIssues` (every save)
  - `sizeGuideCompletenessIssues` and `sizeGuidePublishIssues` (submit and change request)
  - `toCustomerSizeGuide`, which builds the Customer App's existing `{title, columns, rows, note, source}` shape and returns null for anything incomplete, invalid or unsourced
- `submissionIssues(content, offer, { sizeGuideTemplate, requireSizeGuide })`.

Publication rule as built:
- A product with sizes in a size-chart category needs a complete chart (every current size, every required field, "Measured by") to submit.
- Drafts may be incomplete.
- Dimensions (sarees, dupattas, stoles) are optional, because the Customer App shows its Size Guide link only for products with sizes. If given, they must be complete.
- Products approved before this change are **not** unpublished and may send other change requests without a chart. A chart they send must be complete.

Fixture repository (`src/fixtures/products.ts`, `catalog-seed.ts`):
- Every save rejects rows for sizes the product does not have, duplicate rows, unknown fields, implausible values, and a guide whose template does not match the category.
- Submit applies the publication rule.
- A change request with a size-guide edit is stored as proposed content. Customers keep the approved chart until MYOON approves.
- Existing store isolation, staff restriction (`catalog.manage`), revision and idempotency checks are unchanged.
- One seeded approved kurta carries a chart labelled "(fixture values)".

Seller UI:
- **D. Size guide** sits between *C. Product variants* and pricing. Pricing and product information are now E and F, and the summary rail is G.
- It contains: unit (inches or centimetres), "Measured on" (garment or body), and a table of the product's own sizes × the category's fields, all empty to start, with "Needs measurements" on incomplete rows.
- Also: "How to measure", "Measured by" (shown to customers as the source), an optional fit note, and a live **Customer preview** that copies the Customer App sheet.
- Changing the unit converts the numbers from the values as last entered, so toggling never drifts (100 cm → 39.4 in → 100 cm, not 100.1). A notice asks the seller to check converted values.
- Removing a size moves its measurements to "Removed sizes, not shown to customers", with *Restore size* (adds the size back) and *Discard*.
- Changing category starts the new template empty and keeps the previous template's rows, which come back if the seller switches back. No values carry across templates.
- An untouched section is stored as null, so it never creates an empty chart or a change-request field.
- **Product Details** has a read-only *Size guide* panel: basis, unit and source, plus "What customers see in the app". It shows "Size guide not available yet" when there is no chart, and a note when a size-guide change is waiting for MYOON.
- The submit checklist and the summary rail include the size guide when it is required.

Production: the not-configured repository refuses category, draft and change-request calls (tested). There is no real service.

Not done (backend, separate approval):
- SQL for the new columns or table, revisions and `approved_revision`
- `get_product_details` building the existing shape from the approved revision
- `order_items.size_guide_revision`
- Customer App changes, which are optional and not needed for display

---

## Verification (2026-11-26)

| Check | Result |
|---|---|
| Shared contract tests | 128 passed (111 before; +17 size-guide tests) |
| Portal unit suite | 621 passed (602 before this milestone; +3 cancellation, +16 size guide) |
| TypeScript, ESLint (0 warnings), production build, fixture build | pass |
| Bundle security scan | passed |
| Focused Orders and Products browser tests | Orders specs 39 passed; Products and accessibility specs 69 passed |
| Full Playwright regression, including axe accessibility specs, 3 projects | 484 passed, 2 skipped (unchanged skips; +3 size-guide tests) |
| Screenshots | `docs/screenshots/final-cancellation/`: pending request before/after at all ten viewports (1920–360), escalated and historical requests at 1280 and 390, approve and escalate dialogs plus result at 1280/768/390. No horizontal overflow at any size |

Size-guide screenshots: `docs/screenshots/size-guide/`.
- At all ten viewports (1920–360): the empty chart for a new sized kurta (`*-01`) and the filled chart with customer preview (`*-02`).
- At 1280, 768 and 390: unit converted to cm (`*-03`), removed size kept aside (`*-04`), invalid measurements (`*-05`), category templates for dress, bottoms, co-ord, saree and accessories (`*-06`), the Product Details read-only chart (`*-07`) and an older product without a chart (`*-08`).
- No horizontal overflow or console errors at any size.

## Changed files (this milestone)

Seller portal:
- `src/features/orders/domain/order-repository.ts`: `SELLER_CANCELLATION_DECISIONS`, `SellerCancellationDecision`; interface narrowed
- `src/features/orders/order-queries.ts`: hook uses the seller type
- `src/features/orders/presentation/OrderDetailPage.tsx`: two actions, escalated approve-only, escalation note label and hint, copy
- `src/fixtures/orders.ts`: refuses seller rejection before any read or write; reject branch removed
- `src/fixtures/orders.test.ts`, `src/features/orders/presentation/orders.test.tsx`, `e2e/orders.spec.ts`: tests

Size guide:
- `packages/contracts/src/domain/size-guide.ts` (new), `src/domain/product-management.ts`, `src/index.ts`, `test/size-guide.test.ts` (new), `test/product-management.test.ts`
- `seller_portal/src/features/products/product-form.ts`
- `presentation/SizeGuideEditor.tsx` (new), `presentation/SizeGuidePreview.tsx` (new), `ProductEditorPage.tsx`, `ProductDetailPage.tsx`, `ProductSummaryRail.tsx`, `product-labels.ts`
- `src/fixtures/products.ts`, `src/fixtures/catalog-seed.ts`
- `src/shared/styles/products.css`
- Tests: `src/features/products/products.test.tsx`, `src/fixtures/products.test.ts`, `e2e/products.spec.ts`

Pre-edit copies: `docs/recovery/2026-11-26-final-cancellation-size-guide/pre-edit-size-guide/`.

Docs: this file; `docs/recovery/2026-11-26-final-cancellation-size-guide/`; screenshots in `docs/screenshots/final-cancellation/` and `docs/screenshots/size-guide/`.

Unchanged: all SQL and Supabase, `customer_app`, permissions (staff still cannot edit products), the seller *Cancel order* workflow, the shared cancellation enum.
