# MYOON Checkout Stage 2 — Gate C local database acceptance

9 November 2026 (Asia/Calcutta). **PASS — LOCAL DATABASE TESTING ONLY.**

Owner-approved isolated local testing is complete. Genuine Google/JWT/PostgREST
acceptance and any hosted test mutations remain separately unapproved and untested.
No claim of full hosted Gate C, app acceptance or production readiness is made.

## Environment and isolation

- New container: `myoon-gate-c-local-20261109183149` (retained for review).
- Local engine: explicit Docker `desktop-linux`, Windows named-pipe endpoint.
  Docker/Compose environment overrides rejected; cached image checked by ID.
- PostgreSQL 17.11, pinned image
  `sha256:c141fd17ac6a76c4323e90b3aee8ff1a23d2e89e547c2b963cfadc309c079cc2`.
- Network mode **none**, **zero published ports**, PostgreSQL TCP listeners
  disabled; all database access through the container's local Unix socket.
- PGDATA `/var/lib/postgresql/data` is verified **tmpfs**, no bind mounts or
  existing/named volumes attached. This ephemeral data is not a recovery backup
  and may be lost when the container stops. Do not stop/remove it automatically.
- Empty application database and zero Auth users confirmed before migrations or
  fixtures. Platform baseline came from the cached image. No hosted dump/import.
- Applied existing schema files 001–006, 008, 009, 010 only in this new database;
  no 007, new migration, business feature or hosted deployment.
- Approved 010 source SHA-256 remained
  `1C70454E856BC80F03FF4A9C8667BBED8D208F764ED91BE75CD3C8E44C81F41D`.
  All nine local migration source hashes matched after execution.

The new runner records/verifies isolation before application fixtures. For
overlap testing, all child processes explicitly target the same local Docker
context and container. No Supabase CLI, HTTP, remote SQL connector or hosted
database connection was used during this execution task.

## Final executed results

| Suite | Passed assertions | Failed |
|---|---:|---:|
| Existing checkout quote SQL/security | 299 | 0 |
| Same suite after rollback/recovery checks | 299 | 0 |
| Transactional rollback/recovery assertions | 4 | 0 |
| Genuine overlapping local-session/concurrency assertions | 41 | 0 |
| Cart regression | 82 | 0 |
| Address regression | 105 | 0 |
| Minimal variantless READY / ownership / mutation fixture | 35 | 0 |
| Actual 60-second wall-clock expiry | 1 | 0 |
| **Total final assertion executions** | **866** | **0** |

The 299 recovery assertions are a deliberate repeated run, not 299 additional
unique cases. Counts are SQL assertions, not Flutter tests, genuine JWT tests or
hosted checks. No unrelated Flutter suite was repeated for this local SQL work.

### READY, GST, delivery and inventory

The minimal variantless fixture returned READY with quantity one, subtotal
**150000 paise**, delivery **10000 paise**, and payable **160000 paise**.
Included goods tax was **7143** (CGST 3572 + SGST 3571), included delivery tax
**1525**, and informational total tax **8668**. Tax was not added twice.

The synthetic profile/rule/classification use a clearly artificial HSN namespace.
All rates, fees, GSTIN-shaped identifiers, merchant verification flags and
statutory-looking labels in reused local fixtures are **arithmetic test inputs**,
not proof of registration, current tax law, actual coverage or approved charges.

Passing cases include missing versus explicit-zero fees, free-delivery threshold,
minimum order/shortfall, unmapped PIN denial, tax-configuration denial, offer-level
variantless availability and rejection of a quantity increase without numeric
stock. The reused suite additionally covers variant-specific stock/price paths.
No stock is reserved or decremented by quote generation.

Replays retain the quote ID, canonical pricing and expiry; server_time refreshes.
Only one quote/line is retained per identical owner/request. Input changes,
price/availability changes and Cart/address/policy revisions reject stale quotes.
The expiry probe began READY with a 60-second TTL, waited for actual server expiry
and returned QUOTE_EXPIRED without stale pricing. This additional probe did not
rewrite expires_at; some pre-existing expiry unit cases do manipulate timestamps
and are separate from the wall-clock evidence.

### Security and RLS

Fictional local actors A/B were created only in this new database; all local Auth
fixture emails use `@local.invalid`. No real identity or session was copied and
the Google account ending `9e58a2d5` was not used or impersonated.

SQL role/claim simulations verified owner access, foreign quote/line/address
invisibility, foreign quote/address denial and anonymous denial. Customer roles
could not modify product prices or delivery configuration or invoke the private
tax helper. Independent metadata inspection confirmed:

