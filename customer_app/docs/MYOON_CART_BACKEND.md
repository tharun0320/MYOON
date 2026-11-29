# MYOON Cart backend — local implementation and approval report

7 November 2026. Local implementation only. No hosted database/Storage changes,
no physical-phone operations, no proposal007, no commit or push. Hosted Cart is
disabled by default; the owner must approve migration and activation separately.

## Architecture and integration

The existing CartController remains the sole Riverpod source for badges, saved
store carts, quantities, subtotals and loading/error state. CartRepository adds
a local persistence/RPC boundary without a second cart state system. Main enables
persistence in both existing root ProviderScopes. Independent preview/test
containers retain the in-memory adapter unless explicitly enabled.

Guest selections use the already installed SharedPreferences dependency under
`myoon.cart.guest.v1`. Only product display snapshots, actual offer/variant IDs,
quantity, observed price and pending request journals are persisted. Server cart
snapshots are memory-only. Guest reload resolves current product facts; missing,
unknown or unavailable products remain visible and removable with an issue.
Disk writes are serialized; failed persistence rolls back the visible mutation.

Successful sign-in loads the authenticated cart and merges the full guest
snapshot atomically. Duplicate offer/variant lines combine. Server items remain.
Any invalid line, stock or limit conflict rejects the entire merge; Flutter
keeps all guest selections and explains retry/review. Nothing is silently
clamped or dropped. UUID+payload journals survive process restart and uncertain
responses. An uncertain merge or ordinary mutation stays bound to its account;
another account cannot replay it. Account changes discard visible server state
and old asynchronous results. Reconciliation may require signing back into the
original account; this intentional restriction prevents shared-device leakage.

`MYOON_CART_BACKEND` plus the existing approved-development flag gates live RPCs.
No environment/launch configuration was edited to enable it. With the gate on,
the existing auth redirect permits only public discovery/product/store and Cart
paths for guests. Account, Orders, Wishlist, Checkout, addresses and recovery
remain protected. With the gate off existing navigation permissions are unchanged.
No auth UI, validators or sign-in mechanisms were rebuilt.

Product Details continues using its existing Add to Cart callback and animation.
Only optional offer-ID metadata was added to its domain model/live mapper; its
screen design and actions are untouched. Cart line variants are nullable, so
non-configurable products retain their real offer without artificial variants.
Existing widgets/Checkout rendering received mechanical nullable access updates.

Quantity, remove/Undo, clear-one-store, loading skeleton, retry, cart badge,
current-price warnings and integer-paise subtotals use the existing controller
and components. Existing 200 ms numeric/skeleton transitions and purchase
animations remain intact. Persistence/sync copy changes with the active mode;
merge retry is exposed without hiding saved guest lines.

## Database proposal and RPCs

[Proposal008](../supabase/proposals/008_cart.sql) is SQL for a future
version-controlled migration. Existing six migrations remain unchanged; proposal
007 is unrelated and unexecuted. The local harness applies008 as one transaction.

- `customer_carts`: one unique `(user_id,store_id)` cart, multiple stores allowed.
- `cart_lines`: real offer/product and optional variant/product composite FKs,
  quantity1..10, observed-price warning baseline, customer/cart ownership FK.
  `UNIQUE NULLS NOT DISTINCT(cart_id,offer_id,variant_id)` handles absent variants.
- `cart_private.requests`: per-user request UUID and canonical-payload SHA-256.
  Request IDs are not automatically expired; retention needs review before scale.

| Public RPC | Behavior |
| --- | --- |
| cart_get() | Own current lines, authoritative prices/stock and RLS-visible product details |
| cart_mutate(operation,request_id,offer_id?,variant_id?,quantity?,store_id?) | add, set_quantity, remove, clear_store, refresh, restore |
| cart_merge_guest(request_id,items) | Atomic validated merge; UUID retries apply deltas once |
| cart_validate(store_id) | Revalidate exactly one store; no order/reservation/checkout creation |

Every mutation/merge locks the caller's existing profile row across all stores.
This serializes first-cart creation, total-line counts, duplicate additions and
retry markers. Restore is a no-op if another client has already re-added the
line. Refresh explicitly acknowledges the current server price; normal quantity
changes preserve price-change warnings. Client prices/totals/stock never decide
commercial values. Responses set `can_checkout=false` throughout this stage.

Server/guest limits:10 units per line,50 distinct lines across all stores. Unknown
variant numeric stock blocks new additions/increases and validation. Existing
stale lines remain and may be reduced or removed. Products without variants use
their authoritative offer flag; in_stock true with no numeric quantity allows
one unit only, a policy cap rather than an invented stock quantity. Future
checkout must revalidate fulfillment; no inventory is reserved by Cart.

RLS covers all three new tables. Customers can SELECT only their own carts and
lines and have no direct cart DML/TRUNCATE or request-table privileges. Public
RPC wrappers use SECURITY INVOKER so product/review hydration retains caller RLS.
Narrow private SECURITY DEFINER entry points are necessary to perform controlled
writes; they enforce auth.uid ownership, fixed empty search paths, qualified
relations, strict input checks and minimal EXECUTE grants. Internal helpers with
owner arguments are not customer-executable. No catalog/inventory writes occur.

