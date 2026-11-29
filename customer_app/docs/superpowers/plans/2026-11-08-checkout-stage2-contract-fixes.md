# Checkout Stage 2 contract fixes — local execution plan

Spec: owner approval attachment `82154a6d-a005-4335-8193-2309f27b0620`, and `docs/MYOON_CHECKOUT_STAGE2_CONTRACT_RECONCILIATION.md`. Baseline HEAD `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e` with existing dirty work preserved.

## Boundaries and checkpoint

- No hosted calls/mutations, versioned migrations, devices, business/tax policy changes, Orders/payments, dependencies, staging, commits or pushes.
- Quote gate remains default-off. Home Delivery only; live Place Order disabled in every state. Preserve preview functionality and approved layout/colors.
- Initial Git status, tracked patch, complete Checkout/test copies, original 010 and audit are saved in ignored `artifacts/checkout_contract_fixes`. Unrelated source/migration hashes recorded there.
- SQL ownership: `contract_sql_fixes`, proposal 010 and `supabase/tests/checkout_quotes*` only. Flutter ownership: `contract_flutter_fixes`, `lib/features/checkout/**` and corresponding tests only. Coordinator owns documents and final integration verification. Shared-file ownership transfers explicitly before edits.

## Contract decisions

- Keep public RPC names/parameters, JSON `status`, version 1 and current pricing names. No automatic enum expansion.
- Complete READY requires UUID quote/request/address identity, matching store, explicit `lifecycle: CURRENT`, `created_at`, `server_time`, `expires_at`, complete exact-integer pricing and reconciled authoritative total. SQL status responses refresh server time without extending expiry.
- Included delivery tax remains informational; only additional delivery tax contributes to payable. Preserve all configured rates/classifications.
- Request fingerprint must use SHA-256 over deterministic ownership/store/address/dependency binding including monotonic revisions. Identical retained request revalidates; changed binding conflicts, expired/superseded never READY.
- Selected saved-address UUID travels through existing draft/selection callbacks, never inferred from text or silently replaced with the default.

## Tasks and test gates

1. Preserve baseline and inspect actual source. Confirm default-off config, eight existing migrations through 009 and disposable Docker engine. **Done at start.**
2. SQL red→green: permanent replay/conflict, dependency/ABA, status and security regressions; minimal private revision/snapshot helpers and transactional trigger coverage. Extend real overlapping request/dependency races and rollback/recovery. Include existing Cart/Address behavior suites against 010. No hosted execution.
3. Flutter red→green: strict parser/pricing tests, saved local PostgreSQL JSON shape, all unknown status fallbacks, real-controller expiry/loading/retry/account/generation tests, explicit-address selection/edit/delete tests. Implement minimal adapters/controller/UI callback changes without redesign.
4. Reconcile interfaces and review source. Check all P1 findings, permissions/search paths, lock ordering, unchanged tax inputs and disabled ordering. Fix review findings with affected regression coverage.
5. Coordinator final checks: isolated SQL harness; focused Checkout tests; full Flutter suite; `flutter analyze --no-pub`; `flutter build apk --debug`; scoped formatter validation and `scripts/ai/Test-AiSystem.ps1`. Record command exits/counts and distinguish SQL simulations from hosted JWT evidence.
6. Correct prior reports with dated scope/evidence notes while preserving historical audit. Create `docs/MYOON_CHECKOUT_STAGE2_CONTRACT_FIXES_LOCAL.md` with F1–F6 matrix, file list, exact tests, baseline/final Git status and limitations. Verify preserved hashes and empty index. Stop without deploying or Stage 3.

## Review focus

- Nonzero included delivery tax with odd paise must match SQL total; missing/decimal/overflow/inconsistent money must fail closed.
- Transport retry keeps its key; deliberate refresh gets a new key; delayed earlier completion cannot replace newer state.
- Address records differing only by line 2 bind distinct UUIDs; deleted/edited/foreign identity must clear the quote.
- A→B→A catalog/cart/address/policy changes must not resurrect an old READY snapshot; existing Cart/Address RPCs must still work.
- No stale total while loading, after expiry, account changes or resume; unknown statuses and transport failures must reveal no raw backend data.

Completion requires all F1–F5 resolved in source and permanent tests, successful available checks, and honest local-only evidence. Missing business approvals and hosted deployment/acceptance remain outside this task.

## Execution rulings and review notes

- Store IDs remain existing text identities; quote/request/address IDs require UUID syntax. A store UUID migration would exceed this correction.
- Use private catalog/config monotonic epochs and per-owner cart/address epochs rather than altering old migrations or redesigning merchant policy tables. This invalidates conservatively after unrelated catalog/config changes; narrower counters are a later optimization, not a correctness prerequisite.
- Retain the quote/request binding after saved-address deletion by removing the cascade from the new, unapplied proposal definition. Ownership is checked at issuance, deleted address revisions invalidate retained quotes, and no personal address content is duplicated into the request fingerprint output.
- Include the tax evaluation date in the dependency fingerprint, so a date-dependent rule transition cannot silently reuse yesterday's quote.
- Independent review identified an expiry-after-lock wait and AsyncNotifier build/manual-refresh publication race. Both require permanent reproductions and regression fixes before final acceptance.
- Initial RED evidence: SQL baseline checks pass before the changed-address replay assertion fails; strict Dart quote regression initially fails 73 cases; real-controller address/default and lifecycle probes fail before implementation. Evidence under ignored artifacts is distinct from final GREEN acceptance counts.
