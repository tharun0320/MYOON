# MYOON — Sprint B Step 3 local atomic COD order creation

10 November 2026. **PASS for the tested local database contract.** Hosted deployment
and Flutter integration are NOT authorized or performed. Place Order remains unchanged.

## Review and artifact

Read the complete Proposal 011 foundation and the 010 quote implementation, including
its 14 revision triggers, owner-profile locks, canonical fingerprints and retained
quote lifecycle. Reviewed prior local foundation evidence. The existing runner removes
its container on exit and does not enforce network-none, so it was not reused to create
the new environment. Original proposal 011, migrations and old tests were not edited.

New supplementary proposal: `supabase/proposals/011_atomic_order_creation.sql`.
This is NOT a timestamped migration and has NOT been deployed.

SHA-256: `AFEE4AEABACB8735BFB95C0193C1F8140DA3D8C61DF5E890B049157B92F663DF`.
Unchanged foundation SHA-256:
`C83ACBA2A095F2634C389D3F978C8DB02675A74ADDEB4B7EDBCB5D85C510A806`.
All nine existing versioned baseline migration hashes were verified unchanged.
Proposal 007 was not applied or required.

## New contract

`public.order_create_cod(p_quote_id uuid, p_request_id uuid) -> jsonb`

- Public SECURITY INVOKER wrapper; authenticated EXECUTE only.
- Guarded private SECURITY DEFINER implementation:
  `orders_private.create_cod_order(uuid,uuid)`, fixed empty search path.
- Identity exclusively from auth.uid(), with an existing profile; no caller-supplied
  owner, prices, tax, recipient, quantities or payment status.
- Request UUID mandatory. Existing `(user_id, request_id)` binds it to the quote UUID.
  Identical committed retries return the same order/reference/total, even after expiry
  or cart/config changes. Another quote with the same request fails; another request
  cannot consume the same quote. Existing unique constraints are retained.
- Successful response: status ORDER_CREATED, order_id, order_reference,
  total_payable_paise and payment_method cash_on_delivery. It does not mean paid.
- Invalid business input/revalidation raises 22023; unauthorized access raises 42501.
  Operational failures propagate and roll back, rather than returning fake success.

Two new private, RLS-enabled tables have no client table grants:

1. `orders_private.cod_permissions`: per-store explicit opt-in, disabled by default;
   no production business values seeded. No unverified COD fee is invented.
2. `orders_private.creation_receipts`: immutable complete quote/line, delivery-policy
   and tax-profile JSON snapshots, preserving tax basis/rates and delivery breakdown
   that the existing public order columns alone cannot fully represent.

The guarded private entry is narrowly executable by authenticated for invoker
wrapper delegation; direct calls enforce exactly the same identity/ownership checks.
Anonymous/PUBLIC grants are revoked. Existing RLS and table grants are not broadened.

## Atomic behavior

After locking and ownership checks, reject consumed, expired, superseded or non-READY
quotes. Recheck address and current dependency fingerprint with actual 010 status code.
Re-evaluate delivery, current-date tax and prices using actual 010 quote creation in
an intentionally rolled-back subtransaction: its temporary quote/supersession writes
are discarded, while the evaluation result is retained in a PL/pgSQL variable.
No extra quote is left by this evaluation. Compare pricing and line payloads, then
cross-check actual quote columns/line rows to detect internal snapshot inconsistencies.

Both variant stock and variantless offer stock must have a non-NULL numeric quantity
covering the ordered quantity. Boolean availability alone is insufficient, even though
010 can issue READY for a one-unit variantless product with NULL numeric stock. Tests
explicitly reproduce and close that allocation loophole. Stock is deducted once;
zero stock sets in_stock false. Parent offer stock is not double-deducted for variants.

The same transaction creates the immutable header/items, pending_collection COD record,
private receipt and one placed event. No assignment, payment collection or later status
is created. It deletes only this user's successfully ordered store Cart/lines. The
quote is marked superseded with reason_code ORDER_CREATED; existing 010 status consumers
fail closed without a new status enum. Retry looks up the order BEFORE quote validation.
Any failure, including an injected late payment-insert failure, restores stock, Cart,
quote and all order rows together.

Header GST includes goods and delivery components and remains informational where
included in prices. It is never added twice. Full inclusive/exclusive and intra/inter-
state creation checks preserve authoritative line values, GST splits and payable totals.
No GST percentages or delivery fees are hardcoded in the creation function.

## Locks and limitations

This first local implementation is intentionally conservative: a fixed ordered
SHARE ROW EXCLUSIVE table-lock set stabilizes catalog/config/COD rows and serializes
allocation. It precedes profile, quote, address, Cart and ordered offer/variant row locks.
This avoids inventory races and revision-share lock upgrades between simultaneous
order RPCs. Existing 008/009 owner-profile serialization and 010 fingerprint logic
remain intact. Ordinary quote readers can finish while allocation is pending.

**Not a production throughput claim.** These broad locks block catalog/config writers
and serialize independent allocations. A narrowly locked design needs separate review
before high-throughput deployment. Call as one RPC transaction against a previously
issued quote. Arbitrary long outer transactions composing other lock-taking RPCs are
not covered; PostgreSQL deadlock/serialization/lock-timeout errors require retry in a
new transaction using the SAME request UUID. No claim of universal deadlock freedom.
010 does not encode a separate store-hours acceptance gate; one was not invented here.
Business acceptance hours, approved tax metadata and COD policy need explicit review
before hosted activation. No real seller/tax verification is inferred from fixtures.

