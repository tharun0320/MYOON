# @myoon/contracts

Framework-free TypeScript types, Zod schemas, error mapping and an RPC catalog shared by the MYOON web apps (`seller_portal` now, `admin_panel` later). Created in Stage S1A.

This package holds **no credentials, no Supabase client and no network code**. It describes data; it never fetches it.

## What is here

| Module | Contents | Source of truth |
|---|---|---|
| `domain/ids.ts` | Branded `StoreId`, `ProductId`, `OfferId`, `VariantId` (slug pattern), `OrderId`, `UserId`, `RequestId` (UUID), `OrderReference` | Check constraints in migrations and Proposal 011 |
| `domain/money.ts` | `Paise` (safe integer), positive / non-negative variants, `formatPaise` for display only | `*_paise bigint` columns, `currency = 'INR'` |
| `domain/store.ts` | `StoreStatus`, `StoreSummary` | `public.stores` |
| `domain/roles.ts` | `StoreStaffRole`, `SellerMembership`, `SellerCapability`, `roleHasCapabilityHint`, `SellerContext` | `store_staff.role` (Proposal 011); capability matrix **proposed** in S0 §8.2 |
| `domain/catalog.ts` | `InventoryQuantity`, `VariantSummary`, `ProductSummary`, `classifyInventory` | `products`, `product_offers`, `product_variants`, `offer_variant_stock` |
| `domain/orders.ts` | `OrderStatus`, `OrderEventStatus`, `PaymentMethod`, `PaymentStatus`, `CancellationActor`, `SellerOrderSummary` | Proposals 011 and 021 |
| `domain/dashboard.ts` | `SellerDashboardSummary`, `InventoryWarning`, `StoreOpenState` | **Proposed** `seller_dashboard_summary` (Proposal 029) |
| `errors/repository-error.ts` | `RepositoryError` with kinds, SQLSTATE mapping, default wording | SQLSTATEs raised by Proposals 011–020; S0 §9.5 |
| `domain/product-management.ts` (S1B-1) | `ModerationStatus`, `contentEditMode`, `HsnClassification`, `CategoryOption`, `ProductImage` (published or placeholder), `ProductVariant`, `StockSummary`, `ChangeRequest`, `ProductContent`, `OfferTerms`, `SellerProductListItem`, `SellerProductDetail`, `ProductListQuery`, `ProductListPage`, `ProductDraftInput`, `submissionIssues`, `duplicateVariantIssues`, `changedContentFields` | Existing `products`, `product_offers`, `product_variants`, `offer_variant_stock`, `product_images`, `product_tax_classifications`, `categories`; **proposed** moderation columns, change requests and SKU (Proposal 027) |
| `rpc/seller-products.ts` (S1B-1) | `SellerProductRpc`: typed Zod `params` and `returns` for each **proposed** catalog RPC | **Proposed** Proposal 027 |
| `rpc/catalog.ts` | `SELLER_RPC_CATALOG`: every RPC name the seller portal refers to, with its stage | See below |

## Deployed versus proposed

Nothing the seller portal needs is deployed on hosted Supabase today.

| Stage | Meaning | Seller-relevant names |
|---|---|---|
| `hosted_dev` | Applied to the hosted development project (migrations 001–006, 008–010) | None. Catalog tables exist there, but no seller read or write path |
| `local_proposal_on_hold` | SQL written in `customer_app/supabase/proposals/011–023` and verified locally. Packaged in `orders_stage3_v1`, **on hold** until hosted PostgREST is 16.x | `order_details`, `order_seller_advance_status`, `order_confirm`, `order_pack`, `order_ready_for_delivery`, `order_cancel_by_seller`, `order_cancellation_review`, `order_acknowledge_handover`, `order_dispatch_create_wave` |
| `proposed_s0` | Named in the S0 report (Proposals 024–030). **No SQL exists**; names and shapes may change | `seller_context`, `seller_application_*`, `seller_staff_list`, `seller_store_get`, `seller_products_list`, `seller_product_get`, `seller_product_create_draft`, `seller_product_update_draft`, `seller_variant_upsert`, `seller_variant_remove`, `seller_product_submit`, `seller_product_change_request_create`, `seller_product_change_request_cancel`, `seller_offer_set_price`, `seller_offer_set_active`, `seller_media_register_upload`, `seller_categories_list`, `seller_inventory_list`, `seller_inventory_history_list`, `seller_stock_set`, `seller_stock_adjust`, `seller_orders_list`, `seller_dashboard_summary` |

