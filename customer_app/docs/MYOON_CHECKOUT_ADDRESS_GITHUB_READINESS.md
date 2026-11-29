# MYOON Checkout + Address Stage1 — GitHub Readiness

7 November2026. No staging, commits, push, phone interaction, hosted data writes or migrations were performed. Original source checkout and unrelated edits are preserved. Candidate changes exist only in isolated worktrees and local review patches.

## Recommendation

**Ready to commit the prepared candidate content after owner approval. Do not stage the current working tree wholesale.** The source checkout still contains the original SQL runner/privacy/history material; the tested candidates include necessary packaging corrections described below. Approval must cover these candidates, not an unfiltered git add.

## Repository

Source C:/Users/Tharun/customer_app. main tracks origin/main; both local and verified remote tip are97731e5d4bef40418ef4beba43e39ceae8ddb995. origin is tharun0320/MYOON-Customer-App. No later commits. Index empty. Legacy-origin remains configured and untouched; do not push there.

CandidateA: C:/Users/Tharun/.codex/worktrees/checkout-readiness-a/customer_app.
CandidateB (A+B): C:/Users/Tharun/.codex/worktrees/addresses-readiness-b/customer_app.
Both are detached at the same approved Cart baseline; no intermediate commit was manufactured. CandidateA contains only the UI delta. CandidateB contains that exact A overlay followed by the B delta. Reverse validation of A and git apply --check of B on A pass. No stash/reset/source overwrite.

## Proposed Commit A

Message: feat(checkout): polished home-delivery-only checkout experience

Home Delivery fixed; stale pickup rejected, historical enum preserved. Existing MemoryAddressRepository remains the source in A, with saved chooser/auto-selection/labels. Compact store/items, preview payments, quote honesty, skeleton/motion and disabled live Place Order retained. This commit does not depend on address Supabase repository or009. Exact files:

- `docs/AI_HANDOFF.md`
- `docs/MYOON_CHECKOUT_HOME_DELIVERY.md`
- `docs/ai/FEATURE_STATUS.md`
- `docs/ai/HANDOFF.md`
- `integration_test/checkout_test.dart`
- `lib/features/checkout/data/checkout_capability_repository.dart`
- `lib/features/checkout/domain/checkout_models.dart`
- `lib/features/checkout/presentation/providers/checkout_draft_provider.dart`
- `lib/features/checkout/presentation/screens/checkout_screen.dart`
- `lib/features/checkout/presentation/widgets/checkout_address_section.dart`
- `lib/features/checkout/presentation/widgets/checkout_sections.dart`
- `lib/features/checkout/presentation/widgets/checkout_skeleton.dart`
- `test/features/addresses/saved_addresses_test.dart`
- `test/features/cart/cart_screen_test.dart`
- `test/features/checkout/checkout_screen_test.dart`
- `test/features/checkout/home_delivery_policy_test.dart`
- `test_driver/checkout_driver.dart`

## Proposed Commit B

Message: feat(addresses): secure persistent customer delivery addresses

Adds the secure account-bound repository/provider, optional line2/validation, address loading/retry/default/deletion, account/draft isolation, SQL and development acceptance documentation. Shared Checkout files receive only the address-specific second delta. Exact files:

- `docs/AI_HANDOFF.md`
- `docs/MYOON_ADDRESS_009_HOSTED_DEPLOYMENT.md`
- `docs/MYOON_ADDRESS_BACKEND_STAGE1.md`
- `docs/MYOON_ADDRESS_PHONE_ACCEPTANCE.md`
- `docs/ai/FEATURE_STATUS.md`
- `docs/ai/HANDOFF.md`
- `integration_test/checkout_test.dart`
- `integration_test/myoon_address_phone_acceptance_test.dart`
- `lib/features/addresses/data/supabase_address_repository.dart`
- `lib/features/addresses/presentation/address_book_skeleton.dart`
- `lib/features/addresses/presentation/address_provider.dart`
- `lib/features/addresses/presentation/address_screens.dart`
- `lib/features/checkout/domain/checkout_models.dart`
- `lib/features/checkout/presentation/providers/checkout_draft_provider.dart`
- `lib/features/checkout/presentation/widgets/checkout_address_section.dart`
- `supabase/migrations/20261107135333_customer_addresses.sql`
- `supabase/proposals/009_customer_addresses.sql`
- `supabase/tests/customer_addresses_concurrency_setup_local_only.sql`
- `supabase/tests/customer_addresses_local_only.sql`
- `supabase/tests/customer_addresses_rollback_local_only.sql`
- `supabase/tests/customer_addresses_run_local_only.ps1`
- `test/features/addresses/address_backend_test.dart`
- `test/features/addresses/address_checkout_backend_ui_test.dart`
- `test/features/addresses/address_validation_backend_test.dart`
- `test/features/addresses/fixtures/address_list_local_contract.json`
- `test/features/addresses/saved_addresses_test.dart`
- `test_driver/address_backend_local_driver.dart`

## Required packaging corrections included in candidates

