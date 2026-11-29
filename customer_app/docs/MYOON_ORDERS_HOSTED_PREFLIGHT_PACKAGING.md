# Orders Step 7J — Hosted Preflight & Migration Packaging

10 November 2026 (Claude). Canonical repository: `C:/Users/Tharun/customer_app`.

**READ-ONLY HOSTED AUDIT + LOCAL PACKAGING ONLY. Nothing was deployed.**
No hosted write, migration, upgrade, Flutter change, feature flag, phone action, Cron/FCM,
commit or push. Hosted read-only access (project metadata + `SELECT`-only catalog queries)
was authorized by the owner in chat for this step.

## Recommendation: NO-GO today; conditional GO for a schema-only dev deployment

The package is locally ready (33/33 checks, 1,105/1,105 regression assertions). Hosted
deployment stays **NO-GO** until the three owner items in section 7 are closed. Even after
deployment, **Place Order and COD stay disabled** — they need their own approval.

## 1. Hosted read-only findings (`wearnow-customer-dev`, ref `lwjkngivfhgkliqiucwv`)

| Item | Hosted value | How verified |
|---|---|---|
| Project | `ACTIVE_HEALTHY`, ap-south-1, GA channel, org plan **Free** | connector project/org metadata |
| PostgreSQL | **17.11** (Supabase `17.11.0.003`, aarch64) | `version()`, project metadata |
| PostgREST | **14.18** | `pg_stat_activity.application_name` of the `authenticator` connection = `PostgREST 14.18` |
| OpenAPI root version | UNKNOWN (root needs a secret key; not used) | `GET /rest/v1/` → 401 with the publishable key |
| Exposed schemas | `public`, `graphql_public` only | PostgREST `PGRST106` hint for `orders_private` and `checkout_private` |
| Migration history | 9 rows, `20261029172036` … `20261109122703_checkout_quotes`; identical to `supabase/migrations/` | `supabase_migrations.schema_migrations` |
| Branches | none | connector |
| Extensions installed | plpgsql 1.0, pgcrypto 1.3, uuid-ossp 1.1, postgis 3.3.7 (`extensions`), pg_stat_statements 1.11, supabase_vault 0.3.1 | `pg_extension` |
| Not installed | **pg_cron** (1.6.4 available; worker preloaded, extension not created), **pg_net** (0.20.4 available), pg_graphql | `pg_available_extensions` |
| Orders objects | **none**: no `orders_private` schema, none of the 15 public tables, none of the 35 public functions, no `product_offers.stock_quantity` | catalog queries, `GET /rpc/order_create_cod` → 404 |
| Similar names | `store_delivery_zones`, `store_delivery_policies` (Checkout) — distinct from new `delivery_zones` | catalog |
| Baseline tables | 26 tables, all owned by `postgres`, all RLS-enabled; `anon` reads catalog tables only; customer tables grant `authenticated` SELECT only | `pg_class` |
| Default privileges | new `public` tables/functions/sequences made by `postgres` are granted to `anon`, `authenticated`, `service_role` by default | `pg_default_acl` (identical locally) |
| Timeouts | `anon` statement 3 s; `authenticated` statement 8 s; `authenticator` statement 8 s + lock 8 s; global statement 120 s, lock 0, idle-in-transaction 0, deadlock 1 s | `pg_settings`, `pg_db_role_setting` |
| Deploy role | `postgres`: not superuser, BYPASSRLS, CREATEROLE (same as local image) | `pg_roles` |
| Activity | 1 active session, 0 long transactions, 0 replication slots | `pg_stat_activity` |
| Advisors (security) | INFO: 8 tables RLS-without-policy (intended, private); WARN: leaked-password protection off — both pre-existing | connector advisors |
| Backups | WAL archiving on (299 segments archived, 0 failures). Restorable backups / PITR: **UNKNOWN** — not verifiable with the available read-only tools; the org is on the Free plan, so assume no usable backup | `pg_stat_archiver`, org plan |

