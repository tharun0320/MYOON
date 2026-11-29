# MYOON — Checkout Stage 2 Hosted Readiness Blocker Fixes (B1–B3, Local Only)

Date: 9 November 2026. Repository: `C:/Users/Tharun/customer_app`. Branch: `main`. Baseline HEAD: `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e`.

**Final assessment: PASS for local resolution of blockers B1, B2 and B3.** All three technical/permission blockers identified in the [hosted readiness assessment](MYOON_CHECKOUT_STAGE2_HOSTED_READINESS.md) were reproduced against the pre-fix proposal, resolved with minimal fail-closed changes in [010_checkout_quotes.sql](../supabase/proposals/010_checkout_quotes.sql), and locked down with permanent SQL regressions in [checkout_quotes_local_only.sql](../supabase/tests/checkout_quotes_local_only.sql). No hosted Supabase mutations, versioned migrations, merchant/tax seeds, Stage 3 work or Git commits were performed.

---

## 1. Defect reproduction before patching

Pre-fix baseline: [010_checkout_quotes.sql](../supabase/proposals/010_checkout_quotes.sql) SHA-256 `D07B28CAEB2F43E56D882666B3B9651227CB0463B97FCEBFDEFAF9CED21A6A30`.

Reproduction ran inside a disposable `public.ecr.aws/supabase/postgres:17.11.0.006` container (`artifacts/checkout_blocker_fixes/reproduce_b1_b3_before_fix.sql` → `artifacts/checkout_blocker_fixes/reproduce_b1_b3_before_fix.log`) before any source edits:

| Blocker | Pre-fix reproduction setup | Observed pre-fix output |
|---|---|---|
| **B1 — Delivery policy safety** | Current policy set to `status = 'ACTIVE'`, `coverage_mode = 'POLICY_NOT_READY'` while active serviceable PIN `600018` exists for `store-stage2-tn` | Table allowed `('ACTIVE', 'POLICY_NOT_READY')`, and `public.checkout_quote(...)` returned `{"status": "READY", "reason_code": "READY", "total_payable_paise": "160000"}` instead of failing closed |
| **B2 — Configuration access permissions** | Inspected `has_table_privilege` and `pg_policies` on the six delivery/tax configuration tables and queried `store_delivery_policies` / `store_tax_profiles` directly as `anon` | `anon` and `authenticated` held `SELECT` grants and `USING (true)` policies (`store_delivery_policies_read`, `store_delivery_zones_read`, `store_serviceable_pincodes_read`, `store_tax_profiles_read`, `hsn_rate_rules_read`, `product_tax_classifications_read`); `anon` directly read `gstin = '33AABCM1234F1Z4'` from `public.store_tax_profiles` |
| **B3 — Private function permissions** | Inspected `has_function_privilege` and `has_schema_privilege` on `checkout_private.quote_owned(text,uuid,uuid)` and `checkout_private.status_owned(uuid)` | Default `PUBLIC` execution remained unrevoked: `quote_owned_public_exec = true`, `quote_owned_anon_exec = true`, `status_owned_public_exec = true`, `status_owned_anon_exec = true` (relying solely on `schema_usage_anon = false`) |

---

## 2. Minimal local corrections (B1–B3)

### B1 — Delivery policy safety (database constraint + runtime guard)

1. **Table constraint (`public.store_delivery_policies`):**
   Added named table constraint `store_delivery_policies_active_coverage_check`:
   ```sql
   constraint store_delivery_policies_active_coverage_check
     check (status <> 'ACTIVE' or coverage_mode = 'EXPLICIT_PIN_ALLOWLIST')
   ```
   This prevents persisting or activating any policy row with `status = 'ACTIVE'` unless `coverage_mode = 'EXPLICIT_PIN_ALLOWLIST'` (rejecting `('ACTIVE', 'POLICY_NOT_READY')` and `('ACTIVE', 'SUSPENDED')` with SQLSTATE `23514`), while still allowing `UNCONFIGURED` or `SUSPENDED` policies to record `POLICY_NOT_READY` or `SUSPENDED` coverage modes.
