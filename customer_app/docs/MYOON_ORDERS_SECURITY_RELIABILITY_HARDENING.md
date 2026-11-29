# MYOON Step 7F — Local security and reliability hardening

10 November 2026. **Local verification PASS: 1,161 recorded checks passed, 0 failed
in final runs. Hosted deployment: HOLD.** No hosted connection or deployment, Flutter
integration, phone activity, live Cron/FCM, payment gateway, returns or exchanges.

## Exact files

- `supabase/proposals/020_orders_security_reliability.sql`
- `supabase/tests/orders_hardening_run_local_only.ps1`
- `supabase/tests/orders_hardening_before_local_only.sql`
- `supabase/tests/orders_hardening_deadlock_before_local_only.ps1`
- `supabase/tests/orders_hardening_local_only.sql`
- `supabase/tests/orders_hardening_edge_local_only.sql`
- `supabase/tests/orders_hardening_concurrency_local_only.ps1`
- `supabase/tests/orders_hardening_prepare_regressions.ps1`
- `docs/superpowers/plans/2026-11-10-orders-security-hardening.md`
- This report and append-only summaries in `docs/AI_HANDOFF.md`,
  `docs/ai/HANDOFF.md`, `docs/ai/FEATURE_STATUS.md`.

Proposal 020 SHA-256:
`8EA98E571C8AA66B555133E768171BC52BC7DBD82FDF078C7C7636C6580D945A`.
All prior proposal/migration hashes remain unchanged. No versioned migration was
created. The ordered prerequisites are the nine existing versioned SQL files through
Checkout 010, both 011 proposals, then 012–019. Proposal 007 is not involved.

Evidence is retained in `artifacts/orders_hardening/`, including source/container
manifests, baseline negative tests, baseline deadlock logs, final regression logs,
`concurrency_results.json`, `*_overlap.json`, `test_totals.json`, isolation/preservation
checks and initial/final Git status. Earlier race evidence and failed harness setup
evidence are retained separately; no existing evidence or containers were deleted.

## Before/after findings

| Finding | Before evidence | Final result |
|---|---|---|
| Notification read failed for authenticated riders | Actual authenticated-role API call returned 42501 | Guarded private projection returns only current user's rows with bounded pagination |
| Token RPC helper inaccessible | Actual authenticated registration returned 42501 | Narrow helper grants plus internal authorization; no table-write grants |
| Token ownership could be overwritten by supplied value | In a rollback-only baseline transaction, temporarily granting the missing helper EXECUTE reproduced takeover under authenticated role | Existing active or inactive token requires current ownership or an owner-issued one-time transfer proof |
| Future-dated rider eligible for discovery | Synthetic future timestamp received an offer | Discovery and acceptance share fail-closed GPS/time validation |
| Offer-before-order lock inversion | Independent baseline clients produced a real 40P01 deadlock | Expiration takes order first; tested expiration/claim/scheduler paths completed without deadlocks |
| Permanent business rejections used 40001 | Six seller and five dispatch branches | 55000 with stable `MYOON_BUSINESS:<code>` detail; genuine transaction conflicts retain original SQLSTATE |
| Notification worker recovery/IDs needed evidence | Enqueue retry could return NULL; no scoped abandoned-event recovery API | Stable event ID, immutable attempt/recovery audit, admin-only inspection/requeue and tested consumer deduplication model |

The baseline token takeover is a **latent policy defect masked by the broken helper
permission**. The temporary grant was only a local rollback-only reproduction of the
intended API being enabled, not a hosted grant or a claim that the broken endpoint
was already externally usable.

## Notification API authorization and payload privacy

`public.rider_get_notifications(p_limit integer default 20)` remains compatible in
name/signature and now delegates to `orders_private.notifications_owned`. That
SECURITY DEFINER helper checks `auth.uid()`, requires an existing profile and denies
accounts with an inactive/unverified rider record. Customers without rider records
can read their own customer notifications. It filters `recipient_user_id=auth.uid()`;
admin/broadcast NULL recipients are not exposed through the personal feed.
The limit is validated at 1–100 and applied **before** aggregation, fixing the old
ineffective aggregate-level LIMIT. No private outbox SELECT grant was added.

