# MYOON Phone Address Acceptance — Read-only Preflight and Approval

7 November2026. Device vivo V2117, serial1603639821001LD. MYOON installed as com.wearnow.wearnow_customer, version1.0.0/code1, debuggable. Initial foreground was launcher: no input sent; owner manually opened MYOON. Foreground reverified; unlocked and no active call reported. No emulator used, no blind taps, app data clears, uninstall, sign-out or account switch. No personal screens/content were captured.

Hosted dev target `lwjkngivfhgkliqiucwv` verified active healthy;009 checksum matches BEC0179C5DD391815C51BB0B0E4ADBB48E30496336BED0E6721C51BFA07D7DE4. Address count0; existing customer Cart count1, Cart-line/profile/product fingerprints unchanged. No hosted writes or migrations in this phone task.

Genuine current phone authentication and address_list remain unverified. A read-only flutter attach could not discover the app VMservice, and the attach attempt was stopped without terminating MYOON. Do not infer authentication from Home visibility or previous reports; no token was extracted.

## Prepared diagnostic update, not installed

Source lib/main_address_acceptance_readonly.dart; target APK artifacts/address_backend/phone_acceptance/myoon-address-readonly-dev.apk. It initializes the same Supabase SDK/storage as the app, verifies getUser, calls address_list and an owner-column-only SELECT, and prints only count/boolean metadata. It never starts shopping providers, preventing startup Cart merge/retry side effects. It contains no address create/edit/delete operations and never reads/exports credentials or full address fields for logs. No frozen screen source is changed; a separate neutral diagnostic target is temporary.

Build uses approved dev configuration and existing Home/Search/Product/Cart flags true, but explicitly MYOON_ADDRESS_BACKEND=false and MYOON_PHONE_ADDRESS_READONLY=true. No launch/environment files changed. Installed package signerSHA256 e9c95a44b2902329f32af6b8b6393e8062a31fcacd564b2d21af5f4e15d0c61b; the diagnostic must match before any update. Package/code are the same; proposed adb install -r preserves app data. Signature/version failure means STOP, never uninstall.

OWNER APPROVAL NEEDED: original instructions require genuine read-only verification before the enabled install. Since current installation cannot expose a diagnostic, the in-place GATE-OFF diagnostic update is an explicit sequencing exception requiring owner approval. It has not been installed. If session is expired, stop the test and prepare the normal gated-off Login build for manual sign-in, never request credentials.

## Proposed ONE fixture, creation requires approval

Recipient marker: MYOON ADDRESS TEST 20261107
Line1: TEST ONLY — 1 Example Lane
Line2: TEST ONLY — initial fixture
City: Chennai; State: Tamil Nadu; PIN600001; labelHome.
Mobile: format-only placeholder consisting of ten repeated9 digits, not a supplied customer number; never used for SMS/calls or printed as a full phone number in logs/screenshots.
Edit only line2 to TEST ONLY — edited fixture.

No fixture exists yet. After approval and successful genuine read-only check, proceed with the originally authorized normal development address-enabled build (same signing, in-place, existing login), create this fixture through the UI, record its exact UUID and authenticated owner privately, verify save/fresh read/restart/edit/Checkout/Home Delivery only/disabled Place Order, wait for all retries/requests, verify owner+marker+UUID, then delete only it with confirmation and re-read absence. Preserve other addresses/defaults and the existing Cart; never bulk-delete.

## Executed checks and limits

Initial analyzer clean; final diagnostic analyzer/build results are in artifacts/address_backend/phone_acceptance. Relevant Address+Checkout+Cart146 tests passed (no full suite rerun). Genuine authenticated integration is pending; no passing claim. Previous hosted anonymous HTTP evidence remains historical, not a new phone test.

Two-account isolation remains pending separate explicit authorization. Hosted genuine-overlap concurrency remains pending connector capability; neither blocks basic single-account acceptance after approval. Delayed-create-after-delete replay remains a production blocker, not fixed. No Orders, payment, quotes or pickup. No commit/push.

