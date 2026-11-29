# MYOON — Checkout Stage 1: Persistent Delivery Addresses

7 November 2026. Local implementation and verification; hosted deployment is NOT authorized by this report.

## Proposed schema and migration

Proposal: [009_customer_addresses.sql](../supabase/proposals/009_customer_addresses.sql).
One public customer_addresses table stores UUID identity, auth.users owner, recipient name, mobile, address lines1/2, city, state, six-digit Indian PIN, optional Home/Work/Other label, default flag and timestamps. No customer profile fields or checkout commercial data are added. Required lengths/Indian formats/control-character checks are enforced in SQL and shared Flutter validation. A partial unique index prevents multiple defaults; serialized RPCs maintain one default for a nonempty book.

No versioned migration is generated or applied in this stage. Migrations001006008 are preserved; proposal007 is neither required nor applied. Use the existing version-controlled migration workflow only after exact hosted-dev approval, as one transaction.

## Architecture and Flutter files

Account and Checkout still share the existing AddressRepository/addressBookProvider and DeliveryAddress/SavedAddress models. MemoryAddressRepository is temporary storage; SupabaseAddressRepository maps the same model to account-owned RPCs. No duplicate address state or new package was introduced. The default-off MYOON_ADDRESS_BACKEND plus existing WEARNOW_NEW_DEV_AUTH_APPROVED gate controls activation; no environment/launch configuration changed.

Changed/new Flutter files:
- lib/features/addresses/data/supabase_address_repository.dart
- lib/features/addresses/presentation/address_provider.dart
- lib/features/addresses/presentation/address_screens.dart
- lib/features/addresses/presentation/address_book_skeleton.dart
- lib/features/checkout/domain/checkout_models.dart (optional line2/shared validation)
- lib/features/checkout/presentation/providers/checkout_draft_provider.dart (clear address snapshots on identity changes)
- lib/features/checkout/presentation/widgets/checkout_address_section.dart

Tests: test/features/addresses/address_backend_test.dart, address_checkout_backend_ui_test.dart, address_validation_backend_test.dart, fixtures/address_list_local_contract.json and saved_addresses_test.dart. Integration journey adds a synthetic optional line2; test_driver/address_backend_local_driver.dart saves task screenshots. Existing uncommitted Checkout changes remain preserved in artifacts/address_backend/baseline and pre_task.patch; unrelated distance/screenshots are excluded from this task.

## RLS, privileges and operations

Authenticated customers may SELECT only their own rows. No anon/public table or RPC access and no customer direct INSERT/UPDATE/DELETE/TRUNCATE. Four public SECURITY INVOKER entry points (address_list, address_save, address_delete, address_set_default) delegate to narrow private SECURITY DEFINER operations. All have fixed empty search paths, explicit auth.uid ownership and minimal EXECUTE grants. Internal helpers accepting a user ID are not customer-executable. Mutations cannot change owner identity, catalog, inventory, prices or Cart.

First save becomes default; explicit default switches are atomic; deleting the default promotes the earliest remaining row. The same profile-row lock serializes first saves, edits, deletions and default changes. An edit of a deleted/non-owned UUID fails; delete retries are idempotent and reveal no ownership information. Create retries use a stable client UUID and cannot overwrite changed content. The save call also asserts its initiating account ID against auth.uid, protecting against a session changing before HTTP dispatch; that argument cannot establish ownership.

## Account isolation and guest privacy

The configured app already replaces its root ProviderScope on identity changes. The address provider additionally observes identity, recreates the repository, clears prior address payloads before loading, and guards queued/in-flight operations by repository generation and account identity. No authenticated addresses, phone numbers or pending address payloads are persisted in device storage or logged. Real responses are checked before publishing to UI.

Guests keep the existing temporary address experience, with truthful session-only copy. Signing in does not upload guest addresses; signing out or changing accounts discards account-specific memory. No merge policy is implemented. When the backend gate is off, signed-in development builds also retain clearly labelled session-only preview behavior; when enabled, RPC failures never silently fall back to a temporary account-address book.

