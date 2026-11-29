# 03a — Business Domain Boundaries (Stage 1)

All boundaries in this file are **PROPOSED for MYOON**. "Existing" lines are **VERIFIED** against the 19 Nov audit ([01](01_MYOON_CURRENT_STATE.md)). Diagram: [diagrams/02_domain_boundaries.mmd](diagrams/02_domain_boundaries.mmd).

Conventions:
- **Schema** is where the domain's tables live.
- **Interface** lists what other domains and clients may call.
- **Tx** is the transaction boundary.
- Every domain also writes to `audit` and the `platform` outbox inside its own transactions; that is not repeated per domain.

Module rules (enforced by grants plus a CI catalogue test):
1. Tables in `X_private` are owned by role `X_owner` (a non-login role). Only `X`'s definer functions run as `X_owner`.
2. Another domain may call `X`'s exported functions or read `X`'s views. It never writes `X`'s tables.
3. Cross-domain foreign keys are allowed only toward **lower** layers (e.g. `orders` → `catalog`), never upward.

---

### 1. Identity & authentication
- **Responsibilities:** sign-up, sign-in (email, phone OTP, Google), sessions, MFA factors, account recovery, security events.
- **Data:** `auth.*` (Supabase-managed), `public.profiles`, `identity_private.security_events` (new).
- **Depends on:** nothing.
- **Interface:** Supabase Auth API; `auth.uid()`, JWT `aal` claim; `profile_get/update`.
- **Security:** Auth service owns credentials; MYOON never stores passwords or OTPs.
- **Tx:** Supabase Auth's own; the profile is created by trigger in the same insert.
- **Communication:** emits `user.signed_up` (trigger → outbox) for welcome notifications.
- **Existing:** email auth live; profiles live; Google partly verified; phone OTP is a debug simulation.
- **Missing:** SMS provider (hook), MFA policy, leaked-password protection (CS-09), device/session list, suspicious sign-in signals.

### 2. Authorization & permissions (`access`)
- **Responsibilities:** permission catalogue, roles, scoped role assignments, separation-of-duties rules, `has_permission()`.
- **Data:** `access_private.{permissions, roles, role_permissions, role_assignments, sod_rules, assignment_events}`.
- **Depends on:** identity.
- **Interface:** `access_private.has_permission(code, scope_type, scope_id)` (for engines only); `access_grant`, `access_revoke`, `access_my_context` RPCs.
- **Security:** fail closed; no caching across calls; aal2 for MFA-flagged permissions.
- **Tx:** grant/revoke + audit + outbox in one transaction.
- **Communication:** called synchronously by every engine.
- **Existing:** `store_staff`, `admin_users`, `delivery_partners` (unhosted, 011); contracts `roles.ts`.
- **Missing:** everything above (conflict A, [03b §A](03b_ARCHITECTURE_CONFLICTS.md)).

### 3. Customer accounts
- **Responsibilities:** customer profile, addresses, preferences, wishlist, account deletion requests.
- **Data:** `profiles`, `customer_addresses` (+ `address_private`), `customer_private.wishlist_items` (new), `deletion_requests` (new).
- **Depends on:** identity.
- **Interface:** `address_*` RPCs (exist), `wishlist_*` (new).
- **Security:** owner-only; addresses go to sellers and riders only via order snapshots, minimised by order state.
- **Tx:** per RPC.
- **Existing:** profiles, addresses live.
- **Missing:** persisted wishlist, deletion workflow honouring GST record retention.

### 4. Seller onboarding
- **Responsibilities:** application lifecycle (draft → submitted → changes requested → approved/rejected/withdrawn), sections, verification records, agreement acceptance, reviewer decisions.
- **Data:** `seller_private.{applications, application_sections, application_revisions, verification_checks, agreement_acceptances, review_events}`; `public.agreement_versions` (read-only view).
- **Depends on:** identity, access, `store` (approval creates a store), payments-provider adapter (bank beneficiary).
- **Interface:** `seller_application_section_save/get`, `seller_application_submit/withdraw`, `admin_application_*`.
- **Security:** PAN and bank details masked; applicant owns the draft; reviewer ≠ applicant.
- **Tx:** approval = create store + owner assignment + hours + tax profile + status event in **one** transaction.
- **Communication:** outbox `application.submitted/decided`.
- **Existing:** approved UI Screens 1–6, fixture ports; 025 prose.
- **Missing:** all backend ([03b §D](03b_ARCHITECTURE_CONFLICTS.md)).

