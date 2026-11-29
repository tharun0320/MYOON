# MYOON — Physical Phone Address Acceptance

7 November2026. Owner explicitly approved the gate-off diagnostic update and ONE exact synthetic fixture, followed by development-only activation after genuine read-only success. Device vivo V2117 / serial1603639821001LD only. No emulator used.

## Device, package, signature and session

Before installation MYOON was foreground, phone unlocked, both reported call states0. All installations used the same package com.wearnow.wearnow_customer, versionCode1/version1.0.0, and signerSHA256 e9c95a44b2902329f32af6b8b6393e8062a31fcacd564b2d21af5f4e15d0c61b. Install-Checked.ps1 verified foreground/call/lock state, signer and package/version before each adb install -r. No uninstall, data clear, authentication reset, account switch or call interaction. Flutter test input targeted widgets inside MYOON and checked app lifecycle resumed before each input; no blind shell taps or typing.

The diagnostic APK initialized the normal Supabase SDK/session storage without starting shopping providers. Real Auth getUser verified the existing user, then authenticated PostgREST address_list and owner-column SELECT returned count0 with ownership/RPC agreement. No credentials were extracted or logged. Diagnostic gatefalse. The enabled app and both UI-test builds retained the existing login; getUser verified it again after restart and after deletion.

Development target: wearnow-customer-dev / `lwjkngivfhgkliqiucwv`. Migration20261107135333_customer_addresses checksum remained BEC0179C5DD391815C51BB0B0E4ADBB48E30496336BED0E6721C51BFA07D7DE4. No migration or production connection.

## Installations and flags

Diagnostic same-signature gate-off update succeeded. Enabled normal development build and two bounded acceptance phases also installed in place successfully. Auth/Home/Search/Product/Cart development flags preserved; MYOON_ADDRESS_BACKEND=true only in approved dev APKs, not committed launch config/defaults. Final installed APK is the NORMAL lib/main.dart enabled build, not an automatically rerunning test APK. Current app foreground confirmed after final restoration.

UI automation source integration_test/myoon_address_phone_acceptance_test.dart uses the real app/routes/address provider and genuine signed-in Supabase client. Create and resume phases are guarded against duplicate fixture creation and identity changes. Test-only preferences held just fixture UUID/owner across process replacement; both keys were removed after successful cleanup. No new package/dependency, frozen-screen edit or backend architecture change.

## Genuine phone results

- Read-only authenticated address_list: passed, owner match/count0. This is a real phone JWT/PostgREST result, not SQL role simulation.
- Created exactly one approved synthetic Home address through normal AddressEditorScreen. Address UUID d9de259c-df46-4894-92b9-27d765c6ea97; owner verified against authenticated session in memory and exact server row (private ID evidence in artifacts). No full phone/address fields printed to logs or captured in screenshots.
- First address auto-default: passed; default UUID matched the fixture.
- Serialized provider reload plus fresh authenticated table request confirmed save and initial line2. Requests settled before moving on.
- Normal app installed, explicitly force-stopped and reopened without clearing data. Fresh process/session restoration and fresh server address read passed in the resume phase. No sign-in required.
- Edited ONLY line2 through normal AddressEditorScreen. Fresh provider reload confirmed edited line2; same UUID/owner/recipient retained.
- Existing own Cart was read only; no Cart add/update/remove/merge test was invoked. Existing Checkout route selected the sole saved fixture automatically. Home Delivery visible; Store Pickup absent; Place Order callback disabled for live Cart.
- Before deletion, serialized reload settled prior saves, exact UUID/owner/marker/edited-line2 rechecked via the authenticated client, then normal UI Delete confirmation was used. Fresh authenticated read verified absence; existing login remained server-valid.
- Address book before test0, during test1, after cleanup0. No unrelated addresses existed or were modified. No bulk deletion.

## Evidence and exact results

artifacts/address_backend/phone_acceptance holds diagnostic/enabled/create/resume build evidence, sanitized create_result.log/resume_result.log, final_hosted_audit.json and checked-install script. Only pass markers/counts/UUIDs/owner IDs were saved from phone logs. No screenshots of address fields or personal screens were taken.

Fresh automated checks: analyzer clean (9.0s final run); relevant Address/Checkout/Cart146 tests passed,0failed. Two physical UI phases passed (create25s, resume23s); each log's +2 includes teardown, so this is TWO test scenarios, not four. Final anonymous HTTP checks3/3 passed: table401, address_list401, private-schema406. Existing loading/error/retry, invalid phone/PIN, failed save/edit, duplicate retry, stale identity responses, reduced motion and narrow layouts are covered by automated tests; no phone connectivity or authentication disruption was introduced. No full Flutter-suite rerun claimed.

Final hosted read-only audit confirms fixture absent,0addresses,1existingcustomerCart. Cart-line hash46cde7fbb481bbd8254f1e82e1aaad27; profile hash31948eb3c072ec9d48bdc002e43f5cb8; product hashc76099417824f1560114c52f6d085730; offer hash04523e72a603c34efd174a910a7c0150 — all unchanged from preflight. No administrative SQL mutation was used for this phone acceptance.

## Issues and remaining boundaries

No functional/UI failure occurred in the two phone scenarios. The generic Android UI hierarchy dump was unavailable on this vendor device; Flutter widget automation provided the actual UI interactions instead. One immediate post-install foreground query returned no resumed activity during startup; restart was withheld until a subsequent safety check confirmed MYOON resumed with call states0. No safety check was bypassed.

Single-account address development acceptance PASSED. Two-account genuine JWT isolation remains pending separate authorization, and actual overlapping hosted-session concurrency remains pending connector capability. Neither is claimed passed by this phone run. The delayed-create-after-delete retry limitation remains a REQUIRED production fix: exact-once creation across deletion/process restart is not guaranteed.

Home Delivery only, no Orders/payments/quotes/fees integration. Place Order remains disabled. Catalog contains development/demo data; no production readiness claim. No commit/push, unrelated files preserved. Stop for owner review.
