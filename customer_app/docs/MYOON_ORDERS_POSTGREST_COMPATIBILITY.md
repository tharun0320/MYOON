# Orders Step 7H — PostgREST Conflict & Retry Compatibility

10 November 2026. Canonical repository: `C:/Users/Tharun/customer_app`.

**LOCAL-ONLY INVESTIGATION & COMPATIBILITY VERIFICATION COMPLETE.**
Historical Step 7G evidence (`artifacts/orders_jwt_acceptance/`, 92 files), all 31 SQL migration/proposal SHA-256 hashes, and all 35 prior Docker containers were preserved untouched.

- On **PostgREST `v14.18`**, the two transient HTTP conflict-envelope checks (`40001` and `40P01`) remain **BLOCKED BY RUNTIME** because `hasql-transaction`'s `SQL.transaction` (`inRetryingTransaction`) internally catches and retries both codes in an unbounded recursion loop (`fix $ \retry`).
- On **PostgREST `v16.5`** (pinned stable `16.x` release containing upstream PR `#4222` / Issue `#3673` and `hasql-transaction` PR `#23`), **all HTTP conflict-envelope, rollback, bounded client retry, timeout/interruption, and UUID idempotency checks PASS (131/131 assertions on `v16.5`)** with zero SQL changes to Proposals `011`–`020`.
- **Hosted deployment and Flutter integration remain on HOLD** until the actual hosted Supabase PostgREST version and transaction retry behavior on `wearnow-customer-dev` are verified in a separately approved hosted preflight.

---

## 1. Task 1: Upstream Runtime Behavior & Version Matrix

### 1.1 Upstream Root Cause & Fix Identification