- RLS enabled on all **9** checkout tables; **14** revision triggers remain.
- **0** PUBLIC EXECUTE grants on checkout-private functions.
- **0** anonymous EXECUTE permissions on checkout-private functions.
- **0** authenticated DML permissions on private/configuration tables.
- **0** non-synthetic Auth users in the local test database.

These are actual PostgreSQL policy/function tests with simulated local identities,
**not** real Google-authenticated JWT/PostgREST isolation evidence.

### Concurrency

Independent psql processes used separate PostgreSQL sessions. Each overlap case
waited until the first backend entered PgSleep inside its transaction, then
observed the second backend blocked by that first backend through
`pg_blocking_pids` and `wait_event_type='Lock'`. Both exit codes and committed
outcomes were checked. Cases cover supersession, identical-request replay,
expiry while blocked followed by rollback, and Cart/address/policy/delete races.
Local overlap is not hosted concurrency verification.

## Harness corrections and remaining limitations

No application backend, migration SQL, RLS policy or Flutter implementation defect
was identified or changed. Three local harness issues were corrected and their
evidence retained:

1. Initial pre-fixture isolation guard expected tmpfs in Docker `Mounts`, but this
   engine reports it in `HostConfig.Tmpfs`. The guard stopped safely with no
   fixtures. Direct filesystem and PostgreSQL PGDATA checks proved isolation.
   Only the same newly created, recorded, still-empty container was resumed;
   no second container was created.
2. First minimal test incorrectly required byte-identical replay including
   server_time. The reviewed contract deliberately refreshes the server clock.
   The assertion now preserves equality of all retained fields except that clock.
3. Next minimal test incorrectly increased a variantless boolean-stock offer to
   quantity two. Existing business rules correctly reject that without numeric
   stock. The test now asserts rejection and unchanged quantity, then uses
   authenticated remove/add to verify Cart invalidation.

The two initial minimal assertion runs failed and rolled their complete fixture
transactions back; their logs remain preserved. Final results above exclude
those superseded runs and duplicate partial passes. No business logic was
weakened to obtain a pass.

**Container health-label caveat:** the retained container inherited an image
healthcheck using `pg_isready -h localhost`. Because TCP is deliberately disabled,
Docker labels it unhealthy (`localhost:5432 - no response`). Direct Unix-socket
PostgreSQL checks and all tests passed. The new runner now specifies a matching
Unix-socket healthcheck for future starts; the retained container was not
recreated merely to change that metadata. This does not weaken isolation or block
the SQL acceptance result, but do not describe its Docker health label as healthy.

## Preservation and evidence

Before/after inventory confirms all **25 pre-existing containers** retain their
IDs, images, lifecycle state/restart counters and mounts. The original **one named
volume** remains unchanged; no volume was added/deleted. The persistent local
database's harmless probe table/record matched before and after.

The existing checkout runner and quote/Cart/Address SQL suites retained their
original hashes. All unrelated working-tree edits were preserved. No source or
customer/Auth data export, backup change/deletion, Git stage, commit or push.

**Hosted development was untouched:** zero hosted connections in this task, no
hosted reads/writes, migrations, policy/Auth changes, account use or live quote
RPC. Therefore the designated account's existing Cart/item were never targeted.
No phone/emulator interaction, app activation, Orders or payments.

Evidence directory:
`artifacts/gate_c_local/myoon-gate-c-local-20261109183149/`.
Key files: `gate_c_results.json`, `isolation_before_fixtures.json`,
`isolation_final.json`, `security_metadata.json`, `migration_manifest.json`,
`existing_containers_before.json`, `existing_containers_after.json`,
`preservation.json`, `sql_counts.log`, `sql_minimal.log`, `sql_expiry.log`,
`wall_clock_expiry_probe.json`, overlap SQL/output files and the preserved initial
minimal failure logs. The actual tmpfs/TCP evidence is in the final isolation and
security metadata, supplementing the earlier empty Mounts list.

New local tooling:

- `supabase/tests/checkout_gate_c_run_local_only.ps1`
- `supabase/tests/checkout_gate_c_minimal_local_only.sql`
- `supabase/tests/checkout_gate_c_expiry_local_only.sql`

**Decision: Gate C PASS for local database testing only.** Stop here. Hosted data
changes, genuine Google-authenticated acceptance, Gate D activation and Stage 3
remain separate approvals. Retain local synthetic data/container until the owner
decides its disposition; no automatic cleanup.
