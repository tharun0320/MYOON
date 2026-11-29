# MYOON — Checkout Stage 2 Contract Fixes, Local Verification

Date: 8 November 2026. Repository: `C:/Users/Tharun/customer_app`. Branch: `main`. Baseline HEAD: `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e`.

**Final assessment: PASS for the approved local F1–F6 corrections.** All five P1 findings are resolved and covered by permanent tests. This is not hosted acceptance or production readiness, and it does not authorize deployment or Stage 3.

## Scope and baseline

The owner approved local fixes F1–F5 and related F6 evidence gaps in the [contract audit](MYOON_CHECKOUT_STAGE2_CONTRACT_RECONCILIATION.md). No broad architecture or merchant/tax-policy redesign was performed. The initial Git inventory contained 513 entries: 10 tracked modifications and 503 untracked files. Pre-existing work includes the checkout implementation itself, address acceptance work, screenshots and a distance-format experiment.

Initial status, tracked patch, complete Checkout/test copies, original SQL and reports were saved under ignored `artifacts/checkout_contract_fixes`. A hash manifest covers 496 unrelated modified/untracked files plus a separate manifest for versioned migrations and important unrelated source. Initial/final full inventories and preservation results are referenced below. Nothing was reset, stashed, staged, committed or pushed.

## F1–F6 correction matrix

| Finding | Root cause | Local correction / before → after |
|---|---|---|
| F1: delivery tax counted twice | Included delivery tax was passed as an additive charge; presentation reconstructed payable | Included delivery tax stays informational; exact required fields/components/equation must reconcile; adapted pricing carries the authoritative server total. 261525 → 260000 paise for the saved response. |
| F2: permissive READY | Status alone enabled adaptation; optional IDs/timestamps/version and missing/fractional charges were accepted | Version 1, UUID quote/request/address IDs, exact store/request/address binding, CURRENT lifecycle, valid ordered timestamps, conservative lifetime and fully reconciled safe integer pricing are required. Invalid READY becomes unavailable with no payable. |
| F3: incomplete lifecycle | No source revisions, insufficient status checks and missing client expiry/resume/generation handling | Private monotonic epochs/fingerprint invalidate source and ABA changes; status rechecks expiry after blocking validation. Controller clears pending/invalid data, handles expiry and event-driven return/resume, and protects identity/generation publication. |
| F4: unsafe request replay | Retained request returned stored READY without comparing inputs, dependencies or supersession | SHA-256 canonical binding plus revision tombstones; same valid replay revalidates and retains ID/TTL; changed binding conflicts; expired/superseded never READY. Transport retry retains its key; deliberate new attempt receives a new key. |
| F5: ambiguous address | Text matching omitted line 2 and default fallback could select another saved identity | Saved UUID is carried through the existing draft/selection/save/cancel callbacks. Current owner book and full selected snapshot must match; editing/deletion clears usability. No provider-side default substitution. |
| F6: overstated coverage | Static/mocked status checks were described as live/device/full contract evidence | Permanent parser, arithmetic, controller, identity and lifecycle regressions added; prior reports corrected and historical audit retained. No hosted or new interactive device acceptance is claimed. |

## SQL implementation and security

Public signatures remain `checkout_quote(text,uuid,uuid)` and `checkout_quote_status(uuid)`, returning JSON version 1 with `status`. READY adds `created_at` and `lifecycle: CURRENT`; existing quote/request/store/address, server-time, expiry and pricing fields remain. Status returns fresh server time without extending expiry. The final expiry comparison and returned server time use one captured value, including after a blocked writer rolls back.

The eight public proposal tables are preserved. Minimal private support consists of `checkout_private.dependency_revisions`, `bump_dependency()` trigger function and `request_fingerprint(uuid,text,uuid)`. The SHA-256 canonical input binds owner/store/address, cart/address values, revision epochs and tax evaluation date. The hash is a comparison fingerprint, not a signed authorization token. Address content is not copied into a publicly returned fingerprint input.

