# MYOON — Checkout Stage 2 Hosted Integration Readiness

Assessment date: 8 November 2026. Repository: `C:/Users/Tharun/customer_app`.

**Verdict: FAIL for deployment of the current Proposal 010 as-is.** Hosted dependencies are compatible and the existing local regression suite passes, but an additional policy-readiness probe found that an incomplete delivery policy can produce READY. Proposed data-access grants also differ materially from the architecture's RPC-only/private-configuration boundary. These require focused local correction or an explicitly reviewed scope decision before a final migration is approved.

The previous F1–F5 local contract PASS is not withdrawn: this assessment adds deployment/configuration checks beyond that regression scope. This is a completed readiness assessment, not permission to modify SQL, deploy, seed hosted fixtures, enable the app feature or start Stage 3.

## 1. Repository and evidence baseline

- Branch `main`, upstream `origin/main`, HEAD `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e`; no fetch, stage, commit or push.
- Initial dirty inventory: **548 entries — 12 tracked modifications and 536 untracked files**. The implementation, reports, screenshots, address acceptance files and unrelated distance experiment were preserved.
- Initial hashes cover **1,710 existing tracked/untracked files**. The only new non-ignored deliverable is this report. Existing app, SQL, tests, launch configuration and reports were not edited.
- Reviewed proposal: [010_checkout_quotes.sql](../supabase/proposals/010_checkout_quotes.sql), SHA-256 `D07B28CAEB2F43E56D882666B3B9651227CB0463B97FCEBFDEFAF9CED21A6A30`. This checksum identifies the assessed source; it is **not approved for deployment by this report**.
- Read [contract-fixes results](MYOON_CHECKOUT_STAGE2_CONTRACT_FIXES_LOCAL.md), the current [conditional emulator acceptance](MYOON_CHECKOUT_STAGE2_EMULATOR_ACCEPTANCE.md), and the [v2 architecture](MYOON_CHECKOUT_STAGE2_ARCHITECTURE.md), then inspected actual source and hosted metadata.

The baseline's 1,047 Flutter passes, clean analyzer and APK build are previously executed results. They were not rerun for this assessment because application code is unchanged. The current emulator report records a conditional pass, not hosted quote acceptance. Its blanket statement that all catalog prices are GST-inclusive is not established by the inspected catalog schema; merchant-specific tax confirmation remains required. That existing report was left intact.

## 2. Hosted read-only inspection

Confirmed through project metadata: **wearnow-customer-dev**, reference **`lwjkngivfhgkliqiucwv`**, region `ap-south-1`, status `ACTIVE_HEALTHY`, PostgreSQL `17.11.0.003`. No production project was inspected.

Hosted SQL inspection used explicit `BEGIN READ ONLY` transactions and catalog/count SELECTs; `transaction_read_only=on` was observed. No quote, Cart or Address RPC was called. In particular, quote/status RPCs are VOLATILE and can write snapshots/revisions, so they are not suitable read-only preflight probes. No customer address contents, contact numbers, tokens or customer Cart rows were retrieved.

Confirmed:

- Eight expected migrations, through 009; 007 and 010 absent.
- No proposed table/index-name collisions, quote RPC overload/name collisions, `checkout_private` schema or `checkout_revision_%` source triggers.
- All nine inspected source tables have RLS enabled.
- Current Cart/Address owner SELECT policies use `auth.uid() = user_id`; anon has no SELECT/DML/TRUNCATE on their three customer tables. Authenticated has SELECT, with direct INSERT/UPDATE/DELETE/TRUNCATE denied.
- Existing Cart/Address public RPCs are authenticated-only INVOKER wrappers; relevant private entry points are guarded DEFINER functions, fixed empty search paths. Internal helpers remain customer-execution denied.
- Aggregate counts before/after inspection: **1 Cart, 0 addresses, 9 products**, unchanged. This is count evidence, not a row-content checksum audit or a claim that other clients were quiescent. The Cart is existing customer data and was not modified.

### Migration history and source compatibility

| Stage | Hosted version / local versioned file | Raw stored SQL vs local bytes |
|---|---|---|
| 001 | `20261029172036_create_profiles.sql` | Exact SHA-256 match |
| 002 | `20261104060738_home_catalog.sql` | Exact match |
| 003 | `20261105085901_store_hours_exception_fix.sql` | Exact match |
| 004 | `20261105183422_search_catalog.sql` | Comments/header differ; ordered non-comment SQL lines match |
| 005 | `20261106053715_search_stores.sql` | Exact match |
| 006 | `20261106175528_product_details.sql` | Comments differ, including function comments; ordered non-comment SQL lines match |
| 008 | `20261107071409_cart.sql` | Header/blank lines differ; ordered non-comment SQL lines match |
| 009 | `20261107135333_customer_addresses.sql` | Exact match; `BEC0179C5DD391815C51BB0B0E4ADBB48E30496336BED0E6721C51BFA07D7DE4` |