## Local isolation and evidence

New retained container: `myoon-orders-atomic-20261110104356`, PostgreSQL 17.11.
Verified desktop-linux endpoint `npipe:////./pipe/dockerDesktopLinuxEngine`, network
none, no published ports, no host/named-volume mounts, TCP listen_addresses empty,
PGDATA `/var/lib/postgresql/data` on tmpfs (512MB). Unix socket only. No remote DB URLs
or production credentials used. Existing containers/volumes were neither changed
nor deleted. No hosted Supabase connection or customer/Auth export occurred.

All identities, addresses, products, stores and tax assumptions are synthetic. The
local Auth schema-only bootstrap for fresh test databases is from this same synthetic
container; no Auth rows are copied. The app signup trigger is recreated by migration
001 after its function dependency exists. Authenticated/anon evidence is SQL role and
JWT-claim simulation, NOT genuine Google JWT/PostgREST acceptance.

## Final executed results

| Final suite | Passed | Failed |
|---|---:|---:|
| Atomic creation/security/failure cases | 55 | 0 |
| NULL stock, variants, boutique separation | 12 | 0 |
| Inclusive/exclusive + intra/inter-state fiscal preservation | 20 | 0 |
| Existing Orders foundation | 32 | 0 |
| Existing Cart SQL regression | 82 | 0 |
| Existing Address SQL regression | 105 | 0 |
| Existing Checkout SQL regression | 299 | 0 |
| Concurrency overlap + integrity checks (3 scenarios) | 6 | 0 |
| **Final verification set** | **611** | **0** |

PowerShell parsing: both new harnesses pass. No Flutter files were edited; Flutter
analyzer/widget suites and device tests were not rerun for this SQL-only task.

Concurrency used independent psql processes and database connections, not sequential
role switches. A performed creation inside BEGIN and held the transaction with
pg_sleep(3). B was then launched; pg_stat_activity showed its Lock wait and
pg_blocking_pids identified A as blocker before A committed. Scenarios:

- Distinct customers, same last unit: one commits, one rejects; no negative stock,
  exactly one header/item/payment/event and losing Cart retained.
- Two simultaneous replays of a committed request: original order returned; no deduction.
- Two simultaneous first calls with the same request UUID: same order returned;
  one new order and one stock deduction across both calls.

Final race verification used a new synthetic-only clone database within the SAME
container (`myoon_atomic_race_verify`). Earlier retained race data was not deleted.

Counts are the final per-suite assertions/checks, excluding earlier repeated diagnostic
iterations. Earlier failures retained in artifacts: a PowerShell dollar-quote test-harness
error, fresh-database Auth DDL dependencies, and an unchanged foundation admin-count test
run in a polluted race database. Corrected the harness/setup and reran the original
regressions in a clean database; no assertions were weakened to hide failures.

Local evidence: `artifacts/orders_atomic/final_tests.log`, `final_edge.log`, `tax.log`,
`regression_*.log`, `concurrency.log`, worker SQL/stdout/stderr, `baseline_hashes.json`.

## Exact new files

- `supabase/proposals/011_atomic_order_creation.sql`
- `supabase/tests/orders_atomic_run_local_only.ps1`
- `supabase/tests/orders_atomic_fixtures_local_only.sql`
- `supabase/tests/orders_atomic_local_only.sql`
- `supabase/tests/orders_atomic_edge_local_only.sql`
- `supabase/tests/orders_atomic_tax_local_only.sql`
- `supabase/tests/orders_atomic_concurrency_setup_local_only.sql`
- `supabase/tests/orders_atomic_same_request_setup_local_only.sql`
- `supabase/tests/orders_atomic_concurrency_local_only.ps1`
- This report: `docs/MYOON_ORDERS_ATOMIC_LOCAL.md`

No existing application, migration, proposal, test, handoff or status file modified,
respecting the new-files-only boundary. No staging, commits, pushes, phone operations,
returns/exchanges, Flutter integration or Place Order activation.

## Reproduction sequence

Use a NEW recorded network-none container as above; never reuse old MYOON databases.
The setup harness validates its recorded name/ID and rejects Docker overrides/remote
endpoints. It applies an explicit nine-file baseline manifest, then 011 foundation and
this supplementary proposal. It never uses Supabase db push or a hosted connection.

1. Run `orders_atomic_run_local_only.ps1 -Setup` for a fresh recorded container.
2. Run its default atomic suite, plus edge and tax SQL files with ON_ERROR_STOP.
3. Run `-Regression` to create a fresh regression database (refuses an existing target).
4. Only on the synthetic fixture database, run concurrency setup and the concurrency
   harness, then `-Retry`, then same-request setup followed by `-SameFirst`.
5. Keep all local databases/logs until owner approves cleanup. No automatic deletion.

## Decision

Local contract PASS; no unresolved defect observed in the tested one-RPC calling
contract. Coarse-lock throughput, long transaction composition, genuine JWT/PostgREST
acceptance, hosted schema/security review and business COD/tax configuration remain
separate gates. Hosted deployment and Flutter activation require explicit approval.

Design references checked read-only: [Supabase database functions](https://supabase.com/docs/guides/database/functions)
and [PostgreSQL 17 locking](https://www.postgresql.org/docs/17/explicit-locking.html).
