# MYOON Step 7E — Verified delivery completion and COD

10 November 2026. **PASS for isolated local database verification: 1,055 recorded
checks passed, 0 failed in final runs.** No hosted access/deployment, Flutter changes,
real cash handling, phone operations, live Cron/FCM, returns or exchanges.
Orders backend remains unhosted and Place Order remains disabled.

## Exact files

- `supabase/proposals/019_verified_delivery_cod.sql`
- `supabase/tests/delivery_completion_run_local_only.ps1`
- `supabase/tests/delivery_completion_contract_local_only.sql`
- `supabase/tests/delivery_completion_local_only.sql`
- `supabase/tests/delivery_completion_edge_local_only.sql`
- `supabase/tests/delivery_completion_security_local_only.sql`
- `supabase/tests/delivery_completion_concurrency_local_only.ps1`
- `docs/superpowers/plans/2026-11-10-verified-delivery-completion.md`
- This report and append-only status summaries in `docs/AI_HANDOFF.md`,
  `docs/ai/HANDOFF.md`, `docs/ai/FEATURE_STATUS.md`.

Proposal 019 SHA-256:
`8533EDC2EF69CB7A0884B33CDBD765A184F35EC415BB0D9E5F0018FDD6D902FC`.
All pre-existing proposal/migration hashes are unchanged. No versioned migration was
created. Prerequisites: nine versioned migrations through Checkout 010, both 011
proposals and 012–018. Proposal 007 is not used. Existing tests were run unchanged.

## Delivery proof and independent cash evidence

The order owner, authenticated through `auth.uid()`, requests an eight-digit delivery
code after verified pickup. The code is bound to this order and its current assignment,
expires after five minutes, and is returned only once to that customer. Leading zeros
are preserved. Only a salted bcrypt cost-10 hash is stored in the proposal's tables.
Cryptographic random bytes use rejection sampling to avoid modulo bias; rotation
also rejects any value matching a historical code for that order.

Five incorrect attempts exhaust a credential. Twenty total failures exhaust the
order's verification budget across rotations. Issuance has a 30-second cooldown and
a maximum of twenty credentials per order. The order lock serializes checking and
incrementing these limits. They are conservative local security-policy choices;
operational reset/recovery approval remains separate. Failed business responses must
commit normally through the future RPC request transaction to retain attempt counters.

An issuance retry returns `ALREADY_ISSUED` metadata without returning the secret again.
That means the original request exists, not that an expired/invalidated code is active.
If the one-time response was lost, the customer must explicitly request a new UUID
after the cooldown. Old proof is invalidated, never silently extended.

**Delivery proof is not cash proof.** The customer separately and explicitly acknowledges
having tendered cash. Its immutable attestation captures the historical authoritative
amount and current assignment with a five-minute expiry. This acknowledgment has no
amount override argument and does not change the payment ledger. The current assigned
rider must independently confirm receipt of exactly `orders.total_payable_paise`.
Customer and rider identities must differ. Neither side alone can mark COD collected.

These are authenticated digital attestations, not independent physical-world proof
against collusion, coercion or dishonest statements. No real customer interaction or
physical cash collection was performed in this task.

## Public RPC contracts

All public entry points are SECURITY INVOKER wrappers over fixed-empty-search-path,
guarded private SECURITY DEFINER implementations. PUBLIC/anon EXECUTE is revoked;
authenticated execution is narrowly granted. Tables remain private with RLS enabled
and no authenticated table access. Internal assignment-context and trigger functions
are not granted to clients.

| RPC | Arguments | Result |
|---|---|---|
| `order_create_delivery_code` | `p_order_id uuid, p_request_id uuid` | `ISSUED`, `verification_id`, one-time `delivery_code`, `expires_at`; retry `ALREADY_ISSUED` without code |
| `order_acknowledge_cod_tendered` | `p_order_id uuid, p_cash_tendered boolean, p_request_id uuid` | `ACKNOWLEDGED`, `attestation_id`, server `amount_paise`, `expires_at`; same request returns same attestation |
| `order_complete_cod_delivery` | `p_order_id uuid, p_delivery_code text, p_collected_amount_paise bigint, p_cash_received boolean, p_request_id uuid` | `COMPLETED`, `order_id`, immutable `receipt_id`, `amount_paise`, `collected_at`, `order_status: delivered`, `payment_status: collected` |
| `order_get_cod_completion_result` | `p_request_id uuid` | Original successful result for authenticated original collector, or `NOT_FOUND`; read-only, no secret required |
| `order_report_delivery_exception` | `p_order_id uuid, p_reason_code text, p_request_id uuid` | `RECORDED`, `exception_id`, `order_id`, `reason_code`; same request deduplicates |