Customer row contents were not read. Only catalog metadata and planner row estimates were queried.

**Key consequence:** hosted PostgREST is 14.18, the version Step 7H showed silently retries
genuine `40001`/`40P01` conflicts server-side. The client-visible bounded-retry contract
verified on 16.5 does **not** hold on hosted today. Each attempt is capped by the 8 s
statement timeout, and Proposal 020 raises permanent business errors as `55000` (never
retried), but the number of server retries is not bounded by PostgREST itself.

## 2. Migration dependency and collision analysis

Strict order (later files redefine functions from earlier ones, e.g. `create_dispatch_wave`
015→016→017→018, `cron_dispatch_worker` 017→018→020):

| # | Area | Source (approved SHA-256 prefix) | Adds |
|---|---|---|---|
| 01 | Orders foundation | `011_orders_foundation.sql` `c83acba2` | `orders_private`; 9 public tables; `product_offers.stock_quantity` |
| 02 | Atomic COD order creation | `011_atomic_order_creation.sql` `afee4aea` | `cod_permissions`, `creation_receipts`, `order_create_cod` |
| 03 | History and details | `012_…` `8a93766e` | `orders_list`, `order_details` |
| 04 | Cancellation | `013_…` `21c69659` | cancel/review RPCs |
| 05 | Seller fulfillment | `014_…` `c28db88f` | confirm/pack/ready RPCs |
| 06 | Delivery dispatch | `015_…` `15665d03` | zones, config (1 seed row), presence, offers |
| 07 | Rider assignment | `016_…` `232c8f99` | assignment events, claim/withdraw/revoke |
| 08 | Dispatch fallback + outbox | `017_…` `356e7080` | escalations, device tokens, outbox, `dispatch_cron_tick` |
| 09 | Boutique handover | `018_…` `ac4f094d` | handover requests, pickup events |
| 10 | Delivery completion (COD) | `019_…` `8533edc2` | delivery codes, attestations, receipts |
| 11 | Security hardening | `020_…` `8ea98e57` | token transfer, delivery attempts, recovery; `55000` contract |

- **Totals:** 30 tables (15 public, 15 private), 93 functions (35 public RPCs, 58 private), 1 schema.
- **Collisions with hosted:** none (tables, functions, schema, column).
- **Baseline impact:** no baseline function is replaced; no baseline table is altered except
  the additive nullable `public.product_offers.stock_quantity` (+ its check). Verified by a
  catalog fingerprint of 631 baseline objects: 0 changed, 0 removed.
- **Ownership:** all new objects are created by and owned by `postgres`, matching the baseline.
- **Not idempotent by design:** 011b and 020 use plain `create`; the guard refuses a second run.
- **No destructive DDL on existing objects.** The only `drop` statements are `drop … if exists`
  on triggers/policies/one constraint of tables created inside the same bundle.
- **Top-level DML:** one seed row (`delivery_dispatch_config 'default'`). Deletes/updates of
  carts, stock and quotes exist only inside `order_create_cod`, which cannot succeed while
  `cod_permissions` is empty.
- **No `cron.schedule`, no `pg_net`/HTTP call, no extension creation** anywhere in 011–020.
- Proposal headers still say "LOCAL ONLY / not a hosted migration". They are preserved
  byte-for-byte; hosted use is granted only by a separate owner approval.

## 3. Proposed deployment artifact

`supabase/deployments/orders_stage3_v1/` (built by `scripts/checkout/Build-OrdersDeploymentPackage.mjs`):

| File | SHA-256 |
|---|---|
| `orders_stage3_v1.sql` (288,407 bytes) | `82c6387ca6499e54037c07cd5cb6902d4631baeb9f893da3bcef93bc2ce70968` |
| `orders_stage3_v1_emergency_rollback.sql` | `7ff52256cc58269aae888de3db2517e87fe46fbff9f692b6bce86b0bb01e5996` |
| `manifest.json` (segment offsets and hashes) | `31de9af0422af90823f39d491c45e1d3a67a4be4f55e23958d7d9a3ab8ce782f` |

