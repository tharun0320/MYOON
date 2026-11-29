# MYOON Orders Step 7B — Local atomic rider acceptance

Date: 10 November 2026. **PASS for local database testing only.**

817 recorded verification checks passed, 0 failed in the final runs. Hosted deployment,
JWT/PostgREST acceptance, Flutter wiring and physical-device testing were not performed.
No pickup/handover endpoint, order-status advancement, payments or Step 7C work was added.

## Files and artifact

- `supabase/proposals/016_rider_acceptance.sql`
- `supabase/tests/rider_acceptance_fixtures_local_only.sql`
- `supabase/tests/rider_acceptance_local_only.sql`
- `supabase/tests/rider_acceptance_edge_local_only.sql`
- `supabase/tests/rider_acceptance_run_local_only.ps1`
- `supabase/tests/rider_acceptance_concurrency_local_only.ps1`
- This report; append-only summaries in `docs/AI_HANDOFF.md`, `docs/ai/HANDOFF.md`,
  and `docs/ai/FEATURE_STATUS.md`.

All pre-existing proposal/migration SHA-256 hashes were preserved. The supplementary
proposal requires the nine versioned migrations through 010, both 011 proposals,
and proposals 012–015. Proposal 007 is neither needed nor applied. No versioned
migration was created. The source manifest and logs are in
`artifacts/orders_rider_acceptance/`.

## RPC contract and authorization

| Public SECURITY INVOKER RPC | Request | Successful response |
|---|---|---|
| `order_claim_delivery` | `p_offer_id uuid` | `status: ASSIGNED` or `ALREADY_ASSIGNED`, `assignment_id`, `order_id`, `order_status: ready_for_delivery` |
| `rider_withdraw_delivery` | `p_assignment_id uuid, p_reason text` | `status: REVOKED`, `assignment_id`, `order_id`; retry: `ALREADY_REVOKED`, `assignment_id` |
| `order_revoke_delivery` | same | Same response, active platform admin required |

Public wrappers delegate to fixed-empty-search-path SECURITY DEFINER functions
`orders_private.claim_delivery(uuid)` and `release_delivery(uuid,text,boolean)`.
Identity comes exclusively from `auth.uid()`. No caller-supplied rider identity.
Authenticated execution is narrowly granted; PUBLIC/anon execution is revoked.
The private release function also guards both modes internally, including NULL mode.
Private schema must remain outside exposed API schemas in any future deployment.

Expected business rejection: `{"status":"REJECTED","code":"..."}`.
Claim codes: `RIDER_INELIGIBLE`, `ORDER_NOT_READY`, `ORDER_ALREADY_ASSIGNED`,
`OFFER_INACTIVE`, `CANCELLATION_PENDING`, `RIDER_BUSY`, `DISPATCH_UNCONFIGURED`,
`OFFER_EXPIRED`, `RIDER_UNAVAILABLE`, `RIDER_OUTSIDE_COVERAGE`.
Release can reject with `ASSIGNMENT_NOT_RELEASABLE`.
Authentication/foreign-resource authorization failures use SQLSTATE 42501;
missing/invalid arguments use 22023. No broad exception handler masks genuine
40001 serialization or 40P01 deadlock failures. Clients must handle actual
transaction-retry errors separately from stable business rejections.

## Atomic transitions and constraints

Claims lock the order, rider profile, offers in UUID order, then current assignment.
Presence, dispatch policy and store are read under shared row locks; zones are
protected by a short SHARE table lock. The clock is read after all validation locks,
so time spent waiting cannot extend an expired offer. Online/fresh/non-future
presence, active verified rider, current zone, current wave radius and verified
pickup location are revalidated. Missing dispatch policy fails closed.

An existing broadcast placeholder is converted in place. Otherwise a new assignment
is inserted. Winning offer becomes `claimed`; competing `offered` rows become
`cancelled`. Winning retries return the active original assignment without another
mutation or audit event. Such retries need active/verified identity, but do not
re-run location eligibility for an already completed acceptance decision.

