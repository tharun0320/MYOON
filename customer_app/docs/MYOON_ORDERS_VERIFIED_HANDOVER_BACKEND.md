# MYOON Step 7D — Verified boutique pickup and handover

10 November 2026. **PASS for local database acceptance: 918 recorded checks passed,
0 failed in final runs.** No hosted connection/deployment, Flutter changes, phone
operations, live Cron, live notifications, delivery completion or COD collection.

## Exact changes

- `supabase/proposals/018_verified_boutique_handover.sql`
- `supabase/tests/handover_run_local_only.ps1`
- `supabase/tests/handover_contract_local_only.sql`
- `supabase/tests/handover_scheduler_guard_local_only.sql`
- `supabase/tests/handover_local_only.sql`
- `supabase/tests/handover_security_local_only.sql`
- `supabase/tests/handover_concurrency_local_only.ps1`
- `supabase/tests/handover_fallback_regression_local_only.sql`
- `docs/superpowers/plans/2026-11-10-verified-handover.md`
- This report and append-only summaries in `docs/AI_HANDOFF.md`,
  `docs/ai/HANDOFF.md`, `docs/ai/FEATURE_STATUS.md`.

Proposal 018 SHA-256:
`AC4F094D1E97B107D50FBD7CC16742956CA879A47FA23D2F043973D78F064F3A`.
Proposals 011–017 and all pre-existing migrations/tests remain unchanged. No new
versioned migration was created. Prerequisites are the nine versioned migrations
through Checkout 010, both 011 proposals and 012–017. Proposal 007 is not involved.

Evidence: `artifacts/orders_handover/` contains initial/final Git state, source
hashes, positive/negative test logs, worker SQL/output, blocking PID evidence,
`concurrency_results.json`, `test_totals.json`, isolation/preservation metadata.
No hosted credentials or real account identities are used.

## Verification design and RPC contracts

Two separate authenticated identities attest custody. Boutique staff explicitly
acknowledges the parcel handover for the currently assigned rider; that rider must
explicitly confirm receipt within five minutes. GPS, an accepted offer and a rider
button alone are insufficient. There is no SMS, OTP, public secret or external service.
The handover UUID is an identifier bound to the order/assignment/parties, not a bearer
credential granting access. Future UI can pass the boutique's returned identifier to
the assigned rider; no Flutter flow was added in this task.

Digital acknowledgment is evidence of both parties' attestations, not independent
proof against collusion or dishonest physical-world assertions.

| Public RPC, SECURITY INVOKER | Request | Response |
|---|---|---|
| `order_acknowledge_handover` | `p_order_id uuid, p_assignment_id uuid, p_request_id uuid` | `AWAITING_RIDER`, `handover_id`, `assignment_id`, `expires_at`; same request retries return the original record |
| `rider_confirm_handover` | `p_handover_id uuid` | `PICKED_UP`, `order_id`, `assignment_id`, `pickup_event_id`, `picked_up_at`, `order_status: out_for_delivery`; successful retries return `ALREADY_PICKED_UP` with the original event/time |

Seller-request retries after consumption return `ALREADY_PICKED_UP`. Reusing a
seller/request UUID against a different valid handover raises 22023. A distinct new
request while another acknowledgment is pending returns `HANDOVER_ALREADY_PENDING`;
it cannot silently become a renewable alias for another acknowledgment.

Public wrappers delegate to narrowly granted, fixed-empty-search-path SECURITY
DEFINER functions `orders_private.acknowledge_handover` and `confirm_handover`.
Identity is only `auth.uid()`. Auth failures/foreign resources use 42501; invalid
arguments use 22023. Business rejections return `status: REJECTED` with codes:
`ASSIGNMENT_INACTIVE`, `ORDER_NOT_READY`, `CANCELLATION_PENDING`,
`HANDOVER_ALREADY_PENDING`, `HANDOVER_EXPIRED`, `HANDOVER_INACTIVE`,
`SELLER_UNAUTHORIZED`, `PAYMENT_STATE_INVALID`. Seller retry responses also describe
the stored request status. Genuine database errors are not swallowed.

## Atomic state, audit and invariants

New private tables, RLS enabled and all client table privileges revoked:

- `delivery_handover_requests`: order, assignment, seller/rider, seller request UUID,
  acknowledgment/expiry timestamps, pending/consumed/expired/revoked state.
  Unique `(seller_id,request_id)`; at most one pending request per assignment.
- `delivery_pickup_events`: immutable pickup receipt containing both parties,
  seller acknowledgment time, actual server pickup time and verification method.
  Unique order, assignment and handover; append-only tamper-prevention trigger.

Both identities must differ. Staff must belong to the order's boutique; being a
platform admin alone does not grant seller acknowledgment. At receipt time, the
original staff membership must still be active, the rider active/verified and the
same assignment still assigned. Pending cancellation review and missing/non-pending
COD records block transfer.