2. **Runtime guard (`checkout_private.quote_owned`):**
   Immediately after checking `UNCONFIGURED` and `SUSPENDED`, added an explicit fail-closed check before PIN lookup:
   ```sql
   if v_policy.status <> 'ACTIVE' or v_policy.coverage_mode <> 'EXPLICIT_PIN_ALLOWLIST' then
     return jsonb_build_object(
       'contract_version', 1,
       'status', 'DELIVERY_POLICY_UNAVAILABLE',
       'reason_code', 'DELIVERY_POLICY_UNAVAILABLE',
       'reason', 'Delivery details are not available yet.',
       'retryable', true,
       'correlation_id', gen_random_uuid(),
       'server_time', clock_timestamp(),
       'store_id', p_store_id,
       'address_id', p_address_id,
       'currency', 'INR',
       'payable_total_paise', null
     );
   end if;
   ```
   Incomplete or unknown coverage (`POLICY_NOT_READY` or any non-`ACTIVE` / non-`EXPLICIT_PIN_ALLOWLIST` state) can never reach serviceable-PIN evaluation or produce `READY`, even if an active PIN mapping exists or the table constraint were absent. Non-`READY` responses preserve `payable_total_paise: null` and omit `pricing`. No delivery fees, coverage, ETA or new quote statuses were invented.

### B2 — Configuration access permissions

- Removed `grant select ... to anon, authenticated` and all six permissive `USING (true)` policies (`store_delivery_policies_read`, `store_delivery_zones_read`, `store_serviceable_pincodes_read`, `store_tax_profiles_read`, `hsn_rate_rules_read`, `product_tax_classifications_read`) from the six delivery/tax configuration tables:
  - `public.store_delivery_policies`
  - `public.store_delivery_zones`
  - `public.store_serviceable_pincodes`
  - `public.store_tax_profiles`
  - `public.hsn_rate_rules`
  - `public.product_tax_classifications`
- All six configuration tables keep `ENABLE ROW LEVEL SECURITY` and `REVOKE ALL ... FROM public, anon, authenticated` with zero client RLS policies (default-deny). Configuration is evaluated exclusively inside the guarded `SECURITY DEFINER` quote functions.
- Preserved `grant select on public.checkout_quotes, public.checkout_quote_lines to authenticated` and the owner-scoped RLS policies `checkout_quotes_select_own` (`(select auth.uid()) = user_id`) and `checkout_quote_lines_select_own`. `anon` and `PUBLIC` have no privileges on `checkout_quotes` or `checkout_quote_lines`, and `authenticated` has no direct DML (`INSERT`, `UPDATE`, `DELETE`, `TRUNCATE`, `REFERENCES`, `TRIGGER`) on any of the eight tables.

### B3 — Private function permissions

- Explicitly revoked all privileges from `public`, `anon` and `authenticated` across all routines in `checkout_private` and on the exact signatures `checkout_private.quote_owned(text, uuid, uuid)` and `checkout_private.status_owned(uuid)` before granting `EXECUTE` only to `authenticated`:
  ```sql
  revoke all on all functions in schema checkout_private from public, anon, authenticated;
  revoke all on function checkout_private.quote_owned(text, uuid, uuid) from public, anon, authenticated;
  revoke all on function checkout_private.status_owned(uuid) from public, anon, authenticated;
  grant execute on function checkout_private.quote_owned(text, uuid, uuid) to authenticated;
  grant execute on function checkout_private.status_owned(uuid) to authenticated;
  ```
- Explicitly revoked `public`, `anon` and `authenticated` on `public.checkout_quote(text, uuid, uuid)` and `public.checkout_quote_status(uuid)` before granting `EXECUTE` only to `authenticated`.
- Preserved `USAGE` on schema `checkout_private` for `authenticated` only (`PUBLIC` and `anon` have neither `USAGE` nor `CREATE`; `authenticated` has no `CREATE`), preserving the `SECURITY INVOKER` (`public.checkout_quote*`) → `SECURITY DEFINER` (`checkout_private.*_owned`) call chain and internal `checkout_private.lock_owner()` identity/profile lock checks.

---

## 3. Post-fix permission matrix

Verified by catalog privilege queries (`has_schema_privilege`, `has_table_privilege`, `has_function_privilege`, `pg_class.relrowsecurity`, `pg_policies`) and runtime role-switching tests in [checkout_quotes_local_only.sql](../supabase/tests/checkout_quotes_local_only.sql):