AFTER-row triggers cover `customer_carts`, `cart_lines`, `customer_addresses`, `stores`, `products`, `product_offers`, `product_variants`, `offer_variant_stock`, delivery policies/zones/PINs, tax profiles, HSN rules and product tax classifications. Timestamp-only/no-op changes do not bump epochs; transaction rollback restores revisions. Tombstones cover deletes/reinserts and A→B→A. Successfully issued request binding survives address deletion; authenticated address ownership is checked at issuance. Store/product identity is rechecked against current offer eligibility, including an offer moved to another approved store.

Normal Cart/Address RPCs retain the existing owner-profile-first lock order. Quote checks then acquire ordered revision SHARE locks; writers serialize their AFTER-row bumps before committing. Global catalog/config and per-owner Cart/address epochs invalidate conservatively, including some unrelated changes. This is a correctness-first local correction, not a claim of optimal contention or universal deadlock freedom. Administrative multi-domain writes/FK deletions may deadlock and abort safely; callers must reconcile/retry.

Public wrappers remain SECURITY INVOKER, private entry points derive `auth.uid()` and enforce ownership, paths are fixed empty, existing RLS/direct-write restrictions remain, and customers cannot read/write revision rows or invoke internal revision/fingerprint helpers. Local role simulation verifies these boundaries; it is not genuine hosted JWT/PostgREST evidence. No tax rates/classifications, active HSN seeds, fees, statutory decisions, Orders or payment operations were introduced.

Non-READY validation attempts remain stateless: idempotent persisted request binding applies to successfully issued READY snapshots. Quote history/tombstones require a separately approved retention/purge plan before production. The existing Address Stage 1 delayed-create-after-delete issue remains unresolved by this quote correction.

The actual SQL CHECK still names 16 statuses; function bodies now emit 13, including the newly implemented `REQUEST_CONFLICT`. `CHARGES_CONFIGURATION_INCOMPLETE`, `RETRYABLE_CONFLICT` and JSON `UNAUTHORIZED` remain constraint/Flutter alternatives without SQL-return branches; unauthorized calls raise permission errors. `unknown`, transport failure presentation and loading are local states. Store/address/supersession alternate mappings remain as described in the historical audit; no unnecessary enum members were added.

## Flutter behavior and preview safety

Required paise fields use the existing safe integer parser; missing values, strings, doubles/fractions, negatives and overflow fail closed. Included goods tax and included delivery tax are informational. Additional goods/delivery tax, fees, discounts and server total must reconcile exactly; the existing tax model/rates are preserved. The reproduced server response is **260000 paise (₹2,600.00)**; the shared UI formatter may render `₹2,600` rather than a `.00` suffix.

Strict READY validation rejects unsupported version, missing/invalid UUIDs, mismatched identities, malformed/expired timestamps and invalid lifecycle. Server remaining lifetime is conservatively anchored to request/receipt timing, without trusting client-clock skew to extend validity. Unknown or non-READY payloads discard even malformed leftover pricing. Customer messages are stable; bounded wire status/correlation metadata is retained without logging arbitrary exceptions or request/address/token data.

The default-off `MYOON_CHECKOUT_QUOTE_BACKEND` additionally requires `WEARNOW_NEW_DEV_AUTH_APPROVED`. Existing authenticated session boundaries, offline preview, Home Delivery-only layout and theme tokens remain. No frozen screen/card design changes were made. Live Cart/quote mode keeps Place Order disabled and real payment selection unavailable, including READY and error states. Preview only validates an in-memory draft and shows its no-order/payment disclaimer.

Existing release routing is unchanged: unconfigured release/profile rejects shopping/Checkout; configured guests have only approved discovery/Cart access; signed-in configured release can reach isolated local preview when live gates are off. Hidden debug indicators are not security controls. Building a debug APK does not constitute device acceptance.

## Regression evidence and final checks

SQL red→green evidence includes changed-address request replay, expiry during a blocked status request followed by writer rollback, and an offer moved to a different approved store. Flutter red→green evidence includes the 73-case strict contract matrix, saved-address default inference, missing lifecycle hooks and subsequent reviewer-found async/loading paths. Initial failing runs are preserved separately from acceptance results; no failing assertions were deleted to obtain green.