The common lock order is order → rider → assignment → handover, compatible with
the existing withdrawal/revocation paths. Staff/payment shared locks protect the
final validations. Server time is sampled after waiting validation locks, including
expiry during an order-lock wait. Every write participates in the caller transaction.

Only verified receipt consumes the acknowledgment, inserts the immutable pickup
record, changes `ready_for_delivery` to `out_for_delivery`, and appends exactly one
existing primary status event. The six-stage timeline is preserved. No new primary
status or pickup screen was introduced. Existing details/history report the new
status and keep only the currently authorized rider contact visible.

An assignment-status trigger retires its pending acknowledgment on withdrawal or
revocation. A replacement rider needs a new request bound to the new assignment.
Consumed proof is usable only for an authorized retry of the same completed transfer;
it cannot create another order pickup. The existing Step 7B release RPCs reject
withdrawal and ordinary admin revocation after custody because the order is no longer
ready. A future post-pickup incident/recovery process remains unimplemented.

GST, totals, item snapshots, stock and pending COD ledger rows were compared using
nonempty snapshots and remained unchanged. Injecting failure at the primary event
insert rolled back the order transition, credential consumption and pickup receipt.

## Step 7C security review and narrow fixes

**Confirmed and fixed: scheduler GUC bypass.** Proposal 017's SECURITY DEFINER
`create_dispatch_wave` tested `current_user` as postgres/supabase_admin. That is the
definer owner inside the function, not proof of a trusted caller. Authenticated
users had EXECUTE on the helper and could set `orders.internal_caller=true`.
A real `SET LOCAL ROLE authenticated` regression reproduced unauthorized dispatch
before the fix and receives 42501 after it.

Proposal 018 splits the implementation into:

1. `orders_private.dispatch_wave_internal(uuid,integer)`, revoked from
   PUBLIC/anon/authenticated, used only by privileged owner-run worker paths.
2. The existing `create_dispatch_wave` signature, now always checking authenticated
   boutique staff/admin ownership before calling the internal engine.
3. The fallback function, calling the ungranted engine directly; no custom-setting
   authority. Cron no longer sets the setting. Authenticated EXECUTE on the public
   scheduler/outbox worker wrappers is explicitly revoked as well as the existing
   private worker revocations.

The public dispatch wrapper is restored to an invoker delegate. It avoids 017's
UUID cast of text store IDs, preserving the actual text catalog contract.
Existing 40001 dispatch/stage business failures are retained for compatibility;
new handover code does not introduce that misuse or catch genuine serialization errors.

**Outbox recovery and duplication findings:** enqueue keys are unique. Worker state
changes roll back on transaction failure; committed synthetic-sink deliveries are not
processed again. Failure retries are scheduled at `2^attempts` seconds, with the table's
default maximum **3 attempts**; exhausted rows become abandoned. This differs from
the earlier report's five attempts/other field descriptions. Abandoned rows are not
automatically retried, and no new recovery administration API was introduced.
Once real external delivery is added, a crash between send and database commit can
duplicate a delivery. It requires an at-least-once transport contract and idempotency
at the consumer/provider boundary; current tests do not prove exactly-once push.

**Wave 2 policy:** maximum radius 6km, same current dispatch generation, excludes
every rider previously offered in a lower wave. It is not strictly a 3–6km annulus:
an unoffered eligible rider inside 3km can qualify. Fresh generations permit reconsidering
prior riders; old offer IDs remain inactive. Existing policy was preserved and retested.

### Other findings documented, not expanded into implementation

- `rider_get_notifications` is invoker and cannot SELECT the private outbox; token
  registration/unregistration and escalation resolution invokers lack required private
  helper grants. Notification read/token registration permission failures were explicitly
  reproduced under authenticated role. Owner-run 017 tests do not prove client API usability.
- Token helper upsert can transfer a known device token to another owner if that definer
  helper is later exposed; token ownership/re-registration policy needs review before
  actual push activation. Current direct token DML remains self-only via existing RLS.
- Offer cancellation is labeled `claimed_by_other` even for other cancellation reasons;
  withdrawal/revocation notifications share the existing revoked event. Review wording
  before customer/rider notification integration.
- Cron's global expiration phase locks offers before its later order locks; claim paths
  lock orders before offers. This is a potential cross-path lock-order inversion from
  source review, not a reproduced deadlock claim. Dedicated scheduler-versus-claim stress
  verification/fix is required before Cron activation. Handover itself does not lock offers.
- Dispatch discovery can admit future-dated presence because its freshness subtraction
  has no lower bound; acceptance already rejects future timestamps. No scope expansion
  into presence/discovery redesign was performed.

These findings block claiming the entire notification/scheduler subsystem is ready
for hosted/client activation. They do not enable payments or invalidate the verified
local handover guards.

## Executed verification

