# MYOON Address Stage1 — Final Acceptance Handoff

7 November2026. Safety verification complete; remaining genuine-session acceptance BLOCKED on manual sign-in and authorization of test identities. No migration or customer-data mutation performed in this acceptance task.

## Fresh safety check

Confirmed active healthy wearnow-customer-dev, project `lwjkngivfhgkliqiucwv`. Hosted migration20261107135333_customer_addresses and local file both retain SHA256 BEC0179C5DD391815C51BB0B0E4ADBB48E30496336BED0E6721C51BFA07D7DE4. Development config matches the development URL/reference; MYOON_ADDRESS_BACKEND absent/false and defaults false in code. No production connection was used.

Customer_addresses remains empty. Existing customer_carts count1; that record is customer data and must not be used for test cleanup. Profile/product/offer/Cart-line fingerprints match the deployment baseline. Only aggregate counts/hashes were retrieved; no customer address, phone or tokens were read/logged. No physical-phone interaction, install, sign-out, code edit, migration, commit or push.

## Genuine JWT and isolation results

Not run: signed-in PostgREST list/create/fresh read/edit/default/delete, cross-user denial, invalid authenticated input and session-change privacy. The connector supplies administrative SQL, not a genuine customer session; database users must not be assumed to be authorized test identities. No device token extraction, account creation, password/OTP/token request or role-simulation substitution.

Prior hosted28 SQL-role assertions,8 default-transition assertions and3 anonymous HTTP checks remain historical evidence, not new genuine-session acceptance. Prior local933 Flutter/237 SQL and Pixel8 preview also remain local/preview evidence.

## Concurrency

Not verified on hosted. Available connector offers execute_sql but no controllable persistent independent sessions; previous parallel dispatch did not demonstrate overlap. No new service, credentials, extension or account will be introduced to force it. When independent authorized PostgreSQL sessions become available, use isolated synthetic IDs and demonstrate transaction1 holding the profile lock while transaction2 appears waiting in pg_stat_activity/pg_locks; then exercise simultaneous first saves, default/default and delete/default, uniqueness and isolation. Prefer rolled-back transactions. Do not call a serial connector run a race pass.

## Manual sign-in handoff

1. Confirm that two EXISTING development accounts are owned by you or explicitly authorized for testing. Do not send credentials or tokens; the second existing database identity is not automatically authorized.
2. Use the Pixel8 emulator for primary test-account sign-in, keeping the vivo untouched. It must run the configured development MYOON build. If it currently shows only debug preview access, tell the engineer so a configured development sign-in build can be prepared first, with the address gate still false and without clearing data.
3. On that development build, use the normal real Sign In flow yourself. Do not use Debug Explore Home as proof of authentication. Tell the engineer only that the primary account is signed in.
4. Use a SEPARATE emulator/AVD installation for the second authorized account, or another already-authorized isolated test installation. Never switch the owner's phone to the second account. Sign in manually there and confirm completion without sharing secrets.
5. A scoped test harness can then issue PostgREST through each app's existing authenticated client in memory, while the address UI gate remains off. It must log only counts/statuses/test UUIDs, never credentials or address payloads. Account-switch privacy can be exercised on the isolated test installation with manual sign-out/sign-in; never on the owner's phone without explicit authorization.

No sign-in build was installed or launched during this task; this is a handoff, not a claim that an emulator is currently ready for real sign-in.

## Cleanup protocol

No new synthetic records were created, so no cleanup required now. Future persistent fixtures must have independently recorded generated UUIDs and authenticated owner UUID, with synthetic values visibly marked TEST. Before cleanup wait for every save/retry request to finish, reconcile any ambiguous save, reload the exact IDs and confirm their expected owner and synthetic marker. Delete only those exact IDs through the owning session; never bulk-delete by owner/table, never touch the existing Cart or unrelated addresses. Confirm final absence by fresh request. Roll back SQL-only tests where feasible.

## Proposed vivo V2117 acceptance (NOT authorized for execution yet)

After genuine JWT/isolation and hosted-concurrency evidence pass and owner approves activation:
1. Verify adb devices -l selects the vivo V2117 serial; owner unlocks it. Verify MYOON foreground before any UI input; stop on calls/sensitive/unrelated apps.
2. Build only for approved dev with existing auth/Home/Search/Cart/Product settings plus MYOON_ADDRESS_BACKEND=true. Verify projectref and package/signing compatibility. Install in place with adb install -r; never uninstall or clear app data. If signing/version prevents a preserving update, stop.
3. Launch and verify the existing authenticated session remains. Do not automatically sign out or switch account.
4. Create a clearly synthetic Home address, record only its ID/owner and success status; confirm first/default and Home Delivery only. Do not modify any existing address.
5. Refresh via a fresh authenticated request; background/reopen, then restart the app without clearing data. Verify the same saved record persists.
6. Edit only that fixture, check default/selection behavior and failure feedback. Keep real Place Order disabled throughout; do not infer serviceability/fees/taxes/payment eligibility from a valid PIN.
7. After all requests/retries settle, confirm exact ID/owner and delete only the synthetic fixture through confirmation. Verify absence by fresh request. Preserve all other addresses, Cart and login.
8. Use the separate emulator for second-account/isolation/switch tests; leave the owner's session untouched.

## Recommendation and remaining limitations

Keep MYOON_ADDRESS_BACKEND disabled on the physical phone. Genuine JWT/PostgREST acceptance, authorized second-account isolation and demonstrated hosted session overlap are pending. Migration deployment itself remains successful.

REQUIRED BEFORE PRODUCTION: prevent delayed create retries from unexpectedly recreating deleted addresses; exact-once creation across deletion/process restart is NOT provided. No architecture fix is included in this handoff.