The exact registration/unregistration helpers are granted authenticated EXECUTE and
enforce their own identity/ownership checks. The existing guarded escalation-resolution
helper also receives its previously missing narrow grant. Worker, enqueue, expiration,
internal dispatch and scheduler helpers remain ungranted to clients, including admins
using normal client roles. Caller-set `orders.internal_caller` grants no authority.

`safe_notification_payload` retains scalar IDs, machine status/reason codes, bounded
timestamps/numbers and bounded public boutique `store_name`. Customer name, phone,
address/locality/PIN, delivery code, token, transfer proof, arbitrary notes/reasons and
nested/array material are excluded. Only trusted producers can enqueue; public boutique
identity must still come from public catalog data, not secret-bearing free text.
Filtering happens on new enqueue and personal read, so existing private legacy payloads
are not rewritten but cannot leak through this API. Raw provider error bodies and
payloads are omitted from the admin failure summary. No real push was sent.

## Safe device/account transition policy

Existing `rider_register_device_token(token,platform)` allows first registration or
same-owner retry/reactivation. A foreign owner gets `REJECTED/TOKEN_OWNERSHIP_REQUIRED`,
including when the row is inactive. Raw authenticated INSERT/UPDATE/DELETE on the token
registry is revoked; existing self-only SELECT/RLS is retained. Keeping an ownership
tombstone prevents deletion or logout from turning a known token into an unowned token.

Ordinary `rider_unregister_device_token(token)` disables only the caller's token and
invalidates pending transfers. It remains available to an inactive/unverified existing
owner so they can revoke delivery. It does not sign anyone out of Supabase Auth.

New narrow APIs:

- `notification_release_device_token(p_device_token text,p_request_id uuid)`:
  authenticated current owner disables the token and receives a random 256-bit,
  five-minute, token/owner-bound transfer capability. Only its SHA-256 hash is stored.
  Retrying the request returns metadata without disclosing the capability again.
- `notification_claim_device_token(p_device_token text,p_platform text,p_transfer_secret text)`:
  eligible target identity must present the unconsumed owner-issued capability. Token
  and proof rows are locked in that order. One claim changes ownership/reactivates the
  token and appends an immutable ownership event. Same-target retry is historical
  `ALREADY_CLAIMED`; another target cannot replay it. Expiry, owner re-registration,
  a newer release or ordinary unregister invalidate old proofs.

An unverified/inactive rider cannot register, claim or read personal notifications.
This is a conservative account-level policy even if that account also shops as a
customer; logout/release still works. Tokens are not independently attested with FCM
in this task: first registration trusts possession of an as-yet unregistered SDK token.
It does not prove physical device ownership against a stolen unregistered token.

Future client sequence for **ordinary logout**: revoke the token, then sign out.
For an **authorized account switch**: explicitly release while signed in as the owner,
retain the one-time capability securely on that device, sign out, authenticate the new
account, claim, then erase the capability. Do not run ordinary unregister after release,
because it deliberately cancels the pending transfer. If a release response is lost,
the owner must explicitly issue a new request; there is no plaintext-proof recovery.
If no authorized owner session/capability exists, fail closed; no automatic takeover
or unaudited operator override was introduced.

Rotation needs no extra feature: register the new token for the same owner, check
success, then revoke the old token. Same-user retries, cross-account takeover, revoked
tokens, expiry, authorized switch, post-switch registration and old-session rejection
were tested. Live logout/SDK integration is not performed here.

## Locking and GPS corrections

The baseline deadlock was concrete: expiration updated/locked an offer, then its
notification insert needed the referenced order's FK lock; the rider transaction held
that order FOR UPDATE and subsequently needed the offer. PostgreSQL detected 40P01.

Expiration now selects candidate order IDs in deterministic order and acquires each
order FOR UPDATE SKIP LOCKED **before** its offers and notification FK work. It checks
expiry again using server time after locking, processes bounded batches, and never
revives consumed/expired offers. Fallback uses the same expiration helper. Claim and
revocation retain order → rider → offer/assignment locking. Scheduler batches remain
bounded/SKIP LOCKED; no Cron job was installed. Standalone enqueue retries also acquire
the referenced order KEY SHARE before the event-key/index lock. Outbox workers never
subsequently acquire an order lock, avoiding an event → order inversion.