The three raw mismatches were investigated, not ignored. No material SQL difference was found in their ordered non-comment lines. Existing migration files/history were not rewritten or repaired. Full raw hash pairs and line comparisons are saved in local evidence. Future preflight must recognize these documented differences rather than incorrectly claim eight byte-identical migrations.

The local rehearsal used the **actual stored hosted SQL** for 004/006/008 and matching local bytes for the other five. Its baseline matched the hosted metadata across **87 columns, 66 constraints, 20 Cart/Address function definitions/security/grants and nine source-table RLS/ownership records: zero differences** in the compared fields. This is not a whole-database schema/data equivalence claim.

### Inspection limits

The actual PostgREST exposed-schema list was not available from the connected project tool or inspected database/role settings. No checked-in Supabase server config establishes it. Before deployment, independently confirm `public` is exposed and `checkout_private`, `cart_private` and `address_private` are not exposed. Do not infer this solely from schema USAGE grants.

Database-role settings show authenticated statement timeout `8s`, anon `3s`, and authenticator statement/lock timeouts `8s`; actual end-to-end PostgREST timeout/retry behavior remains to be exercised. Backup/PITR availability, latest successful backup, retention and restore rights were not verified and must not be assumed from project health.

## 3. Dependencies, ordering and Flutter activation boundary

Required database dependencies include `auth.users(id)`, `auth.uid()`, `public.profiles`, `stores`, `products`, `product_offers`, `product_variants`, `offer_variant_stock`, `customer_carts`, `cart_lines`, `customer_addresses`, and the existing `cart_private.item_status(text,text,integer)` eligibility helper. ID types and required keys were checked: store/product/offer/variant IDs remain text; customer/address/request/quote IDs are UUIDs.

Keep the complete applied baseline 001–006 → 008 → 009, then one future 010 migration. Search/hours history stays preserved even where not a direct quote dependency. **007 is neither required nor authorized.** Proposals 001–009 and `data_hosted_dev_product_fixtures.sql` are not a queue to replay: their relevant changes already have applied versioned counterparts or separate fixture approvals.

Quote APIs remain `public.checkout_quote(text,uuid,uuid)` and `public.checkout_quote_status(uuid)`, JSON version 1 with `status`. READY requires validated quote/request/address UUIDs, matching store/request/address, CURRENT lifecycle, creation/server/expiry timestamps and reconciled integer-paise pricing. Unknown/non-READY responses expose no payable. Quotes reserve no stock and create no order/payment.

Source flags:

| Flag | Requirement / inspected state |
|---|---|
| `WEARNOW_NEW_DEV_AUTH_APPROVED` | Auth initialization approval gate; defaults off |
| `MYOON_CHECKOUT_QUOTE_BACKEND` | Quote gate; defaults off and additionally requires the auth approval gate |
| `MYOON_CART_BACKEND` | Required for genuine server Cart acceptance; preserve existing approved live behavior |
| `MYOON_ADDRESS_BACKEND` | Required for genuine persistent-address UUID acceptance |
| `MYOON_HOME_BACKEND`, `MYOON_SEARCH_BACKEND`, `MYOON_PRODUCT_BACKEND` | Preserve approved development launch values; Categories reuses the Home integration |

These are source defaults, not an inspection of the currently installed APK. No launch configuration or device was changed. Flag names do not prove environment identity: a later build must positively verify the approved project-ref/URL pair, rather than trust a boolean or use production configuration. Reuse the existing authenticated Supabase session and its owned profile/Cart/address; do not request credentials/tokens in chat or silently switch accounts.

Live Cart/quote Checkout keeps Place Order disabled for every status, including READY, and real payment selection unavailable. Home Delivery remains the only supported flow. Existing release/guest routing and preview isolation were inspected previously; this task did not rerun a device journey or claim real checkout connectivity.

## 4. Local rehearsal and results

Used the existing disposable Docker PostgreSQL tooling/image `public.ecr.aws/supabase/postgres:17.11.0.006`; no new service, dependency, hosted database, ports or host bind mounts. The patch release differs from hosted `.003`, so binary identity is not claimed; both are PostgreSQL 17.11.

