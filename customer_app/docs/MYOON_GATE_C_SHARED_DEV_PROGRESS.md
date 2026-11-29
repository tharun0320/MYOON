# Gate C shared development acceptance — current progress

9 November 2026. Owner supersedes the separate-project proposal: both existing
Auth accounts are owner-controlled development identities. Scoped synthetic
testing in `wearnow-customer-dev` is authorized. No new Supabase project was
created; do not pursue the cancelled project/OAuth setup.

Primary account ends `9e58a2d5`: Google identity, 1 existing Cart and 1 item.
Second account has email and Google identities, no Cart. Both authentication
methods were inspected as metadata only; this is not genuine session acceptance.

## Prepared work

- `supabase/fixtures/checkout_gate_c_hosted_catalog.sql`: eight new labelled
  synthetic catalog/configuration inserts only; **not executed**. It uses the
  otherwise-unused arithmetic HSN namespace and changes no existing user data,
  migrations or policies. New synthetic store/product would be discoverable in
  this owner-only development environment under unchanged RLS.
- `integration_test/myoon_gate_c_session_test.dart`: bounded startup and genuine
  SDK getUser session check; no writes; never logs credentials or full user IDs.
- `integration_test/myoon_gate_c_hosted_test.dart`: gated primary/secondary SDK
  PostgREST acceptance, fixture-only address/Cart mutations and original Cart/item
  comparison. **Not executed.** Does not sign out or switch accounts automatically.
- `test_driver/gate_c_driver.dart`: existing integration-driver mechanism.

Focused Flutter analysis of these three Dart files passed with no issues.
Read-only session diagnostic ran on Pixel 8: no saved session; reports
MANUAL_GOOGLE_SIGN_IN_REQUIRED. The harness completing successfully does not
constitute authenticated acceptance. Owner then requested physical phone only.
A debug arm64 read-only diagnostic APK built successfully. It has **not** been
installed on the physical phone. Verify package/signature compatibility before
any same-package update; never uninstall or clear data.

## Physical connection blocker

The vivo briefly appeared with launcher foreground, then disconnected. A later
ADB server refresh exposed it as unauthorized. Owner accepted the USB prompt,
but it again disappeared from ADB. Windows still reports the ADB interface OK.
Two explicit server refreshes and a bounded six-sample reconnect check failed
to obtain a stable authorized device. Only emulator remains visible.

No phone taps, typing, swipes, account switch, sign-out, installation, app-data
clear or checkout request occurred. Require stable `device` state, unlocked phone,
MYOON foreground and no active call before continuing. Owner must reconnect via
a reliable data USB connection and accept debugging authorization if prompted.

## Preservation and next step

Read-only before/after canonical fingerprints confirm all existing Cart rows,
Cart lines, addresses and migration history unchanged. Fixture store count **0**,
quote count **0**. No hosted fixture inserts, quote mutations, cleanup, migration,
OAuth change, Git stage/commit/push or retained Docker-container action.

Next: verify authorized phone and exact app/signature, install the read-only
diagnostic in place, validate the current real primary session; ask for private
Google Sign-In only if required. Only then seed the authorized scoped catalog
and execute the primary PostgREST tests. Secondary-account interaction still
requires a deliberate manual sign-in step; no automatic sign-out. Preserve the
original Cart/item and request approval before destructive cleanup.