Columns and tables proposed for the catalog (none exist): `products.owner_store_id`, `products.moderation_status`, `products.moderation_note`, `products.reviewed_by`, `products.reviewed_at`, a seller SKU (no SKU column exists anywhere in MYOON SQL today), `product_change_requests`, `inventory_adjustments`, and a pending offer price held for MYOON review (S1B-2: `PendingPriceChange`; storage not designed yet).

Inventory rules the proposed RPCs must enforce (S1B-2, after the acceptance review): the effective price and a pending price are separate, and only a MYOON reviewer decision publishes a pending price; which changes need review is an open business decision and no threshold is part of this package; listing needs an approved product in an approved store; a signed stock adjustment is refused while stock is null; a one-option product is addressed only by `variantlessVariantId(productId)`; request ids are scoped to the calling user; ledger entries take the actor from `auth.uid()` and record the request id.

Tables that exist only in local proposals: `store_staff`, `admin_users`, `orders`, `order_items`, `order_status_events`, `order_payments`, `order_cancellation_requests`. Tables that exist nowhere yet: `seller_applications`, `store_staff_invitations`, `store_status_events`, `product_change_requests`, `inventory_adjustments`, `admin_audit_log`.

## Rules

- `roleHasCapabilityHint` decides what the UI renders. It is **not** authorisation. Every server call must re-check membership, role and store status (S0 §8.1).
- Money stays in integer paise. Never convert to rupees for arithmetic.
- Unknown SQLSTATEs map to `unknown` and are not retried.
- When a proposed RPC is written in SQL, move it to `local_proposal_on_hold` in `rpc/catalog.ts` and add a contract test that parses a recorded response with the Zod schema (S0 §9.6).

## Seller orders (S1B-3)

- `domain/seller-orders.ts`: order queue and detail read models, status events, cancellation requests, delivery and handover state, server-computed actions, and camelCase action results.
- `rpc/seller-orders.ts` holds three things:
  - The exact parameters and JSON results of the LOCAL Orders proposals: `order_confirm`, `order_pack`, `order_ready_for_delivery`, `order_seller_advance_status`, `order_cancel_by_seller`, `order_cancellation_review` and `order_acknowledge_handover`. They are on hold and not hosted. Mappers convert the results to the domain types.
  - The PROPOSED read RPCs `seller_orders_list` and `seller_order_details`. No SQL exists for them.
  - Typed error mapping from `MYOON_BUSINESS:<CODE>` details.
- Only `order_acknowledge_handover` takes a request id. The SQL does not emit the error codes marked `proposed` in `ORDER_ERROR_CODES` today.
- Seller views carry no recipient name, phone or street address. See `docs/MYOON_SELLER_S1B3_ORDERS_DESIGN.md`.

## Store management (S1B-4A)

- `domain/store-management.ts`: full store profile, weekly opening/closing hours (`store_hours`), date-specific exception closures and special hours (`store_hour_exceptions`), delivery policy summary (`store_delivery_policies`, `store_serviceable_pincodes`), and tax profile summary (`store_tax_profiles`).
- `rpc/seller-store.ts`: typed Zod `params` and `returns` for `seller_store_get`, `seller_store_profile_update`, `seller_store_hours_replace`, `seller_store_hour_exception_set`, and `seller_store_hour_exception_delete` (Proposal 026, proposed).
- Physical address modification clears `location_verified` and generates a simulated pending review. Sellers cannot self-verify stores or GSTINs.

## Seller applications (S1B-4B-2)

- `domain/seller-application.ts` and `rpc/seller-application.ts` hold the PROPOSED Proposal 025 application model and RPCs: `seller_application_get`, `_save`, `_submit` and `_withdraw`. No SQL exists for them.
- Field limits and value sets come from deployed SQL: `stores` (name, category label, fashion groups, address, description) and `store_tax_profiles` (legal name, trade name, GSTIN pattern, state code, taxpayer type).
- The content schema is strict, so an applicant cannot set status, verification, reviewer or store fields.
- `applicationContentIssues(content, 'draft' | 'submit')` is the single completeness rule, used by both the portal and the fixture server.
- Application statuses are separate from store statuses. See `docs/MYOON_SELLER_S1B4B2_ONBOARDING_DESIGN.md`.

## Commands

```bash
npm run typecheck --workspace @myoon/contracts
npm run test --workspace @myoon/contracts
```