Completion requires a mandatory request UUID. Exact successful retries return the
original receipt/time, before active-assignment validation because successful delivery
has already released that assignment. Changed successful-request arguments return
`REQUEST_MISMATCH`. A new request against a delivered order returns
`ORDER_ALREADY_DELIVERED`; it cannot collect again. The collector-only lookup permits
recovery after process restart without persisting a delivery secret. It returns the
historical outcome, not a new collection or a promise about subsequent administrative
payment adjustments. Other accounts cannot retrieve that collector's result.

Only the owner can issue codes or acknowledge cash. Only the active verified assigned
rider can perform a new completion, and a matching immutable 018 pickup receipt is
mandatory. Anonymous, unrelated riders, revoked assignments and customer attempts
to complete are denied. A legitimate historical collector can read their own receipt
even after the active assignment has completed; that read does not mutate anything.

Authorization failures use 42501; malformed/missing arguments use 22023. Expected
business failures return `status: REJECTED` and codes including:
`ASSIGNMENT_INACTIVE`, `ORDER_NOT_OUT_FOR_DELIVERY`, `NO_VERIFIED_PICKUP`,
`ISSUE_RATE_LIMITED`, `ISSUE_LIMIT_EXHAUSTED`, `ORDER_ATTEMPTS_EXHAUSTED`,
`CASH_CONFIRMATION_REQUIRED`, `AMOUNT_MISMATCH`, `PAYMENT_STATE_INVALID`,
`VERIFICATION_REQUIRED`, `VERIFICATION_STATE_INVALID`, `ATTEMPTS_EXHAUSTED`,
`VERIFICATION_EXPIRED`, `VERIFICATION_INCORRECT`, `CUSTOMER_CASH_ACK_REQUIRED`,
`CASH_ACK_EXPIRED`, `REQUEST_MISMATCH`, `ORDER_ALREADY_DELIVERED`,
`EXCEPTION_STATE_INVALID`. No new permanent-business use of 40001 and no broad
exception handler masks genuine serialization/deadlock failures.

## Database objects, locking and atomicity

Five new private tables, all RLS enabled and client table grants revoked:

- `delivery_verification_guards`: persistent aggregate failure/issuance guard per order.
- `delivery_confirmation_credentials`: assignment/customer binding, slow hash, bounded
  attempts, issued/expiry/invalidation/consumption timestamps, customer/request uniqueness.
  A partial unique index permits one non-invalidated, unconsumed credential per order.
- `cod_customer_attestations`: immutable customer cash-tender evidence and historical amount.
- `cod_collection_receipts`: immutable receipt, collector/request uniqueness and unique
  order, payment, assignment, verification and attestation references.
- `delivery_exception_events`: immutable actor/request/reason/timestamp audit, deduplicated
  by actor/request. No unbounded free-text personal data is collected.

New attestations, receipts and exception events have append-only tamper-prevention
triggers. An assignment transition invalidates unused delivery credentials. Database
owners remain trusted operators; this does not claim tamper resistance against superusers.

New mutation paths lock **order → rider → assignment → payment → proof/guard records**.
Expiry is sampled after waits, and rechecked after the final proof lock/hash work.
The order must still be out for delivery, with the exact assigned rider and pickup
receipt. The ledger amount must equal the immutable order total and remain COD
pending collection, without existing collector/timestamp or reconciliation metadata.
Missing/inconsistent payment or verification-guard state fails closed.

One transaction inserts the COD receipt, records the exact collected amount/time/
collector in the existing ledger, consumes delivery proof, marks the order delivered,
and inserts one existing primary Delivered event. The existing terminal-order trigger
completes the assignment, releases its rider and invalidates outstanding offers;
the existing contact projection/RLS masks rider contact after delivery. Unused codes
are invalidated. The cash attestation remains immutable, consumed through its unique
receipt reference; it cannot fund a second receipt.

No live catalog price is read to calculate collection. Historical item/GST/delivery/
total snapshots and stock remain unchanged. Payment becomes **collected**, not settled
or reconciled; reconciliation fields remain unset. No partial cash, tips, refund,
gateway, settlement or reconciliation operation was added.