Both discovery and acceptance now call `rider_location_eligible`: online, nonempty,
valid two-dimensional WGS84 point, valid coordinate ranges, timestamp not in the future,
and age within the configured window. The approved zone containment, 3km/6km radii,
nearest-driver ordering and lower-wave exclusions remain unchanged. Public presence
updates accept no client timestamp; after waiting on a conflicting row update they
store and return the actual server-observed timestamp. Invalid NaN/infinite GPS input,
future/stale/empty/offline records and the positive valid path were tested.

## Error contract and compatibility impact

| Condition | Contract after 020 |
|---|---|
| Authorization failure | 42501 |
| Invalid bounded input | 22023; existing unrelated table-integrity validations remain database integrity errors |
| Cancelled/delivered/not-ready/already-assigned dispatch, active earlier wave | 55000 plus `MYOON_BUSINESS:ORDER_CANCELLED`, `ORDER_DELIVERED`, `ORDER_NOT_READY`, `ORDER_ALREADY_ASSIGNED`, `WAVE_ONE_ACTIVE` |
| Cancelled/delivered seller progression, invalid transition, pending cancellation | 55000 plus `ORDER_CANCELLED`, `ORDER_DELIVERED`, `INVALID_TRANSITION`, `CANCELLATION_PENDING` details |
| Actual serialization/inventory conflict | 40001 retained |
| Actual deadlock | 40P01 retained |

The eleven permanent branches no longer invite blind serialization retries. Existing
human messages and function signatures remain. Clients must map 55000/details to a
business message and reserve bounded retry behavior for genuine transaction conflicts.
The 011 atomic `Inventory changed` conflict signal is retained. Tests injected 40001
and 40P01 through a trigger to verify wrapper propagation; those are regression probes,
not claimed as naturally occurring final deadlocks. The natural baseline 40P01 is
separately captured. No new broad exception handler hides transaction errors.

Strict batch/limit validation rejects NULL/out-of-range values rather than treating
them as an unbounded/default request. The token table's direct-write revocation and
new transition handshake also require future clients to use the approved RPC contract.
There is no deployed Orders Flutter adapter to silently update in this task.

Historical SQL tests were preserved. The preparation script generates four explicit
compatibility variants under `artifacts/orders_hardening/compatibility_tests/`:
dispatch and seller tests expect 55000, the fallback test expects customer locality to
be absent from push data, and the old negative permission-gap tests now require working
authenticated read/registration. Other regression files run unchanged. These copies
do not weaken ownership, amount, stock, contact or payment assertions.

## Outbox reliability and authorized recovery

Database creation is exactly once for a correctly chosen idempotency key. Enqueue
returns the original event UUID on an identical retry and rejects mismatched recipient/
order/type/content for that key. Worker retries and admin recovery preserve the event ID.

`process_notification_outbox` is still a privileged **synthetic sink**, not an FCM
implementation. It locks bounded due rows SKIP LOCKED, records immutable attempts,
uses exponential backoff `2^attempt` seconds, and abandons exhausted events. Default
maximum remains three; accepted configuration is 1–10. Attempt records are unique by
event, recovery generation and attempt number. Duplicate polling does not resend a
committed synthetic success. Transaction failure rolls back markers/audit together.

- `admin_list_notification_failures(p_limit integer default 50)` exposes bounded
  failed/abandoned event metadata only to an active authenticated admin.
- `admin_retry_notification(p_event_id uuid,p_request_id uuid,p_reason_code text)`
  permits explicit recovery of an abandoned event with `TRANSIENT_RESOLVED`,
  `TOKEN_REFRESHED` or `OPERATOR_REVIEWED`. It records immutable admin/request/reason
  audit, increments recovery generation, resets the attempt budget and requeues the
  same event. Repeating the same request cannot reset it twice. Delivered events cannot
  be requeued through this API. No broad worker/table access is granted to the admin.

Four new private tables (RLS, no client access): `device_token_transfers`,
`device_token_ownership_events`, `notification_delivery_attempts`,
`notification_recovery_events`. Ownership, attempt and recovery audit is append-only.
One new outbox recovery-generation column and bounded-attempt constraint are additive.
Unexpected legacy values/collisions must stop a future migration, not be silently fixed.