An ignored wrapper reuses the checked-in runner, exact proposal bytes and unchanged SQL suites. Only evidence output, migration-input copies and assessment probes differ. No checked-in tooling/test/SQL file changed. Command:

```powershell
powershell -ExecutionPolicy Bypass -File artifacts/checkout_hosted_readiness/rehearsal_run.ps1
```

Sequence: clean image bootstrap → actual hosted-equivalent baseline SQL → baseline metadata comparison → transactional dependency/failure probes → exact 010 application → configuration/ACL probes → existing SQL/security/Cart/Address/rollback/concurrency suites → remove the newly created container.

| Rehearsal | Result |
|---|---|
| Quote behavior/security | **209 assertions passed** |
| Quote suite replay after transactional rollback restoration | **209 passed** |
| Existing rollback/restoration checks | **4 passed** |
| Genuine local overlapping-session checks | **41 passed**, seven two-session scenarios with observed lock blocking |
| Unchanged Cart regression suite | **82 passed** |
| Unchanged Address regression suite | **105 passed** |
| Regression total | **650 passed, 0 failed** |
| Missing 009/address component | Expected application failure; transaction restored baseline, no partial 010 objects — **passed** |
| Missing 008/Cart component | Expected application failure; baseline restored, no partial 010 objects — **passed** |
| Deliberate failure after full 010 DDL | Expected error; entire proposal rolled back — **passed** |
| Exact clean retry after those failures | Quote RPC and 14 source revision triggers created — **passed** |
| Additional readiness safety probe | **FAILED invariant:** incomplete delivery policy returned READY; see B1 |
| Additional ACL observations | Confirmed the permission discrepancies in B2/B3 |

Thus **650 regression assertions plus four positive failure/recovery checks passed; one additional readiness invariant failed**. Expected missing-dependency/division-by-zero errors are intentional recovery tests, not regression failures. The first two wrapper setup attempts failed because a normal empty database lacked Supabase Auth bootstrap and a database-template clone had active image sessions. Final probes instead ran transactionally inside the existing isolated bootstrapped database; those setup failures are preserved and are not counted as passing tests.

The seven concurrency scenarios cover quote supersession, identical request replay, expiry after a rolled-back blocking writer, and quote vs Cart mutation/address edit/policy change/address deletion. These are actual independent local PostgreSQL sessions, **not hosted JWT/PostgREST or internet/multi-device concurrency**. The existing rollback suite proves transactional drop/restoration, not committed destructive teardown of customer data. New aborted-application/clean-retry probes add forward recovery evidence.

## 5. Confirmed blockers and required decisions

### B1 — Incomplete coverage can incorrectly produce READY

With an isolated synthetic complete fixture, set a current policy to `status='ACTIVE'`, `coverage_mode='POLICY_NOT_READY'`, leaving an active PIN mapping. `checkout_quote` returned **READY**. The policy evaluation checks missing/UNCONFIGURED status and suspension, but does not reject this incomplete coverage mode before using the PIN mapping (proposal around lines 797–850).

This contradicts the architecture requirement that unknown/incomplete coverage block READY. The current CHECK constraints permit the inconsistent combination. **Required before deployment approval:** focused local guard/constraint and permanent negative tests for incomplete policy modes, without inventing fees, PIN coverage or tax values. No fix was made in this assessment; the probe transaction rolled back and hosted configuration was not touched.

### B2 — Proposed customer/public reads differ from the approved architecture

The architecture specifies private configuration/RPC-only access. Current SQL keeps eight tables in `public` and explicitly grants:

- anon/authenticated SELECT on delivery policies, zones, PIN mappings, tax profiles, HSN rules and product classifications, with USING(true) read policies;
- authenticated SELECT on own quote headers/lines, protected by owner RLS.

Local privilege probes confirmed these grants. In particular, future tax profiles include legal name/GSTIN/provenance fields that would be readable to anon if `public` is exposed. This is proposed exposure, not a claim that such data was leaked from hosted 010 tables, which do not yet exist.

**Required decision:** reconcile the intended API/privacy boundary before approving SQL. Recommended minimal change is revoking unnecessary customer table SELECT grants while preserving guarded quote RPCs, rather than moving tables or redesigning the app. Update affected permission tests and obtain a new reviewed checksum. If any public configuration read is intended, explicitly approve its exact columns/projection instead of broad tax-profile access.

