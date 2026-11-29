# Orders Step 7G — local JWT/PostgREST acceptance

10 November 2026. Canonical repository: `C:/Users/Tharun/customer_app`.

**CONDITIONAL PASS / HOLD for complete Step 7G acceptance.** Genuine local Auth,
HTTP authorization and the complete synthetic order lifecycle passed. Two required
transient HTTP error-envelope checks are blocked by PostgREST 14.18's automatic
transaction retries. They are recorded as unsuccessful assertions, not hidden or
relabelled as passing SQL simulations. No hosted deployment is authorized.

## Executed results

| Phase | Passed | Unsuccessful / blocked | Evidence |
|---|---:|---:|---|
| Real Auth/JWT/HTTP acceptance phase, including supporting SQL integrity observations | 207 | 2 | `artifacts/orders_jwt_acceptance/http_results.json` |
| Separate PostgreSQL-role regression assertions | 1,105 | 0 | `artifacts/orders_jwt_acceptance/sql_regressions/totals.json` |
| Node syntax checks | 6 files | 0 | `node --check` on the six new `.mjs` files |

Flutter analysis, widget tests and emulator checks were not run: this task changes
only local SQL/API acceptance tooling and documentation, with no Flutter changes.

The HTTP-phase count includes response assertions and supporting local SQL stock,
snapshot and overlap observations; it is not a count of HTTP requests. SQL-role
tests do not count as Auth/JWT acceptance. Final API runner exit code **2** denotes
the two blocked requirements; the regression runner exited **0**. Earlier harness
attempts failed on fixture assumptions (pickup coordinates not marked verified,
the existing one-unit nonvariant Cart limit, and absent automatic customer
notifications). The test setup was corrected; no proposal/business logic was changed.

### Fresh isolated environment

| Service | Container | Version |
|---|---|---|
| PostgreSQL | `myoon-jwt-db-20261110102414155` | Supabase PostgreSQL `17.11.0.006` |
| Auth | `myoon-jwt-auth-20261110102414155` | GoTrue `v2.197.0` |
| REST | `myoon-jwt-rest-20261110102414155` | PostgREST `v14.18` |
| Separate SQL regressions | `myoon-jwt-regression-1794306948272` | Same PostgreSQL image |

API services share one Docker **internal** network. The database has no host port.
Auth/REST requested loopback bindings, but this Docker Desktop installation did
not actually publish them on the internal network. Host connections failed. The
HTTP client therefore runs as `curl` inside the new database container, connecting
over TCP/HTTP to the actual Auth and REST services. This is genuine HTTP traffic,
not direct SQL masquerading as API testing. Actual/requested port projections and
container IDs are in `isolation.json`; the SQL regression container uses network
mode `none`. No external authentication service, real OAuth account, email, FCM or hosted Supabase endpoint
was contacted. An official PostgREST image was downloaded for this local setup.

The API stack uses fresh synthetic-only PGDATA and no pre-existing bind/named
volumes. Containers and evidence are retained; this is disposable testing storage,
not a recovery backup. Docker's inherited Supabase image health probe is not the
acceptance criterion: PostgreSQL queries, actual Auth `/health`, and REST HTTP
requests established service availability. This is a minimal Auth/REST/DB stack,
not a full Supabase gateway/Studio/Storage installation; Supabase CLI was unavailable.

### Applied local dependencies

Nine unchanged versioned SQL files were applied in order:

```text
20261029172036_create_profiles
20261104060738_home_catalog
20261105085901_store_hours_exception_fix
20261105183422_search_catalog
20261106053715_search_stores
20261106175528_product_details
20261107071409_cart
20261107135333_customer_addresses
20261109122703_checkout_quotes
```

Then unchanged proposals `011_orders_foundation`, `011_atomic_order_creation`,
012–020 in numeric order. Each source file ran in its own transaction. The local
runner records the exact applied-file list; this is not a hosted migration-history
deployment. Proposal 007 was not applied. **31 prior migration/proposal hashes are
unchanged**, including Proposal 020:
`8EA98E571C8AA66B555133E768171BC52BC7DBD82FDF078C7C7636C6580D945A`.

## Genuine identities and API authorization

