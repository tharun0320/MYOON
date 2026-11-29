# Google Sign-In development milestone — 31 October 2026

Status: local browser OAuth improvements implemented; owner approved development
configuration and automatic verified same-email linking on 31 October 2026.
Remote configuration and real Google verification are blocked by tool access.
Email completion is owner-reported, with Claude's live-device evidence in
[handoff](AI_HANDOFF.md). Email flows were not repeated with real credentials here.

## Inspected configuration

- Project: wearnow-customer-dev, `lwjkngivfhgkliqiucwv`.
- Read-only `/auth/v1/settings` returned Google **false**, email **true**.
  Local `SUPABASE_GOOGLE_LINKING_REVIEWED` is **false**. Neither was changed.
- The connector's read-only SQL call returned "tool not available"; hosted
  profiles/triggers/RLS could not be independently rechecked this turn.
- Existing supabase_flutter 2.18.3, SDK PKCE persistence, app_links callback,
  repository, Riverpod session and GoRouter guards retained. No new dependency.
- Android namespace/application ID: `com.wearnow.wearnow_customer`.
- Android callback: `com.wearnow.customer.dev://auth/callback`; installed app
  resolves it to MainActivity (singleTop, exported, BROWSABLE). Flutter's own
  deep-link handler is disabled so the SDK handles auth callbacks.
- Pixel 8 emulator has Google Play Services installed. This alone does not prove
  Google account availability or successful provider authentication.
- Debug SHA-1: `8A:AA:E9:24:F1:E8:20:97:82:FC:B7:E4:9E:5C:11:7C:6D:38:A8:B0`.
- Debug SHA-256: `E9:C9:5A:44:B2:90:23:29:F3:2A:F6:B8:B6:39:3E:80:62:A3:1F:CA:CD:56:4B:2D:21:AF:5F:4E:15:D0:C6:1B`.
- Release currently uses debug signing. No production signing certificate is
  configured/claimed. No keystore or signing settings changed.

## Configuration proposal for owner review

Chosen flow: external system browser -> Google -> hosted Supabase Auth callback
-> Android app callback -> SDK PKCE exchange/session. This is the existing
`signInWithOAuth` integration, not native `google_sign_in` or Firebase.

1. In Google Cloud / Google Auth Platform select the dedicated WearNow development
   project. Review Branding (WearNow name, owner-selected support/developer email,
   legitimate app/domain/privacy details). Do not invent these values.
2. Under Audience select External for consumer Google accounts; while in Testing,
   add only owner-authorized test Google accounts. Internal restricts users to the
   selected Workspace organization. Review publishing/verification before release.
3. Limit Data Access to basic identity: `openid`, email and profile. No Google API
   access, offline refresh access or paid services are requested by the app.
4. Create/review a **Web application** OAuth client dedicated to development.
   Authorized redirect URI must be exactly:
   `https://lwjkngivfhgkliqiucwv.supabase.co/auth/v1/callback`.
   Android custom schemes do not belong in Google's Web redirect list. This
   mobile browser flow needs no JavaScript origin; add only actual web origins
   if a web client is separately authorized later.
5. After explicit approval, enter Web client ID and secret in Supabase Dashboard
   -> Authentication -> Sign In / Providers -> Google, then enable Google. Keep
   nonce checks and email verification protections enabled. No secret goes in
   Flutter, dart-defines, source control, handoff, screenshots or terminal logs.
6. Review Supabase URL Configuration. The app return allowlist must contain
   exactly `com.wearnow.customer.dev://auth/callback`; verify Site URL as well.
   Preserve the working Email settings. Do not add broad callback wildcards.
7. After provider/linking review and approval, launch the dev build using the
   private config plus `--dart-define=SUPABASE_GOOGLE_LINKING_REVIEWED=true`.
   Leave the checked-in example and private file unchanged until that review.
8. Android OAuth client ID/package/SHA registration is **not required for this
   selected browser flow**. Native sign-in would need a separate compatible
   SDK/Android-client review and server client ID. Do not mix those instructions
   into this implementation. Release needs a separate production project/client,
   owned signing keys and production callback review.

## Local behavior and limits

Existing Google button and linking consent dialog preserved. Google launches in
the external browser with `prompt=select_account`. Browser launch alone is not
login success. The request waits for an SDK signedIn session containing a Google
identity; duplicate requests and attempts while signed in are rejected. Existing
SDK persistence, logout, root-container identity reset and GoRouter Home redirect
remain the session mechanism. No second controller or client-side account merge.

Failures are mapped to fixed safe messages. Provider `access_denied` is treated
as cancellation. Browser closure/back without a callback is not directly reported
by url_launcher; a three-minute timeout clears loading with incomplete-flow
feedback. Immediate browser-close cancellation remains a limitation requiring a
separate platform approach if the owner requires it. Late valid SDK callbacks can
still restore a session; a timeout does not revoke the provider authorization.

The app still projects account details from AuthUser metadata; it does not yet
retrieve `public.profiles` into a profile repository. No profile retrieval or
hosted profile-count claim is made by these changes.

## Profiles and linking review

The existing migration creates profiles on auth.users INSERT with the auth UUID
as primary key. A linked identity for the same auth UUID should reuse that row;
an ordinary repeated login should not insert a new auth user. This is source-based
expectation, **not real Google/profile evidence**. Google may supply name under
`full_name`/`name`, while the current trigger consumes `display_name`; a NULL name
is allowed. No schema/trigger changes authorized or made.