- Existing `delivery_assignments_one_active_idx`: one broadcast/assigned row per order.
- New `delivery_assignments_one_rider_idx`: one assigned row per non-NULL rider.
- `accepted_offer_id`: unique FK to the consumed offer.
- Offers unique on `(order_id, partner_id, dispatch_generation, wave_number)`.
- New positive generation columns on orders and offers preserve old offers as history.
- Private `delivery_assignment_events`: accepted/revoked/completed audit, unique
  `(assignment_id,event_type)`, RLS enabled, no client table privileges, append-only trigger.

Acceptance does not change order status, inventory, COD state or the primary
`order_status_events` timeline. There is no new customer timeline stage.

Withdrawal/admin revocation locks the same order/rider and offer/assignment sequence,
revokes the assignment, cancels outstanding offers and increments the generation.
Retries of the old revocation cannot revoke a replacement assignment. A fresh wave
may offer to previously considered riders; old IDs remain inactive. Dispatch counts
now reflect actual successful inserts rather than conflicts. Dispatch time is refreshed
after the order lock. Existing dispatch signatures and legacy business errors remain.

Delivered/cancelled transitions cancel offers and complete/revoke active assignments,
release the rider and audit the transition. Withdrawal after physical custody is
deliberately unsupported: release only operates while `ready_for_delivery`. Any
future custody/reassignment policy belongs to a separately approved step.

## Contact/privacy evidence

The original 012 formatter is replaced in the supplementary proposal using the same
signature/OID and projection, adding active/verified checks. The direct-read RLS
helpers are hardened consistently. Before assignment, full-address reads by riders
are denied and offer summaries omit street address/contact. After acceptance, only
the currently authorized rider is returned in customer details/history. Competing,
revoked, unverified, completed and cancelled contacts are masked. Customer actions
cannot select or replace a rider. Store staff/admin access remains as previously designed.

SQL-role tests exercised authenticated table RLS as well as guarded public RPCs.
They are simulations using synthetic `request.jwt.claim.sub`, not genuine signed
JWTs or PostgREST requests. Neither old developer account was used.

## Executed checks

| Suite | Recorded passing checks | Failed |
|---|---:|---:|
| Rider acceptance/security | 64 | 0 |
| Additional eligibility, constraints, terminal states | 20 | 0 |
| Eight overlapping-session races, four assertions each | 32 | 0 |
| Dispatch foundation | 18 | 0 |
| Seller fulfillment | 22 | 0 |
| Cancellation | 29 | 0 |
| History/details | 27 | 0 |
| Orders foundation | 32 | 0 |
| Atomic order creation | 55 | 0 |
| Atomic edge cases | 12 | 0 |
| Atomic GST cases | 20 | 0 |
| Cart | 82 | 0 |
| Addresses | 105 | 0 |
| Checkout quotes | 299 | 0 |
| **Total** | **817** | **0** |

Counting convention: focused suites record individual `pg_temp.check` successes;
unchanged regression suites use their executed `PASS:` notices (some group multiple
SQL ASSERT statements); concurrency counts observed overlap, expected result,
active-assignment count, and uniqueness/audit/status integrity per race. These are
verification checks, not 817 independent test files. Historical report totals were
not reused: Dispatch emitted 18 PASS notices and Cancellation 29 in these runs.
Repeated runs are not added to the total. PowerShell parsing passed separately.
Flutter tests/analyzer were not rerun because no Flutter files changed.

Nonempty payment, item, stock and order-financial snapshots remained equal through
acceptance/withdrawal/reassignment tests. Assignment acceptance did not add a primary
status event. Injected transaction failure rolled back offers, assignment and audit.
Constraints were tested directly against duplicate order and duplicate rider assignments.

### Real overlap evidence

Independent `docker exec ... psql` processes held transactions open with `pg_sleep(4)`.
For every case the observer captured a waiting second backend with
`wait_event_type='Lock'` and the first backend in `pg_blocking_pids(second_pid)`.
Both workers exited successfully under bounded statement/process timeouts.