| Suite | Passing checks | Failed |
|---|---:|---:|
| Handover/auth/expiry/rollback/custody/integrity | 52 | 0 |
| Scheduler guard/outbox/Wave 2 security review checks | 23 | 0 |
| RPC existence and standalone spoofed-setting regression | 2 | 0 |
| Eight genuine overlapping-session races, four assertions each | 32 | 0 |
| 016 acceptance main/edge | 64 + 20 | 0 |
| 017 fallback/outbox/scheduler | 24 | 0 |
| 015 dispatch | 18 | 0 |
| 014 seller fulfillment | 22 | 0 |
| 013 cancellation | 29 | 0 |
| 012 history/details | 27 | 0 |
| 011 foundation | 32 | 0 |
| 011 atomic order creation/main/edge/GST | 55 + 12 + 20 | 0 |
| Cart | 82 | 0 |
| Addresses | 105 | 0 |
| Checkout quotes | 299 | 0 |
| **Total** | **918** | **0** |

Counts use executed `PASS:` checks, grouping existing suites exactly as emitted;
some notices cover multiple SQL assertions. Concurrency counts observed overlap,
expected response, pickup audit count, and combined status/timeline/COD integrity per
race. Repeated runs are not added. Negative-first contract/spoof tests and a pending
request regression failed as expected before implementation/fix; final runs passed.
The old acceptance suite initially encountered stale synthetic presence and passed
after refreshing only the new test container's fixtures. BusyBox `df` compatibility
in the new race runner was corrected. No backend checks were bypassed.

Fresh local application of the final complete migration/proposal sequence and the
prior regressions passed. SQL authentication uses local role/claim simulation;
there is no genuine Google/JWT/PostgREST evidence. No Flutter analyzer/tests or emulator
checks were needed or run because this task changes no Flutter files.

### Concurrency evidence

Independent psql processes overlap while the first transaction sleeps for four
seconds holding its locks. The observer records second-session `wait_event_type=Lock`
and the first PID in `pg_blocking_pids(second_pid)`. Bounded SQL/process timeouts apply.

| Race | Result after first transaction | Pickup events |
|---|---|---:|
| Duplicate receipt confirmations | `ALREADY_PICKED_UP` | 1 |
| Pickup then admin revoke | `ASSIGNMENT_NOT_RELEASABLE` | 1 |
| Admin revoke then pickup | `ASSIGNMENT_INACTIVE` | 0 |
| Pickup then rider withdrawal | `ASSIGNMENT_NOT_RELEASABLE` | 1 |
| Withdrawal then pickup | `ASSIGNMENT_INACTIVE` | 0 |
| Synthetic terminal status change then pickup | `ASSIGNMENT_INACTIVE` | 0 |
| Expiry during lock wait | `HANDOVER_EXPIRED` | 0 |
| Pickup then seller attempts earlier stage | Existing 40001 rejection, caught only by test | 1 |

The status-change controller uses privileged SQL against only a synthetic fixture;
it is not a new cancellation capability. Existing cancellation restrictions remain.

## Environment, reproducibility and remaining gates

New retained container: `myoon-handover-20261110141156`, PostgreSQL 17.11, cached
Supabase image `public.ecr.aws/supabase/postgres:17.11.0.006`. Verified local
desktop-linux named-pipe endpoint, network `none`, no published ports/binds/named
volumes, Unix-socket SQL, 1GiB temporary PGDATA. No live Cron jobs were installed.
Only the new container's synthetic source/database copies were used; the clone harness
temporarily quiesces that source's known platform workers and restores connections
in `finally`. Existing container identities/running/exited states and SQL source hashes
were preserved. No automatic cleanup occurred. Tmpfs is disposable, not a backup.

Primary sequence: initialize the new runner with `-Initialize -Regression`; load the
existing `rider_acceptance_fixtures_local_only.sql`; run handover contract, scheduler
guard, main/security suites; run `handover_concurrency_local_only.ps1`. The 017 wrapper
requires its unchanged fixture and suite copied to their named `/tmp` paths. Atomic
order-creation tests use their existing fixtures in a separate clean database created
by `-BootstrapClean -Database handover_clean_<timestamp>`. All runners reject remote
Docker overrides and validate the recorded new container ID/isolation.

Future deployment must separately approve/version the final artifact, verify hosted
dependencies/grants and private exposed-schema boundaries, apply atomically once,
and obtain genuine authenticated acceptance. Before commit, a transaction rollback
removes the installation. After custody receipts exist, preserve immutable audit;
use reviewed forward recovery instead of dropping pickup records or rolling physical
custody back to ready. Real incident handling, delivery completion and cash collection
require separate design/approval. No production-readiness claim.

Reference checks used official [Supabase function guidance](https://supabase.com/docs/guides/database/functions)
and [PostgreSQL 17 locking documentation](https://www.postgresql.org/docs/17/explicit-locking.html).
Stopped after local verification. No staging, commit or push.
