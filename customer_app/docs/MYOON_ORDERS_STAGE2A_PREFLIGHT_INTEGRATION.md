# Orders Stage 2A — Hosted Preflight & Flutter Integration

12 November 2026 (Claude). Repository: `C:/Users/Tharun/customer_app`.

**Read-only hosted preflight + local Flutter adapter only. Nothing was deployed.**
No hosted write, migration, Auth change, new project, Cashfree call, order creation,
payment-state change, commit or push. Place Order stays disabled. Hosted Orders
deployment stays on **HOLD**.

## 1. PostgREST version (deliverable 1)

**Hosted PostgREST = 14.18** (observed 2026-11-11 19:26:52 UTC).

| Evidence | Value |
|---|---|
| `pg_stat_activity.application_name` for every `authenticator` connection (4 live connections) | `PostgREST 14.18` |
| Any connection whose `application_name` matches `%postgrest%` | `PostgREST 14.18` only |

PostgREST sets `application_name` itself to `PostgREST <version>` on its pool connections,
so this is direct evidence from the running server, not an inference from PostgreSQL.
It matches the Step 7J result (10 Nov). The OpenAPI root (`GET /rest/v1/`) was not
used because it needs a secret key.

**Gate result:** the owner's 10 Nov decision requires hosted 16.x before deployment.
14.18 < 16.x → **NO-GO, HOLD continues**. No upgrade attempted or proposed by the agent.

## 2. Orders backend compatibility report (deliverable 2)

### Hosted prerequisites (`wearnow-customer-dev`, `lwjkngivfhgkliqiucwv`)

Re-ran the deployment bundle's own guard checks as plain `SELECT`s:

| Requirement (bundle guard) | Hosted | Result |
|---|---|---|
| PostgreSQL 17 | 17.11 (`170011`, Supabase `17.11.0.003`, aarch64), `ACTIVE_HEALTHY`, ap-south-1 | PASS |
| 13 baseline tables present and owned by `postgres` (profiles … store_tax_profiles) | 13/13 present, all `postgres` | PASS |
| Migration `20261109122703_checkout_quotes` recorded | yes — 9 migrations, identical list to 7J | PASS |
| `orders_private` schema absent | absent | PASS |
| 15 public relation names free | 0 collisions | PASS |
| Public `order*/rider*/dispatch*/notification*/admin_*` functions absent | none | PASS |
| `product_offers.stock_quantity` absent | absent | PASS |
| Activity | 1 active session, 0 transactions > 5 min, 0 replication slots | PASS |
| Extensions | plpgsql, pgcrypto, uuid-ossp, postgis 3.3.7, pg_stat_statements, supabase_vault; **pg_cron / pg_net not installed** (preloaded, 1.6.4 / 0.20.4 available) | OK for schema-only; blocks scheduler/notifications |
| Role timeouts | anon 3 s; authenticated 8 s; authenticator 8 s + lock 8 s | unchanged |
| **PostgREST ≥ 16.x (owner gate)** | **14.18** | **FAIL → HOLD** |

Only catalog metadata was read. No customer rows were read.

### Deployment artifact integrity (local)

`supabase/deployments/orders_stage3_v1/` re-hashed today; all match the Step 7J record:
bundle `82c6387c…0968`, emergency rollback `7ff52256…5996`, manifest `31de9af0…782f`.
Proposals 011–020 prefixes unchanged (`afee4aea`, `c83acba2`, `8a93766e`, `21c69659`,
`c28db88f`, `15665d03`, `232c8f99`, `356e7080`, `ac4f094d`, `8533edc2`, `8ea98e57`).

### Migration order and dependencies

Unchanged from Step 7J (strict order; later files redefine earlier functions, e.g.
`format_order` 012→016, `create_dispatch_wave` 015→018, `cron_dispatch_worker` 017→020):
011 foundation → 011 atomic COD → 012 history/details → 013 cancellation → 014 seller
fulfillment → 015 dispatch → 016 rider acceptance → 017 fallback/outbox → 018 handover →
019 delivery/COD → 020 hardening. 021/022 (online payments) are **not** part of this bundle.

### Contract findings relevant to the Flutter integration

1. **Read RPCs used:** `public.orders_list(p_limit int, p_offset int)` and
   `public.order_details(p_order_id uuid)` (012; `format_order` final body from 016).
   Both are `SECURITY INVOKER` wrappers over `orders_private` definers, `authenticated`
   only, identity from `auth.uid()`; the client never sends a user id.