### 5. Store management
- **Responsibilities:** store profile, media, location, verified location, hours/exceptions, delivery policy, tax profile, store status (pending/active/suspended/closed).
- **Data:** `stores`, `store_hours`, `store_hour_exceptions`, `store_delivery_*`, `store_tax_profiles` (exist); `store_private.status_events` (new).
- **Depends on:** access.
- **Interface:** `store_open_state` (exists), `seller_store_*` (026 prose), `admin_store_set_status`.
- **Security:** delivery fee and tax changes need admin approval (they change customer prices).
- **Tx:** per change + dependency revision bump (exists in `checkout_private`).
- **Existing:** catalog/delivery/tax tables live.
- **Missing:** seller write RPCs, status events.

### 6. Product catalog
- **Responsibilities:** categories, attributes, products, variants (always ≥ 1), images, size guides, moderation and change requests, HSN classification.
- **Data:** `categories`, `products`, `product_variants`, `product_images`, `product_size_guides`, `product_tax_classifications` (exist); `catalog_private.{change_requests, media_uploads, category_attributes}` (new).
- **Depends on:** store, access.
- **Interface:** public read RPCs (exist); `seller_product_*`, `admin_product_*`.
- **Security:** `products.is_active` written only by moderation; sellers edit only `owner_store_id` products.
- **Tx:** draft edits with revision compare-and-set.
- **Communication:** outbox `product.published` (search refresh, notifications).
- **Existing:** read side live.
- **Missing:** write side, moderation, attributes ([03b §B](03b_ARCHITECTURE_CONFLICTS.md)).

### 7. Inventory
- **Responsibilities:** stock per store × variant, reservations, movement ledger, low-stock signals.
- **Data:** `offer_variant_stock` → evolves to `inventory_levels`; `inventory_private.{movements, reservations}`.
- **Depends on:** catalog, store.
- **Interface:** `inventory.reserve/release/commit/adjust` (engine-only); `seller_stock_set/adjust` RPCs; public availability as coarse flags.
- **Security:** exact counts hidden from the public (MY-010).
- **Tx:** reservation in the same transaction as quote confirm / order creation.
- **Existing:** variant stock live.
- **Missing:** reservations table, ledger, default variants.

### 8. Pricing & promotions
- **Responsibilities:** store offer price, compare-at price, price-change bounds, coupons and promotions (future).
- **Data:** `product_offers` (exists); `pricing_private.{price_changes, promotions, promotion_redemptions}` (new, later).
- **Depends on:** catalog, store.
- **Interface:** `seller_offer_set_price`; `pricing.evaluate(cart)` (engine-only, called by checkout).
- **Security:** promotion budgets and redemption limits enforced server-side.
- **Tx:** a redemption reserved with the quote and consumed with the order.
- **Existing:** prices live.
- **Missing:** price history, promotions (P2).

### 9. Shopping cart
- **Responsibilities:** per-customer cart, per-store groups, guest merge.
- **Data:** `customer_carts`, `cart_lines`, `cart_private.requests` (exist).
- **Depends on:** catalog, inventory (validation only).
- **Interface:** `cart_get/mutate/validate/merge_guest` (exist).
- **Security:** owner only; idempotent mutations.
- **Tx:** per mutation with owner lock (exists).
- **Existing:** complete for dev.
- **Missing:** request-journal retention (CS-10).

### 10. Checkout
- **Responsibilities:** quote (items, tax, delivery fee, totals), serviceability, quote expiry, conversion to order or payment intent.
- **Data:** `checkout_quotes`, `checkout_quote_lines`, `hsn_rate_rules`, `checkout_private.*` (exist).
- **Depends on:** cart, catalog, pricing, inventory, store (delivery/tax), customer (address).
- **Interface:** `checkout_quote`, `checkout_quote_status` (exist), `checkout_confirm` (new).
- **Security:** server computes every amount; the quote is bound to user + address + dependency revisions.
- **Tx:** quote creation; confirm = reserve stock + create payment intent record (online) or order (COD).
- **Existing:** quotes live.
- **Missing:** confirm step, reservations, promotions.