The final run created eight independent local Auth accounts: Customer A, Customer B,
seller, unrelated seller, Rider A, Rider B, unverified rider and admin. These are
fresh synthetic `local.invalid` identities; previous harness-attempt identities also
remain in this new disposable database. No real account or Auth data was copied.

Signup and password grants go through GoTrue HTTP. Each issued JWT's HS256 signature,
subject, audience, authenticated role and expiry are checked in memory; GoTrue
`/user` verifies the identity again. The same actual Auth-issued JWT is attached to
PostgREST requests. Tampered signatures fail HTTP 401. Passwords and JWTs are never
placed in command arguments, saved in evidence, or printed. Curl receives bodies
and Authorization headers via stdin. Service secrets are local-only runtime Docker
environment values, accessible to local Docker administrators, not application
configuration or hosted credentials.

Privileged SQL only bootstraps synthetic catalog/role fixtures and observes integrity.
It never injects JWT claims for API acceptance. The separate regression phase uses
explicit SQL-role simulations and is labelled accordingly. Authenticator,
authenticated and anon are verified non-superuser/non-BYPASSRLS roles.

Verified over HTTP:

- Customer A/B list only their own orders; foreign Details returns `order: null`.
  Direct Orders table SELECT hides foreign rows and shows the owner's row.
- Anonymous Orders requests fail HTTP 401 / `42501`.
- Customers, riders and unrelated boutique staff cannot advance seller statuses.
  User-editable `role: super_admin` metadata does not grant admin access.
- Customer cannot claim/revoke an assignment; a rider cannot claim another rider's
  offer. Unverified rider presence and notification/token operations are denied.
- Only authorized seller/admin can dispatch/revoke; competing rider acceptance is
  rejected; ordinary customers cannot use administrative inspection/recovery.
- `orders_private` profile access fails HTTP 406 / `PGRST106`; private helpers are
  absent from the public RPC surface (404 / `PGRST202`). Workers fail `42501` even
  with a signed-in admin JWT. No scheduler session-setting bypass was introduced.
- Raw device-token INSERT fails HTTP 403 / `42501`.

Role grants are supplied by narrowly scoped local fixture rows, not elevated JWT
role claims. The mock admin has the authenticated database role and a synthetic
`admin_users` row. No hosted RLS/authentication configuration was changed.

## Complete synthetic HTTP lifecycle

```text
READY quote → COD order → placed → confirmed → packing → ready_for_delivery
→ Rider A acceptance → admin revocation → Rider B reassignment
→ seller handover acknowledgment + rider confirmation → out_for_delivery
→ customer delivery-code verification + cash-tender attestation
→ rider synthetic COD attestation → delivered / collected
```

Address creation, Cart mutation, quote issuance and order creation used real HTTP
RPCs. Reusing the creation request UUID returned the original order. Customer B's
separate order was cancelled; repeated cancellation restored stock only once.
The lifecycle retained the server quote's financial snapshots:

| Snapshot | Paise |
|---|---:|
| Product subtotal | 150,000 |
| Delivery fee | 10,000 |
| Included tax total | 8,668 |
| CGST / SGST / IGST | 4,335 / 4,333 / 0 |
| Payable | 160,000 |

These are explicitly synthetic arithmetic assumptions, not merchant tax verification
or legal GST configuration. Included tax is not added to payable a second time.
Items, GST/charges and totals matched throughout, including after a later synthetic
catalog-price change. Stock started at 50, two orders consumed two units, cancellation
restored one, and pickup/completion/retries left 49. Completion retry and lost-response
receipt lookup returned the same receipt. The completed assignment hid contact.

Contact was hidden before acceptance (including boutique confirmation), displayed only
for assigned Rider A, hidden immediately on revocation, replaced by Rider B, and hidden
after delivery. A foreign rider could not confirm pickup. Customer B could not obtain
Customer A's delivery code. All codes stayed in memory and are omitted from evidence.

Additional actual HTTP checks covered foreign quote rejection, Cart mutation quote
invalidation, stale and expired quote allocation rejection, and unknown numeric stock
not allocating an order. Expiry and unknown-stock scenarios use explicit local-only
fixture changes, followed by actual JWT/PostgREST calls. No claim is made that time
was allowed to elapse naturally. The pre-existing one-unit limit for nonvariant Cart
lines was respected and its rejection tested; it was not changed in this task.