An injected failure at the Delivered-event insert rolled back receipt, code consumption,
payment collection, order status, assignment completion and dependent audit/outbox
mutations. Genuine database failures propagate; clients retry the same request UUID.

## Failure and operational exception process

Recognized audit reasons: `RECIPIENT_UNAVAILABLE`, `DELIVERY_REFUSED`,
`PAYMENT_UNAVAILABLE`, `VERIFICATION_FAILED`, `ADMIN_ASSISTANCE`, `PAYMENT_DISPUTE`,
`RECONCILIATION_DISCREPANCY`. The current assigned rider, owning customer or authorized
admin can record appropriate cases. Completed-order reports are restricted to dispute,
discrepancy or admin-assistance reasons. These reports do not resolve themselves.

- Unavailable/refusing recipient or inability to pay: keep out for delivery and pending
  COD; record the appropriate exception and request admin review.
- Wrong code: persist a bounded failed attempt; do not collect or deliver.
- Expired code/attestation: require fresh explicit customer action, subject to limits.
- Exhausted limits: preserve the hold and audit an assistance request; no counter-reset
  or override RPC is provided.
- Connection loss after submission: retry the same UUID; after process restart use the
  collector-only result lookup. Neither path adds another collection.
- Withdrawal after pickup: existing ordinary release/revocation remains rejected.
- Post-pickup custody incident, payment dispute or settlement discrepancy: audit only;
  separately authorized operational recovery/reconciliation is required. No refund,
  return, exchange, extra order state or silent delivery override was introduced.

## Security/privacy and carried-forward blockers

Only the owner receives a newly issued plaintext code; no code/hash is included in
rider summaries, order projections, receipt responses, exception records or notification
payloads. The proposal does not log secrets or include them in error messages. Tests
hold codes in local SQL variables; concurrency uses an isolated, private **fixture-only**
`delivery_test` table/helper so worker SQL/output never contains the generated code.
That test schema is absent from Proposal 019, never deployed, and contains only synthetic
ephemeral test material. No real accounts, tokens, phone numbers or customer data were used.

The local image reports `log_statement=ddl`, `pgaudit.log=none` and
`log_parameter_max_length_on_error=0`. No logging settings were changed. Future hosted
activation additionally requires TLS and a review of API/client/observability logging
to redact code request/response bodies; local checks do not prove hosted log privacy.

Step 7D findings remain explicitly unresolved and unchanged:

- Notification helper grants/read adapter gaps; owner-run SQL tests do not prove
  authenticated notification APIs work.
- FCM token ownership/re-registration protection before exposing the definer helper.
- Scheduler global-expiration versus claim lock-order inversion; dedicated stress/fix
  remains required before Cron activation. New delivery functions do not enable Cron.
- Future-dated dispatch presence filtering; acceptance already rejects such presence.
- Legacy permanent business errors using 40001 in seller/dispatch paths; no new misuse.
- Real outbox delivery needs an at-least-once/consumer-idempotency contract. Synthetic
  sink tests do not establish exactly-once external notification delivery.

No additional fixes to these subsystems were necessary for local delivery completion.
No live notification readiness, hosted deployment readiness or production readiness claim.

## Executed tests

| Suite | Passed | Failed |
|---|---:|---:|
| Delivery completion/COD/authorization/rollback/history | 69 | 0 |
| Delivery limits/payment-state edges | 41 | 0 |
| New RPC grants/RLS/privacy checks | 18 | 0 |
| New contract existence | 1 | 0 |
| Ten genuine overlapping-session cases, four assertions each | 40 | 0 |
| 018 pickup/security/contract/scheduler guard | 52 + 23 + 1 + 1 | 0 |
| 017 fallback | 24 | 0 |
| 016 rider acceptance main/edge | 64 + 20 | 0 |
| 015 dispatch | 18 | 0 |
| 014 seller fulfillment | 22 | 0 |
| 013 cancellation | 29 | 0 |
| 012 history/details | 27 | 0 |
| 011 foundation | 32 | 0 |
| 011 atomic/main/edge/GST | 55 + 12 + 20 | 0 |
| Cart | 82 | 0 |
| Addresses | 105 | 0 |
| Checkout quotes | 299 | 0 |
| **Total** | **1,055** | **0** |