2. **Details scope is wider than the list:** `order_details_owned` also returns orders
   to store staff and admins. The list is strictly `user_id = auth.uid()`. The payload has
   no `user_id`, so the app cannot tell a staff-visible order from an owned one. Harmless
   while no `store_staff`/`admin_users` rows exist; before staff accounts exist, consider
   a customer-only details RPC (new SQL, needs approval).
3. **Proposal 021 compatibility blocker:** 021 widens `payment_method` to `online_*` and
   `payment_status` to `refund_pending`/`refunded`. The existing Flutter contract parser
   fails closed on any non-COD order, so one online order would make the whole history
   page an "invalid response" error. The parser must gain online-payment support before
   021 is deployed. Refund statuses already map safely to "Status unavailable".
4. **Not-deployed signal:** with the RPC absent PostgREST answers `PGRST202` (HTTP 404);
   the adapter maps this, `PGRST106`, `42883` and a bare `404` to an explicit
   *unavailable* state.
5. **Conflict retries on 14.18:** reads are `STABLE`, lock-free and not affected by the
   14.18 retry behaviour in practice; the adapter's own retry (2 max) covers transient
   read failures only. The 14.18 issue still applies to the mutation RPCs, which this
   stage does not call.

### Rollback and recovery requirements (unchanged from 7J, still required)

1. Manual logical backup (`pg_dump` schema + data) immediately before deployment, stored
   off-project with SHA-256 recorded; Free plan backup/PITR availability is UNKNOWN.
2. Record the 9-row migration list and a schema-only dump for comparison.
3. Deploy in a quiet window; the bundle's 5 s lock timeout aborts rather than queueing.
4. Recovery ladder: failure during apply → automatic full rollback (one transaction);
   applied but unused → emergency rollback script (separate approval); any Orders row
   exists → forward-fix only.
5. Real-world events (cash collected, parcel handed over) are recovered operationally.

## 3. Flutter files modified (deliverable 3)

| File | Change |
|---|---|
| `lib/features/orders/data/supabase_orders_repository.dart` | **new** — live adapter, flag, error mapping |
| `lib/features/orders/presentation/providers/orders_provider.dart` | `ordersRepositoryProvider` now selects the live adapter when enabled + configured + signed in; new `ordersBackendEnabledProvider`, `ordersRpcProvider` |
| `lib/features/orders/domain/orders_failure.dart` | new `OrdersFailureKind.unavailable` + message |
| `lib/features/orders/domain/models/orders_api_contract.dart` | COD payment status shown as customer labels (Pending collection / Collected / Voided / Status unavailable) instead of raw codes |
| `lib/features/orders/presentation/screens/orders_screen.dart` | existing error slot shows the unavailable / sign-in / account-changed message; same layout |
| `lib/features/orders/presentation/screens/order_details_screen.dart` | existing error view shows "Order details are not available yet" for undeployed RPCs |
| `test/features/orders/supabase_orders_repository_test.dart` | **new** — 40 tests |

`dart format` also re-wrapped three already-modified files (whitespace only, no code
change): `order_list_entry.dart`, `order_details_sections.dart`, `order_status_badge.dart`.

## 4. Repository implementation summary (deliverable 4)

- **Activation:** `--dart-define=MYOON_ORDERS_BACKEND=true` **and** the existing
  `WEARNOW_NEW_DEV_AUTH_APPROVED`, a configured `ConnectedAuthRepository` and a signed-in
  user. Default off — without it the app keeps `EmptyOrdersRepository` (current behaviour).
- **Session / scope:** RPC via the existing `Supabase.instance.client`; customer scope is
  enforced by the server through `auth.uid()`. The repository is bound to one user id and
  checks the live session before and after every call; a mismatch (logout or account switch
  mid-request) drops the response with `accountChanged`.
- **No stale orders:** the provider is keyed on `ordersAccountProvider`; any auth change
  rebuilds it, and the existing feed/details providers reset to loading. Logout returns the
  empty repository.
- **History:** `orders_list` with `p_limit`/`p_offset`, parsed by the existing strict
  `OrdersPage` contract; server pagination echo must match the request.
- **Details:** `order_details` with a lower-cased UUID; non-UUID ids (e.g. preview ids)
  return not-found without a request; a response for a different id is rejected.