1. B SQL runner expected seven migrations and separately applied proposal009, so it stopped once the eighth versioned migration existed. CandidateB now replays001006008009 from versioned files once, checks proposal/versioned checksum equality and uses atomic application for008/009. Original root runner remains untouched for owner review.
2. Proposed public docs omit unnecessary device/fixture-owner identifiers. The reusable phone test emits owner_verified=true rather than an owner UUID and requires explicit MYOON_ADDRESS_ACCEPTANCE_APPROVED plus the approved dev reference before running. No fresh phone execution was performed; this guard was analyzed, not device-accepted again.
3. Candidate status/handoff docs carry focused milestone updates and retain historical evidence as text instead of broken links to excluded private screenshots/ignored logs. No capture/log is added. Stale intermediate audit/preflight reports are not part of either commit.

## Fresh verification

| Check | A | A+B |
|---|---|---|
| flutter analyze --no-pub | Clean | Clean (also after test guard) |
| Full flutter test --no-pub | 915 passed,0failed | 931 passed,0failed |
| flutter build apk --release | Passed,70.1MB | Passed,70.4MB |
| Documentation validator | Passed,519 links | Passed,521 links |
| B patch applies over A | Yes | Combined B overlay tested |

B isolated SQL/security suite237 passed:105 behavior,105 recovery,2 rollback,25 concurrency/persistence checks across5 actual local overlapping races and engine restart. All tests use a fresh disposable local Supabase PostgreSQL17.11 database and the versioned009; container stopped afterward. Hosted concurrency is not inferred from these local results.

Counts exclude two unrelated distance-experiment tests present in the source checkout. No feature assertion was removed to achieve a pass. Checkout/address navigation and Cart regressions are included in both full suites as applicable.

Initial release attempts with --no-pub failed because generated plugin metadata still referenced the test-only integration plugin. Normal flutter build apk --release regenerated the ignored registrant and both builds passed; no source/dependency/lockfile changes were needed. Nonfatal Java/SDK/Cupertino font warnings remain; no unrelated dependency/UI fix was introduced. Fresh Windows worktrees also converted skill files to CRLF, breaking byte-hash checks; restoring exact committed policy blobs fixed that checkout-only issue, with no policy diff included.

No device test or authenticated integration journey was rerun in this readiness task. Previous accepted single-account vivo evidence is documented; the new opt-in guard is statically analyzed. Release APKs are verification artifacts, not production-signed release deliverables or a production readiness claim.

## Migration/config consistency

Read-only hosted check confirmed wearnow-customer-dev / `lwjkngivfhgkliqiucwv`. 009 is already applied as20261107135333_customer_addresses. Root proposal, versioned file and hosted stored SQL retain SHA256 BEC0179C5DD391815C51BB0B0E4ADBB48E30496336BED0E6721C51BFA07D7DE4. Seven original migrations001006008 remain unchanged;007 absent. No migration required/reapplied.

MYOON_ADDRESS_BACKEND remains false by default in code; no committed/local launch config changed. The accepted phone build previously enabled it explicitly; that installed app was not touched now. Cart production implementation files are absent from both deltas; only scoped Checkout navigation assertions in Cart tests change. No Home/Search/Categories/ProductCard/StoreCard design changes.

## Excluded and preserved

- supabase/proposals/007_review_helpful_votes.sql and its review_helpful_votes_local_only.sql test.
- lib/core/utils/distance_formatter.dart, test/core/utils/distance_formatter_test.dart and test/core/widgets/product_card_distance_test.dart.
- All docs/screenshots additions and modified current_screen.png; no personal captures staged.
- lib/main_address_acceptance_readonly.dart, temporary preflight/final-sign-in handoffs and obsolete Checkout audit/UI drafts.
- All artifacts, APKs/test APKs, logs, local config, credentials, signing material and generated build/setup files.

All original root edits and excluded files remain in place. The proposed public canonical docs are sanitized copies; original detailed/private local reports are retained. Exact source status and recoverable tracked patch are saved locally under artifacts/checkout_address_readiness. No customer data or configuration was copied into the candidates.

## Privacy/security review

Outgoing A/B additions scanned for JWTs, secret keys, private-key headers, device serial and actual owner UUID: no matches. Local synthetic test inputs are labelled synthetic/LOCAL and remain necessary for validation/security coverage. No authentication credentials, personal addresses, screenshots or real phone numbers enter the proposals. Existing .gitignore excludes artifacts/APKs/local JSON/secrets. No .gitignore or dependency change is needed.

RLS/ownership/default uniqueness and safe-function/grant controls remain the approved009 design; SQL untouched. First commit can build independently; B's only dependency is the prepared A delta. No current development-checkpoint blocker remains in the prepared content; applying unfiltered source files would reintroduce packaging/privacy problems.

## Remaining release limitations

Single-account genuine JWT/PostgREST and vivo save/restart/edit/Checkout/cleanup previously passed for development. Two-account JWT isolation and genuinely overlapping hosted sessions remain pending. Delayed create retry after deletion remains a REQUIRED production blocker; exact-once creation across deletion/process restart is not guaranteed. No delivery serviceability verification, server-generated Checkout quote, Orders or payments. No production readiness claim.

## Review packets

Local exact-file manifests and patches: artifacts/checkout_address_readiness/manifests.json, commit-a.patch and commit-b.patch. Patch checksums in candidate_review.json. Apply only to the documented baseline/overlays; do not apply baseline patches blindly to the dirty source working tree. Future staging must use reviewed content for shared files while preserving unrelated working copies. Owner approval is required before any staging/commit/push action; this task stops here.