| Race | Second request result | Active assignments in tested orders |
|---|---|---:|
| Riders A/B, same order | `ORDER_ALREADY_ASSIGNED` | 1 |
| Same rider, two orders | `RIDER_BUSY` | 1 |
| Winning retry | `ALREADY_ASSIGNED` | 1 |
| Accept then admin revoke | `REVOKED` | 0 |
| Revoke then old competing claim | `OFFER_INACTIVE` | 0 |
| Seller packing-to-ready then claim | `ASSIGNED` | 1 |
| Synthetic terminal status change then claim | `ORDER_NOT_READY` | 0 |
| Expiry during order-lock wait | `OFFER_EXPIRED` | 0 |

The cancellation-race controller directly changed only synthetic local order status;
it is not evidence of an authorized ready-stage customer cancellation RPC. Existing
seller/customer cancellation restrictions were separately regression tested.
Results/PIDs are in `concurrency_results.json`, `*_overlap.json` and worker logs.

## Legacy 40001 audit

Proposal 014 uses 40001 for cancelled/delivered orders, three invalid stage transitions
and pending cancellation review (six permanent business branches). Proposal 015 uses
it for cancelled/delivered/not-ready/already-assigned orders and active wave-1 blocking
wave-2 (five branches). These existing contracts remain unchanged, including the
supplementary dispatch replacement, to preserve callers/regressions. Document them
as business failures; do not indiscriminately retry them. A separate coordinated API
change can replace them later. The 011 atomic inventory-changed 40001 is a genuine
retry/conflict signal and is retained. New claim/release paths do not add this misuse.

## Isolation, setup issues and remaining risks

New container: `myoon-rider-acceptance-20261110124420`, PostgreSQL 17.11, image
`public.ecr.aws/supabase/postgres:17.11.0.006`, desktop-linux local named-pipe endpoint.
Network mode `none`; no published ports, host binds or named-volume mounts; SQL uses
local Unix sockets. PGDATA is disposable tmpfs. Existing containers and their data
were not started, stopped, modified or deleted. Original container identities,
exited states/codes and source hashes were compared with the initial manifest.

Initial setup hit the image's temporary-server restart; readiness now requires the
completed initialization marker. Early logical-clone attempts failed on platform
ownership/managed tables and left five partial synthetic probe databases retained.
The successful harness briefly blocks new connections only to this NEW synthetic
source database, terminates its two known platform workers using its local bootstrap
superuser, clones via template1, and restores connections in `finally`. It rejects
unexpected source sessions. SQL tests run as the ordinary database owner and/or
authenticated roles. No hosted credentials/connections or real records are involved.
Fixture expectation mistakes were corrected before the final passing runs.

The eight race databases, clean regression database, partial probes and container
are retained. The current 512 MiB tmpfs has about 49 MiB remaining; further clone
runs now stop below a 64 MiB safety threshold. Future new-container initialization
uses 1024 MiB. No automatic cleanup occurred. Evidence files survive a container
stop; tmpfs database contents do not. This is not a recovery backup system.

Remaining deployment gates: separately review/version the proposal, check legacy
duplicate rider assignments before creating the index, verify hosted dependency and
exposed-schema baselines, obtain deployment approval, and then obtain genuine
JWT/PostgREST acceptance evidence. No hosted readiness or production readiness claim.
Business assumptions for dispatch/freshness remain configurable, not commercial SLA.

Apply a future approved artifact atomically once. Before commit, transaction rollback
removes the entire installation. After committed assignments/audits exist, prefer
forward recovery and do not drop history, generations, constraints or masking logic
blindly. Hosted rollback/containment requires a separately reviewed plan.

Stopped at Step 7B. No Flutter activation, pickup flow, phone use, deployment,
Git staging, commit or push.

Reference: fixed paths and locking were checked against the official
[Supabase function guide](https://supabase.com/docs/guides/database/functions) and
[PostgreSQL 17 locking documentation](https://www.postgresql.org/docs/17/explicit-locking.html).