| Attribute | PostgREST `v14.18` (Pre-16) | PostgREST `v16.0` – `v16.5` (Stable 16) | Verified Upstream Source |
|---|---|---|---|
| **Transaction Runner** | `SQL.transaction` (`retryOnError = True`) | `SQL.transactionNoRetry` (`retryOnError = False`) | `src/PostgREST/MainTx.hs`, `AppState.hs`, `CLI.hs`, `Config/Database.hs` ([PR #4222](https://github.com/PostgREST/postgrest/pull/4222)) |
| **Underlying Library** | `hasql-transaction` (`inRetryingTransaction`) | `hasql-transaction` (`transactionNoRetry`) | [hasql-transaction Issue #22](https://github.com/nikita-volkov/hasql-transaction/issues/22), [PR #23](https://github.com/nikita-volkov/hasql-transaction/pull/23) |
| **First Stable Release with Fix** | Not backported to `14.x` (`14.18` released 2026-09-10) | **`v16.0`** (released 2026-08-07); latest stable is **`v16.5`** (released 2026-10-18) | [PostgREST CHANGELOG.md](https://github.com/PostgREST/postgrest/blob/main/CHANGELOG.md), [Issue #3673](https://github.com/PostgREST/postgrest/issues/3673) |
| **`40001` (`serialization_failure`)** | Internally retried in unbounded loop (`fix $ \retry`); returns HTTP `200` if a retry succeeds | **Not retried by server**; transaction aborts and immediately returns **HTTP `500`** with `{"code":"40001",...}` | `Hasql/Transaction/Private/Sessions.hs` (`handleTransactionError`) |
| **`40P01` (`deadlock_detected`)** | Internally retried in unbounded loop (`fix $ \retry`); returns HTTP `200` if a retry succeeds | **Not retried by server**; transaction aborts and immediately returns **HTTP `500`** with `{"code":"40P01",...}` | `Hasql/Transaction/Private/Sessions.hs` (`handleTransactionError`) |
| **New Config Required?** | N/A | **No** — `SQL.transactionNoRetry` is unconditional | `src/PostgREST/MainTx.hs` |

### 1.2 Answers to Task 1 Questions

1. **Which stable PostgREST 16 release contains the `40001` retry fix?**
   - **PostgREST `v16.0` (2026-08-07)** is the first stable release containing the fix (*"Fix automatic transaction retries on `40001 (serialization_failure)` errors to prevent replication lag by @laurenceisla in #3673"*, implemented in PR `#4222`, merge commit `41b86fffa507b752e130539dcd9e1fb00a10cad7`). All subsequent `16.x` stable releases (`v16.1`, `v16.2`, `v16.3`, `v16.4`, and **`v16.5` [2026-10-18]**) include it. PostgREST uses even-numbered major versions (`14`, `16`) for stable releases and reserves odd numbers (`15`) for development. The change was not backported to `14.18`.
2. **Is `40P01` behavior also corrected?**
   - **Yes.** In `nikita-volkov/hasql-transaction` ([PR #23](https://github.com/nikita-volkov/hasql-transaction/pull/23), `library/Hasql/Transaction/Private/Sessions.hs`), `handleTransactionError` matches **both** `"40001"` and `"40P01"` with the same `retryOrThrow = if retryOnError then onTransactionError else throwError error` branch. Because PostgREST `v16.0+` invokes `SQL.transactionNoRetry` (`retryOnError = False`), **neither `40001` nor `40P01` is internally retried in PostgREST 16**.
3. **Is new runtime configuration required?**
   - **No** configuration flag is required to disable internal retries on `40001`/`40P01`; `SQL.transactionNoRetry` is the unconditional behavior in `v16.0+`.
   - General `v16` configuration compatibility notes:
     - Requires PostgreSQL 14+ (local and target stack use PostgreSQL `17.11.0.006`).
     - `jwt-role-claim-key` uses RFC 9535 JSON Path (`$.role`) in `16.0` (`#4984`), with pre-v16 JSPath backwards compatibility restored in `16.2` (`#5171`). When left at default, no change is needed.
     - `db-schemas` fails at startup if it includes `pg_catalog` or `information_schema` (`#4359`).
4. **Did the HTTP response contract change?**
   - For `40001` and `40P01`: instead of silently re-executing the transaction and returning HTTP `200 OK`, PostgREST `16.0+` immediately aborts the failed transaction and returns **HTTP `500 Internal Server Error`** with the standard PostgREST JSON error envelope (`code`, `message`, `details`, `hint`).
   - All other SQLSTATE mappings (`42501` -> `401`/`403`, `22023` -> `400`, `55000` -> `500`, `PGRST106` -> `406`, `PGRST202` -> `404`) are identical between `v14.18` and `v16.5`.
5. **Can Supabase-managed hosting be assumed to use PostgREST 16?**
   - **No.** Managed Supabase projects roll out PostgREST upgrades on a platform-controlled schedule and may still run `v12.x` or `v14.x` (as noted in [Supabase Discussion #50151](https://github.com/orgs/supabase/discussions/50151)). Hosted runtime behavior must be treated as unknown until verified against the actual hosted project.

---

## 2. Task 2 & Task 3: Isolated API Compatibility & Conflict Tests

### 2.1 Fresh Isolated Local Test Stack

Evidence directory: `artifacts/orders_postgrest_compatibility/`
Runner: `scripts/checkout/Run-OrdersPostgrestCompatibility.mjs`
Local test instrumentation: `supabase/tests/orders_postgrest_compat_local_only.sql`

| Service | Container Name | Image & Digest | Network |
|---|---|---|---|
| PostgreSQL 17 | `myoon-compat-db-20261110110703134` | `public.ecr.aws/supabase/postgres:17.11.0.006` (`sha256:c141fd17ac6a...`) | `myoon-compat-net-20261110110703134` (`--internal`) |
| GoTrue Auth | `myoon-compat-auth-20261110110703134` | `public.ecr.aws/supabase/gotrue:v2.197.0` (`sha256:1736a63078f5...`) | `myoon-compat-net-20261110110703134` (`--internal`) |
| PostgREST 14.18 | `myoon-compat-rest14-20261110110703134` | `postgrest/postgrest:v14.18` (`sha256:c7cd7e265a85b05248abf53f4473fcec7e327c282d0bd0cf60f1551996d09fcf`) | `myoon-compat-net-20261110110703134` (`--internal`) |
| PostgREST 16.5 | `myoon-compat-rest16-20261110110703134` | `postgrest/postgrest:v16.5` (`sha256:1347d7552b88f17832912c06afbf7c43209af6eeeb60834b04aae12c9bd9d5cc`) | `myoon-compat-net-20261110110703134` (`--internal`) |

Both `rest14` and `rest16` connected to the same isolated PostgreSQL 17 database (`authenticator` role) and validated genuine HS256 JWTs issued by GoTrue `v2.197.0` over HTTP.

### 2.2 Side-by-Side HTTP Conflict Comparison (`v14.18` vs. `v16.5`)

Source evidence: `artifacts/orders_postgrest_compatibility/conflict_comparison.json`

| Metric / Observation | `v14.18` (`40001`) | `v16.5` (`40001`) | `v14.18` (`40P01`) | `v16.5` (`40P01`) |
|---|---|---|---|---|
| **RPC Exercised** | `jwt_test_serialization` | `jwt_test_serialization` | `jwt_test_deadlock` | `jwt_test_deadlock` |
| **Overlapping Backend PIDs** | `[408, 824]` | `[415, 941]` | `[408, 824]` | `[415, 941]` |
| **PG Engine Errors Logged** | `1` | `1` | `1` | `1` |
| **Internal Server Retry?** | **Yes** (`true`) | **No** (`false`) | **Yes** (`true`) | **No** (`false`) |
| **Initial HTTP Statuses** | `[200, 200]` | **`[200, 500]`** | `[200, 200]` | **`[500, 200]`** |
| **Initial Elapsed Time** | `5,183 ms` (2×2.5s) | `2,678 ms` (1×2.5s) | `6,148 ms` | `3,663 ms` |
| **Error Body `code`** | *(Hidden from client)* | **`"40001"`** | *(Hidden from client)* | **`"40P01"`** |
| **DB Counter Before Client Retry** | `"2"` (already retried) | **`"1"`** (rolled back cleanly) | `"2,2"` (already retried) | **`"1,1"`** (rolled back cleanly) |
| **Bounded Client Retry Attempts** | `0` (not triggered) | **`1`** (<= 2 max) | `0` (not triggered) | **`1`** (<= 2 max) |
| **Client Retry HTTP Status** | N/A | **`200`** | N/A | **`200`** |
| **Final DB Counter Value** | `"2"` | **`"2"`** | `"2,2"` | **`"2,2"`** |
| **Check Outcome** | `BLOCKED_BY_RUNTIME` | **`PASS`** | `BLOCKED_BY_RUNTIME` | **`PASS`** |

#### Exact HTTP 500 Error Envelopes Observed on PostgREST `v16.5`

- **Serialization Failure (`40001`) on `v16.5`**:
  ```json
  {
    "code": "40001",
    "details": null,
    "hint": null,
    "message": "could not serialize access due to concurrent update"
  }
  ```
- **Deadlock Detected (`40P01`) on `v16.5`**:
  ```json
  {
    "code": "40P01",
    "details": "Process 941 waits for ShareLock on transaction 1135; blocked by process 415.\nProcess 415 waits for ShareLock on transaction 1134; blocked by process 941.",
    "hint": "See server log for query details.",
    "message": "deadlock detected"
  }
  ```

### 2.3 Boundedness, Timeout/Interruption & Idempotency Proofs

1. **Unbounded Server Retry Loop on `v14.18` (`multiWaveV14`)**:
   - A single `POST /rpc/jwt_test_serialization_window` (`p_sleep_sec: 1.4`) request on `v14.18` was hit by two sequential fast concurrent updates (`p_sleep_sec: 0.1`).
   - PostgreSQL logged **`2` separate `40001` serialization failures** during that single HTTP call before the 3rd internal execution succeeded and returned HTTP `200` (`finalCounterValue: 3`).
   - Confirmed in `Hasql/Transaction/Private/Sessions.hs`: `inRetryingTransaction` uses `fix $ \retry -> ...` with no maximum attempt counter or backoff.
   - **Risk on `v14.18`**: Under sustained contention or if any function accidentally raises `40001`/`40P01` deterministically, `v14.18` loops until statement or socket timeout, holding pool connections and generating WAL/log churn.
2. **Bounded Client Retry Exhaustion on `v16.5` (`clientExhaustionV16`)**:
   - When `40001` contention was sustained across the initial call and both bounded client retries (`maxClientRetries: 2`), `v16.5` did zero internal retries and the client stopped deterministically after **`3` total HTTP attempts** (`victimHttpStatuses: [500, 500, 500]`, `victimErrorCodes: ["40001", "40001", "40001"]`).
3. **HTTP Connection Timeout / Interruption, Request UUID Reuse & Zero Runaway Transactions**:
   - While an exclusive lock was held on `public.checkout_quotes` for `2.4s`, `customerA` invoked `POST /rpc/order_create_cod` (`p_request_id = orderAReqUuid`) with a `1.0s` HTTP client timeout (`curl --max-time 1`).
   - Client timed out at `1,129 ms` (`exitCode: 28`, `"Operation timed out after 1001 milliseconds with 0 bytes received"`).
   - Once the lock released, `pg_stat_activity` confirmed **`activeAfterTimeout = 0`** (`usename = 'authenticator' and state = 'active'`) — **no runaway server transactions**.
   - Retrying `POST /rpc/order_create_cod` with the **original `p_request_id` UUID** (`orderAReqUuid`), followed by a second UUID retry (`ALREADY_CREATED`), produced:
     - `orders_for_request`: **`1`**
     - `payments_for_order`: **`1`**
     - `items_for_order`: **`1`**
     - `placed_events`: **`1`**
     - `stock_remaining`: **`49`** (deducted once from `50`).
   - Full 6-stage lifecycle (`placed -> confirmed -> packing -> ready_for_delivery -> out_for_delivery -> delivered`) and UUID retries on `order_acknowledge_handover`, `order_complete_cod_delivery`, `order_get_cod_completion_result`, and `order_cancel` all passed on `v16.5` with zero duplicate mutations.

---

## 3. Task 4: API Error Mapping & Flutter Contract Assessment

### 3.1 Verified SQLSTATE-to-HTTP Mapping (`v14.18` & `v16.5`)

| SQLSTATE / Code | Category | Triggered Scenario in Suite | `v14.18` HTTP Status | `v16.5` HTTP Status | Server Auto-Retry? | Client Retry Allowed? |
|---|---|---|---:|---:|---|---|
| `42501` (Anon) | Insufficient Privilege | Anonymous `orders_list` | `401` | `401` | No | **Never** |
| `42501` (Auth) | Insufficient Privilege | Unauthorized role (`customerA` -> `admin_list_notification_failures`, `dispatch_cron_tick`, raw `fcm_device_tokens` insert) | `403` | `403` | No | **Never** |
| `22023` | Invalid Parameter Value | Null UUIDs on `order_create_cod`, expired/stale quote | `400` | `400` | No | **Never** |
| `55000` | Object Not In Prerequisite State | Permanent MYOON business rule (`order_confirm` on `cancelled` or `ready_for_delivery` order) | `500` | `500` | **No** (verified 1 PG error per call on both) | **Never** |
| `PGRST106` | Schema Not Exposed | `Accept-Profile: orders_private` | `406` | `406` | No | **Never** |
| `PGRST202` | Function Not Found | Unexposed helper `/rpc/create_cod_order` | `404` | `404` | No | **Never** |
| `40001` | Serialization Failure | Concurrent `SERIALIZABLE` update | `200` *(hidden by auto-retry)* | **`500`** (`code: "40001"`) | Yes on `v14.18` / **No on `v16.5`** | **Yes** (bounded <= 2 retries, with same `p_request_id`) |
| `40P01` | Deadlock Detected | Competing lock-order cycle | `200` *(hidden by auto-retry)* | **`500`** (`code: "40P01"`) | Yes on `v14.18` / **No on `v16.5`** | **Yes** (bounded <= 2 retries, with same `p_request_id`) |

### 3.2 Evaluation: Does HTTP `500` for `55000` Require Remapping Before Flutter Integration?

- **Why PostgREST returns HTTP `500` for `55000`**:
  - PostgREST's built-in `pgErrorStatus` table maps Class `55` (`55000` `object_not_in_prerequisite_state`, `55006`, `55P03`) to HTTP `500 Internal Server Error`, while preserving `"code": "55000"` and the exact exception `"message"` in the JSON response body.
- **Should SQL Proposals `011`–`020` be altered to use `PT409` or `P0001`?**
  - **No.** Changing `55000` to a PostgREST-proprietary `PT409` SQLSTATE would violate standard ANSI/PostgreSQL error classes and break the 1,105 existing SQL regression assertions that validate `SQLSTATE '55000'`.
- **Compatibility-Safe Flutter Error-Handling Contract**:
  - In `supabase_flutter`, any non-2xx PostgREST response throws a `PostgrestException` containing `code` (the PostgreSQL SQLSTATE string), `message`, `details`, and `hint`.
  - Before live Flutter Orders integration is enabled, the Flutter Orders repository error mapper must classify `PostgrestException` by **`error.code` (SQLSTATE)** rather than raw HTTP status `500` alone:
    1. **`code == '40001' || code == '40P01'` (Transient Database Conflict)**:
       - Eligible for **bounded client retry** (maximum 2 retries with 100–250 ms jittered backoff), **always reusing the original `p_request_id` UUID** on mutating RPCs.
       - Never convert `40001`/`40P01` silently into a permanent business rejection unless all bounded retries are exhausted, in which case surface a retryable *"Temporary conflict — please try again"* message.
    2. **`code == '55000'` (Permanent Domain Prerequisite State Conflict)**:
       - Classify as a deterministic domain state conflict (equivalent to semantic HTTP `409 Conflict` in the app domain model, e.g., `OrderStateConflictFailure`), **never retry**, and trigger an immediate state refresh (`order_details` / `orders_list`) so the UI reflects the current server state.
    3. **`code == '22023'` (Invalid Input / Stale Quote)**:
       - Classify as a validation / quote-refresh required error (`400`), **never retry** with the same stale quote.
    4. **`code == '42501'` (Authorization / Ownership Denial)**:
       - Classify as unauthorized (`401`/`403`), **never retry**.

---

## 4. Task 5: Final Decision Matrix & Updated Step 7G Gate Status

### 4.1 HTTP Conflict & Error Contract Decision Matrix

| Requirement / Verification Check | PostgREST `v14.18` Outcome | PostgREST `v16.5` Outcome | Supporting Evidence |
|---|---|---|---|
| **Genuine `40001` HTTP Error Envelope** | **BLOCKED BY RUNTIME** *(internally retried -> HTTP 200)* | **PASS** *(HTTP 500, `code: "40001"`, 0 server retries)* | `conflict_comparison.json` (`v14_18.40001` vs `v16_5.40001`) |
| **Genuine `40P01` HTTP Error Envelope** | **BLOCKED BY RUNTIME** *(internally retried -> HTTP 200)* | **PASS** *(HTTP 500, `code: "40P01"`, 0 server retries)* | `conflict_comparison.json` (`v14_18.40P01` vs `v16_5.40P01`) |
| **Bounded Client Retry on `40001` / `40P01` (<= 2 retries)** | **BLOCKED BY RUNTIME** *(client retry branch unreachable)* | **PASS** *(1 retry succeeded; exhaustion capped at 2 retries / 3 total attempts)* | `conflict_comparison.json` (`v16_5`, `clientExhaustionV16`) |
| **Failed Conflict Transaction Rollback Integrity** | **PASS** *(rollback occurred before internal retry)* | **PASS** *(counter `1` / `1,1` before client retry; `2` / `2,2` after retry)* | `conflict_comparison.json` |
| **HTTP Timeout / Disconnect + Original `p_request_id` UUID Reuse** | **PASS** *(verified in Step 7G/7H)* | **PASS** *(curl exit 28 -> retry with same UUID -> 1 order, 1 payment, stock 49)* | `compatibility_checks.json` (checks 443–490) |
| **No Runaway Server Transactions After Failure/Timeout** | **PASS** (`activeHttpTransactions = 0`) | **PASS** (`activeAfterTimeout = 0`, `finalActiveTx = 0`) | `compatibility_checks.json`, `preservation_check.json` |
| **`42501` Authorization Failure Mapping (`401` / `403`)** | **PASS** | **PASS** | `compatibility_checks.json` (checks 312–380, 404–418) |
| **`22023` Invalid Input Mapping (`400`)** | **PASS** | **PASS** | `compatibility_checks.json` (checks 382–394) |
| **`55000` Permanent Business Error Mapping (`500`, 0 retries)** | **PASS** | **PASS** | `compatibility_checks.json` (checks 530–603) |

### 4.2 Updated Step 7G Acceptance-Gate Status

- **Historical Step 7G Record (`PostgREST 14.18`)**: Unchanged (`207` passed, `2` blocked by `v14.18` automatic transaction retry, `1,105` SQL regressions passed).
- **Step 7H Local Compatibility Status (`PostgREST 16.5`)**: **LOCAL PASS (`131/131` checks on `v16.5`)**. All validated Orders SQL Proposals (`011`–`020`) are 100% compatible with PostgREST `16.5` without modification, and both previously blocked HTTP conflict-envelope and bounded client retry requirements pass on `PostgREST 16.5`.
- **Overall Hosted Deployment Gate**: Remains **HOLD** until hosted runtime preflight confirms the PostgREST version on `wearnow-customer-dev`.

---

## 5. Remaining Hosted Compatibility Concerns & Recommended Next Step

### 5.1 Remaining Hosted Compatibility Concerns
1. **Unknown Hosted PostgREST Version on `wearnow-customer-dev`**:
   - If `wearnow-customer-dev` runs PostgREST `< 16.0` (e.g. `12.x` or `14.x`), genuine `40001`/`40P01` errors will be retried internally by PostgREST rather than surfaced to the Flutter client.
   - Because Proposal `020` already migrated all permanent MYOON business errors from `40001` to `55000`, `v14.x` will **not** enter infinite retry loops on MYOON business rule rejections (verified: `55000` is never retried by `v14.18`).
   - However, under `v14.x`, genuine `40001`/`40P01` database contention is retried inside `hasql-transaction` up to PostgreSQL's `statement_timeout` (`authenticator` role default in Supabase is typically `8s`).
2. **Statement Timeout Guardrail**:
   - Regardless of whether hosted Supabase runs PostgREST `14.x` or `16.x`, ensuring a bounded `statement_timeout` (e.g. `5s`–`8s`) and `lock_timeout` on the `authenticator` / `authenticated` roles guarantees that no transaction can hang indefinitely.

### 5.2 Recommended Next Step
1. Keep hosted deployment and Flutter Place Order on **HOLD** until owner review of this Step 7H report.
2. When authorized for **read-only hosted preflight** on `wearnow-customer-dev`:
   - Inspect the live PostgREST version (`GET /` root OpenAPI `info.version` or project infrastructure version) and `authenticator` role `statement_timeout`.
   - If hosted PostgREST is `< 16.0`, either:
     - **(Option A)** Upgrade PostgREST to `16.x` via Supabase project infrastructure settings so client-visible `40001`/`40P01` envelopes match local `v16.5`, **or**
     - **(Option B)** Formally accept server-managed transient retry for `40001`/`40P01` on `v14.x` (safe because Proposal `020` eliminated all non-transient `40001` raises and bounded `statement_timeout` caps server execution), while keeping the client's bounded `40001`/`40P01` retry handler active for forward compatibility when Supabase upgrades to `v16+`.

---

## 6. Preservation Evidence

Verified in `artifacts/orders_postgrest_compatibility/preservation_check.json`:
- **31/31** SQL migration and proposal SHA-256 hashes unchanged (`allSqlHashesUnchanged: true`).
- **35/35** prior Docker containers (including all Step 7G containers) preserved with identical IDs and running states (`allPriorContainersPreserved: true`).
- **92/92** Step 7G evidence files in `artifacts/orders_jwt_acceptance/` unchanged (`allStep7gEvidenceUnchanged: true`).
- **0** active HTTP transactions remaining (`activeHttpTransactions: 0`).
- Git `HEAD` unchanged at `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e`; no commits, pushes, hosted calls, or Flutter edits performed.