### B3 — Private entry EXECUTE relies on schema denial

The new private entry functions do not explicitly revoke default PUBLIC EXECUTE. Local `has_function_privilege('anon', ...quote_owned..., 'EXECUTE')` was true, while anon schema USAGE was false. **This does not mean anon can currently call the private endpoint:** schema denial and owner validation still protect it. However, it differs from the least-privilege matrix. Internal fingerprint/revision helpers are correctly customer-denied.

Recommended before approval: explicitly revoke PUBLIC/anon EXECUTE on the two private entries, then grant authenticated execution on their exact signatures. Preserve owner checks, INVOKER wrappers, private schema non-exposure and all existing 001–009 grants. No permission was changed here.

### B4 — Business/configuration and architecture reconciliation

No hosted delivery or tax configuration exists for 010. Do not infer inclusion from catalog prices, MRP/reference price, category labels or the emulator report. Approve operator authority, exact synthetic coverage, fees/overrides, minimum/free-threshold basis/funding, tax registration/classification/jurisdiction/price basis, delivery tax treatment and TTL before any READY acceptance.

The conceptual architecture also describes immutable configuration publication, independently verified delivery-tax basis, explicit confirmed absence of extra charges, operational issuance limits and controlled retention. The current SQL has a store-wide tax model, revision tracking but no enforced immutable publication mechanism, zero other-charge/discount outputs, and no implemented issuance-budget/purge mechanism. These differences need explicit reconciliation and configuration validation; do not claim all architectural safeguards exist because the F1–F5 suite passes. No legal rate decision or new architecture is proposed by this assessment.

### B5 — External verification/operational gates

Confirm actual exposed schemas, backup/recovery availability, final reviewed migration bytes and owner-approved configuration before application. Genuine authorized JWT/PostgREST isolation, hosted overlapping-session behavior and fresh hosted quote/app acceptance remain untested. The Address Stage 1 delayed-create-after-delete retry limitation remains a production blocker. No production-readiness claim is appropriate.

## 6. Existing hosted advisor baseline

Read-only advisor results, with 010 absent:

- Security: one INFO for intentionally default-denied `cart_private.requests` having RLS/no policy; one WARN for [disabled leaked-password protection](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection). No Auth setting was changed.
- Performance: six [unindexed foreign-key INFO findings](https://supabase.com/docs/guides/database/database-linter?lint=0001_unindexed_foreign_keys) on existing Cart/variant-stock relationships and three [unused-index INFO findings](https://supabase.com/docs/guides/database/database-linter?lint=0005_unused_index). No index was added/dropped; proposal 007 was not used.

The private-table notice is explained by [the RLS/no-policy advisor rule](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy). These are pre-existing baseline observations, not findings caused by this assessment or a deployed 010. Future post-deployment advisors must be diffed against this baseline; any predicted new notice is not an observed hosted result.

## 7. Proposed files and exact future deployment sequence

**No new versioned migration file was created.** Proposed future artifact: `supabase/migrations/<workflow-generated-approved-version>_checkout_quotes.sql`, containing only the final reviewed, hardened 010 schema/functions/grants/triggers. Do not invent a timestamp in this report. Fixture configuration is a separate explicitly approved operation, not bundled real-merchant seeds or an automatic second migration. Existing migrations remain immutable.

Future sequence, each dependent on the indicated approval:

1. **Local correction approval:** resolve B1 and B2/B3 plus B4's scope decisions locally, retain default-off flags, rerun the relevant expanded SQL/Flutter checks, and issue a final object/grant manifest and new SHA-256. This report does not authorize implementation.
2. **Recovery proof:** verify an available restricted backup/export and tested restore path for the development baseline, including existing customer Cart/address/profile data and catalog/schema/grants/history. Record backup time, retention, location and authorized restorer without exposing credentials. The earlier 009 report did not establish a full hosted backup; do not reuse its additive-change rollback narrative as proof of PITR.
3. **Preflight reread:** positively verify project name/ref/URL, exact eight migration versions and documented hash differences, current dependency schemas/functions/ACLs, no 010 collisions, approved exposed schemas and a quiet development-write window. Check active transactions/locks without collecting query text or PII. Stop if state advanced unexpectedly.
4. **Migration-specific owner approval:** approve only the final checksum, exact new versioned file/object/grant manifest, target `wearnow-customer-dev / lwjkngivfhgkliqiucwv`, backup and recovery plan. Current `D07B...` is an assessed baseline, not the future hardened artifact.
5. **Version-controlled preparation:** use the project's existing migration-generation workflow, copy the exact approved SQL, verify byte checksum and Git diff, and verify that no unrelated pending file/007 will be included. This happens only in the separately approved deployment task.
6. **Atomic application:** use the existing Supabase migration workflow to apply **only** the approved 010 to that dev reference in one transaction. The proposal itself does not wrap its DDL; the runner must. Record the returned version and ensure the sole new file matches applied SQL/history. Never blindly push all pending proposals, repair/rewrite old history, reset or reseed.
7. **Gate-off security smoke:** inspect actual new objects, ownership/search paths/ACLs/RLS, all 14 revision triggers, helper exposure and unchanged 001–009 function definitions/data fingerprints. Diff security/performance advisors. Confirm quote/Order/payment feature gates remain off; no merchant configuration is automatically activated.
8. **Separately approved hosted fixtures/identities:** authorize exact synthetic stores/offers/variants/configurations/addresses/Cart lines and two test identities, expected results and exact cleanup IDs. Keep the existing customer Cart intact. Never use another person's account or create accounts without approval. Test anon denial, both real JWT owners, foreign IDs, unknown-policy/fee/tax failures, READY reconciliation, expiry/replay/conflict and actual overlapping sessions with block evidence. Normal quote calls can persist data; this is not read-only inspection.
9. **Separately approved development app activation:** only after hosted security/functional checks pass, enable `MYOON_CHECKOUT_QUOTE_BACKEND=true` in an approved dev-only launch, with live Cart/Address and existing session. Preserve app data; no automatic phone installation/sign-out. Test return/resume/loading/retry/address UUID binding and no stale total. Place Order and real payments remain disabled.
10. **Review and stop:** record fixture cleanup after no requests/retries remain in flight, unchanged protected customer/catalog data, advisors, app results and remaining production blockers. Do not start Stage 3 or infer production authorization.

## 8. Monitoring, containment and recovery limits

During a future authorized window, monitor migration lock waits, Cart/Address latency/error rates, statement timeouts/deadlocks, quote states/conflicts/expiry, snapshot growth and advisor differences. Retain only bounded status/correlation identifiers in app diagnostics; never log JWTs, full addresses, phones, raw request bodies or arbitrary backend exception text. Global catalog/config and per-owner epochs can invalidate unrelated quotes and add contention; do not claim universal deadlock freedom or current production capacity.

If application fails **before commit**, confirm full rollback and absence of partial 010 objects; compare migration history to determine whether anything was recorded. Investigate before retrying the same approved artifact. Do not repair migration history blindly.

If already committed, **prefer containment and reviewed forward repair**, preserving quote/request history and existing customer data. A client flag alone does not disable direct RPC calls or the new source triggers. A separately approved incident action may need to revoke only the new quote public/private entry execution before changing 010 triggers; never revoke existing Cart/Address services or disable invalidation while quote issuance remains available. Exact emergency SQL must be reviewed, not executed from this plan.

Destructive removal of 010 objects or full-database restore requires new approval, restricted export, dependency inspection and a plan for writes since backup. The local DROP/ROLLBACK rehearsal is not a hosted downgrade script. Never drop customer Cart/Address/catalog objects, reset/reseed the database, or restore over new customer work automatically. Idempotency is bounded by retained successful request records; purge policy requires separate approval.

## 9. Evidence and final scope

Ignored evidence: `artifacts/checkout_hosted_readiness/` contains the initial/final Git inventories and hashes, hosted catalog/RLS/advisor snapshots, raw/non-comment migration comparisons, local schema comparison, scratch rehearsal wrapper and `rehearsal/` logs. Important files are `schema_compatibility.json`, `migration_comparison.json`, `rehearsal/sql_counts.log`, `rehearsal/readiness_extra_checks.log`, `rehearsal/readiness_configuration_probe.log` and `remote_final_preflight.json`.

Final checks: shared documentation validator **PASS** (20 mirrored skills, 40 frontmatters, 540 local links); report-specific **4 local links valid**; **all 1,710 pre-existing files byte-identical**; index empty. The sole new non-ignored file is this report; final inventory therefore has 549 entries (12 tracked modifications, 537 untracked files). Proposal checksum remains unchanged.

No hosted mutation, versioned migration creation, app/UI/configuration edit, fixture upload, device interaction, commit/push, order/payment or Stage 3 implementation occurred. **Do not deploy the current proposal; obtain approval for the focused readiness corrections and a subsequent final migration review.**