Supabase documents automatic same-email identity linking and removal of unconfirmed
identities to prevent pre-account takeover. The app delegates linking entirely to
Supabase, never merges by client email/metadata, never calls manual linkIdentity,
and requires sign-out before starting another Google request. Review this automatic
linking behavior before enabling: a verified Google identity matching the confirmed
email/password account is intended to share one auth UUID/profile. Do not delete
users or unlink identities to test it without approval.

After approval, verify a new owner-authorized Google identity, returning identity,
account chooser, consent rejection/browser back, offline mode, configuration error,
restart, logout/relogin, and original email/password login. For each real customer,
compare the authenticated UUID to exactly one existing profile through that user's
Data API session; check cross-customer denial using a second authorized account.
Confirm same-email verified linking preserves UUID and password access, and inspect
identity verification server-side without storing tokens or personal data in reports.

## Evidence

Execution results are recorded in the current [handoff](ai/HANDOFF.md).
Artifacts: `artifacts/google_auth_20261031/`. Initial focused test attempt stalled
on Flutter's upstream version fetch; rerun uses `--no-version-check`. Initial
analyzer findings were style notices and were corrected. One initial test used
SDK recoverSession (initialSession event), which does not model OAuth signedIn;
corrected test uses a mocked ID-token HTTP response to emit signedIn.

## Official sources reviewed

- [Supabase Google setup](https://supabase.com/docs/guides/auth/social-sign-in/auth-google)
- [Flutter browser OAuth](https://supabase.com/docs/reference/dart/auth-signinwithoauth)
- [Identity linking](https://supabase.com/docs/guides/auth/auth-identity-linking)
- [Mobile deep links](https://supabase.com/docs/guides/auth/native-mobile-deep-linking)
- [Google server OAuth credentials/redirects](https://developers.google.com/identity/protocols/oauth2/web-server)
- [Supabase changelog](https://supabase.com/changelog)

No remote settings, database schemas, identities or user data changed. No Phone,
Home backend, Firebase or production deployment work.

## Approved configuration continuation — 31 October 2026

Owner explicitly approved the development Web OAuth client, testing-mode consent
screen, client credentials in Supabase, provider enablement and documented automatic
verified same-email linking. Do not request this approval again. Before enabling,
owner requires confirming the exact callback in Supabase Dashboard and verifying
the Google Cloud project/client belongs to the WearNow development environment.

Access attempts: computer-use native helper failed with "native pipe is unavailable"
(OS error 2), including one retry and retry after resetting/reinitializing its
JavaScript kernel. Supabase get_project connector returned "tool not available".
No callable browser connector or gcloud CLI is available. Do not bypass this by
reading browser credential stores or copying tokens into scripts.

Read-only public settings recheck: expected development ref matches; Google false,
email true, local Google gate false. The hosted Dashboard callback and Google
Cloud consent/client configuration remain unverified. Both gates stay unchanged
until the required configuration checks can actually be made. This is an access
blocker, not missing owner approval. No real OAuth test was attempted.

Fresh Flutter analysis passed; full test result is recorded in the latest handoff.
Artifacts: `artifacts/google_auth_approved_20261031/`. Resume with Dashboard/Cloud
access, verify prerequisites, apply only approved development settings, then run
the real provider/profile/session/linking/isolation matrix. Do not mark complete.

## Claude continuation — 31 October 2026
Read-only recheck with the working Supabase connector: project reachable; one user
(email identity, confirmed, one profile, 0 sessions); public settings Google false,
email true; `/authorize?provider=google` returns 400 until enabled. Nothing changed.
Agents will not create the OAuth client or enter its secret: the secret must not
pass through agent tools, chat or logs. Owner performs Google Cloud and Supabase
steps; the agent then verifies from public endpoints (settings Google true;
`/authorize` redirect shows client_id and the exact redirect_uri), sets the private
local gate true, and runs the real matrix with owner-signed-in test accounts.

## Brave resume — 31 October 2026 (Codex)

Owner requested Brave; reports "plugin is not found" in setup. Bundled read-only
diagnostics detect Brave and pass its shared native-host manifest/registry checks.
No callable browser-control runtime is exposed in this chat, so connection remains
unverified. Supabase get_project and plugin discovery return tool unavailable.
Fresh public Auth settings: Google false, email true; private local gate false.
No configuration, credentials, accounts, application code or schema changed.
Existing work checkpointed at `backups/google_brave_resume_20261031_114405`.

[Official browser recovery](https://learn.chatgpt.com/docs/chrome-extension)
recommends updating the desktop app, restarting browser/app, confirming Manage in
Computer Use, trying a new chat with Brave selected and reinstalling through
Settings if needed. Real Google testing remains unexecuted. Existing approvals
and owner-only secret handling stand; see the latest [handoff](ai/HANDOFF.md).

Fresh Brave recheck in a new chat on 31 October reproduced the missing callable
browser controls and unavailable Supabase/plugin discovery. Public settings still
show Google false/email true; local gate false. No real OAuth testing or app,
private configuration, remote setting or account changes. Existing work checkpoint:
`backups/google_brave_recheck_1793429238`. Existing approvals remain sufficient;
restoring browser access is the prerequisite. See the latest handoff for validation.