## Notifications and token capabilities

Synthetic tokens only; no provider sends or outbox worker activation:

- Registration and same-owner retry succeed. Raw-value takeover fails even after
  unregister, preserving the owner tombstone.
- Owner release issues a proof once; release retry does not redisclose it. Authorized
  target claim and same-target retry succeed; cross-target replay and expired proof fail.
  Expiry uses a local test-only timestamp fixture rather than waiting five minutes.
- Rider dispatch notifications are generated by the real local lifecycle triggers.
  Explicit per-customer outbox fixture rows separately prove positive personal-list
  access and cross-account isolation. They do **not** prove automatic customer-facing
  transactional notification generation; current event names remain dispatch-oriented.
- Admin-only abandoned-event projection omits raw payload/token material; requeue and
  idempotent recovery generation pass. Customers cannot inspect or recover failures.

## Real conflicts and the two blockers

Test-only, identity-guarded `jwt_test_serialization()` and `jwt_test_deadlock(integer)`
RPCs operate on private synthetic counters. They are not proposals, feature APIs or
deployment artifacts. There are **no fabricated `RAISE 40001/40P01` statements**.

Actual independent HTTP transactions overlap. `pg_stat_activity` records distinct
backend PIDs concurrently active; PostgreSQL's isolated engine logs show one genuine
serialization failure and one genuine deadlock during the final scenarios. Only
canonical error counts are retained, never raw engine logs. Serializable isolation is
returned by the successful serialization RPC. Failed transactions leave no partial
counter increments: final counters are `2` and `2,2` after two committed requests.
See `http_conflicts.json` for PIDs, overlap, durations and exact HTTP outcomes.

| Required envelope | Database conflict occurred | Actual client response | Result |
|---|---|---|---|
| `42501` | Authorization denial | 403 authenticated / 401 anonymous | PASS |
| `22023` | Invalid input/stale allocation | 400 | PASS |
| `55000` | Permanent seller transition conflict | 500, code retained | PASS |
| `40001` | Genuine concurrent serialization failure | Both requests eventually 200 | BLOCKED |
| `40P01` | Genuine competing-row-lock deadlock | Both requests eventually 200 | BLOCKED |

PostgREST 14.18 retries transient transactions internally. Consequently these two
codes do not reach the HTTP client in the observed tests. No permanent business error
was retried by the harness. Bounded client retry code exists (maximum two retries,
only `40001`/`40P01`), but that branch was **not executed** because no such client
error arrived. A curl timeout does not establish cancellation/boundedness of a server
retry loop. Do not claim the requirement passed merely because eventual commits did.

This matches upstream's documented pre-16 retry limitation. Before hosted integration,
verify the actual hosted PostgREST version/retry behavior and separately approve a
compatible runtime/version strategy or revised contract. This task did not upgrade
the runtime to manufacture a passing comparison or alter proposal errors.