Counts use executed PASS notices/check functions; some unchanged regression notices
group multiple SQL assertions. Races count observed overlap, expected response,
receipt count, and combined order/Delivered-event/payment integrity. Duplicate-request
response validation also compares the returned receipt IDs. Repeated executions are
not double-counted. Contract and result-recovery tests failed before the corresponding
implementation, then passed. PowerShell parsing and project documentation validation
are separate checks. No Flutter tests/analyzer were run because no Flutter files changed.

Fresh isolated application of the complete final baseline/proposal sequence succeeded.
All authentication tests are local SQL-role/claim simulations, not genuine JWT/PostgREST,
Google authentication, phone acceptance or real customer/cash evidence.

### Genuine concurrency evidence

Independent PostgreSQL client processes hold the first transaction open with four-second
sleep. For every race an observer captured second-session `wait_event_type=Lock` and
the first PID in `pg_blocking_pids(second_pid)`. Bounded SQL/process timeouts apply.

| Race | Second result | COD receipts |
|---|---|---:|
| Same request UUID | Original `COMPLETED` result/receipt | 1 |
| Different completion UUID | `ORDER_ALREADY_DELIVERED` | 1 |
| Complete then ordinary admin revoke | `ASSIGNMENT_NOT_RELEASABLE` | 1 |
| Ordinary revoke denied, then complete | `COMPLETED` | 1 |
| Privileged synthetic revocation, then complete | 42501 | 0 |
| Payment voided before completion | `PAYMENT_STATE_INVALID` | 0 |
| Complete then pending-only payment compare-and-set | `NOT_PENDING`; collected preserved | 1 |
| Code expires during order-lock wait | `VERIFICATION_EXPIRED` | 0 |
| Fifth failed attempt versus valid completion | `ATTEMPTS_EXHAUSTED` | 0 |
| First completion rolled back, then retry | `COMPLETED`, one committed receipt | 1 |

The forced-revocation and payment-change controllers use only privileged synthetic
local fixture SQL, not a newly authorized production incident/settlement API. The
pending-only compare-and-set is a test controller, not implemented administrative
payment functionality. All final guards were included in the final concurrency run;
earlier evidence is retained separately. Receipt/status/payment invariants held.

## Isolation, preservation and reproduction

Retained new container: `myoon-delivery-completion-20261110143054`, PostgreSQL 17.11,
cached `public.ecr.aws/supabase/postgres:17.11.0.006`, local desktop-linux named pipe.
Verified network `none`, no published ports, host binds or named-volume mounts,
Unix-socket SQL, and 1GiB tmpfs PGDATA. Existing containers and their data were never
started, stopped, removed or changed. Hash/state manifests preserve initial evidence.
An optional final job-count probe found that this local database has no `cron.job`
relation; the corrected non-mutating inventory records that absence. No Cron
installation or activation was performed. This probe did not modify data.

The clone harness temporarily quiesces only its NEW synthetic source's known platform
workers to create independent local case databases, restoring source connections in
`finally`. Case databases, synthetic records, code fixtures and evidence are retained;
no automatic cleanup occurred. Tmpfs is disposable on stop, not a recovery backup.

Reproduction: initialize `delivery_completion_run_local_only.ps1 -Initialize -Regression`;
load unchanged `rider_acceptance_fixtures_local_only.sql`; run the new contract, main,
edge and security SQL files through that runner; run the new concurrency runner.
Prior atomic and fallback suites use a separate clean database from
`-BootstrapClean -Database completion_clean_<timestamp>` and their unchanged fixtures.
The 017 wrapper expects its fixture/suite copied to their named `/tmp` paths. Never
run these synthetic fixtures against hosted Supabase.

Git remains `main` at `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e`; existing unrelated
dirty/untracked work is preserved. No staging, commit or push.

Future gates: independently approve/version/deploy the SQL, verify hosted dependencies,
private API exposure and grants, logging/TLS, real authenticated acceptance, owner-approved
code/exception UX and operational custody/cash-recovery procedures. Before a transaction
commits, rollback removes all dependent completion writes. After a real receipt/custody
commit, preserve audit and use reviewed forward recovery; do not undo real physical cash
or custody by blindly restoring an earlier status. No settlement or refund flow exists.

Reference checks: official [PostgreSQL pgcrypto](https://www.postgresql.org/docs/17/pgcrypto.html),
[PostgreSQL 17 locking](https://www.postgresql.org/docs/17/explicit-locking.html) and
[Supabase functions](https://supabase.com/docs/guides/database/functions).

Stopped after local verification. Hosted deployment and live integration require
separate approval.