### 11. Orders
- **Responsibilities:** order (one per store per checkout), items with immutable snapshots, state machine, cancellations, deadlines, status events.
- **Data:** `orders`, `order_items`, `order_status_events`, `order_cancellation_requests` (011–014, unhosted).
- **Depends on:** checkout, catalog (snapshot), inventory, access.
- **Interface:** `orders.create_from_quote` (engine), `orders.transition`, customer/seller/admin read RPCs.
- **Security:** actor × transition matrix (Stage 7); contact data minimised by state (029).
- **Tx:** create = order + items + stock commit + status event + outbox.
- **Communication:** emits `order.*` events.
- **Existing:** local only.
- **Missing:** hosting after conflicts A/B are fixed.

### 12. Payments
- **Responsibilities:** payment attempts, provider orders/sessions, provider event inbox, capture confirmation, refunds, disputes.
- **Data:** move from `orders_private` (021) to `payments_private.{attempts, provider_events, refunds, disputes}`.
- **Depends on:** checkout (amount), orders (refund target).
- **Interface:** `payments.confirm(event)`, `payments.request_refund(order, amount, reason)`; Edge Functions for provider calls.
- **Security:** amount/currency match, signature, unique provider event id, exclusive lock for the refund cap (MY-008).
- **Tx:** event store → confirm → (process function) order creation, in one transaction.
- **Existing:** 021–022 local.
- **Missing:** provider decision (OD-05), hosting.

### 13. Financial ledger
- **Responsibilities:** double-entry journal (customer receivable, platform cash/PG clearing, seller payable, commission revenue, tax payable, refunds) in integer paise.
- **Data:** `ledger_private.{accounts, journal_entries, postings}` (append-only).
- **Depends on:** orders, payments (events).
- **Interface:** `ledger.post(entry)` (engine-only, called from posting rules); finance read RPCs.
- **Security:** no update/delete; sum of postings per entry = 0 (constraint trigger).
- **Tx:** posting in the same transaction as the triggering event.
- **Existing:** `store_settlements` single row (021) only.
- **Missing:** all (Stage 8).

### 14. Seller settlements
- **Responsibilities:** per-order seller earnings, holds until delivery + return window, adjustments, statements.
- **Data:** `settlement_private.{settlement_lines, settlement_periods, adjustments}`; `finance_private.commission_policies/rules` ([03b §C](03b_ARCHITECTURE_CONFLICTS.md)).
- **Depends on:** ledger, orders, returns.
- **Interface:** `seller_settlements_list`, `seller_statement_get`.
- **Security:** seller sees own store only; finance roles see all.
- **Tx:** eligibility sweep (cron) marks lines payable.
- **Existing:** literal 10% (CS-04).
- **Missing:** all.

### 15. Payouts
- **Responsibilities:** payout batches, beneficiary references, transfer execution, failure/retry, reconciliation with bank statements.
- **Data:** `settlement_private.{payout_batches, payouts, beneficiaries}` (token/reference + masked account only).
- **Depends on:** settlements, seller onboarding (bank reference), payments-provider adapter.
- **Interface:** `finance_payout_batch_create/approve`; Edge Function executes.
- **Security:** maker–checker, aal2, beneficiary cooling-off after change.
- **Tx:** approval locks the batch; execution is async via outbox.
- **Existing:** none.
- **Missing:** all.

### 16. Delivery & fulfilment
- **Responsibilities:** delivery partners, zones, availability, offers/assignment, pickup handover code, delivery OTP/COD, exceptions, tracking.
- **Data:** 015–019 tables (`delivery_zones`, `rider_presence`, `delivery_offers`, `delivery_assignments`, …) → `delivery_private` + rider-facing views.
- **Depends on:** orders (calls `orders.transition`), store, access.
- **Interface:** `rider_*` RPCs (bundle), `order_acknowledge_handover`.
- **Security:** rider sees only assigned orders, contact only while active.
- **Tx:** claim = assignment row with unique active constraint.
- **Existing:** local bundle.
- **Missing:** rider app, maps provider, hosting.

### 17. Returns & refunds
- **Responsibilities:** return requests, eligibility window, reverse pickup, inspection, refund decision, replacement.
- **Data:** `orders_private.{return_requests, return_items, return_events}` (032 prose).
- **Depends on:** orders, delivery, payments (refund request via outbox), ledger.
- **Interface:** `return_request_create`, `seller_return_decide`, `admin_return_decide`.
- **Security:** customer only for own delivered orders within the window (owner policy OD-09).
- **Tx:** decision + refund request event.
- **Existing:** none.
- **Missing:** all (Stage 7).