Final SQL command, run by the coordinator after the last source hardening:

```powershell
powershell -ExecutionPolicy Bypass -File supabase/tests/checkout_quotes_run_local_only.ps1
```

**650 assertions passed, 0 failed:** 209 behavior/security, 209 rollback-restoration replay, 4 rollback checks, 41 concurrency assertions, 82 unchanged Cart regressions and 105 unchanged Address regressions. Exact baseline filenames are whitelisted. The harness verifies the disposable local PostgreSQL 17.11 image, no published ports/host bind mounts, and cleans up only its newly created named container.

Seven actual two-session scenarios cover supersession, identical request replay, expiry after a rolled-back blocking writer, quote vs Cart mutation, address edit, policy update and address deletion. Each observes the second PostgreSQL backend blocked by the first using `pg_blocking_pids` and `pg_stat_activity`; these are seven pairs, not 41 concurrent users. Process waits are bounded. SQL rollback evidence is transactional drop/restoration and a repeated behavior suite, not a committed teardown and reapplication.

Fresh real local RPC JSON is saved at `artifacts/checkout_contract_fixes/sql_ready_contract.json`. It includes nonzero informational delivery tax and authoritative total 260000 paise. Hosted Supabase was not called; SQL roles/JWT claims are simulated only in the disposable database.

The permanent corrected PostgreSQL fixture has identical pricing values and top-level field names to the coordinator's final real RPC capture. Its clock fields are rebased only for deterministic offline replay. The fresh-JSON replay and real parser/controller/UI tests do not substitute for hosted integration evidence.

Independent read-only review found the post-lock expiry race and manual-resume Cart guard defect; both received permanent regression coverage. Review found no remaining actionable F1–F5 P1 defect in the stable source. An initial-build/refresh overlap candidate test already passed before a defensive guard was added; it is not claimed as a reproduced RED defect.

| Check | Current result |
|---|---|
| Focused Checkout tests | **132 passed, 0 failed**, coordinator run; `flutter test test/features/checkout/ --no-pub --reporter expanded` |
| Checkout + Address focused tests | **157 passed, 0 failed**, implementation run independently inspected; includes all existing Address tests |
| Full Flutter suite | **1,047 passed, 0 failed**, coordinator final rerun after style cleanup; `flutter test --no-pub --reporter expanded` |
| Analyzer | **Clean, 0 issues**; `flutter analyze --no-pub` |
| Debug Android APK | **PASS**; `flutter build apk --debug`, built `build/app/outputs/flutter-apk/app-debug.apk`; no installation |
| Scoped formatter | **20 files, 0 changes**; `dart format --output=none --set-exit-if-changed lib/features/checkout test/features/checkout` |
| Shared documentation validator | **PASS**; `scripts/ai/Test-AiSystem.ps1`: 20 mirrored skills, 40 frontmatters, 540 local links |
| Preservation / index | **PASS**; 493 unrelated files byte-identical, three original continuity prefixes intact, protected migrations/source unchanged, empty index |

The permanent new suites contain **80 contract tests and 16 real-controller tests**, in addition to the retained baseline checks. The focused run predates a braces/import-only cleanup; the subsequent complete 1,047-test run includes all 132 Checkout tests on the final source. The first analyzer run reported 16 style notices (missing braces/redundant imports); scoped Dart fixes resolved them, and the final full-suite/analyzer/build gates all passed. The Gradle build emitted a Java native-access warning but exited successfully; no SDK/JDK settings or unrelated source were changed.

Final evidence logs are `flutter_checkout_final.log`, `flutter_checkout_addresses.log`, `flutter_full_final.log`, `flutter_analyze_final.log`, `flutter_build_debug_final.log`, `sql_final_run.log` and `sql_counts.log` under `artifacts/checkout_contract_fixes`. Quote SQL SHA-256: `D07B28CAEB2F43E56D882666B3B9651227CB0463B97FCEBFDEFAF9CED21A6A30`.

