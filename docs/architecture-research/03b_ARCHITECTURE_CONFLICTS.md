# 03b — Resolving the Stage 0 Architecture Conflicts

Everything in this file is **PROPOSED for MYOON** unless a line is labelled otherwise. Nothing is implemented. The **amend-before-hosting** point matters for every item: 011–023 are not on any hosted database yet (VERIFIED, 01 §2.2). Fixing them now costs edits to local SQL; fixing them after hosting costs data migrations.

---

## A. One identity, membership, role and permission model

### A.1 What exists (VERIFIED)

| Object | Where | Shape | Problem |
|---|---|---|---|
| `public.store_staff` | 011:45 (unhosted) | `(user_id, store_id, role ∈ owner/manager/staff, is_active)`, unique (user, store) | Role title doubles as permission set; no "exactly one owner" rule in 011 (025 adds it); no grantor/expiry/reason history |
| `public.admin_users` | 011:73 (unhosted) | `(user_id unique, role ∈ super_admin/support_admin, is_active)` | Two roles only; one role per person; MY-004: helpers check "is active admin" for wide actions |
| `public.delivery_partners` | 011 (unhosted) | Profile + `is_active`, `is_verified` | Profile and permission mixed |
| Proposal 025 / contracts `roles.ts` | Prose + TS | Capability matrix per store role, `store_capability(store, capability)` | Good idea, but hard-codes role → capability and covers stores only |
| Proposal 030 | Prose | Widens `admin_users.role`, `require_admin(capability)` with aal2 | Separate checker from the store one |

### A.2 External patterns (VERIFIED, 02 §4)

- Medusa `rbac_role_assignment(role, reference, reference_id, scope, scope_id)`.
- Saleor permission codes plus groups limited to channels.
- Vendure `Role { permissions[], channels[] }`.
- Amazon gates PII behind roles plus order state.

All four separate **what you may do** (permission), **bundles** (role) and **where** (scope).

### A.3 Proposed model

```
auth.users ──< access_private.role_assignments >── access_private.roles ──< role_permissions >── permissions
                 (user_id, role_id, scope_type, scope_id,                 (code, scope_type,
                  granted_by, granted_at, expires_at,                       requires_mfa, sensitive)
                  revoked_at, revoked_by, reason)
```

- **Permission** is a stable code such as `orders.advance`, `orders.cancel`, `catalog.edit`, `stock.adjust`, `team.manage`, `application.review`, `refund.approve`, `payout.approve`, `pii.unmask`, `access.grant_platform`. Each permission has `scope_type ∈ {store, platform}` and a `requires_mfa` flag.
- **Role** is a named bundle with a fixed `scope_type`. Roles are data, so changing what a manager can do is a reviewed migration, not code.
- **Assignment** places one role on one user in one scope. `scope_id` is the store id for store roles and null for platform roles. History is kept by revoking a row, never deleting it.
- **Customer** is not a role. Any authenticated user acts on their own data (`auth.uid()` ownership checks). This avoids an assignment row for every shopper.
- **Profiles stay separate from permissions.** `delivery_partners` keeps KYC, vehicle and verification state. The `delivery_partner` role grants the rider permissions only while the profile is verified (the checker requires both).
- **One checker:** `access_private.has_permission(code, scope_id)`. It:
  - resolves on every call (no cache);
  - checks that the assignment is active and not expired;
  - checks the store status for store scope (suspended stores lose write permissions);
  - checks `aal2` when `requires_mfa`;
  - fails closed on an unknown code.
  The 025 `store_capability()` and 030 `require_admin()` become thin wrappers or disappear.

| Persona | Role (scope) | Example permissions |
|---|---|---|
| Customer | — (ownership) | own cart, addresses, orders, returns |
| Seller owner | `store_owner` (store) | all store permissions incl. `team.manage`, `bank.change`, `settlement.view` |
| Store manager | `store_manager` (store) | orders, cancel/review, catalog, price, stock, hours, dashboard |
| Seller staff | `store_staff` (store) | `orders.view`, `orders.advance`, `stock.adjust` |
| Delivery partner | `delivery_partner` (platform; later zone) | `delivery.claim`, `delivery.handover`, `delivery.complete` |
| Support staff | `support_agent` (platform) | read orders/stores/applications masked, notes, tickets |
| Application reviewer | `application_reviewer` (platform) | `application.review`, `store.verify_location` |
| Catalog moderator | `catalog_moderator` (platform) | `product.moderate` |
| Finance staff | `finance_operator` / `finance_approver` (platform) | create vs approve refunds/payouts; reconciliation |
| Ops admin | `ops_admin` (platform) | store suspend/reinstate, dispatch escalations |
| Security admin | `security_admin` (platform) | `access.grant_platform`, audit read |
| Super admin | `super_admin` (platform, break-glass) | everything; use alerts the other admins; 2 holders maximum |