| Object | `PUBLIC` | `anon` | `authenticated` | Migration / DEFINER owner |
|---|---|---|---|---|
| Schema `checkout_private` | No `USAGE`, no `CREATE` | No `USAGE`, no `CREATE` | `USAGE` only (no `CREATE`) | Owner |
| `public.checkout_quote(text,uuid,uuid)` (`SECURITY INVOKER`) | No `EXECUTE` | No `EXECUTE` | `EXECUTE` (requires `auth.uid() IS NOT NULL`) | Owner |
| `public.checkout_quote_status(uuid)` (`SECURITY INVOKER`) | No `EXECUTE` | No `EXECUTE` | `EXECUTE` (requires `auth.uid() IS NOT NULL`) | Owner |
| `checkout_private.quote_owned(text,uuid,uuid)` (`SECURITY DEFINER`) | No `EXECUTE` | No `EXECUTE` | `EXECUTE` (enforces `lock_owner()` + `auth.uid()`) | Owner |
| `checkout_private.status_owned(uuid)` (`SECURITY DEFINER`) | No `EXECUTE` | No `EXECUTE` | `EXECUTE` (enforces `lock_owner()` + `auth.uid()`) | Owner |
| `checkout_private.bump_dependency()` | No `EXECUTE` | No `EXECUTE` | No `EXECUTE` | Owner / trigger execution |
| `checkout_private.request_fingerprint(uuid,text,uuid)` | No `EXECUTE` | No `EXECUTE` | No `EXECUTE` | Owner |
| `checkout_private.lock_owner()` | No `EXECUTE` | No `EXECUTE` | No `EXECUTE` | Owner |
| `checkout_private.validate_gstin(text)` | No `EXECUTE` | No `EXECUTE` | No `EXECUTE` | Owner |
| `checkout_private.resolve_hsn_rate(text,bigint,date)` | No `EXECUTE` | No `EXECUTE` | No `EXECUTE` | Owner |
| `checkout_private.calculate_line_tax(bigint,integer,integer,text,boolean)` | No `EXECUTE` | No `EXECUTE` | No `EXECUTE` | Owner |
| `public.store_delivery_policies` (RLS enabled, 0 client policies) | No privileges | No privileges | No privileges | Full via DEFINER |
| `public.store_delivery_zones` (RLS enabled, 0 client policies) | No privileges | No privileges | No privileges | Full via DEFINER |
| `public.store_serviceable_pincodes` (RLS enabled, 0 client policies) | No privileges | No privileges | No privileges | Full via DEFINER |
| `public.store_tax_profiles` (RLS enabled, 0 client policies) | No privileges | No privileges | No privileges | Full via DEFINER |
| `public.hsn_rate_rules` (RLS enabled, 0 client policies) | No privileges | No privileges | No privileges | Full via DEFINER |
| `public.product_tax_classifications` (RLS enabled, 0 client policies) | No privileges | No privileges | No privileges | Full via DEFINER |
| `public.checkout_quotes` (RLS enabled, `checkout_quotes_select_own`) | No privileges | No privileges | `SELECT` own rows only (`user_id = auth.uid()`); no DML | Full via DEFINER |
| `public.checkout_quote_lines` (RLS enabled, `checkout_quote_lines_select_own`) | No privileges | No privileges | `SELECT` own quote lines only; no DML | Full via DEFINER |
| `checkout_private.dependency_revisions` (RLS enabled, 0 policies) | No privileges | No privileges | No privileges | Full via DEFINER |

---

## 4. Permanent regression coverage and execution results

Added **90 permanent SQL assertions** to [checkout_quotes_local_only.sql](../supabase/tests/checkout_quotes_local_only.sql) (increasing single-pass assertions from 209 to **299**, and full harness assertions across initial pass + post-rollback recovery pass from 650 to **830**):

- **B1 permanent assertions (15):**
  - Valid `ACTIVE + EXPLICIT_PIN_ALLOWLIST` with active PIN `600018` produces `READY` (`total_payable_paise = 160000`).
  - `UPDATE` and `INSERT` with `ACTIVE + POLICY_NOT_READY` or `ACTIVE + SUSPENDED` rejected by `store_delivery_policies_active_coverage_check` (`23514`).
  - `UNCONFIGURED + POLICY_NOT_READY`, `UNCONFIGURED + EXPLICIT_PIN_ALLOWLIST`, `UNCONFIGURED + SUSPENDED`, and missing current policy (`is_current = false`) with active PIN `600018` return `DELIVERY_POLICY_UNAVAILABLE` with `payable_total_paise = null` and no `pricing` object.
  - `SUSPENDED + POLICY_NOT_READY` and `SUSPENDED + SUSPENDED` with active PIN `600018` return `DELIVERY_UNAVAILABLE` (`reason_code = 'DELIVERY_SUSPENDED'`) with `payable_total_paise = null` and no `pricing` object.
  - Defense-in-depth subtransaction test drops `store_delivery_policies_active_coverage_check`, sets `ACTIVE + POLICY_NOT_READY` and `ACTIVE + SUSPENDED` with active PIN `600018`, verifies `quote_owned` still returns `DELIVERY_POLICY_UNAVAILABLE` / `DELIVERY_UNAVAILABLE` with `payable_total_paise = null` and persists zero `checkout_quotes` rows, then rolls back the subtransaction and verifies the constraint remains intact.