## Approved UI preserved

Saved addresses appear first. One valid address auto-selects; multiple preserve a valid selection or require a choice. Optional line2 and labels use existing forms/model. Saved-address options provide default selection and confirmed deletion. Loading uses existing skeleton/motion tokens; initial errors offer Retry; failed saves preserve fields and feedback. Home Delivery is fixed. Place Order remains disabled for server Cart, preview actions never create orders, and an address/PIN never establishes serviceability, fees, taxes, ETA or payment eligibility.

## Verification

Final Flutter verification: flutter analyze --no-pub clean; flutter test --no-pub **933 passed,0 failed**. New adapter tests include actual local SQL response parsing, account-switch/raw-loading privacy, stale queued/in-flight operations, auth-error draft clearing, retry identity, no guest upload and persistence through repository recreation. Widget checks cover default/confirmed deletion, loading/error/Retry, optional line2, long addresses, 320dp up to3x text, existing Checkout2x/reduced-motion/quote/navigation regressions. Final isolated SQL: **237 passed,0 failed** (105 behavior,105 recovery,2 rollback,25 concurrency/persistence assertions across5 real overlapping sessions). PostgreSQL17.11 database engine restart preserved addresses. Migration SHA256: BEC0179C5DD391815C51BB0B0E4ADBB48E30496336BED0E6721C51BFA07D7DE4.

Pixel8 preview: **1 scenario passed,0 failed** on the bounded retry, with10 screenshots under docs/screenshots/myoon_addresses_stage1. The saved-address screenshot was inspected: optional line2, default marker, edit/options controls and Home Delivery layout are visible without overflow. Only synthetic preview data was used. No live address loading is claimed. First run timed out before test steps while the Flutter test extension was unavailable; the runner was stopped without clearing app data. A bounded retry uses the already-built guest-preview APK. That APK verifies the changed form/layout and guest path; final account-identity guards are covered by the later full Flutter run and SQL tests, not by this preview APK. SQL detail: artifacts/address_backend/sql_review.md; logs: artifacts/address_backend. Pixel8 screenshots: docs/screenshots/myoon_addresses_stage1. The Flutter parser consumes an actual exported synthetic local SQL response.

## Remaining risks and deployment requirements

Real JWT/PostgREST access and hosted app restart acceptance remain unverified until deployment approval. Local SQL auth claims and injected Flutter RPC tests do not prove hosted connectivity. The client create retry UUID/payload is retained only in memory; after a process restart a failed save must reload server addresses before retrying. No tombstone/request journal exists: a delayed explicit create replay after deletion can recreate its UUID; exact-once behavior across deletion/restart is not promised. Concurrent edits use serialized last-writer-wins, without an edit-version conflict UI. The shared profile lock can serialize Address and Cart work for the same customer.

Addresses are sensitive data: apply appropriate retention, restricted backup access and deletion procedures before production use. Persisted addresses do not provide delivery coverage, quote, Order or payment functionality. No production readiness claim.

## Rollback and recommendation

Preferred rollback disables the address client gate and retains saved data. Schema removal would delete addresses: obtain separate approval and an access-restricted backup/export first, then remove only009-owned public RPCs, private schema and customer_addresses in a transaction. The local rollback rehearsal removes those objects inside a transaction and rolls back; existing001006008 objects survive and recovery tests run again.

Recommend hosted-dev deployment only after review of the final proposal/hash, target/history/backups, and explicit owner approval. Generate the versioned migration, apply only to wearnow-customer-dev, run hosted privileges/RLS/advisors and two-user JWT tests, then separately enable the gate and test account-switch/restart acceptance. Do not enable quotes, Orders or payments. No hosted changes, physical phone interaction, commit or push occurred in this task.


Implementation review references: [Supabase RLS documentation](https://supabase.com/docs/guides/database/postgres/row-level-security). The schema uses owner-scoped policies and explicit grants; local tests verify the proposal's actual ACLs rather than inferring hosted settings.
