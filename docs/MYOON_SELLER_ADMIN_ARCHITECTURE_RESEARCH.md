# MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH

**Stage S0 — open-source reverse engineering and architecture plan for `seller_portal` and `admin_panel`**
Prepared 12 November 2026 by Claude. Read-only research: no repository was cloned or forked, no third-party code was copied, no React project was initialised, and nothing in `customer_app`, `seller_portal`, `admin_panel`, the migrations or hosted Supabase was changed. The only file written is this report.

## How to read this report

| Label | Meaning |
|---|---|
| **Verified (source)** | I read the cited file through the public GitHub API, or the cited MYOON file on disk, in this session. |
| **Verified (MYOON doc)** | Stated in an existing MYOON report; I did not re-run the underlying check. |
| **Unverified** | Not confirmed in this session. Treat as a lead, not a fact. |

Reference-project claims describe the default branch as it stood on 12 November 2026. Star counts and release tags come from the GitHub API on that date.

## Headline findings

1. **MYOON's backend is already stricter than most references on the points that matter**: every write goes through an RPC, private schemas hold the `SECURITY DEFINER` engines, `search_path` is pinned to empty, money is integer paise, and stock is decremented under row locks. The new work should extend that pattern and should not introduce direct table writes from the browser.
2. **The largest gap is product ownership.** `public.products` has no owner and no moderation state, and the migrations say catalog writes "stay with the service role". A seller cannot safely create a product until that is designed (section 7).
3. **Seller and admin role tables are locked inside the Orders bundle.** `store_staff` and `admin_users` are created by Proposal 011, and the `orders_stage3_v1` deployment guard aborts if either table already exists. Hosted seller and admin backends therefore cannot go live before the Orders bundle, which is on HOLD until hosted PostgREST is 16.x. UI and local-database work are not blocked.
4. **Roles exist but are not enforced.** `store_staff.role` (owner / manager / staff) and `admin_users.role` (super_admin / support_admin) are stored, but `is_store_staff()` and `is_admin()` ignore the role. Any staff member can do anything an owner can; any admin can do anything a super admin can.
5. **There is no admin audit log, no seller order list RPC, no seller onboarding, no staff management, no media upload path and no dashboard statistics.** These are the new proposals (section 7).
6. **Store staff can read customer phone numbers and addresses for every order the store has ever received**, directly from `public.orders`, with no time limit. This should be narrowed before real data is connected (section 8).

---

## 1. Verified reference projects

Six projects were selected for architectural relevance. Framework match with MYOON was not a criterion.