Official references: [PostgREST 14 transactions](https://docs.postgrest.org/en/v14/references/transactions.html),
[upstream automatic-retry issue](https://github.com/PostgREST/postgrest/issues/3673),
[Supabase troubleshooting](https://github.com/orgs/supabase/discussions/50151),
[PostgREST changelog](https://github.com/PostgREST/postgrest/blob/main/CHANGELOG.md).

## Separate SQL regressions

| Suite | Passing assertions |
|---|---:|
| Cart / Addresses / Checkout | 82 / 105 / 299 |
| Orders foundation / history / cancellation | 32 / 27 / 29 |
| Atomic creation / edge / tax | 55 / 12 / 20 |
| Dispatch foundation / seller fulfillment | 18 / 22 |
| Rider acceptance / edge | 64 / 20 |
| Handover / contract / scheduler guard / security | 52 / 1 / 1 / 23 |
| Delivery completion / edge / security / contract | 69 / 41 / 18 / 1 |
| Hardening / edge | 60 / 30 |
| Dispatch fallback | 24 |
| **Total** | **1,105** |

The historical four compatibility adapters from Step 7F were regenerated only inside
the new evidence directory: dispatch/seller expect permanent `55000`, fallback expects
sanitized payloads, and handover security expects the repaired notification grants.
Original test/proposal files remain unchanged. Historical injected-error SQL tests are
SQL regressions only; they are not evidence for the genuine HTTP conflicts above.

## Exact task files and usage

New executable test tooling:

- `scripts/checkout/orders-jwt-common.mjs`: local isolation/bootstrap and private HTTP transport.
- `scripts/checkout/Run-OrdersLocalJwt.mjs`: API acceptance entry point and conditional exit.
- `scripts/checkout/orders-jwt-acceptance.mjs`: Auth identities, RPC lifecycle/security assertions.
- `scripts/checkout/orders-jwt-conflicts.mjs`: overlapping HTTP conflict tests.
- `scripts/checkout/orders-jwt-regressions.mjs`: fresh network-none SQL regression runner.
- `scripts/checkout/orders-jwt-evidence.mjs`: read-only hash/container/snapshot checks.
- `supabase/tests/orders_jwt_conflicts_local_only.sql`: local instrumentation only; never deploy.

Documentation: this report, `docs/AI_HANDOFF.md`, `docs/ai/HANDOFF.md` and
`docs/ai/FEATURE_STATUS.md`. Before-images of those three pre-existing dirty documents
were attempted in the ignored evidence directory before appending this task's status.
The flattened checkpoint names for `docs/AI_HANDOFF.md` and `docs/ai/HANDOFF.md`
collide on Windows; only two independent pre-append copies exist. Shared HANDOFF
was updated only by appending the exact status section; its reconstructed prior
prefix is retained but is not independent pre-change hash evidence. No application
or SQL source replacement depended on this documentation checkpoint.

Executed at the canonical repository:

```powershell
node scripts/checkout/Run-OrdersLocalJwt.mjs --resume
node scripts/checkout/orders-jwt-regressions.mjs
node scripts/checkout/orders-jwt-evidence.mjs
```

`--resume` verifies/reuses only this new test stack. Omitting it creates another fresh
test stack; the regression runner always creates another fresh local container. Do
not run these commands expecting to connect a phone or hosted project. No cleanup is
automatic. Earlier failure diagnostics are retained; the final result JSON and
recorded exit codes above determine current status. Evidence is ignored by Git under `artifacts/orders_jwt_acceptance/`.

## Preservation, remaining gates and hosted preflight

Branch remains `main`, HEAD `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e`.
Initial dirty working tree and all excluded work were preserved. `preservation.json`
confirms 31 prior source hashes and 31 retained container IDs/running states unchanged.
Initial/final Git inventories and safe runtime metadata are retained. No staging,
commit, push, hosted connections, real records, Flutter edits or phone operations.
No real Place Order, payments, FCM or Cron were enabled. Test services and synthetic
records remain retained; no automatic deletion was performed. Final active API
transaction count was zero.

Before any separately approved hosted work:

1. Resolve the transient HTTP-envelope/runtime compatibility gate; rerun actual HTTP
   conflict and bounded-retry acceptance on the intended version.
2. Read-only confirm the exact approved development project, current migration history,
   object/extension dependencies, collisions, exposed schemas and least-privilege grants.
   Do not assume hosted 011–020 exist or run an unrestricted database push.
3. Verify approved encrypted backup and tested recovery evidence. Review exact ordered,
   versioned artifacts and checksums, with explicit owner deployment approval.
4. Separately approve synthetic identities/fixtures and their discovery visibility;
   use genuine hosted authentication only after authorization. Preserve existing data.
5. Review logs/TLS/JWT signing, timeout/cancellation and pool behavior on the actual
   platform. Local email/password JWT acceptance does not verify Google OAuth, hosted
   gateway/API keys, Flutter adapters, device capability storage, or network retries.
6. Keep client activation, Place Order, live notifications, scheduler, external payment
   and production readiness separately gated. Real FCM delivery/deduplication and the
   previously documented notification wording/recovery policies remain unverified.

Stopped after local API acceptance and evidence. No hosted deployment or next-stage
implementation begins from this report.