Exact role-to-permission bundles are drafted in Stage 3 and are an owner decision (OD-08).

### A.4 Multiple roles without privilege escalation

| Rule | Mechanism |
|---|---|
| You cannot grant what you do not hold | `access_grant` requires `team.manage` (store) or `access.grant_platform` (platform), **and** the grantor must hold every permission in the role being granted, in that scope |
| No self-grant, no self-revoke of the last owner/super admin | Checks in `access_grant`/`access_revoke` |
| Exactly one active `store_owner` per store | Partial unique index |
| Ownership transfer | Separate two-party flow (current owner initiates, new owner accepts with aal2), deferred as contracts already note |
| Separation of duties | `sod_rules(role_a, role_b, mode)`: e.g. `finance_operator` × `finance_approver` cannot both be held by one person; `application_reviewer` cannot decide an application where they are the applicant or a member of that store; a rider cannot be offered an order from a store where they hold a store role |
| Platform grants | `aal2` + reason, and for `super_admin`/`security_admin` a second approver |
| Revocation is immediate | Checker reads assignments on every call; Realtime "context changed" ping makes clients refetch |
| Tokens carry no roles | JWT custom claims are **not** used for authorization (stale until refresh). The database is the source of truth |

### A.5 Migration path

1. Before hosting the Stage 3 bundle, replace 011's `store_staff`/`admin_users` tables with the `access_private` tables.
2. Ship **compatibility views** `public.store_staff` and `public.admin_users` (read-only, filtered to the caller) so bundle functions and contracts keep working. Rewrite `is_store_staff`/`is_admin` helpers to call `has_permission`. This also fixes MY-004 (title-based checks) and folds in 024 (revoke PUBLIC execute).
3. Contracts `roles.ts`: map `owner/manager/staff` → `store_owner/store_manager/store_staff`. The browser keeps using capabilities only for rendering.
4. Contract step later: drop the views when no caller remains.