The bundle is one explicit transaction (`begin … commit`, `lock_timeout 5s`, `statement_timeout 120s`):

1. **Guard** — PostgreSQL 17, role `postgres`, baseline tables present and owned by `postgres`,
   migration `20261109122703` recorded (when the history table exists), no Orders name collision.
2. **Eleven segments** — the approved proposals, byte-identical (each re-hashed inside the bundle).
3. **Post-check** — exact object counts, no baseline object dropped, RLS on every new table,
   no `anon` privilege on new relations or API functions, every `SECURITY DEFINER` function pins
   `search_path`, `cod_permissions` empty, no Orders cron job. Any failure rolls everything back.

The proposal files, their hashes and `supabase/migrations/` are unchanged. The bundle was not
placed in `supabase/migrations/` because it is not applied.

## 4. Local regression results

Runner: `scripts/checkout/Run-OrdersDeploymentPackageVerification.mjs`. Evidence:
`artifacts/orders_deployment_package/`. Two fresh `--network none`, tmpfs-only containers of
`public.ecr.aws/supabase/postgres:17.11.0.006` (retained: `myoon-pkg-a-20261110122119`,
`myoon-pkg-b-20261110122119`). **33/33 checks passed.**

| Area | Result |
|---|---|
| Reproducibility | two builds byte-identical; disk = fresh build; manifest and segment hashes match |
| Clean apply | success in 0.7 s on the 9-migration baseline |
| Equivalence | schema fingerprint after the bundle = fingerprint after applying 011–020 one by one (1,400 objects) |
| Baseline preservation | 631 baseline objects: 0 changed, 0 removed; only `product_offers.stock_quantity` + check attached |
| Failure mid-deployment | injected error, client not stopping on errors → database identical to baseline |
| Guards | name collision, wrong role, second application all refused with no change |
| Rollback of unused deployment | emergency script restores the exact baseline fingerprint; re-apply reproduces the same schema |
| Rollback with data | refused once any Orders row exists |
| Regression suite | **24 suites, 1,105 assertions, 0 failures** (Checkout 299, Addresses 105, Cart 82, Orders/dispatch/handover/delivery/hardening 619) |
| Preservation | 31 SQL hashes unchanged; 43 prior containers untouched |

Not rerun in this step: the PowerShell concurrency runners and the JWT/PostgREST HTTP
acceptance (Steps 7F–7H). They exercised the same SQL, which the fingerprint check shows is
identical. Local image is `17.11.0.006` x86_64; hosted is `17.11.0.003` aarch64 (same 17.11
engine, same extension versions, same default privileges and role timeouts). Four historical
suites ran through the same reviewed 020-contract adapter used in Steps 7F–7I. Four containers
from my own failed first attempts (script bugs) were removed; nothing pre-existing was touched.

## 5. Safety review

| Requirement | Status | Evidence |
|---|---|---|
| Checkout Stage 2 unchanged | PASS | fingerprint: 0 baseline changes; 299 checkout assertions |
| Profiles, carts, addresses untouched | PASS | no DDL/DML on them at deploy time; 187 cart/address assertions |
| Historical Orders data and audit protected | PASS | tamper triggers tested; rollback script refuses when rows exist |
| Private schemas not exposed | PASS | hosted exposes only `public`, `graphql_public`; `anon` has no usage on `orders_private` |
| Least-privilege grants | PASS with one note | `anon`: nothing. `authenticated`: SELECT (RLS-filtered) on 14 public tables, no direct writes, 33 RPCs. `dispatch_cron_tick` and `notification_outbox_process` are not executable by `authenticated` |
| No destructive DDL | PASS | section 2 |
| COD disabled | PASS | `cod_permissions` empty, enforced by the post-check |
| No Cron/FCM auto-start | PASS | no schedule or HTTP call in the SQL; pg_cron and pg_net are not even installed on hosted |
| No Flutter flags | PASS | no Flutter or config file touched |
| Bounded conflict handling | **PARTIAL** | bounded on PostgREST 16.5 (Step 7H); on hosted 14.18 bounded only by the 8 s statement timeout |