### 18. Reviews & ratings
- **Responsibilities:** verified-purchase reviews, store ratings, moderation, helpful votes.
- **Data:** `reviews` (exists), votes (007 unhosted).
- **Depends on:** orders (verified purchase).
- **Interface:** `get_product_reviews` (exists), `review_create`.
- **Security:** one review per order item; moderation queue.
- **Existing:** read live (0 rows).
- **Missing:** write path (P2).

### 19. Notifications
- **Responsibilities:** templates, channel routing (push, SMS, email, in-app), preferences, device tokens, delivery attempts.
- **Data:** `notify_private.{messages, attempts, preferences}`, device tokens (017 `fcm_device_tokens`).
- **Depends on:** consumes events only.
- **Interface:** none for writes from domains except outbox events.
- **Security:** no PII in push payloads beyond what is necessary.
- **Tx:** independent (at-least-once, dedupe by event id).
- **Existing:** 017 outbox (local), app in-memory inbox.
- **Missing:** provider choices, worker.

### 20. Customer support
- **Responsibilities:** tickets linked to an order/store/application, internal notes, SLA timers.
- **Data:** `support_private.{tickets, messages, notes}`.
- **Depends on:** reads other domains via admin read RPCs.
- **Interface:** `support_ticket_*`.
- **Security:** support agents see masked contact data; unmasking is audited.
- **Existing:** Help screen with "contact unavailable".
- **Missing:** all (P2, after launch blockers).

### 21. Admin operations
- **Responsibilities:** the Admin Panel's use cases. It owns **no business tables**: it calls each domain's `admin_*` RPCs.
- **Data:** none except saved views/settings.
- **Depends on:** all domains (read), access.
- **Security:** platform roles + aal2 + audit (Stage 10).
- **Existing:** S0 030 prose.
- **Missing:** app and RPCs.

### 22. Audit & compliance
- **Responsibilities:** append-only audit log of privileged and sensitive actions; data-access log for unmasking; retention schedules (GST records), deletion handling.
- **Data:** `audit_private.{events, data_access_events}` (append-only, monthly partitions later).
- **Depends on:** none (lowest layer).
- **Interface:** `audit.record(...)` (engine-only), `admin_audit_list`.
- **Security:** no update/delete/truncate grants; tamper trigger.
- **Tx:** always inside the acting transaction; if the audit write fails, the action fails.
- **Existing:** payment audit events (021, local).
- **Missing:** shared audit domain.

### 23. Reporting & analytics
- **Responsibilities:** seller dashboard, admin ops metrics, finance reports, exports.
- **Data:** `reporting` schema: views + nightly rollup tables (038 prose); later a warehouse via CDC.
- **Depends on:** reads everything; writes nothing upstream.
- **Interface:** `seller_dashboard_summary`, `admin_ops_summary`, export jobs.
- **Security:** row scoping by the same `has_permission`.
- **Existing:** none.
- **Missing:** all (P2; read replica at growth stage).

### Platform (supporting, not a business domain)
`platform_private.{outbox, idempotency_keys, jobs, feature_flags, config}`. The single outbox and idempotency pattern generalises the existing `cart_private.requests` and `checkout_private` request fingerprints.

---

## Coupling problems found

| # | Problem | Evidence | Fix |
|---|---|---|---|
| 1 | payments ↔ orders cycle | 021 creates orders inside payment confirm | Process function + outbox (03 §7) |
| 2 | orders ↔ delivery cycle | Rider RPCs update order status directly (bundle) | `orders.transition` owned by orders |
| 3 | Settlement computed inside payment confirm with a literal | 021:920–931 | Ledger posting rules ([03b §C](03b_ARCHITECTURE_CONFLICTS.md)) |
| 4 | Delivery, staff, admin and payments tables all in `orders_private` | Stage 3 manifest | Split into `delivery_private`, `access_private`, `payments_private` **before** first hosting (cheap now, expensive later) |
| 5 | Two delivery-zone concepts: `store_delivery_zones` (010, hosted) and `delivery_zones` (015, unhosted) | Hosted table list; manifest | Stage 2 + Stage 9 reconcile: serviceability (customer-facing) vs dispatch zones (rider-facing) |
| 6 | Onboarding ports only in `seller_portal` | CS-07 | Move contracts to `packages/contracts` at Stage 4 |