Decision: [ADR-005](ARCHITECTURE_DECISIONS.md#adr-005).

---

## B. Inventory ownership

### B.1 What exists (VERIFIED)

- Hosted `offer_variant_stock(offer_id, product_id, variant_id, stock_quantity, in_stock)` holds **store-specific variant stock**, because `product_offers` is per store.
- 011 (unhosted) adds `product_offers.stock_quantity` for products without variants, and `order_create` branches between the two (`011_atomic_order_creation.sql:84–114`).
- The Customer App supports "no options" products in Product Details (handoff, 7 Nov).

### B.2 Options

| Option | Pros | Cons |
|---|---|---|
| Product-level stock | Simple for single-SKU items | Breaks as soon as a size is added; two code paths everywhere |
| Variant-level only, with a **default variant** for no-option products | One code path; matches Medusa (default variant, VERIFIED), Saleor and Vendure (stock keyed on variant, VERIFIED) | Needs a backfill and UI that hides a lone default variant |
| Both (today's 011) | No backfill | Every reservation, adjustment, report and test doubles; overselling bugs hide in the less-used branch |
| Seller-level (shared across a seller's stores) | Fits multi-store chains | MYOON sells from a physical boutique; delivery originates per store |

### B.3 Proposal

**One authoritative row per (store offer, variant).** `offer_variant_stock` evolves into `inventory_levels` with:
- `on_hand`;
- `reserved`, maintained by the reservation engine;
- a generated `available = on_hand − reserved`;
- `CHECK (on_hand >= 0 AND reserved >= 0 AND reserved <= on_hand)`.

Every product has at least one variant. A product with no options has one `is_default` variant whose label is hidden by the apps.

- **Reservations:** `inventory_private.reservations(id, level_id, quantity, quote_id/order_id, expires_at, status)`.
  - Online payments reserve at checkout confirm with a TTL.
  - COD converts directly at order creation.
  - Order confirm commits: `on_hand −= q`, `reserved −= q`, and a movement row is written.
  - Expiry and cancel release.
- **Movements:** an append-only ledger (`sale`, `release`, `adjustment`, `return_restock`, `correction`) with actor and request id, following Vendure's typed movements.
- **Overselling prevention:**
  - single-statement conditional updates (`UPDATE … SET reserved = reserved + q WHERE id = $1 AND on_hand - reserved >= q`), checking the affected row count;
  - multi-line orders lock levels in **sorted id order** to avoid deadlocks;
  - the whole reservation happens in the quote-confirm transaction;
  - a cron sweep releases expired reservations;
  - concurrency tests already exist for cart/orders (86 SQL test files) and are extended.
- **Not now:** multiple locations per store, seller-level pooled stock, backorders. Columns are not added for them (YAGNI); `inventory_levels` can gain a `location_id` later.

### B.4 Migration and compatibility

1. Do not host 011's `product_offers.stock_quantity`; edit 011 to use variant stock only.
2. Backfill: for each offer with no variant row, create a default variant + level (count of affected hosted products is **UNKNOWN**; Stage 2 checks with an aggregate-only query).
3. `get_product_details` keeps returning "no options" when the only variant is the default, so the Customer App needs no change. A regression test covers it.
4. Seller Portal inventory list shows the default variant as the product row.

Decision: [ADR-006](ARCHITECTURE_DECISIONS.md#adr-006). OD-04 updated to "evaluation proposed: unified variant model".

---

## C. Commission

### C.1 What exists (VERIFIED)

`021_online_payments_foundation.sql:920–931`:

```
v_commission   := round(q.subtotal_paise * 0.10)::bigint; -- standard 10% platform commission
v_net_boutique := q.total_payable_paise - v_delivery_fee - v_commission;
```

Problems:
1. Unapproved rate (CS-04).
2. Computed once per order inside payment confirmation, so it can't vary by category or store and can't be reversed per line on a partial return.
3. `round()` on numeric is half-away-from-zero; a rounding rule was never decided.
4. Net payout is derived from the GST-inclusive total, so tax on commission and marketplace tax withholdings (GST TCS, income-tax TDS on e-commerce operators) are not represented. Their rates and applicability are **UNKNOWN in this research**; Stage 8 must verify them from official sources.
5. Settlement happens before delivery and before the return window.

### C.2 Proposal

- **Policy versioning:** `finance_private.commission_policies(id, version, status ∈ draft/approved/retired, effective_from, effective_to, approved_by, approved_at, second_approver)`. Only one approved policy is effective at a time (exclusion constraint on the range).
- **Rules:** `commission_rules(policy_id, priority, store_id NULL, category_id NULL, promotion_id NULL, valid_from, valid_to, basis ∈ {percent_bps, fixed_per_unit_paise, fixed_per_order_paise}, value, min_paise, max_paise, applies_to ∈ {taxable_value, gross_value})`.
  - Resolution: most specific match wins (store + category > store > category > promotion window > default), with priority as tie-break.
  - Basis points avoid floats; integer arithmetic with an explicit rounding rule.
- **Snapshot per order line:** `order_item_commission(order_item_id, policy_id, rule_id, basis, rate_bps, base_paise, commission_paise, computed_at)`. It is written **once at order creation** and never recomputed. A later policy change affects only new orders.
- **Posting:** commission is a ledger posting (seller payable → commission revenue), recognised on delivery. A partial return posts a proportional reversal against the snapshot. Manual corrections are new adjustment entries, never edits.
- **Taxes on commission and withholdings** are separate ledger lines with their own versioned rate tables, filled only with owner/CA-approved values (Stage 8).
- **Initial state:** no rate is assumed. Until the owner approves a policy, the engine **refuses** to create online orders that need commission (fail closed), or uses an explicitly approved zero-rate policy if the owner chooses that (OD-01).

Decision: [ADR-008](ARCHITECTURE_DECISIONS.md#adr-008).

---

## D. Seller onboarding backend

### D.1 Screen-to-backend map

| Screen (route) | Data captured (from ports, VERIFIED) | Owning domain | Storage (PROPOSED) | Verification | Sensitive |
|---|---|---|---|---|---|
| 1 `/register` | Mobile + OTP, email + code | Identity | Supabase Auth user (phone + email confirmed). No application row yet | Phone OTP via SMS provider (OD-06); email OTP | Phone, email |
| 2 `/onboarding/business` | Business type, GST/non-GST, GSTIN, legal/trade name, state code, taxpayer type; PAN name, PAN, enrolment id for non-GST | Seller onboarding | `application_sections('business_tax')`. PAN encrypted or tokenized, masked on read; GSTIN plain (public registry data) | Format + check digit now (exists in contracts); registry verification via provider later (OD-07) → `verification_checks` | PAN |
| 3 `/onboarding/store` | Store name, categories, logo, storefront photo | Seller onboarding → Store on approval | Section `store_profile`; images in private bucket `onboarding/{application_id}/…`, copied to public store media on approval | Moderation by reviewer | — |
| 4 `/onboarding/location` | Address, landmark, weekly hours (incl. overnight) | Seller onboarding → Store | Section `location_hours` | Reviewer sets `location_verified` | Address |
| 5 `/onboarding/bank` | Holder name, account number, IFSC | Seller onboarding → Payouts | **Preferred:** pass the number once through an Edge Function to the payout provider's beneficiary API; store provider reference + `•••• last4` + IFSC + holder name. **Fallback** (no provider yet): application-level encryption with the key in Edge secrets, never in the DB | Penny-drop / beneficiary validation via provider (UNVERIFIED API, S1-21) | Account number |
| 6 `/onboarding/review` | Read-only summary + agreement acknowledgment | Seller onboarding | `agreement_acceptances(user, agreement_version_id, accepted_at, client_info)`; `agreement_versions(version, content_hash, effective_from)`. Text is owner/legal-provided (OD-10) | — | — |
| 7 (not started) | Submit + status | Seller onboarding | `seller_application_submit` freezes an `application_revision` snapshot of all sections | Completeness validation server-side | — |

### D.2 Lifecycle (state machine)

`draft → submitted → in_review → (changes_requested → submitted)* → approved | rejected`. `withdrawn` is reachable from `draft`, `submitted` and `changes_requested`.

After approval, the store has its own lifecycle: `pending_activation → active ↔ suspended → closed`.

- **Draft persistence:** each section saved independently with a revision number (compare-and-set). Resuming means reading all sections.
- **One live application per user**, enforced by a partial unique index (025).
- **Duplicates across users:** unique index on a keyed hash (HMAC with a server pepper) of GSTIN and of PAN among live/approved applications. This detects re-use without exposing values.
- **Changes requested:** reviewer comments per section; only the flagged sections are editable; resubmission creates a new revision; history is preserved.
- **Approval transaction:** store + `store_owner` assignment + hours + tax profile (verified or unverified) + beneficiary link + status events + audit + outbox, all in one transaction (03a §4).
- **Activation:** separate from approval if the owner wants a checklist first (e.g. at least one approved product); OD-11.
- **Bank change after approval:** step-up (re-OTP/aal2) → new beneficiary → verification → payout hold for N days (OD-12) → notification to owner phone + email → audit.
- **Suspension/reactivation:** admin RPC with reason; suspended store loses write permissions and goes invisible to customers; in-flight orders continue (S0 §8.2).

### D.3 Retiring `/apply` safely

Today `/apply` is the working (fixture) submission and Screens 2–6 hand back to it (`routes.tsx` comments, VERIFIED).

1. Extend the 025 application contract into the section model (contracts package). Keep `SellerApplication` readable as a projection of the sections.
2. Build section RPCs + submit; switch Screens 2–6 from fixture ports to them (Stage 4 implementation, owner-approved).
3. Ship Screen 7 (owner design approval first).
4. Put `/apply` behind a flag that redirects to the first incomplete screen; keep `/apply/status` until Screen 7's status view replaces it.
5. Remove `/apply` and its contract fields once no live draft uses the old shape (no live data exists today, so the cost is code only).

Decision: [ADR-009](ARCHITECTURE_DECISIONS.md#adr-009).