External delivery remains **at least once**. The synthetic crash test committed a
consumer receipt in an independent session while the producer's delivery-marker
transaction later rolled back. A retry observed the same stable event ID twice; the
model consumer's UUID-keyed inbox applied it once. This models the real send/ack gap
and consumer deduplication requirement without pretending a PostgreSQL transaction
can atomically commit an external FCM send. The consumer model is test-only, absent
from Proposal 020. Real consumers/provider retries must use the stable event ID and
current authorized recipient/token binding; no exactly-once external-send claim.

## Final executed verification

| Suite | Passing checks | Failed |
|---|---:|---:|
| Hardening ownership/API/recovery/GPS/error checks | 60 | 0 |
| Hardening privilege/privacy/error-propagation edges | 30 | 0 |
| Fourteen real overlapping-session scenarios, four assertions each | 56 | 0 |
| 019 completion/main/edge/security/contract | 69 + 41 + 18 + 1 | 0 |
| 018 pickup/main/security/contracts | 52 + 23 + 1 + 1 | 0 |
| 017 fallback | 24 | 0 |
| 016 acceptance/main/edge | 64 + 20 | 0 |
| 015 dispatch | 18 | 0 |
| 014 seller fulfillment | 22 | 0 |
| 013 cancellation | 29 | 0 |
| 012 history/details | 27 | 0 |
| 011 foundation | 32 | 0 |
| 011 atomic/main/edge/tax | 55 + 12 + 20 | 0 |
| Cart | 82 | 0 |
| Addresses | 105 | 0 |
| Checkout quotes | 299 | 0 |
| **Total** | **1,161** | **0** |

These are executed PASS checks/notices, not 1,161 independent files. Some unchanged
notices group multiple SQL assertions. Repeated runs and expected baseline vulnerability
reproductions are not added to the final count. The ten Step 7E and eight Step 7D race
suites were not counted again; this step's fourteen scenarios cover the changed paths.
PowerShell parsing and project documentation validation are separate checks. A fresh
ordered application of the full final SQL sequence succeeded in a clean local database.
No Flutter analyzer, Flutter tests or emulator checks were run because Flutter is unchanged.

### Concurrency evidence

Independent psql processes are bounded by statement/process timeouts. Blocking tests
capture the first PID in `pg_blocking_pids(second_pid)` with a Lock wait. SKIP LOCKED
tests deliberately **do not block**: observers capture both independent transactions
alive after their work, with the first lock-holding transaction still open. All final
workers exited successfully, with no 40P01/deadlock detected in the tested scenarios.

1. Expiration skips an order held by claim; expired offer is not revived.
2. Expiration commits first; a late claim rejects the inactive offer.
3. Cron skips an order being claimed; one assignment wins.
4. Parallel Cron workers partition work without duplicate offers.
5. Concurrent same-order fallback returns the already-active wave.
6. Admin revocation plus fallback increments generation and produces fresh offers only.
7. Competing authorized token claimants produce one owner/audit; loser cannot replay.
8. Simultaneous initial registration produces one owner, no takeover.
9. Logout/revocation invalidates a pending transfer before a competing claim.
10. Outbox workers process distinct locked events without duplicate attempts.
11. Concurrent enqueue retry returns one stable database event.
12. Send/ack crash boundary produces two transport observations but one consumer application.
13. Concurrent admin recovery deduplicates the recovery request/generation.
14. Presence update after row-lock wait records actual observation time.

The synthetic consumer initially lacked INSERT privileges because its fixture tables
were owned by the local bootstrap role. The test harness was corrected by granting
only its test-schema tables to the local SQL test owner, not to authenticated users
or production tables. Prior failed evidence is retained. All fourteen cases passed
again against the final proposal; no approval, authorization or data-integrity check
was bypassed to make them pass.

## Isolation and preservation

New retained container `myoon-hardening-20261110150720`: PostgreSQL 17.11, cached
`public.ecr.aws/supabase/postgres:17.11.0.006`, verified desktop-linux local named pipe,
network `none`, no published ports/binds/named volumes, Unix-socket SQL, 2GiB tmpfs.
No hosted project was connected. Known platform background workers were quiesced only
inside this NEW synthetic source while cloning, with connections restored in `finally`.
Baseline/final case databases, synthetic data and evidence are retained; no cleanup.
Tmpfs is disposable, not a recovery backup. Existing container identities and their
running/exited states/codes were verified unchanged. Existing application/cart/customer
data, private backups, prior SQL and unrelated working-tree changes were preserved.