## Verification and evidence

Evidence: [artifacts/cart_backend](../artifacts/cart_backend/).

The disposable Supabase PostgreSQL17.11 database loaded migrations001006 in order,
then008 with psql -1. Final local checks:82 behavior assertions,82 repeated after
recovery,2 rollback assertions and22 concurrency assertions across five real
overlapping-session races: **188 passed,0 failed**. Intentional rejected SQL
sessions are expected race assertions. Tests cover ownership/RLS/ACLs, invalid
identity/input, null variants, stock/prices, limits, atomic/idempotent merge,
price acknowledgement, unpublished review isolation, moved offers and Undo.
The initial missing-RPC red test is retained separately. The harness starts no
host port, uses no hosted credentials and stops its dedicated container afterward.

Flutter consumes an exported actual authenticated local cart_get response in a
parser contract regression. Repository tests cover restart, disk failure,
account switches, merge rejection/ack loss, UUID retry identity, current prices,
limits and nonvariant offers. Existing Cart/Product Details/Home/Search/Categories
tests are retained; final analyzer/full-suite/device results are recorded below.

Final automated Flutter verification: `flutter analyze --no-pub` clean;
`flutter test --no-pub` **906 passed,0 failed**, including the actual SQL response
parser, gated guest-route security and existing Cart/Product/Home/Search/Category
regressions. The first full run found the old preview toast wording changed;
that wording was restored for the disconnected adapter, and the final full run
passed. No failing assertion was removed or relaxed.

Pixel8 local integration: **1 scenario passed,0 failed**. It used the real Android
SharedPreferences plugin with an isolated test key, added a guest line, changed
quantity, removed/Undid it, recreated the repository/provider scope and forced a
native storage reload before verifying quantity, identity and exact paise total.
Two screenshots under artifacts/cart_backend/screenshots were saved; the
restored Cart image was inspected with no overflow or design change. This is
repository/scope recreation with native disk reload, not an automated OS process
kill/relaunch test. The normal app cart key and physical phone were untouched.
Hosted sign-in merge is not claimed from this local emulator scenario.

## Task files

New repository: `lib/features/cart/data/cart_repository.dart`. Cart domain and
integration changes: cart_models, cart_preview_policy, cart_controller,
cart_screen status/retry copy, and nullable access in cart_item_card. Main and
the existing auth redirect/router wire persistence and gated guest access.
ProductDetails model/live mapper add only offer-ID metadata. Checkout screen
nullable access preserves its existing design. No Product Details screen edit.

New tests: cart_repository_test, cart_guest_access_test, cart_sql_contract_test
and its exported local JSON fixture; cart_backend_local_test and driver.
Existing cart_navigation_test uses a host-only preferences mock; the Android
integration uses the real plugin. test/support/cart_journey has mechanical
nullable variant access. New SQL tests/harness are cart_local_only,
cart_rollback_local_only, cart_concurrency_setup_local_only and
cart_run_local_only.ps1. Proposal008 and this report/status/handoff complete the
task delta. Other dirty Cart UI/shared files predate this backend task and remain.

## Rollback, dependencies and hosted approval

Rollback was rehearsed locally inside a rolled-back transaction; all001006
objects survive and Cart behavior passes again after recovery. Before any future
hosted rollback, disable the live gate, export customer cart/request data and
obtain approval for the data-preserving recovery plan. Remove only008-owned
public functions, cart_private objects and the two cart tables. Exact script:
[rollback rehearsal](../supabase/tests/cart_rollback_local_only.sql).

Cart UI has existing uncommitted dependencies on AppMotion, AnimatedNumber,
Skeleton/CartSkeleton and approved status colors. A future focused commit must
review `lib/core/theme/app_colors.dart`, `lib/core/widgets/store_card.dart`
(StoreOpenStatusBadge), the existing store-status companion changes/tests and
the approved Cart UI files. These dependencies were preserved. ProductCard
distance formatting/test changes are unrelated and must remain excluded.
The pre-task patch/status and relevant baseline copies are saved under evidence.

Before hosted approval: review008 and its hash, PostgreSQL compatibility,
function ownership/grants, target dev project/migration history and backup plan.
Then generate a versioned migration with the existing workflow; apply only to
wearnow-customer-dev after approval. Review PostgREST exposure and run real JWT,
cross-account, sign-in merge and physical-phone acceptance before enabling the
live gate in the approved development launch config. No hosted behavior is
claimed from mocked Flutter RPCs or SQL sessions with simulated auth claims.

Checkout quotes, delivery fees, reservations, orders and payments remain outside
scope. Cart data is current, not an immutable checkout quote. Hard deleting
referenced catalog rows is intentionally restricted to prevent silent cart loss;
admin cleanup/export needs an explicit procedure. Approval and hosted end-to-end
verification remain pending. Do not start another screen.