**Note (least privilege):** 15 `orders_private` helper/trigger functions keep PostgreSQL's
default `PUBLIC EXECUTE` (`is_admin`, `is_store_staff` ×2, `is_delivery_partner`,
`is_delivery_partner_assigned`, three `can_*_view_*`, three `prevent_*_tampering`, four `trg_*`).
They are not reachable by `anon` (no schema usage) or through the API (schema not exposed), and
the RLS helpers must stay executable by `authenticated`. A small follow-up proposal revoking
`PUBLIC` and granting only what RLS needs would tidy this; it is not in the bundle because it
would be new, unapproved SQL. Also, `anon` can already read `product_offers`, so it will be able
to read the new `stock_quantity` column (all NULL at deployment).

## 6. Backup and recovery prerequisites

1. Take a full logical backup (`pg_dump`, schema + data) of `wearnow-customer-dev` immediately
   before deployment and keep it off the project; record its SHA-256. Platform backup availability is
   unverified on the Free plan, so treat this dump as the only recovery path.
2. Record the pre-deployment migration list (9 rows) and a schema-only dump for comparison.
3. Deploy in a quiet window; the bundle's 5 s lock timeout aborts rather than queueing behind traffic.
4. Recovery ladder: (a) failure during deployment → automatic full rollback (verified);
   (b) just deployed and unused → emergency rollback script (verified, needs its own approval);
   (c) any Orders row exists → **forward-fix only**; the script refuses.
5. A database rollback cannot undo real-world events. Once cash has been collected or a parcel
   handed over, recovery is operational (refund, return, reconciliation), not SQL.

## 7. Operational readiness blockers

Owner decisions needed before any hosted deployment:

1. **PostgREST 14.18 on hosted.** Either accept server-managed retry of genuine conflicts,
   capped by the 8 s statement timeout (Step 7H "Option B"), or wait for a platform upgrade to
   16.x. No upgrade was attempted or is proposed here.
   **Owner decision (10 Nov 2026, chat): wait for PostgREST 16.x.** Hosted deployment stays on HOLD
   until the hosted runtime reports 16.x; re-run this read-only preflight then.
2. **Backup.** Approve and perform the manual logical backup in section 6.
3. **Deployment channel.** The bundle carries its own `begin/commit`. It was rehearsed with
   `psql -f`; the Supabase migration API path with an embedded transaction was not rehearsed
   (Free plan has no branch to test on). Choose the channel and how the history row is recorded.

Blockers for going live after the schema exists (all remain HOLD):

4. COD is off for every store until `cod_permissions` rows are separately approved.
5. No `store_staff`, `delivery_partners`, `admin_users` or `delivery_zones` rows exist; hosted
   holds only development fixture stores.
6. Dispatch fallback needs a scheduler; pg_cron is not installed and nothing is scheduled.
7. Notifications stop at the outbox; no FCM sender exists.
8. Flutter Orders error mapping by SQLSTATE (`40001`/`40P01`/`55000`/`22023`/`42501`) is not built; Place Order stays disabled.
9. Hosted JWT/HTTP acceptance (the Step 7G matrix) has not been run against the hosted runtime.
10. Optional hardening follow-up for the 15 private functions noted in section 5.

## 8. Files added (nothing existing was modified except the handoff/status notes)

- `supabase/deployments/orders_stage3_v1/` — bundle, emergency rollback, manifest, `SHA256SUMS`
- `scripts/checkout/Build-OrdersDeploymentPackage.mjs`, `scripts/checkout/Run-OrdersDeploymentPackageVerification.mjs`
- `artifacts/orders_deployment_package/` — evidence (git-ignored)
- this report

**STOP.** Awaiting separate owner approval before any hosted deployment.