- **B2 permanent assertions (56):**
  - Metadata checks across all six configuration tables confirming `relrowsecurity = true`, zero privileges for `PUBLIC`, `anon` and `authenticated`, and zero rows in `pg_policies`.
  - Metadata checks on `checkout_quotes` and `checkout_quote_lines` confirming no privileges for `PUBLIC`/`anon` and `SELECT`-only for `authenticated`.
  - Runtime `anon` direct `SELECT` denial (`42501`) across all eight tables.
  - Runtime `authenticated` direct `SELECT` denial (`42501`) across all six configuration tables.
  - Runtime `authenticated` quote generation (`checkout_quote`), revalidation (`checkout_quote_status`), owner `SELECT` on own `checkout_quotes` and `checkout_quote_lines`, compatibility with `cart_validate` and `address_list`, and cross-user isolation (Bob sees `0` of Alice's quotes, quote lines, carts and addresses).
- **B3 permanent assertions (19):**
  - Schema `checkout_private` `USAGE`/`CREATE` matrix for `PUBLIC`, `anon` and `authenticated`.
  - Exact signature `EXECUTE` matrix for `checkout_private.quote_owned(text,uuid,uuid)`, `checkout_private.status_owned(uuid)`, `public.checkout_quote(text,uuid,uuid)`, `public.checkout_quote_status(uuid)` and all six internal helpers (`bump_dependency`, `request_fingerprint`, `lock_owner`, `validate_gstin`, `resolve_hsn_rate`, `calculate_line_tax`).
  - Runtime execution denial (`42501`) for `anon` and for `authenticated` with null `auth.uid()` across both public wrappers and both private entry functions, plus positive owner execution through the `SECURITY INVOKER` → `SECURITY DEFINER` call chain.

### Executed verification summary

| Verification suite | Command | Pass / Fail | Evidence log |
|---|---|---|---|
| Pre-fix defect reproduction (B1–B3) | Disposable PostgreSQL 17.11 container on pre-fix `010` | Reproduced B1, B2, B3 | `artifacts/checkout_blocker_fixes/reproduce_b1_b3_before_fix.log` |
| Checked-in local Docker SQL harness | `powershell -ExecutionPolicy Bypass -File supabase/tests/checkout_quotes_run_local_only.ps1` | **830 passed, 0 failed** (299 behavior/security + 299 post-rollback recovery + 4 rollback + 41 concurrency across 7 two-session lock races + 82 Cart + 105 Address) | `artifacts/checkout_blocker_fixes/sql_harness_run.log`, `sql_harness_counts.log` |
| Hosted-equivalent baseline rehearsal | `powershell -ExecutionPolicy Bypass -File artifacts/checkout_blocker_fixes/rehearsal_run.ps1` | **830 passed, 0 failed** + **4 passed** dependency/atomic-rollback recovery checks + **PASS** B1/B2/B3 configuration & ACL probe | `artifacts/checkout_blocker_fixes/rehearsal_run.log`, `rehearsal/readiness_extra_checks.log`, `rehearsal/readiness_configuration_probe.log` |
| Focused Flutter Checkout + Address tests | `flutter --no-version-check test test/features/checkout/ test/features/addresses/ --no-pub --reporter expanded` | **157 passed, 0 failed** | `artifacts/checkout_blocker_fixes/flutter_checkout_addresses.log` |
| Flutter static analysis | `flutter --no-version-check analyze --no-pub` | **0 issues** | `artifacts/checkout_blocker_fixes/flutter_analyze.log` |
| Shared AI docs & skills validator | `powershell -ExecutionPolicy Bypass -File scripts/ai/Test-AiSystem.ps1` | **PASS** (20 mirrored skills, 40 frontmatters, 540 local links; 10 report links verified) | `artifacts/checkout_blocker_fixes/test_ai_system.log` |

---

## 5. Changed files, checksums and preservation evidence

### Checksums

| File | Role | Before SHA-256 | After SHA-256 |
|---|---|---|---|
| [supabase/proposals/010_checkout_quotes.sql](../supabase/proposals/010_checkout_quotes.sql) | Proposal 010 SQL (unversioned, local only) | `D07B28CAEB2F43E56D882666B3B9651227CB0463B97FCEBFDEFAF9CED21A6A30` | `1C70454E856BC80F03FF4A9C8667BBED8D208F764ED91BE75CD3C8E44C81F41D` |
| [supabase/tests/checkout_quotes_local_only.sql](../supabase/tests/checkout_quotes_local_only.sql) | Local SQL regression suite | `B955C7EDD00FCF0FC0258DCD2311C1F9BC0B56735DEDFB147645A715276237C7` | `2591EFACA42815A65AD1F417DDC4546695F80671CD3C454A79D6F2979D867E79` |
| [docs/MYOON_CHECKOUT_STAGE2_HOSTED_BLOCKER_FIXES_LOCAL.md](MYOON_CHECKOUT_STAGE2_HOSTED_BLOCKER_FIXES_LOCAL.md) | This deliverable report | *(new file)* | Recorded in `artifacts/checkout_blocker_fixes/final_preservation.json` |

### Preservation audit

- Initial Git inventory (`artifacts/checkout_blocker_fixes/initial_status.txt`): **549 entries** (12 tracked modifications, 537 untracked files) across **1,711 existing tracked/untracked files** (`artifacts/checkout_blocker_fixes/initial_hashes.json`).
- Pre-edit backup copies saved in `backups/checkout_blocker_fixes/`.
- Only **2 existing files** (`supabase/proposals/010_checkout_quotes.sql` and `supabase/tests/checkout_quotes_local_only.sql`) were modified, and **1 new deliverable** (`docs/MYOON_CHECKOUT_STAGE2_HOSTED_BLOCKER_FIXES_LOCAL.md`) was created.
- All **1,709 other pre-existing tracked and untracked files** (including all Flutter application files, versioned migrations `001`–`006`/`008`/`009`, proposal `007`, SQL runner scripts, screenshots and prior reports) are verified **100% byte-identical** to `initial_hashes.json`.
- Git index remains completely empty (`git diff --cached` has 0 lines); HEAD remains `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e`; no `git add`, `commit`, `push`, `stash` or `reset` was run.

---

## 6. Remaining blockers before hosted deployment

While **B1, B2 and B3 are resolved locally**, the following non-code/external gates from the [hosted readiness report](MYOON_CHECKOUT_STAGE2_HOSTED_READINESS.md) remain open and block hosted migration deployment or live quote activation:

1. **B4 — Business/merchant configuration and architecture scope approval:**
   - No hosted delivery policies, zones, serviceable PIN mappings, store tax profiles, HSN rate rules or product tax classifications exist in `wearnow-customer-dev`.
   - Operator authority, exact synthetic or merchant coverage, base/override fees, minimum order and free-delivery thresholds, seller GST registration/jurisdiction, tax model (`inclusive`/`exclusive`/`exempt`), HSN classifications, delivery tax treatment and quote TTL require explicit owner approval before any `READY` quote can be issued in hosted dev.
   - Reconcile remaining conceptual-architecture differences (store-wide `tax_model` vs per-offer tax treatment table, revision triggers without an enforced immutable configuration-publication guard, zero other-charges/discount fields, and absence of an automated quote-issuance rate-limit/retention purge job) as explicit Stage 2 scope decisions before migration sign-off.
2. **B5 — External operational, backup and hosted verification gates:**
   - Independently confirm the hosted PostgREST exposed-schema configuration (`public` exposed; `checkout_private`, `cart_private`, `address_private` unexposed).
   - Verify a restricted backup/export and tested restore path for `wearnow-customer-dev` (`lwjkngivfhgkliqiucwv`) before applying any migration.
   - Obtain explicit owner approval for the new Proposal 010 SHA-256 (`1C70454E856BC80F03FF4A9C8667BBED8D208F764ED91BE75CD3C8E44C81F41D`) before generating a versioned migration file in `supabase/migrations/`.
   - Genuine hosted JWT/PostgREST two-account isolation, hosted overlapping-session lock verification, and physical-device/emulator live quote acceptance remain pending post-deployment gates.
   - The Address Stage 1 delayed-create-after-delete retry limitation remains an open production blocker.

**Disposition:** Stop after local verification. Do not deploy Proposal 010 or enable `MYOON_CHECKOUT_QUOTE_BACKEND` without separate owner approval.