| # | Project | Repository | Licence | Latest release | Last push | Stars | Security policy | Why it is here |
|---|---|---|---|---|---|---|---|---|
| 1 | **Mercur** (marketplace layer on Medusa) | [mercurjs/mercur](https://github.com/mercurjs/mercur) | MIT | v2.4.1 (4 Nov 2026) | 10 Nov 2026 | 1,895 | [SECURITY.md](https://github.com/mercurjs/mercur/blob/main/SECURITY.md) | Closest match: sellers, members, invites, per-seller offers on shared products, product change requests, vendor and admin API surfaces |
| 2 | **Medusa** | [medusajs/medusa](https://github.com/medusajs/medusa) | MIT, with separately licensed enterprise materials | v2.22.6 (9 Nov 2026) | 11 Nov 2026 | 37,195 | [SECURITY.md](https://github.com/medusajs/medusa/blob/develop/SECURITY.md) | Inventory levels and reservations, actor-typed authentication, RBAC module |
| 3 | **Vendure** | [vendurehq/vendure](https://github.com/vendurehq/vendure) | GPLv3 or commercial | v3.8.1 (23 Oct 2026) | 11 Nov 2026 | 8,582 | [SECURITY.md](https://github.com/vendurehq/vendure/blob/master/SECURITY.md) | Channel-per-seller isolation, role-to-channel binding, server-side permission guard, locked stock ledger, order state machine |
| 4 | **Saleor** | [saleor/saleor](https://github.com/saleor/saleor) | BSD-3-Clause | 3.23.48 (10 Nov 2026) | 10 Nov 2026 | 23,555 | [SECURITY.md](https://github.com/saleor/saleor/blob/main/SECURITY.md) | Stock / allocation / reservation model with row locks, permission enums, order event log, content-sniffing upload validation |
| 5 | **Spree** | [spree/spree](https://github.com/spree/spree) | BSD-3-Clause | v6.0.3 (5 Nov 2026) | 12 Nov 2026 | 15,831 | [.github/SECURITY.md](https://github.com/spree/spree/blob/main/.github/SECURITY.md) | Roles scoped to a resource (store or seller), invitation lifecycle with token rotation |
| 6 | **Basejump** | [usebasejump/basejump](https://github.com/usebasejump/basejump) | MIT | v2.0.3 (14 Jan 2024) | 6 Aug 2026 | 939 | none found | The only Supabase-native reference: membership tables, RLS helper functions, invitation RPCs, pgTAP database tests |

Maturity notes:

- **Mercur, Medusa, Vendure, Saleor and Spree** are actively maintained with releases in the last three weeks. Mercur is the youngest (its seller module's first migration is dated March 2026) and depends on Medusa v2 internals.
- **Vendure's multi-vendor code is an example plugin** under `packages/dev-server/example-plugins/multivendor-plugin`, not a production feature. It hard-codes a shipping rate and generates a fake connected-account id with `Math.random()` ([mv.service.ts](https://github.com/vendurehq/vendure/blob/master/packages/dev-server/example-plugins/multivendor-plugin/service/mv.service.ts)). Use it for the isolation idea only.
- **Vendure is GPLv3.** MYOON copies no code from any reference, so the licence has no effect, but it is a further reason not to borrow snippets.
- **Saleor has no native multi-vendor model.** It is included for inventory, permissions and audit patterns.
- **Spree:** no `vendor` model exists in the open-source core tree I listed. Its role and invitation models mention sellers in comments. Whether open-source Spree 6 ships a full marketplace is **unverified**.
- **Basejump** is low-activity (no release since January 2024). It is a pattern reference, not a dependency candidate.
- Considered and not used: Bagisto (multi-vendor is a paid extension), Open Food Network (AGPL, domain-specific), Sharetribe and Reaction Commerce (deprecated or archived, unverified in this session).

---

## 2. Architecture comparisons

### 2.1 How each reference isolates one seller from another

| Project | Tenancy mechanism | Where it is enforced | Assessment |
|---|---|---|---|
| Mercur | `Seller`, `Member` and a `SellerMember` join row with `role_id` and `is_owner`. The request names a seller in an `x-seller-id` header; middleware looks up the membership row for the authenticated member on every request and rejects if absent or if the seller is suspended or terminated | Server middleware ([ensure-seller-middleware.ts](https://github.com/mercurjs/mercur/blob/main/packages/core/src/api/utils/ensure-seller-middleware.ts)), then list filters injected server-side ([filter-by-seller-id.ts](https://github.com/mercurjs/mercur/blob/main/packages/core/src/api/utils/filter-by-seller-id.ts)), then a per-record ownership check on detail routes ([vendor/orders/[id]/route.ts](https://github.com/mercurjs/mercur/blob/main/packages/core/src/api/vendor/orders/%5Bid%5D/route.ts)) | **Strong.** The client-supplied seller id is only a selector; it is never trusted. The membership read is deliberately uncached so a removed member loses access on the next request |
| Vendure | Each seller gets a `Channel`. Products, stock locations and shipping methods are assigned to channels. A `Role` holds a permission list and a set of channels | Server guard ([auth-guard.ts](https://github.com/vendurehq/vendure/blob/master/packages/core/src/api/middleware/auth-guard.ts)) reads the permissions declared on each resolver and throws `ForbiddenError` | **Strong**, but heavy: a channel per seller duplicates configuration |
| Saleor | Channels plus permission groups with `restricted_access_to_channels` ([account/models.py](https://github.com/saleor/saleor/blob/main/saleor/account/models.py)) | Server-side permission checks on GraphQL mutations | **Not seller-grained.** Permissions such as `MANAGE_PRODUCTS` are global ([permission/enums.py](https://github.com/saleor/saleor/blob/main/saleor/permission/enums.py)). Unsuitable as a marketplace model without custom work |
| Spree | `Role` belongs to a polymorphic resource (store or seller); `RoleUser` joins a user to a role ([role_user.rb](https://github.com/spree/spree/blob/main/spree/core/app/models/spree/role_user.rb)) | Server-side ability classes | Sound model. Enforcement detail **unverified** |
| Basejump | `accounts` and `account_user` with an `account_role` enum | Postgres RLS using a `SECURITY DEFINER` helper `has_role_on_account()` ([basejump-accounts.sql](https://github.com/usebasejump/basejump/blob/main/supabase/migrations/20240414161947_basejump-accounts.sql)) | **Right shape for Supabase**, with weaknesses listed in 3.3 |
| **MYOON today** | `store_staff (user_id, store_id, role, is_active)` | RLS helper `orders_private.is_store_staff(store_id)` and checks inside `SECURITY DEFINER` RPCs after locking the row | **Strong mechanism, incomplete coverage**: role ignored, store status ignored, only Orders use it |

**Lesson for MYOON:** keep the Basejump/MYOON shape (membership table plus definer helper), and add Mercur's three layers: resolve membership on every call, inject the store filter server-side, and re-check ownership on every single-record operation.

### 2.2 Authentication and actor separation

| Project | Approach | Take-away |
|---|---|---|
| Medusa / Mercur | Authentication middleware is parameterised by actor type and can require MFA with a maximum age ([authenticate-middleware.ts](https://github.com/medusajs/medusa/blob/develop/packages/core/framework/src/http/middlewares/authenticate-middleware.ts)). Admin and vendor are separate route trees with separate middleware stacks | One identity system, but each surface declares which actor types it accepts |
| Vendure | Separate Admin API and Shop API endpoints; administrators and customers are different entities | Admin surface is physically separate from the shopper surface |
| Saleor | One `User` table with an `is_staff` flag | Simple, but a single flag is a weak boundary |
| **MYOON** | One Supabase Auth user pool. Customer, staff, rider and admin status are rows in separate tables keyed by `auth.users.id` | Keep. Never derive privilege from `user_metadata` (user-editable). Resolve it from tables inside RPCs |

### 2.3 Permissions

| Project | Model | Weakness seen |
|---|---|---|
| Mercur | Named seller roles (administration, inventory, orders, accounting, support) in [seller/common.ts](https://github.com/mercurjs/mercur/blob/main/packages/types/src/seller/common.ts); routes declare `requirePermission(key, right)` | **Fails open.** When the permissions module is not enabled the middleware grants every permission and sets `permissions_enforced = false` ([permissions-middleware.ts](https://github.com/mercurjs/mercur/blob/main/packages/core/src/api/utils/permissions-middleware.ts)). MYOON must fail closed |
| Medusa | RBAC module with policy (`resource`, `operation`), role, role-policy and role-assignment tables ([rbac models](https://github.com/medusajs/medusa/tree/develop/packages/modules/rbac/src/models)) | How widely core routes enforce it is **unverified** |
| Vendure | Flat permission list stored on the role | Coarse but always enforced by the guard |
| **MYOON** | Role column only | Not enforced (finding 4) |

A full policy engine is not needed for V1. A fixed role-to-capability matrix compiled into SQL helpers is enough, and is easier to test exhaustively.

### 2.4 Product model in a marketplace

| Project | Model |
|---|---|
| Mercur | Shared product and variant records; each seller sells through an **`Offer`** row (`seller_id`, `variant_id`, `product_id`, SKU, inventory flags) with a unique `(seller_id, sku)` index ([offer.ts](https://github.com/mercurjs/mercur/blob/main/packages/core/src/modules/offer/models/offer.ts)). Because prices hang off a shared variant, the vendor API must block field paths that would expose other sellers' prices ([restrict-vendor-fields.ts](https://github.com/mercurjs/mercur/blob/main/packages/core/src/api/utils/restrict-vendor-fields.ts)) |
| Vendure | Product assigned to the seller's channel; per-channel price |
| **MYOON** | Shared `products` and `product_variants`; per-store `product_offers` (price, `is_active`, stock) and `offer_variant_stock`. This is the same idea as Mercur's offers and already exists |

MYOON's structure is the right one. What it lacks is ownership of the shared product row and a moderation step.

### 2.5 Product moderation

Mercur models edits to live products as a **change request**: a `ProductChange` with status, `created_by`, confirm / decline / cancel actors and timestamps, a decline reason, internal and external notes, plus ordered `ProductChangeAction` rows holding the proposed changes and an `applied` flag ([product-change.ts](https://github.com/mercurjs/mercur/blob/main/packages/core/src/modules/product-edit/models/product-change.ts), [product-change-action.ts](https://github.com/mercurjs/mercur/blob/main/packages/core/src/modules/product-edit/models/product-change-action.ts)). The live product is untouched until an admin confirms. This is the pattern MYOON should adopt for customer-visible fields. None of the other references has an equivalent.

### 2.6 Seller lifecycle

Mercur's seller status is `pending_approval → open`, with `suspended` and `terminated`, and separate admin endpoints for approve, suspend, unsuspend, terminate and unterminate, each backed by a validation step ([admin/sellers routes](https://github.com/mercurjs/mercur/tree/main/packages/core/src/api/admin/sellers/%5Bid%5D), [seller workflows](https://github.com/mercurjs/mercur/tree/main/packages/core/src/workflows/seller/workflows)). It also stores `status_reason`, `approved_at`, `rejected_at`, and a temporary closure window (`closed_from`, `closed_to`, `closure_note`) on the seller ([seller.ts](https://github.com/mercurjs/mercur/blob/main/packages/core/src/modules/seller/models/seller.ts)). A suspended seller can still read its own profile so the portal can show the notice.

MYOON's `stores.status` (`draft`, `pending`, `approved`, `suspended`) already covers the same states. It has no reason, actor or timestamp for the transition.

### 2.7 Invitations

| Project | Token handling |
|---|---|
| Mercur | Stores `token_hash`, `expires_at`, `accepted`, `role_id`; unique pending invite per `(email, seller)` ([member-invite.ts](https://github.com/mercurjs/mercur/blob/main/packages/core/src/modules/seller/models/member-invite.ts)). **Good** |
| Spree | Secure token, expiry (two weeks by default), and the token is regenerated when the invite is resent so a leaked earlier link stops working ([invitation.rb](https://github.com/spree/spree/blob/main/spree/core/app/models/spree/invitation.rb)). **Good** |
| Basejump | Token stored in plaintext in the table, 24-hour validity ([basejump-invitations.sql](https://github.com/usebasejump/basejump/blob/main/supabase/migrations/20240414162100_basejump-invitations.sql)). **Weak**: a database read leak is an account-takeover path |

### 2.8 Order fulfilment

| Project | Model |
|---|---|
| Vendure | Explicit state machine with an allowed-transition table ([default-order-process.ts](https://github.com/vendurehq/vendure/blob/master/packages/core/src/config/order/default-order-process.ts)) |
| Saleor | Order status plus a rich `OrderEvents` audit vocabulary ([order/__init__.py](https://github.com/saleor/saleor/blob/main/saleor/order/__init__.py)) |
| Mercur | Vendor routes for fulfilments, shipments, mark-as-delivered and cancel, each behind `requirePermission("orders", …)` ([vendor/orders/middlewares.ts](https://github.com/mercurjs/mercur/blob/main/packages/core/src/api/vendor/orders/middlewares.ts)) |
| **MYOON** | Server-validated `placed → confirmed → packing → ready_for_delivery`, row lock, idempotent retry, append-only `order_status_events`, two-party handover, tamper triggers (Proposals 011, 014, 018, 020) |

MYOON's fulfilment design is at least as rigorous as the references. Nothing needs redesigning; the seller portal only needs read RPCs on top.

---

## 3. Database design analysis

### 3.1 Inventory and concurrency

| Project | Stock representation | Concurrency control | Verdict |
|---|---|---|---|
| Medusa | `InventoryLevel` per item and location with `stocked_quantity`, `reserved_quantity`, `incoming_quantity`; `ReservationItem` rows tied to a line item ([inventory-level.ts](https://github.com/medusajs/medusa/blob/develop/packages/modules/inventory/src/models/inventory-level.ts), [reservation-item.ts](https://github.com/medusajs/medusa/blob/develop/packages/modules/inventory/src/models/reservation-item.ts)) | The reservation step resolves a dedicated locking module ([reserve-inventory.ts](https://github.com/medusajs/medusa/blob/develop/packages/core/core-flows/src/cart/steps/reserve-inventory.ts)) | Sound. Lock scope and ordering **unverified** |
| Vendure | `StockLevel` with `stockOnHand` and `stockAllocated`, unique per variant and location ([stock-level.entity.ts](https://github.com/vendurehq/vendure/blob/master/packages/core/src/entity/stock-level/stock-level.entity.ts)) | An admin enters an absolute stock figure, but it is applied as a delta against a value read under a write lock inside a transaction, with all variants locked up front in a shared order ([stock-movement.service.ts](https://github.com/vendurehq/vendure/blob/master/packages/core/src/service/services/stock-movement.service.ts)). Every change writes a ledger row | **Best reference for seller stock edits** |
| Saleor | `Stock.quantity` plus `Allocation` rows, plus `Reservation` rows with `reserved_until` ([warehouse/models.py](https://github.com/saleor/saleor/blob/main/saleor/warehouse/models.py)) | `select_for_update` inside atomic transactions for allocate, deallocate, increase and decrease ([warehouse/management.py](https://github.com/saleor/saleor/blob/main/saleor/warehouse/management.py)) | Sound |
| Spree | `stock_item`, `stock_movement` | **Unverified** (the file did not yield to inspection in this session) |
| **MYOON** | `product_offers.stock_quantity` (variantless), `offer_variant_stock.stock_quantity`, a derived `in_stock` flag, and `orders_private.stock_reservations` with a 12-minute TTL (Proposal 021) | Order creation locks quote, cart, then offer and variant rows `FOR UPDATE` in `(offer_id, variant_id)` order, and decrements with a `stock_quantity >= quantity` guard (Proposal 021, `create_cod_order`) | Sound for sales. **No seller-side write path and no adjustment ledger** |

Rules MYOON's seller stock RPCs must follow, drawn from the above:

- Take the same row locks in the same order as `create_cod_order` (offer row, then variant row; multiple rows sorted by `offer_id, variant_id`). A different order will produce the 40P01 deadlocks Proposal 020 already had to remove.
- Accept an absolute target only with the value the seller last saw (compare-and-set), or accept a signed delta. Never blind-overwrite: an order placed between the seller's read and write would be silently erased.
- Refuse to set stock below the quantity held by live reservations.
- Maintain `in_stock` in the same statement as `stock_quantity`.
- Write one append-only ledger row per change.

### 3.2 Keys, ownership and audit across the references

| Concern | Strong pattern seen | Weak pattern seen |
|---|---|---|
| Membership uniqueness | Mercur: unique `(seller_id, member_id)`; MYOON: unique `(user_id, store_id)` | — |
| Exactly one owner | Mercur validates in workflow steps (`check-seller-has-owner`, `validate-not-owner`) | Application-level only; a partial unique index is stronger |
| Soft delete | Mercur and Medusa use `deleted_at` with partial unique indexes | Adds a filter to every query; MYOON's `is_active` plus immutable history is simpler |
| Audit trail | Vendure `HistoryEntry` linked to the administrator ([history-entry.entity.ts](https://github.com/vendurehq/vendure/blob/master/packages/core/src/entity/history-entry/history-entry.entity.ts)); Saleor order events; Mercur product-change actor fields | No reference showed a **tamper-proof** admin audit log. MYOON's trigger-enforced append-only tables are stronger than all of them |

### 3.3 RLS: what Basejump gets right and wrong

Basejump is the only reference that uses Postgres RLS, so it is examined closely. Enabling RLS did not make it secure by itself; these are the specifics.

**Right:**

- Membership checks live in a `SECURITY DEFINER` helper, which avoids recursive policy evaluation on the membership table.
- Mutations that need cross-row validation (role changes, member removal, invitation acceptance) are RPCs, not table writes.
- The database has its own test suite covering roles, invitations and member removal ([supabase/tests/database](https://github.com/usebasejump/basejump/tree/main/supabase/tests/database)).

**Weak:**

- Definer functions set `search_path = public` rather than empty. Any object a lower-privileged role can create in `public` can shadow an unqualified name. MYOON's `set search_path = ''` with fully qualified names is the safer form.
- Invitation tokens are stored in plaintext.
- "Team accounts can be created by any user" is a policy. For a marketplace, store creation must be an approval workflow, never an insert policy.
- `accounts` allows direct `UPDATE` by owners through a policy. Column-level control then depends on triggers. MYOON's RPC-only writes avoid this class of mistake.

### 3.4 Storage and uploads

| Project | Validation | Verdict |
|---|---|---|
| Saleor | Detects MIME type from the file's first bytes with libmagic, checks it against an allow-list, checks that the extension matches the detected type, and opens images with Pillow ([validators/file.py](https://github.com/saleor/saleor/blob/main/saleor/graphql/core/validators/file.py)) | **Strong** |
| Mercur | Allow-list of image MIME types matched against the file extension, both taken from the client's multipart headers; files stored with `access: "public"` ([uploads/middlewares.ts](https://github.com/mercurjs/mercur/blob/main/packages/core/src/api/vendor/uploads/middlewares.ts), [uploads/route.ts](https://github.com/mercurjs/mercur/blob/main/packages/core/src/api/vendor/uploads/route.ts)). No content inspection appears in those two files; whether the file provider adds any is **unverified** | **Weaker**: a renamed non-image passes. SVG is correctly excluded |

None of the references uses Supabase Storage, so bucket policies are designed from first principles in section 8.4.

---

## 4. Seller Dashboard feature blueprint

For each feature: what the references do, what MYOON has, and what the seller portal needs. "Existing RPC" means it is written in a proposal, not that it is deployed (see section 6).

| # | Feature | Reference practice | MYOON today | Seller portal needs |
|---|---|---|---|---|
| 1 | Registration and onboarding | Mercur: `create-seller-account` creates seller plus owner member in `pending_approval`; professional details (corporate name, registration number, tax id), address and payment details are separate records | Supabase Auth only. No application concept | New `seller_applications` table and submit / status RPCs. Applicant supplies store name, address, map pin, legal name, GSTIN, contact. No store row exists until approval |
| 2 | Store creation and ownership | Mercur creates the seller at registration; Vendure's example creates seller, channel, role and admin together under a super-admin context | `stores` has status but no owner link except through `store_staff` | Admin approval RPC creates the `stores` row (status `pending`), the owner `store_staff` row and an unverified `store_tax_profiles` row in one transaction |
| 3 | Owner and staff permissions | Mercur: five named roles, `is_owner` flag, invites with hashed token | `store_staff.role` exists, unenforced; no invite or management RPC; a staff member can read only their own row | Capability matrix (section 8.2), staff list / invite / accept / change-role / remove RPCs, single-owner constraint |
| 4 | Product creation and updates | Mercur: vendor creates; edits to live products become change requests | No write path. No owner on `products` | Draft → submit → admin review flow; change requests for customer-visible fields on approved products |
| 5 | Variants and inventory | Vendure: locked delta updates and ledger. Saleor: allocations and reservations | Tables exist; sales path locks correctly; reservations in Proposal 021 | Variant upsert RPC (draft products only, or via change request), stock set / adjust RPCs, price RPC, adjustment ledger |
| 6 | Image upload and storage | Saleor content sniffing | `product_images.url` must be `https://` and at most 2,048 characters. One public dev bucket holds fixtures. No upload path | Quarantine bucket, server-side verification and re-encode, publish to a public bucket (section 8.4) |
| 7 | Order receipt and acceptance | Mercur vendor order list filtered server-side | `order_confirm` exists. `order_details` already serves staff. **No seller order list RPC** (`orders_list` is customer-only) | `seller_orders_list` with status filter and keyset pagination; polling first, Realtime later |
| 8 | Packing, cancellation, handover | Vendure state machine | `order_pack`, `order_ready_for_delivery`, `order_cancel_by_seller`, `order_cancellation_review`, `order_acknowledge_handover`, `order_dispatch_create_wave` all exist with locking and idempotency | UI only, plus error mapping. No new SQL |
| 9 | Operating hours and availability | Mercur: closure window on the seller | `store_hours`, `store_hour_exceptions`, `store_open_state()` exist, read-only | Hours and exception RPCs. A temporary closure is an exception row, so no new column is needed |
| 10 | Dashboard statistics | Mercur has dedicated statistics repositories and routes for sellers and offers | None | One `seller_dashboard_summary` RPC returning counts and totals for a bounded date range, computed server-side |
| 11 | Error handling and notifications | — | RPCs return typed JSON status codes and SQLSTATEs with a documented HTTP mapping; a notification outbox exists but targets riders | Shared error mapper (section 9.5). New-order alert by polling; sound and browser notification are client-side |
| 12 | Mobile-responsive design | Mercur and Medusa dashboards are responsive web apps | Not applicable | Boutique staff will use phones at the counter. Order queue and stock edit must work at 360 px width with large touch targets; tables collapse to cards |

How the references talk to their backends: Mercur, Medusa and Spree use REST with per-route middleware; Vendure and Saleor use GraphQL with per-resolver permission metadata. In every case the browser holds only a user session and the server decides scope. MYOON's equivalent is the browser calling `public.*` RPC wrappers over PostgREST with the user's JWT.

---

## 5. Admin Dashboard feature blueprint

| # | Feature | Reference practice | MYOON today | Admin panel needs |
|---|---|---|---|---|
| 1 | Authentication and authorisation | Medusa: separate actor type, optional MFA with maximum age. Vendure: separate Admin API | `admin_users` table with **no client grant**; `is_admin()` definer helper | Separate origin, MFA required and checked server-side, an `admin_context` RPC, role-aware helper |
| 2 | Seller application approval | Mercur `approve` endpoint with a validation step | None | List / detail / approve / reject / request-changes RPCs with mandatory reason |
| 3 | Store verification and suspension | Mercur suspend / unsuspend / terminate with reasons | `stores.status`, `is_verified`, `location_verified`; `store_tax_profiles.verification_status`. No write path | Status-change RPC, GSTIN and location verification RPCs, each audited |
| 4 | Product moderation | Mercur product-change confirm / decline with internal and external notes | None | Review queue, approve / reject with seller-visible reason, HSN classification verification, emergency takedown |
| 5 | Order oversight | Mercur admin order groups | Admin passes every Orders RLS policy and `order_details`; admins may advance status and review cancellations; dispatch-escalation and notification-failure RPCs exist | `admin_orders_list` with filters and keyset pagination. Detail reuses `order_details` |
| 6 | Seller and customer support | Saleor `CustomerNote`, `IMPERSONATE_USER` permission | None | Read-only lookup RPCs and internal notes. **No impersonation in V1** |
| 7 | Role and permission management | Medusa RBAC tables; Vendure roles | Two roles stored, unenforced, no management path | Super-admin-only grant / revoke RPCs; guard against removing the last super admin |
| 8 | Audit logs | Vendure history entries; Saleor events | Order events and payment audit are append-only. **No log of admin actions** | Append-only `admin_audit_log`, written inside the same transaction as every admin mutation |
| 9 | Operational reports | Mercur statistics routes | None | Server-computed summaries: pending applications, moderation backlog, orders by status, stuck orders, escalations |
| 10 | Action safeguards | Mercur validation steps before state changes | Idempotency keys and row locks on Orders RPCs | Mandatory reason, request id, typed confirmation in the UI for destructive actions, fresh-MFA requirement for the most sensitive ones |

**Is authorisation server-side in the references?** Yes in all five commerce projects: Mercur and Medusa in route middleware, Vendure in a resolver guard, Saleor in mutation permission checks, Spree in ability classes (Spree **unverified** in detail). The one fail-open path found is Mercur's permission resolver when its module is disabled (section 2.3). In MYOON the admin panel must contain no authorisation logic that matters: hiding a button is a courtesy, the RPC is the control.

---

## 6. MYOON existing-schema mapping

Sources: `customer_app/supabase/migrations/*`, `customer_app/supabase/proposals/011`–`023`, `customer_app/supabase/deployments/orders_stage3_v1`, and the reports under `customer_app/docs`.

### 6.1 Deployment state

| Layer | State | Evidence |
|---|---|---|
| Migrations 001–006, 008–010 (profiles, catalog, hours fix, search, product details, cart, addresses, checkout quotes) | Applied to hosted `wearnow-customer-dev` | Verified (MYOON doc): nine migrations match the repository |
| Proposal 007 (review helpful votes) | Not hosted | Verified (MYOON doc) |
| Proposals 011–020 (Orders, fulfilment, dispatch, handover, COD, hardening) | Local only. Packaged as `orders_stage3_v1`. **HOLD** | Hosted PostgREST is 14.18; owner decision of 10 November 2026 is to wait for 16.x. Re-checked 12 November: still 14.18 |
| Proposals 021–022 (online payments, Cashfree hardening) | Local only | Not in the bundle |
| Proposal 023 (customer-only order details) | Local only, not applied | Verified (source) |
| Storage | One public bucket, `dev-fixture-images`, used for fixtures | Verified (MYOON doc). No storage policies exist in any migration or proposal |

### 6.2 What exists, by area

| Area | Objects | Notes relevant to seller and admin work |
|---|---|---|
| Authentication | Supabase Auth; `public.profiles (id → auth.users, display_name)` created by trigger; select own, update `display_name` only | Every auth user gets a profile. Sellers and admins are ordinary auth users with extra rows elsewhere |
| Stores | `stores` (text slug id, name, logo, cover, address, description, PostGIS `location`, `location_verified`, `time_zone`, `status`, `is_verified`, `is_demo`) | Public read only when `status = 'approved'`. No transition metadata |
| Hours | `store_hours`, `store_hour_exceptions`, `store_open_state()` | Read-only. I found no call to `store_open_state` in the quote or order-creation SQL, so a closed store appears able to receive orders. **Unverified** beyond a text search; needs an owner decision either way |
| Products | `products` (text slug id, name, brand, category, `is_active`, `is_featured`, description, attributes), `product_images`, `product_variants`, `product_size_guides` | Public read when `is_active`. **No owner, no moderation status** |
| Offers and stock | `product_offers` (unique `(product_id, store_id)`, price, original price, `in_stock`, `is_active`; `stock_quantity` added by 011), `offer_variant_stock` (per offer and variant: stock, optional price override) | Public read. `anon` can read exact stock quantities |
| Cart and checkout | `customer_carts`, `cart_lines`, `checkout_quotes`, `checkout_quote_lines`; RPC-only writes; dependency-revision triggers on stores, products, offers, variants, stock, delivery and tax tables | Any seller change to price, stock or product data already invalidates open quotes through these triggers. Seller RPCs get this for free |
| Delivery configuration | `store_delivery_policies` (versioned, one current), `store_delivery_zones`, `store_serviceable_pincodes` | No client grants. Seller cannot read or change them |
| GST | `store_tax_profiles` (legal name, GSTIN, state code, taxpayer type, tax model, `verification_status`), `hsn_rate_rules`, `product_tax_classifications` (HSN per product or variant, `verification_status`); server-side tax calculation | No client grants. `order_items.hsn_code` is `not null`, so a product without a verified HSN classification cannot be ordered |
| Orders | `orders`, `order_items`, `order_status_events`, `order_payments`, `order_cancellation_requests`; immutability triggers; `order_create_cod`, `orders_list`, `order_details`, `customer_order_details` (023), cancel RPCs | Staff and admins pass the read policies |
| Seller fulfilment | `order_seller_advance_status`, `order_confirm`, `order_pack`, `order_ready_for_delivery`, `order_cancel_by_seller`, `order_cancellation_review`, `order_acknowledge_handover`, `order_dispatch_create_wave` | Complete for V1 |
| Riders and dispatch | `delivery_partners`, `delivery_assignments`, `delivery_zones`, `delivery_dispatch_config`, `rider_presence`, `delivery_offers`, `delivery_admin_escalations`, handover and COD-completion private tables, rider RPCs | Out of scope for the two web apps except admin escalation handling |
| Roles | `store_staff (user_id, store_id, role ∈ owner/manager/staff, is_active)`; `admin_users (user_id, role ∈ super_admin/support_admin, is_active)`; helpers `is_store_staff`, `is_admin`, `is_delivery_partner` | Role columns unenforced. No management RPCs |
| Admin functions | `admin_list_dispatch_escalations`, `admin_resolve_dispatch_escalation`, `admin_list_notification_failures`, `admin_retry_notification`, `order_revoke_delivery` | The only admin surface today |
| Payments | `payment_attempts`, `payment_refunds`, private reservations, webhooks, settlements (10% commission), audit events | Seller payout view is a later phase |

### 6.3 Classification against the references

**Already implemented**

- Per-store offers on shared products (the Mercur offer model).
- Server-side price, tax and stock authority; integer money.
- Order state machine with locking, idempotency and append-only events.
- Stock decrement under ordered row locks; reservations with TTL.
- Membership table and definer helper for store scoping.
- Admin table hidden from clients.
- Automatic quote invalidation when catalog data changes.

**Needs improvement**

| Item | Why |
|---|---|
| Role enforcement | `is_store_staff` and `is_admin` ignore `role` |
| Store status in authorisation | Staff of a suspended store keep full fulfilment rights (seen in Proposal 014; the Proposal 020 rewrite was read only in part). Decide deliberately which actions a suspended store keeps |
| Customer data exposure to staff | `orders_read` plus the table grant lets any staff member select recipient name, phone and full address for all of the store's orders indefinitely |
| Public exact stock | `anon` can read `stock_quantity`. Competitors can track sales. Consider column-level grants that expose only `in_stock` |
| Private-function privileges | Fifteen `orders_private` helper and trigger functions keep default `PUBLIC EXECUTE` (reported in the Step 7J preflight). Deployment prerequisite, section 8.6 |
| Leftover overload | `orders_private.is_store_staff(uuid)` added in 017 although store ids are text. Harmless; remove in the hardening proposal |
| Staff visibility | `store_staff_read_own` lets a user see only their own row, so an owner cannot list their team |
| Admin role vocabulary | Two roles are too few for moderation, operations and finance separation, and the check constraint is inside the frozen bundle |

**Missing**

Product ownership and moderation; seller applications; store status history; staff invitations and management; seller catalog write RPCs; inventory adjustment ledger; media upload pipeline and bucket policies; seller order list; seller dashboard summary; seller access to hours, delivery and tax configuration; admin audit log; admin role management; admin list and report RPCs; support notes.

**Requires a new database proposal**

Everything under "Missing", plus the improvements above. Proposed numbering and content are in section 7.

**Blocked by existing deployment decisions**

| Blocker | Effect |
|---|---|
| Hosted PostgREST 14.18; Orders bundle on HOLD until 16.x | No Orders, `store_staff` or `admin_users` on hosted. Seller and admin proposals depend on those tables, so none can be deployed to hosted first |
| `orders_stage3_v1` guard rejects pre-existing `store_staff`, `admin_users`, `orders_private` and `product_offers.stock_quantity` | The role tables cannot be carved out and deployed early without building and re-verifying a new bundle. That is an owner decision; this report assumes the bundle stays as approved |
| Proposals 011–020 are byte-frozen inside the bundle | Every fix to them is a new additive proposal applied after the bundle |
| Cashfree and Place Order not activated | Seller portal order screens can be exercised only with fixtures or the local stack |
| Free plan, backups unverified | A logical backup is required before any hosted deployment |

**Not needed (for V1)**

- A channel per seller (Vendure) or a generic RBAC policy engine (Medusa).
- A second product, store, order or customer table. Sellers and admins are views over the existing ones.
- Multi-warehouse stock locations. One boutique is one location.
- Admin impersonation of customers or sellers.
- Seller-defined promotions, price lists and commission configuration.
- Soft-delete columns.

---

## 7. Missing tables and RPCs

Design rules, identical to the existing proposals: public wrapper `SECURITY INVOKER` → private `SECURITY DEFINER` engine with `set search_path = ''`; identity only from `auth.uid()`; lock before authorise before mutate; `p_request_id uuid` on every mutation; `revoke all … from public, anon, authenticated` then grant the minimum; no client `INSERT`, `UPDATE` or `DELETE` grants on any table.

All proposals below apply **after** `orders_stage3_v1` and Proposal 023. Numbers are suggestions.

### 7.1 Proposal 024 — Orders privilege hardening (prerequisite)

No new tables. Revoke `PUBLIC EXECUTE` on the fifteen `orders_private` helper and trigger functions; grant `authenticated` only the RLS helpers that policies call; drop the `is_store_staff(uuid)` overload; add a regression test that enumerates every function in every private schema and fails if `PUBLIC` or `anon` holds `EXECUTE`.

### 7.2 Proposal 025 — Seller roles and onboarding

| Object | Purpose |
|---|---|
| `seller_private` schema | Engines and helpers |
| `seller_private.store_capability(store_id text, capability text) → boolean` | Single source of truth for the matrix in 8.2. Checks active membership, role and store status. Fails closed on an unknown capability |
| Partial unique index on `store_staff (store_id) where role = 'owner' and is_active` | Exactly one active owner |
| `public.seller_applications` | `id uuid`, `applicant_user_id`, proposed store name, address, coordinates, legal name, GSTIN, contact phone, `status ∈ draft/submitted/changes_requested/approved/rejected/withdrawn`, reviewer id, decision reason, timestamps, resulting `store_id`. Unique live application per applicant. Select own only |
| `seller_private.store_staff_invitations` | `store_id`, email, role (never `owner`), **token hash**, `expires_at`, accepted / revoked timestamps, inviter. No client grant |
| `public.store_status_events` | Append-only: store, from, to, actor type, actor id, reason, timestamp. Tamper trigger. Staff of the store and admins may read |

RPCs: `seller_context()` (memberships, roles, store statuses, latest application); `seller_application_save`, `seller_application_submit`, `seller_application_withdraw`; `seller_staff_list`, `seller_staff_invite`, `seller_staff_invite_revoke`, `seller_staff_accept_invite(token)`, `seller_staff_set_role`, `seller_staff_remove`, `seller_ownership_transfer`.

### 7.3 Proposal 026 — Seller store configuration

Additive columns: none required. RPCs: `seller_store_get` (profile, hours, exceptions, current delivery policy, current tax profile with verification status); `seller_store_profile_update` (name, description, logo, cover; an address or coordinate change clears `location_verified` and raises an admin task); `seller_store_hours_replace`; `seller_store_hour_exception_set` / `_delete`; `seller_delivery_policy_propose` (creates a non-current revision for admin approval, because fees and coverage affect what customers pay); `seller_tax_profile_propose` (new unverified revision).

### 7.4 Proposal 027 — Product ownership, moderation and catalog writes

Additive columns on **existing** tables (no duplicate product table):

| Column | Meaning |
|---|---|
| `products.owner_store_id text references stores(id)` | Null for the platform-owned catalog that exists today. A seller may edit only products their store owns |
| `products.moderation_status text` | `draft`, `pending_review`, `approved`, `rejected`, `suspended`. Existing rows default to `approved` |
| `products.moderation_note text`, `products.reviewed_by`, `products.reviewed_at` | Seller-visible reason and reviewer |

New tables:

| Table | Purpose |
|---|---|
| `public.product_change_requests` | For edits to approved products: product, store, proposed changes as a validated JSON document, `status ∈ pending/approved/rejected/cancelled`, submitter, reviewer, reason, timestamps. One pending request per product |
| `public.inventory_adjustments` | Append-only ledger: offer, variant, delta, resulting quantity, reason code, actor, request id, timestamp. Tamper trigger |
| `seller_private.catalog_requests` | Idempotency records for catalog mutations |

Visibility rule (how seller products reach the Customer App) is in section 9.3. In short: `products.is_active` remains the customer-facing gate and is written **only** by moderation RPCs; `product_offers.is_active` is the seller's own on/off switch.

RPCs: `seller_products_list`, `seller_product_get`; `seller_product_create_draft` (server generates the slug id; creates product, the store's offer with `is_active = false`, and an unverified HSN classification); `seller_product_update_draft`; `seller_variant_upsert`, `seller_variant_remove` (drafts only); `seller_product_submit` (validates: at least one image, price, numeric stock, HSN code, category); `seller_product_change_request_create` / `_cancel`; `seller_offer_set_price` (bounded, `original > price` rule already enforced by constraint); `seller_offer_set_active`; `seller_stock_set(offer, variant, expected_quantity, new_quantity, request_id)`; `seller_stock_adjust(offer, variant, delta, reason, request_id)`.

Decision needed from the owner: whether price changes on approved products go live immediately (recommended, within a sanity bound such as ±70% per change, with the change logged) or need review.

### 7.5 Proposal 028 — Product media

Bucket definitions and `storage.objects` policies (section 8.4); `seller_private.media_uploads` (object path, store, product, declared type, byte size, state `uploaded/verified/rejected/published`, checksum); RPCs `seller_media_register_upload`, `seller_media_list`, `seller_media_reorder`, `seller_media_remove`; one Edge Function `media-verify` that runs with the service role on the server.

### 7.6 Proposal 029 — Seller order read models

`seller_orders_list(store_id, status_filter, cursor, limit)` with keyset pagination on `(placed_at, id)`, returning only what the queue needs; `seller_order_details(order_id)` returning items, status history, cancellation request and assignment state, with recipient phone and street address present only while the order is in an active state; `seller_dashboard_summary(store_id, from, to)`. With these in place, **revoke the direct `SELECT` path for staff** by removing the staff branch from the Orders table policies (section 8.3).

### 7.7 Proposal 030 — Admin foundation

| Object | Purpose |
|---|---|
| `admin_private` schema | Engines |
| `admin_private.require_admin(capability text)` | Raises unless the caller is an active admin whose role grants the capability **and** the JWT carries `aal2`. Fails closed |
| `public.admin_audit_log` | Append-only: id, actor user id, actor role at the time, action code, target type, target id, reason, before and after snapshots (JSON, with secrets and customer contact fields excluded), request id, timestamp. No client grant; read through RPC. Tamper trigger; no `TRUNCATE` privilege |
| Widen `admin_users.role` | Add `ops_admin`, `catalog_moderator`, `finance_viewer` by replacing the check constraint |
| `admin_private.support_notes` | Internal notes on a store, order or application |

RPCs: `admin_context`; `admin_seller_applications_list` / `_get` / `_decide`; `admin_stores_list` / `_get`; `admin_store_set_status` (approve, suspend, reinstate; reason mandatory); `admin_store_verify_location`; `admin_tax_profile_decide`; `admin_delivery_policy_decide`; `admin_products_review_queue`; `admin_product_decide`; `admin_product_change_request_decide`; `admin_tax_classification_decide`; `admin_product_takedown`; `admin_orders_list`; `admin_users_list`, `admin_user_grant`, `admin_user_revoke` (super admin only; cannot revoke self; cannot remove the last super admin); `admin_audit_log_list`; `admin_ops_summary`; `admin_support_note_add` / `_list`.

Every mutating admin RPC inserts its audit row in the same transaction as the change. An RPC that cannot write its audit row must fail.

---

## 8. RLS and security recommendations

### 8.1 Principles

1. **RPC-only writes.** No `INSERT`, `UPDATE` or `DELETE` grant to `authenticated` on any table. RLS is the second line of defence.
2. **Identity from the token, scope from the database.** RPCs never accept a user id. They accept a store id only as a selector and verify it against `store_staff`.
3. **Fail closed.** Unknown capability, missing role, missing MFA or unknown store status means refusal. This is the lesson from Mercur's fail-open resolver.
4. **No authorisation cache.** Resolve membership on every call, as Mercur does.
5. **Not-found for foreign ids.** A seller asking for another store's product or order receives the same response as for a non-existent id, so ids cannot be probed (Mercur's `ensureSellerIdParamMiddleware` does this).
6. **Browser keys.** Both apps ship only the project URL and the publishable (anon) key. The service-role key, the JWT secret, Cashfree secrets and the cron secret never enter either bundle, any `VITE_`-prefixed variable, or the repository.

### 8.2 Capability matrix (proposed)

| Capability | owner | manager | staff |
|---|---|---|---|
| View orders, advance status, acknowledge handover | ✓ | ✓ | ✓ |
| Cancel an order, review a cancellation request | ✓ | ✓ | — |
| Adjust stock | ✓ | ✓ | ✓ |
| Change price, activate or deactivate an offer | ✓ | ✓ | — |
| Create, edit, submit products and media | ✓ | ✓ | — |
| Edit store profile, hours, closures | ✓ | ✓ | — |
| Propose delivery policy or tax profile | ✓ | — | — |
| Invite, change role, remove staff | ✓ | — | — |
| Transfer ownership | ✓ | — | — |
| View dashboard revenue figures | ✓ | ✓ | — |

Store status modifies the matrix: `pending` and `draft` stores may edit configuration and draft products but receive no orders; `suspended` stores may read, and may complete orders already in progress, but may not create or change catalog data.

| Capability | support_admin | catalog_moderator | ops_admin | finance_viewer | super_admin |
|---|---|---|---|---|---|
| Read stores, products, orders, applications | ✓ | ✓ | ✓ | ✓ | ✓ |
| Add support notes | ✓ | ✓ | ✓ | — | ✓ |
| Decide products, change requests, HSN classifications | — | ✓ | — | — | ✓ |
| Decide seller applications, verify location and GSTIN | — | — | ✓ | — | ✓ |
| Suspend or reinstate a store, take down a product | — | — | ✓ | — | ✓ |
| Resolve dispatch escalations, retry notifications, revoke delivery | — | — | ✓ | — | ✓ |
| Read audit log | — | — | ✓ | ✓ | ✓ |
| Grant or revoke admin roles | — | — | — | — | ✓ |

The existing RPCs that call `is_admin()` (order status advance, cancellation review, escalation and notification RPCs) need replacement bodies that call the capability helper. Those are additive `create or replace` statements in Proposal 030.

### 8.3 RLS changes

| Table | Today | Recommendation |
|---|---|---|
| `orders`, `order_items`, `order_payments`, `order_status_events`, `order_cancellation_requests` | Customer, **staff**, admin, assigned rider | Remove the staff and admin branches once Proposal 029 and 030 read RPCs exist. Staff and admins then reach orders only through definer RPCs that minimise and time-limit personal data |
| `store_staff` | Own row, or admin | Unchanged. Team listing goes through `seller_staff_list` |
| `products` | `is_active` | Unchanged. Seller reads of their own drafts go through RPC |
| `product_offers`, `offer_variant_stock` | Public read including `stock_quantity` | Replace the table grant with column grants that omit `stock_quantity`, after confirming the Customer App reads stock only through RPCs. Needs a Customer App regression run |
| `seller_applications` | new | Select own. No write grants |
| `product_change_requests`, `inventory_adjustments`, `store_status_events` | new | No client grants; RPC reads |
| `admin_audit_log`, `admin_users` | none | No client grants |

### 8.4 Product media design

The design assumes standard Supabase Storage features: per-bucket `allowed_mime_types` and `file_size_limit`, RLS policies on `storage.objects`, and `storage.foldername()`. I did not re-read the Supabase documentation in this session, so confirm these against the current docs ([access control](https://supabase.com/docs/guides/storage/security/access-control), [bucket restrictions](https://supabase.com/docs/guides/storage/buckets/creating-buckets)) during S4. **Unverified.**

| Step | Control |
|---|---|
| 1. Upload | Private bucket `seller-uploads`. Size limit 5 MB. Allowed types JPEG, PNG, WebP. Insert policy: the first path segment must be a store id for which the caller has the media capability; path shape `{store_id}/{product_id}/{uuid}`. No update. No public read. Seller may read and delete only their own store's prefix |
| 2. Register | `seller_media_register_upload` records the object against a product the store owns and enforces a per-product image cap (the existing `position between 0 and 49` constraint allows 50; recommend 8) |
| 3. Verify | The `media-verify` Edge Function, server-side with the service role: read the bytes, check magic numbers, decode as an image, reject anything else, reject extreme dimensions, **re-encode** to WebP or JPEG (which strips metadata and neutralises polyglot files), compute a checksum |
| 4. Publish | The function writes the re-encoded file to public bucket `product-media` under a server-chosen name and inserts or updates `product_images` with that URL. Only the service role can write to `product-media` |
| 5. Clean up | Delete the quarantine object. A scheduled job purges unregistered uploads older than 24 hours |

SVG, GIF and HEIC are excluded. The browser never supplies a URL for `product_images`; it supplies an upload id. This closes the path where a seller points an image URL at an arbitrary external host.

### 8.5 Session and account isolation

| Risk | Control |
|---|---|
| Seller portal and admin panel sharing a session | Different origins (for example `seller.` and `admin.` subdomains). Browser storage is per origin. Use a distinct `storageKey` in each Supabase client as well |
| Admin session persistence | Admin panel stores the session in memory or `sessionStorage`, with a short idle timeout. MFA enrolment is mandatory; `require_admin` checks the `aal` claim server-side |
| Account switch leaving stale data | Key every cached query by user id and store id; clear the query cache and reset in-memory state on `SIGNED_OUT`, `SIGNED_IN` with a different user, and on store switch. The Customer App already uses generation guards for this; mirror the approach |
| User in several stores | Active store is explicit UI state and is passed to every RPC. It is never inferred server-side from "the user's store" |
| Customer signing in to the seller portal | `seller_context()` returns no memberships; the portal shows only the application flow |
| Removed staff with a live tab | Next RPC fails with 42501; the client signs the store context out |

### 8.6 Deployment prerequisites (before any real data)

1. Hosted PostgREST reports **16.x** in a repeat read-only preflight (owner gate of 10 November 2026). Agents must not attempt the upgrade.
2. Full logical backup taken and checksummed immediately before deployment.
3. `orders_stage3_v1` approved and applied unchanged.
4. Proposal 023 applied and the Customer App switched to `customer_order_details`.
5. **Proposal 024 applied: the outstanding Orders private-function privilege hardening** (fifteen `orders_private` functions with default `PUBLIC EXECUTE`, reported in `MYOON_ORDERS_HOSTED_PREFLIGHT_PACKAGING.md`).
6. Proposals 025–030 verified locally with SQL assertions and genuine JWT tests over PostgREST 16.5, then approved individually.
7. First super admin created by a one-off, reviewed SQL statement run by the owner. There is no self-service path to admin.
8. MFA enabled for every admin account.
9. Bundle scan of both web apps shows no service-role key or other secret.
10. Supabase security advisors show no new findings.
11. Orders, COD permissions, Cron, FCM and Cashfree stay off until separately approved.

### 8.7 Threat model and required tests

Each test must pass at two levels before real data is connected: SQL role simulation, and a genuine JWT over PostgREST. Fixture actors: Seller A owner, Seller A staff, Seller B owner, Customer C, support admin, super admin, anonymous.

| # | Threat | Controls | Required tests |
|---|---|---|---|
| T1 | Seller A reads or changes Seller B's data | Membership resolved per call; server-side store filter; per-record ownership check; not-found for foreign ids | For **every** seller RPC: call as A with B's store id, product id, offer id, variant id, order id, media id and invitation id. Expect 42501 or not-found and zero row changes. Direct `SELECT` as A on every table returns none of B's private rows. Generate this suite from the function catalogue so a new RPC without a cross-tenant test fails CI |
| T2 | Unauthorised admin action | No client grant on `admin_users`; `require_admin(capability)`; `aal2` check; no client-side authorisation | Every `admin_*` RPC as customer, seller owner and anonymous → refused. As support admin for a capability held only by ops or super admin → refused. Valid admin with an `aal1` token → refused. Deactivated admin → refused on the next call |
| T3 | Client-side price or stock manipulation | Customer App already computes price server-side. Seller price RPC validates bounds and ownership. No direct table writes | `UPDATE` on `product_offers` and `offer_variant_stock` as any authenticated role → permission denied. Negative, zero, overflow and non-integer prices rejected. Price change on another store's offer rejected. Seller cannot set `products.is_active`, `is_featured` or `moderation_status` through any RPC parameter, including by sending extra JSON keys |
| T4 | Privileged keys in browser code | Publishable key only; secrets only in Edge Function environment | CI step greps the built bundles for the service-role JWT role claim, `service_role`, Cashfree and cron secret names. Review that no secret uses a `VITE_` prefix |
| T5 | Unsafe product image uploads | Quarantine bucket, size and type limits, server-side magic-byte check, re-encode, server-chosen public name | Upload an HTML file renamed `.jpg`, an SVG with script, a polyglot, an oversize file, a decompression-bomb image, and a path into another store's prefix. All rejected; none reaches `product-media`. A seller-supplied external URL can never appear in `product_images` |
| T6 | Duplicate order fulfilment | Row lock, sequential transition check, `ALREADY_IN_TARGET_STATUS` idempotent reply, request ids on handover | Two concurrent `order_confirm` calls → exactly one status event. Double-click replay with the same request id → no duplicate. Two staff accounts racing pack versus cancel → exactly one outcome and stock restored at most once. These exist for 014 and 018; rerun them through the seller portal's repository layer |
| T7 | Concurrent inventory changes | Shared lock order with order creation; compare-and-set; reservation floor; ledger | Seller `seller_stock_set` racing `order_create_cod` on the last unit → never negative, never oversold, ledger sums to the final quantity. Two sellers' sessions editing the same variant → one succeeds, one gets a conflict. Stock set below reserved quantity → rejected. A deadlock test with reversed lock order must find none |
| T8 | Account switching and session isolation | Separate origins and storage keys; cache keyed by user and store; reset on auth change | Browser test: sign in as A, load orders, sign out, sign in as B → no A data in DOM, cache or network replay. Switch store for a two-store user → no cross-store rows. Seller session cookie or token is not accepted as an admin session and vice versa (it is the same JWT; the admin RPCs must still refuse) |
| T9 | Unauthorised order visibility | Orders reachable by staff only through RPCs; personal data only in active states | Staff of A cannot fetch B's order by id. Staff cannot read recipient phone or address of a delivered or cancelled order. After Proposal 029, direct `SELECT` on `orders` as staff returns nothing. Customer App regression: a customer still sees only their own orders |
| T10 | Auditability of admin actions | Audit row in the same transaction; append-only trigger; no client grant | Every mutating admin RPC produces exactly one audit row with actor, role, reason and target. Forced failure after the mutation rolls back both. `UPDATE`, `DELETE` and `TRUNCATE` on the log fail for every role available to the API. Rejected attempts are not logged as successes |
| T11 | Privilege escalation through staff management | Owner-only capability; `owner` cannot be granted by invite; single-owner index | Manager inviting, promoting self, or removing the owner → refused. Invite token reuse, expired token, token for a different email → refused. Tokens are stored hashed (inspect the table) |
| T12 | Moderation bypass | `is_active` written only by moderation RPCs; change requests for live products | A draft, pending, rejected or suspended product never appears in `get_home`, `search_catalog`, `get_product_details` or direct table reads as `anon`. An approved product edited by its seller shows the old content until the change request is approved |

---

## 9. Cross-app integration design

### 9.1 Two projects, one contract package

Recommended workspace layout (nothing here has been created):

```text
MYOON/
  customer_app/          existing Flutter app, unchanged
  seller_portal/         React + TypeScript (Vite)
  admin_panel/           React + TypeScript (Vite)
  packages/
    contracts/           shared, framework-free TypeScript
      src/rpc/           one file per RPC: name, zod input schema, zod output schema
      src/domain/        Money (integer paise), ids, status enums, capability names
      src/errors/        SQLSTATE and status-code → typed error mapping
      src/generated/     Supabase-generated database types
```

`packages/contracts` is the single place where an RPC's name and shape are written down. Both apps import it; neither app calls `supabase.rpc()` with a string literal outside its repository layer. The SQL proposals remain the source of truth; a contract test (9.6) keeps the package honest.

Suggested stack, all conventional choices: Vite, React Router, TanStack Query for server state, Zod for runtime validation of every RPC response, React Hook Form for forms, `@supabase/supabase-js` for auth and RPC transport, Vitest and Testing Library, Playwright for browser journeys. Reuse the MYOON colour tokens from the Customer App's design system document.

### 9.2 Folder, route and service structure

Feature-first, mirroring the Customer App's `features/*/{data,domain,presentation}` split.

```text
seller_portal/src/
  app/            router, providers, auth and store guards, layout shell
  features/
    auth/         sign-in, session, sign-out
    onboarding/   application form, status
    store/        profile, hours, closures, delivery, tax
    team/         staff list, invites
    catalog/      products, variants, media, change requests
    inventory/    stock and price editing
    orders/       queue, details, fulfilment actions, cancellation review
    dashboard/    summary
  shared/         ui kit, error boundary, formatters, query keys
  fixtures/       development data, excluded from production builds
```

| Seller route | Screen | Capability |
|---|---|---|
| `/sign-in` | Sign in | public |
| `/apply`, `/apply/status` | Application form and status | signed in, no store |
| `/select-store` | Store picker | member of more than one store |
| `/s/:storeId` | Dashboard | any member |
| `/s/:storeId/orders`, `/orders/:orderId` | Queue and details | orders |
| `/s/:storeId/products`, `/products/new`, `/products/:productId` | Catalog | catalog (read-only for staff) |
| `/s/:storeId/inventory` | Bulk stock and price | stock |
| `/s/:storeId/store`, `/store/hours`, `/store/delivery`, `/store/tax` | Configuration | store settings |
| `/s/:storeId/team` | Staff | owner |
| `/accept-invite` | Invitation acceptance | signed in |

```text
admin_panel/src/
  app/            router, providers, admin and MFA guard, layout shell
  features/
    auth/         sign-in, MFA enrolment and challenge
    applications/ seller application review
    stores/       directory, detail, verification, suspension
    moderation/   product queue, change requests, HSN review
    orders/       oversight, escalations, notification failures
    support/      lookup, notes
    access/       admin users and roles
    audit/        audit log viewer
    reports/      operational summary
```

| Admin route | Screen | Minimum role |
|---|---|---|
| `/sign-in`, `/mfa` | Sign in and second factor | — |
| `/` | Operational summary | any admin |
| `/applications`, `/applications/:id` | Seller applications | ops_admin to decide |
| `/stores`, `/stores/:id` | Store directory and detail | ops_admin to change |
| `/moderation/products`, `/moderation/changes`, `/moderation/tax` | Review queues | catalog_moderator |
| `/orders`, `/orders/:id`, `/orders/escalations` | Oversight | ops_admin to act |
| `/support` | Lookup and notes | support_admin |
| `/access` | Admin roles | super_admin |
| `/audit` | Audit log | ops_admin, finance_viewer, super_admin |

Repository interfaces, one per feature, defined in `domain` and implemented twice:

```ts
// illustrative shape only
interface SellerOrdersRepository {
  list(q: { storeId: StoreId; status?: OrderStatus; cursor?: Cursor }): Promise<Page<SellerOrderSummary>>;
  get(orderId: OrderId): Promise<SellerOrderDetails>;
  confirm(orderId: OrderId, notes?: string): Promise<AdvanceResult>;
  pack(orderId: OrderId): Promise<AdvanceResult>;
  markReady(orderId: OrderId): Promise<AdvanceResult>;
  cancel(orderId: OrderId, reason: string): Promise<CancelResult>;
  acknowledgeHandover(orderId: OrderId, assignmentId: AssignmentId, requestId: RequestId): Promise<HandoverResult>;
}
```

`FixtureSellerOrdersRepository` serves S1; `SupabaseSellerOrdersRepository` arrives in S6 and S7. A provider chooses the implementation from a build-time flag that defaults to fixtures, matching the Customer App's `MYOON_*_BACKEND` gates.

### 9.3 How a new seller product becomes visible in the Customer App

The Customer App needs **no change**. Its queries already require three conditions, and the design assigns each to a different party:

| Gate (existing column) | Controlled by | Set through |
|---|---|---|
| `stores.status = 'approved'` | Admin | `admin_store_set_status` |
| `products.is_active = true` | Admin (moderation) | `admin_product_decide`, `admin_product_takedown` |
| `product_offers.is_active = true` | Seller | `seller_offer_set_active` |

```text
Seller: create draft ──► add variants, stock, price, images, HSN ──► submit
            products.is_active = false, moderation_status = draft → pending_review
Admin:  review ──► approve ─────────────► products.is_active = true, moderation_status = approved
                └► reject (with reason) ► stays hidden; seller edits and resubmits
Seller: switch listing on ──────────────► product_offers.is_active = true
Customer App: get_home / search_catalog / get_product_details now return it
```

Further conditions the submit RPC must check, because the existing customer path depends on them:

- **Numeric stock on every sellable row.** The cart reports `UNKNOWN` availability when `stock_quantity` is null and caps quantity at one for variantless offers.
- **An HSN classification.** Order creation needs an HSN code for every line; admin verification of the classification is part of approval.
- **A current, verified store tax profile and an active delivery policy** for the store, or checkout quotes will not reach `READY`.
- **`https://` image URLs** produced by the media pipeline.

Edits after approval: price, stock and listing on/off take effect immediately and automatically invalidate open checkout quotes through the existing dependency-revision triggers. Name, description, images, category, variants and HSN go through a change request and stay as they were until approved.

Existing demo and fixture rows keep `owner_store_id` null and `moderation_status = 'approved'`, so current Customer App behaviour is preserved byte for byte. That is the regression to prove in S4.

### 9.4 Authentication flow

Seller portal:

1. Sign in with Supabase Auth (same user pool as customers; email OTP or password as the owner decides).
2. Call `seller_context()`.
3. No membership and no application → `/apply`. Application in progress → `/apply/status`. One store → `/s/:storeId`. Several → `/select-store`.
4. Guards use the returned role only to choose what to render. Every RPC re-checks.
5. Any 42501 from a store-scoped call triggers a `seller_context()` refresh and, if the membership is gone, a return to step 3.

Admin panel:

1. Sign in, then MFA challenge (enrol on first use).
2. Call `admin_context()`. A non-admin receives a generic "not authorised" screen and is signed out; the response does not reveal whether the account exists as an admin.
3. Session kept in memory or `sessionStorage`; idle timeout; re-challenge MFA before role changes and store suspension.

### 9.5 Error, loading and empty states

One mapper in `packages/contracts/errors`, driven by the mapping already documented in `MYOON_ORDERS_POSTGREST_COMPATIBILITY.md`:

| Server signal | Client state | UI |
|---|---|---|
| RPC JSON `status` other than success (for example `ALREADY_IN_TARGET_STATUS`, `REJECTED` with a code) | Typed business result | Inline message; refresh the record |
| 42501 → HTTP 401 / 403 | `Unauthorised` | Re-resolve context; never retry |
| 22023 → 400 | `Invalid` | Field-level or form-level message |
| 55000 | `BusinessRuleViolation` | Explain; do not retry |
| 40001 / 40P01 → 500 on PostgREST 16 | `Conflict` | Retry at most twice with the **same** request id, then show "updated elsewhere, reloaded" |
| Network failure or timeout | `Unreachable` | Keep the request id; offer retry; for stock and status changes, re-read before retrying |

Every screen defines four states explicitly: loading (skeletons shaped like the content), empty (says what will appear here and what to do next), error (what failed, whether data may be stale, a retry control) and ready. Mutations disable their control while pending and are never optimistic for stock, price, order status or any admin action; the screen shows the server's answer.

### 9.6 Testing strategy

| Layer | What | Tooling |
|---|---|---|
| Database | Assertions per proposal, rollback scripts, concurrency races, the generated cross-tenant suite (T1) and privilege enumeration | Existing `*_local_only.sql` and `.ps1` pattern on the isolated local PostgreSQL 17.11 containers |
| API | Genuine JWTs for each fixture actor over local PostgREST 16.5 | Existing `scripts/checkout/Run-OrdersLocalJwt.mjs` pattern |
| Contract | For every RPC in `packages/contracts`: the function exists with that signature, and recorded real responses parse with the Zod schema | Vitest against the local stack |
| Unit and component | Repositories with a mocked transport; guards; error mapper; forms; each of the four screen states | Vitest, Testing Library |
| Browser | Sign-in, onboarding, product creation to submission, order queue actions, account switch (T8), admin review flows | Playwright against fixture mode, later against the local stack |
| Cross-app | Seller creates → admin approves → Customer App shows; customer orders → seller fulfils; admin suspends → Customer App hides | S8, local stack plus the Flutter integration tests |
| Static | Type check, lint, bundle secret scan (T4), dependency audit | CI |

### 9.7 Development fixture strategy

- Fixtures are typed with the contract schemas, so a fixture that drifts from the contract fails to compile.
- Fixture repositories simulate latency, empty lists, each error class and the conflict path, selectable from a developer-only panel.
- Fixture mode is the default build flag and is visibly labelled in the UI. Production builds exclude the `fixtures` directory and fail the build if a fixture import survives.
- All names, phone numbers and addresses are obviously synthetic, following the Customer App rule against invented customer data that could pass as real.
- Database fixtures for the local stack follow the existing `*_fixtures_local_only.sql` convention and reuse the `devfx-` prefix and `is_demo` flags. They are never applied to hosted.

---

## 10. Prioritised implementation roadmap

Legend — **Fixtures**: can be built now with no backend. **Local RPC**: needs the proposal applied to the local stack only. **Hosted RPC**: needs hosted deployment and is behind the PostgREST 16.x gate.

Agent recommendations follow the project's two-agent convention: one edit owner per task, the other reviews. Claude is suggested as owner where the work is security-sensitive SQL or cross-cutting design; Codex where it is high-volume UI or test implementation. The owner can swap them freely.

### Stage S1 — Seller Portal UI foundation

| | |
|---|---|
| Tasks | Scaffold `seller_portal` and `packages/contracts`. App shell, router, guards, design tokens. Fixture repositories for every feature. All screens in section 9.2 with four states each. Responsive layouts at 360, 768 and 1280 px. Developer fixture panel |
| Dependencies | Owner approval of this report, of the stack in 9.1 and of the capability matrix |
| Backend need | **Fixtures** |
| Complexity | Medium |
| Recommended agent | Codex builds; Claude reviews contracts and guards |
| Acceptance criteria | Every route renders in loading, empty, error and ready states from fixtures. Type check, lint and unit tests pass. Playwright journey covers sign-in to order queue in fixture mode. Owner visual review at phone and desktop widths |
| Security requirements | No Supabase keys required to run. No `supabase.rpc` string outside repositories. Fixture mode labelled. No real personal data |

### Stage S2 — Admin Panel UI foundation

| | |
|---|---|
| Tasks | Scaffold `admin_panel` on the same contracts package. Shell, MFA screens (fixture), queues, detail views, decision dialogs with mandatory reason, audit log viewer, role management UI |
| Dependencies | S1 contracts package |
| Backend need | **Fixtures** |
| Complexity | Medium |
| Recommended agent | Codex builds; Claude reviews |
| Acceptance criteria | As S1. Destructive actions require a typed confirmation and a reason before the button enables |
| Security requirements | Separate project, separate build, separate origin planned. No shared runtime state with the seller portal. Session not persisted to `localStorage` |

### Stage S3 — Seller onboarding and roles

| | |
|---|---|
| Tasks | Write Proposals 024 and 025 with tests and rollback. Capability helper. Application, invitation and staff RPCs. Wire the onboarding and team features to the local stack |
| Dependencies | S1. Local stack with `orders_stage3_v1` and 023 applied |
| Backend need | **Local RPC** to build and verify. **Hosted RPC** to go live |
| Complexity | High |
| Recommended agent | Claude writes SQL; Codex reviews and writes the JWT tests |
| Acceptance criteria | SQL assertions and rollback pass. T1 and T11 pass at both levels. Privilege enumeration test passes. Existing 1,105 Orders regressions unchanged |
| Security requirements | Hashed invite tokens. Single-owner index. No store row before approval. Fail-closed capability helper. Proposal 024 closes the `PUBLIC EXECUTE` finding |

### Stage S4 — Product, variant and inventory backend

| | |
|---|---|
| Tasks | Proposals 026, 027 and 028. Media Edge Function. Stock RPCs with the shared lock order. Change requests. Wire catalog, inventory and store configuration features |
| Dependencies | S3 |
| Backend need | **Local RPC**; **Hosted RPC** to go live. Edge Function and buckets need hosted or a local Supabase stack |
| Complexity | **Very high** — the riskiest stage |
| Recommended agent | Claude writes SQL and concurrency tests; Codex implements the Edge Function and UI wiring; cross-review |
| Acceptance criteria | T3, T5, T7 and T12 pass. Customer App Flutter suite and catalog SQL suites pass unchanged with the new columns present. Demo catalog output of `get_home` and `search_catalog` is byte-identical before and after |
| Security requirements | Seller cannot write any moderation or visibility column. Compare-and-set stock. Ledger append-only. Re-encoded media only. Storage confirmed against current Supabase documentation |

### Stage S5 — Admin approval and moderation

| | |
|---|---|
| Tasks | Proposal 030. Audit log. Role-aware replacements for existing `is_admin()` callers. Application, store, product and tax decision RPCs. Wire admin features |
| Dependencies | S2, S3, S4 |
| Backend need | **Local RPC**; **Hosted RPC** to go live |
| Complexity | High |
| Recommended agent | Claude writes SQL; Codex reviews and wires UI |
| Acceptance criteria | T2 and T10 pass. Every mutating admin RPC has an audit assertion. Last-super-admin guard proven |
| Security requirements | `aal2` enforced in SQL. Audit in the same transaction. No client grants on admin tables. First super admin created only by the owner |

### Stage S6 — Secure frontend-backend integration

| | |
|---|---|
| Tasks | Supabase repositories for every feature in both apps. Contract tests. Error mapper end to end. Session isolation. Bundle secret scan in CI. Hosted deployment of 024–030 when the gate opens |
| Dependencies | S3–S5 verified locally. For hosted: prerequisites in 8.6 |
| Backend need | **Local RPC** for development. **Hosted RPC — blocked** until PostgREST 16.x, the Orders bundle and owner approvals |
| Complexity | High |
| Recommended agent | Codex implements repositories; Claude runs the security review and the hosted preflight |
| Acceptance criteria | Contract tests green against the local stack. T4 and T8 pass. Both apps run end to end locally with genuine JWTs. Hosted: read-only preflight passes, then per-proposal deployment with checksums |
| Security requirements | Publishable key only. Distinct origins and storage keys. Fixture code absent from production bundles. No agent performs the PostgREST upgrade |

### Stage S7 — Orders and fulfilment integration

| | |
|---|---|
| Tasks | Proposal 029. Seller order queue, details and actions on the real RPCs. Handover acknowledgement. Admin oversight, escalations. Remove the direct staff and admin read branches from Orders RLS. Polling for new orders |
| Dependencies | S6. Orders bundle applied in the target environment |
| Backend need | **Fixtures** for UI already done in S1. **Local RPC** for integration. **Hosted RPC — blocked** by the Orders gate; real orders further blocked until Place Order and payments are activated by the owner |
| Complexity | Medium (the hard SQL already exists) |
| Recommended agent | Codex implements; Claude reviews the RLS change |
| Acceptance criteria | T6 and T9 pass. Full lifecycle `placed → delivered` driven from the seller portal and a simulated rider on the local stack. Conflict retry verified on PostgREST 16.5 |
| Security requirements | Same request id on retry. No optimistic status. Personal data minimised and time-limited. Proposals 011–023 unmodified |

### Stage S8 — Cross-app testing and release readiness

| | |
|---|---|
| Tasks | Cross-app journeys in 9.6. Full threat-model suite T1–T12 at both levels. Accessibility and phone-width pass. Security advisors. Backup and rollback rehearsal. Runbooks for suspension, takedown and admin offboarding. Release checklist |
| Dependencies | S1–S7 |
| Backend need | **Hosted RPC** for final acceptance |
| Complexity | High |
| Recommended agent | Claude leads verification and the security review; Codex fixes; owner signs off |
| Acceptance criteria | All suites green with recorded evidence. Customer App regression suite unchanged. No open high-severity finding. Owner go / no-go recorded |
| Security requirements | Every item in 8.6 satisfied and evidenced. Orders, COD, Cron, FCM and Cashfree activation remain separate owner decisions |

### Sequencing summary

| Can start immediately | Can be built and verified locally, not deployed | Blocked on hosted |
|---|---|---|
| S1, S2 | SQL for S3, S4, S5; local integration for S6, S7 | Hosted deployment of 024–030; real-data integration; S8 final acceptance |

The critical path to real data is: hosted PostgREST 16.x → backup → Orders bundle → 023 → 024 → 025–030. Nothing in S1 or S2 waits for it.

---

## Decisions needed from the owner

1. Approve or amend the stack and workspace layout in 9.1.
2. Approve or amend the seller and admin capability matrices in 8.2.
3. Keep the Orders bundle frozen (assumed here), or authorise a rebuilt bundle so that `store_staff` and `admin_users` can be deployed before Orders.
4. Price changes on approved products: live immediately within a bound (recommended), or reviewed.
5. Should a closed store be able to receive orders? Today nothing appears to prevent it.
6. Should a suspended store be allowed to finish orders already in progress (recommended: yes)?
7. Hide exact stock quantities from anonymous readers (recommended), accepting a Customer App regression run.
8. Seller sign-in method for the portal, and whether one user may belong to more than one store in V1.

## Limits of this research

- Reference code was read file by file through the GitHub API. Call chains were not traced end to end and nothing was executed. Statements about a reference describe the cited files only.
- Items marked **Unverified** in the text: Spree's marketplace scope, ability enforcement and stock locking; the extent of Medusa RBAC enforcement and lock ordering; whether Mercur's file provider inspects content; Supabase Storage feature details; the absence of an opening-hours check at order time; the status of projects listed as considered and not used.
- MYOON's deployment state is taken from project reports dated 10–12 November 2026. Hosted Supabase was not queried in this session.
- Proposals 015–022 were read at the level of their object definitions and grants, with selected functions read in full. A line-by-line audit of those proposals was outside this stage.

**Stopped here. No implementation will begin without owner approval.**
