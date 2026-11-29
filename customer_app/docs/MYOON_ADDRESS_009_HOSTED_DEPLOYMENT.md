# MYOON Address 009 — Hosted Development Deployment

7 November2026. Owner authorized ONLY wearnow-customer-dev; reference `lwjkngivfhgkliqiucwv`, ap-south-1, ACTIVE_HEALTHY. No production operation.

## Migration and preflight

Versioned migration: [20261107135333_customer_addresses.sql](../supabase/migrations/20261107135333_customer_addresses.sql).
Approved/submitted/local-file AND hosted migration-history SHA256:
`BEC0179C5DD391815C51BB0B0E4ADBB48E30496336BED0E6721C51BFA07D7DE4`.
Hosted history contains the exact10747-character approved SQL as one statement.
Supabase CLI3.0.0 migration-new generated the initial local file; the approved bytes were copied unchanged, applied atomically through the existing MCP deployment workflow, then the NEW file alone was renamed to the hosted-assigned version. No migration history repair or existing-file edit.

Baseline/history preserved:
- 20261029172036 create_profiles
- 20261104060738 home_catalog
- 20261105085901 store_hours_exception_fix
- 20261105183422 search_catalog
- 20261106053715 search_stores
- 20261106175528 product_details
- 20261107071409 cart (008)
- Added20261107135333 customer_addresses (009)

007 remains unapplied. Preflight found no customer_addresses/address_private/public address-RPC collisions. Profiles/auth and Cart dependencies existed. All seven baseline migration SQL fingerprints remained unchanged after deployment.

Recovery path: additive migration applied transactionally; empty new table, unchanged existing data, reviewed local rollback rehearsal and default-off client gate. Preferred operational rollback disables the gate and retains data; removing009 objects requires separate approval, restricted export/backup first if addresses exist. No full hosted database backup was created or claimed in this task.

## Security verification

Hosted metadata confirms RLS enabled and SELECT policy auth.uid()=user_id. Anon has no table grants; authenticated has SELECT only, no INSERT/UPDATE/DELETE/TRUNCATE. Four public address RPCs are SECURITY INVOKER, authenticated-only. All nine functions have fixed empty search_path.

Internal private helpers lock_owner/snapshot are NOT customer-executable. Three narrow private entry functions list_owned/save_owned/change_owned DO have authenticated EXECUTE because the approved public INVOKER wrappers require it. They enforce auth.uid ownership themselves. This is the reviewed design, not a claim that every function in the private schema is denied. Genuine anonymous HTTP verifies that address_private is not exposed through PostgREST.

## Functional tests and evidence

Evidence/scripts: artifacts/address_backend/hosted.
- **28 passed,0failed** hosted SQL role-simulation assertions in one rolled-back transaction: create/read/edit/delete, first default, switch/promotion, retry idempotency, missing identity, forged expected UID/owner input, invalid name/mobile/PIN, two-user row/RPC isolation, raw write denial and internal helper ACL.
- **8 passed,0failed** additional default-transition assertions from two client requests; each creates only synthetic addresses in its own rolled-back transaction. Parallel client dispatch did NOT demonstrate overlapping hosted sessions (monitor returned no overlap). Do NOT claim a hosted concurrency race passed. Actual overlapping session races remain verified by prior local237-check suite, not this hosted run.
- **3 passed,0failed** genuine anonymous PostgREST checks: public table GET401, address_list POST401, private-schema profile406.
- Hosted function modes/paths/grants/policy metadata inspected against exact proposal.
- **Blocked:** genuine authenticated JWT/PostgREST CRUD/isolation, needing manual sign-in for authorized development test identities. No passwords/tokens requested or logged; no Auth users/customer accounts created.

Two existing identities were used ONLY as transaction-local SQL role/claim simulations. RPC results containing synthetic addresses were suppressed, returning counts/outcomes only. Every test transaction rolled back. Post-test customer_addresses count0; Auth/profile counts2, Cart count1. Before/after profile, product, offer and Cart-line fingerprints match. No existing address or unrelated record was deleted.

## Advisor comparison

No new security or performance findings. Pre-existing findings unchanged:
- Security WARN: [Leaked password protection disabled](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection).
- Security INFO: [RLS without policy](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy) on cart_private.requests (intentionally denied via grants/RLS).
- Performance INFO:6 [unindexed foreign keys](https://supabase.com/docs/guides/database/database-linter?lint=0001_unindexed_foreign_keys) across cart_lines/customer_carts/offer_variant_stock;3 [unused indexes](https://supabase.com/docs/guides/database/database-linter?lint=0005_unused_index) on products/stores.

No unrelated advisory remediation was applied. Before/after advisor outputs saved in evidence.

## Required production follow-up and activation plan

**Required before production release:** prevent a delayed create retry from unexpectedly recreating a deleted address. Current stable UUID retry does not provide exact-once creation across deletion/process restart; no tombstone/journal was added during deployment. Track and test an approved retry lifecycle/server protection design before production use.

MYOON_ADDRESS_BACKEND remains disabled; no environment/launch files or phone installs changed. No real delivery coverage, fees, taxes, quote, Orders or payments are enabled.

Recommended next stage, after owner review: use manual sign-in on an explicitly approved development test device; verify two genuine JWT users through PostgREST, including cross-user denial, save/refresh/signout/account-switch/restart privacy. Verify overlapping default changes with independent hosted sessions/transport that supports actual overlap. Then explicitly authorize a development-only build with MYOON_ADDRESS_BACKEND=true and the existing approved auth/dev flags, preserving app data. The physical phone must not be activated automatically. Keep live ordering disabled.

Deployment is successful; metadata, role-level functional checks and anonymous HTTP passed. Signed-in end-to-end acceptance and hosted overlap proof are still pending, so broad activation is NOT yet recommended. No Flutter code changed during deployment; previous local933 Flutter/237 SQL/Pixel8 results are historical baseline, not fresh runs in this task. No commit or GitHub push.