Git remains `main` at `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e`; no staging, commit,
reset, stash or push. Test authentication used synthetic local accounts and SQL-role/
claim simulation, including actual authenticated and anonymous roles. That is not
genuine JWT validation or PostgREST authorization evidence.

## Remaining risks and genuine JWT/PostgREST acceptance plan

The demonstrated permission, ownership, lock-order, future-GPS and permanent-error
defects are locally corrected. Remaining integration gates are explicit:

- No actual FCM/transport or device-token attestation has been configured or tested.
  Client secure storage/erasure of the transfer capability and logout/account-switch
  sequencing need a separately approved implementation/acceptance step.
- Revalidate active recipient/token ownership immediately before real send and scope
  client notification handling to the signed-in account. Pending provider deliveries
  cannot be assumed retractable after logout.
- SKIP LOCKED is nonblocking but can defer busy orders; scheduling fairness/load testing
  beyond these bounded races remains unverified. Real transaction conflicts still need
  bounded retries and monitoring.
- Legacy cancellation notification naming still uses `claimed_by_other` for some generic
  cancellations. It is not a security bypass, but truthful notification wording/event
  semantics need review before live rider messaging. No new UI was added to mask it.
- First registration relies on SDK-token possession; lost owner sessions/capabilities
  fail closed. Any operator recovery/account-deletion/retention policy needs separate
  audited approval rather than removing tombstones ad hoc.
- Real Google/JWT/PostgREST, exposed-schema/grant configuration, request/log redaction,
  transport consumer deduplication and hosted performance remain unverified.

Future acceptance, only after separate approval:

1. Read-only verify `wearnow-customer-dev` identity/reference, actual migration baseline,
   object collisions, backup/recovery and private schema exposure. Do not assume the
   hosted database already has 011–020. Review/version the exact ordered artifacts and
   checksums; never perform an unrestricted push of unrelated proposals.
2. Approve exact synthetic fixture IDs, role assignments and visibility. Preserve the
   owner's existing Cart/item and unrelated addresses/catalog. Do not copy local fixtures
   containing privileged setup/cleanup directly into hosted Supabase.
3. Use the two existing owner-authorized development accounts in isolated emulator/test
   sessions after confirming each authentication method. The owner signs in privately
   through Google where applicable. No passwords, OTPs, tokens or transfer proofs in chat
   or logs; no physical-phone interaction is authorized by this report.
4. Let the authenticated SDK attach genuine JWTs to actual PostgREST calls. Verify personal
   notification reads/pagination and cross-user denial, customer/rider isolation, private
   table/worker denial and anonymous denial. Confirm `orders_private` is not exposed.
5. With synthetic tokens only, verify same-owner retry, raw-value takeover rejection,
   logout/revoke, rotation, secure owner release → private account switch → target claim,
   expiry/replay/unverified-rider rejection, and queued-event account isolation.
6. Verify admin-only failure inspection/recovery with a separately approved scoped test
   admin role; normal clients must not execute workers. Verify 55000/details through the
   actual HTTP error envelope and that genuine conflicts remain distinguishable.
7. If separately approved, run scoped hosted overlap/performance tests without live Cron
   or FCM, using synthetic sinks. Record JWT versus SQL-role evidence separately. Review
   exact test-row cleanup with no in-flight requests; no destructive cleanup is authorized now.

**Hosted readiness assessment: HOLD for deployment/activation, local hardening PASS.**
No unresolved reproduced local security defect is being excused by the JWT limitation,
but local simulation cannot prove the actual hosted API boundary or transport. Exact
artifact approval, hosted preflight/recovery checks and genuine authenticated acceptance
are still required. No production readiness claim. Before an approved artifact commits,
transaction rollback removes its changes; after token transfers or recovery audit exists,
preserve history and use reviewed forward recovery rather than restoring broad grants.

References: official [PostgreSQL locking](https://www.postgresql.org/docs/17/explicit-locking.html),
[SQLSTATE definitions](https://www.postgresql.org/docs/17/errcodes-appendix.html) and
[Supabase functions](https://supabase.com/docs/guides/database/functions).
Stopped after local verification; no hosted deployment or Flutter integration.