Git remains on `main` at the unchanged baseline SHA. Final inventory: **522 entries — 12 tracked modifications and 510 untracked files**; all remain unstaged/uncommitted. The initial inventory was 513 entries (10 modified, 503 untracked). The increase includes the new permanent tests/fixtures, plan/report and two previously unmodified Checkout files now corrected. Full exact path inventories are saved as `initial_status.txt` and `final_status.txt`; no remote fetch/push or new commit occurred.

## Changed file inventory

These are the 27 files changed or added by this correction, compared with the preserved dirty baseline. Several already existed as untracked work; “changed” here does not imply this task originally authored the whole file.

Implementation (8):

- `lib/features/checkout/data/supabase_checkout_quote_repository.dart`
- `lib/features/checkout/domain/checkout_models.dart`
- `lib/features/checkout/domain/checkout_quote_models.dart`
- `lib/features/checkout/presentation/providers/checkout_draft_provider.dart`
- `lib/features/checkout/presentation/providers/checkout_quote_provider.dart`
- `lib/features/checkout/presentation/screens/checkout_screen.dart`
- `lib/features/checkout/presentation/widgets/checkout_address_section.dart`
- `lib/features/checkout/presentation/widgets/checkout_quote_banner.dart`

Permanent Flutter tests/fixtures (7):

- `test/features/checkout/checkout_quote_backend_test.dart`
- `test/features/checkout/checkout_quote_contract_test.dart`
- `test/features/checkout/checkout_quote_controller_test.dart`
- `test/features/checkout/checkout_quote_ui_test.dart`
- `test/features/checkout/quote_contract_fixture.dart`
- `test/features/checkout/fixtures/postgres_ready_corrected.json`
- `test/features/checkout/fixtures/postgres_ready_saved.json`

SQL (4):

- `supabase/proposals/010_checkout_quotes.sql`
- `supabase/tests/checkout_quotes_local_only.sql`
- `supabase/tests/checkout_quotes_rollback_local_only.sql`
- `supabase/tests/checkout_quotes_run_local_only.ps1`

Documentation (8):

- `docs/MYOON_CHECKOUT_STAGE2_LOCAL_IMPLEMENTATION.md`
- `docs/MYOON_CHECKOUT_STAGE2_EMULATOR_ACCEPTANCE.md`
- `docs/MYOON_CHECKOUT_STAGE2_CONTRACT_RECONCILIATION.md` — historical body retained; added current-report pointer
- `docs/MYOON_CHECKOUT_STAGE2_CONTRACT_FIXES_LOCAL.md`
- `docs/superpowers/plans/2026-11-08-checkout-stage2-contract-fixes.md`
- `docs/AI_HANDOFF.md` — append-only continuity note
- `docs/ai/HANDOFF.md` — append-only continuity note
- `docs/ai/FEATURE_STATUS.md` — append-only continuity note

Shared handoff/status updates are required by project instructions; the existing content of all three files was preserved byte-for-byte as a prefix. Preservation verification found **493 unrelated modified/untracked files byte-identical**, plus **3 continuity prefixes intact**, with no unexpected changes. Versioned migrations and proposal 007 remain unchanged. The quote configuration file and dependency manifests were not edited.

Evidence-only logs/backups under ignored `artifacts/checkout_contract_fixes` are local and excluded from the source inventory. They include full initial/final Git inventories, preservation hashes, RED/GREEN logs and the actual local SQL response. No personal captures or diagnostic/test APKs were added to source.

## Remaining risks and disposition

Hosted application/security/functional testing, genuine JWT and hosted overlapping sessions are unverified because Proposal 010 is not deployed. Merchant commercial/tax values and production retention need approval. Conservative epochs can cause extra refreshes and contention. Broader operational timeout/deadlock/retry and production recovery planning remain necessary. This task does not resolve the Address Stage 1 delayed-create retry limitation or implement serviceability rollout, Orders, payments, invoices or TCS.

No hosted changes, new versioned migration, device interaction, staging, commit, push or Stage 3 work was performed. The approved local contract corrections pass; merchant/business configuration, hosted deployment/security/functional acceptance, production retention/recovery and any future checkout submission remain separate approval gates. Stop here for owner review.