- **Statuses:** the existing contract parser maps the 7 order statuses + legacy `shipped`;
  anything else becomes "Status unavailable". Payment status stays separate from
  fulfilment and is never inferred (Delivered + pending_collection stays "Pending collection").
- **Errors:** 12 s timeout per attempt; read-only retry max 2 for serialization, deadlock,
  timeout and connection; no retry for unavailable/auth/input. Server messages are never
  shown. Mapping: `PGRST202`/`PGRST106`/`42883`/`404` → unavailable; `42501`/`PGRST301-303`/
  `401`/`AuthException` → sign in again; `57014`/`PGRST003`/`504` → timeout;
  socket errors/`502`/`503`/`PGRST000-002` → connection; malformed JSON → invalid response.
- **Mutations:** none. `cancelOrder` refuses locally without contacting the backend;
  cancellation remains preview-only. No create, payment, rider or Cashfree call exists.
- **Design:** no layout change; only the copy inside the existing error slots varies.

## 5. Tests (deliverable 5)

| Check | Result |
|---|---|
| New focused suite `supabase_orders_repository_test.dart` | 40/40 passed |
| Full Flutter suite | 1298/1298 passed (section 8) |
| `flutter analyze` | No issues |
| Android debug build | built (section 8) |

## 6. Remaining blockers (deliverable 6)

1. Hosted PostgREST 14.18; owner gate requires 16.x (platform-managed; no agent upgrade).
2. Manual logical backup not taken (needs approval at deployment time).
3. Deployment channel not chosen (`psql -f` rehearsed; migration-API path not rehearsed).
4. Hosted JWT/HTTP acceptance (Step 7G matrix) not run on hosted.
5. 021 parser support for online payments (finding 3) before any 021 deployment.
6. Customer-only details scope decision (finding 2) before staff/admin accounts exist.
7. Live-device verification of `MYOON_ORDERS_BACKEND=true` against deployed RPCs is only
   possible after deployment; today the flag would show the unavailable state.
8. COD permissions, staff/rider/admin/zone data, pg_cron scheduler, FCM sender, Place Order
   and Cashfree all remain HOLD.

## 7. Proposed hosted deployment plan (deliverable 7 — for separate approval)

Prerequisite: a repeated read-only preflight shows hosted PostgREST **16.x**.

1. Re-run this preflight (version, guard checks, hashes, activity) the same day.
2. Owner approves the backup; take `pg_dump` schema+data off-project and record SHA-256.
3. Apply `orders_stage3_v1.sql` exactly as hashed via the approved channel in a quiet window
   (single transaction; guard + 11 segments + post-check).
4. Record migration history as approved (one row, e.g. `orders_stage3_v1`), mirror in
   `supabase/migrations/`.
5. Post-deploy read-only verification: object counts, RLS, grants (no `anon`), advisors,
   `cod_permissions` empty, no cron jobs; `orders_list` as a signed-in test user returns
   an empty page.
6. Build with `MYOON_ORDERS_BACKEND=true` and verify on the Pixel 8 emulator: empty history,
   logout/account-switch, offline. Place Order stays disabled.
7. Stop for owner review before any COD permission, Place Order, scheduler or payment work.

## 8. Regression evidence

Logs in `artifacts/stage2a_orders/` (git-ignored).

| Check | Result |
|---|---|
| `flutter analyze` (whole project) | No issues |
| Focused Orders suite (`test/features/orders`, incl. 40 new) | 203/203 passed |
| Full Flutter suite (first run) | 1297 passed, **1 failed** — `orders_screen_test` "debug preview controls stay unavailable…": the new provider read auth state even with the flag off, and that test's stub auth throws on any access. Fixed by checking the flag first, so flag-off is byte-for-byte the old path. |
| Full Flutter suite (rerun after fix) | **1298/1298 passed** (1258 Stage 1 baseline + 40 new) — `full_test_rerun.log` |
| Stage 1 Store/Nearby tests (`test/features/stores`, `nearby_stores`, `nearby_products`) | 93/93 passed; no Stage 1 file was modified |
| Android debug APK | built (`build/app/outputs/flutter-apk/app-debug.apk`) — `build_debug.log` |
| Device run | not run: with the RPCs undeployed a device run can only show the unavailable state, which the widget tests cover; live verification belongs to deployment step 6 |
| AI docs validator (`scripts/ai/Test-AiSystem.ps1`) | PASS (20 skills, 617 local links) |
