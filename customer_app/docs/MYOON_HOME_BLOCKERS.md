# Myoon — remaining Home blockers, 4 November 2026

Continuation of [Home sign-off](MYOON_HOME_SIGNOFF.md). The completed 699 Flutter
tests, clean analyzer and 32 catalog SQL tests have not been repeated in this
continuation. No application UI/auth code was changed.

## Initial signed-in acceptance attempt (superseded by phone evidence below)

Pending human sign-in on the existing Pixel 8. No app data has been cleared and
no credential files have been read. The owner asked whether the agent could log
in; the Windows computer-use workflow requires the human to complete authentication.
The emulator was observed on Create an account, so the owner was directed to the
existing Log in entry. No account creation or authentication form was submitted
by the agent. No authenticated acceptance pass is claimed.

## Store-hours proposal review

Reviewed unchanged files:

- [003_store_hours_exception_fix.sql](../supabase/proposals/003_store_hours_exception_fix.sql)
- [home_hours_exceptions_local_only.sql](../supabase/tests/home_hours_exceptions_local_only.sql)

Proposal SHA-256:
`498F20AD201DC15471C738956477BEC3A02BE2DFE87ABA2719FE396F95AC82F5`.

**Ready for specific owner approval; NOT applied hosted.** Fresh read-only
migration history still contains only `create_profiles` and `home_catalog`.
Hosted helper inspection confirms the unchanged old body, text return type,
stable volatility, SECURITY INVOKER, empty search path, PUBLIC execute revoked,
and anon/authenticated execute granted.

The proposal retains the function name, input/output types, default timestamp,
volatility and security settings. It uses CREATE OR REPLACE without DROP, changes
no table/policy/grant/data and preserves dependent RPC identity. PostgreSQL
documents that replacement preserves ownership and permissions:
[CREATE FUNCTION](https://www.postgresql.org/docs/17/sql-createfunction.html).
The same properties were independently compared before/after locally, including
replacement twice. Transaction rollback restored the prior local function.

Date policy retained from the proposal: an explicit exception overrides the
whole local date. A closed date suppresses both its own weekly opening and the
previous overnight tail. A special overnight opens that evening, and its next-day
tail replaces the previous weekly schedule unless today's explicit exception
overrides it. Missing weekly hours stay unknown outside a known exception span.

## Fresh focused verification

**26/26 passed locally**, separate from the prior 40-test report:

- **18 migration-safety/targeted checks** in the new
  [local safety script](../supabase/tests/home_hours_migration_safety_local_only.sql):
  preserved OID/owner/ACL/signature/default/volatility/security/config, all public
  table/column ACLs and RLS flags/policies unchanged, no schedule/store mutations,
  PUBLIC execute still revoked, weekly overnight evening/tail/end boundary,
  Sunday→Monday wrap, UTC→IST, both occurrences of 01:30 across a New York DST
  fallback, holiday suppression and invoker/RLS behavior for anon/authenticated.
- **8 existing focused exception regressions** rerun against the unchanged
  proposed function: closed/shortened/daytime previous exceptions, special
  overnight evening/tail, no premature opening, special-only tail and current
  holiday overriding the previous special tail.

All schema/fixture writes above were confined to a new disposable PostgreSQL
17.11 container, network disabled with no published ports. No hosted mutations.
Evidence: `artifacts/home_blockers_20261104/migration_safety.log` and
`exception_regressions.log`. No full Flutter/catalog rerun was needed for this
proposal-only review.

## Approval and application boundary

Owner must approve the exact proposal above specifically for
`wearnow-customer-dev` (project ref `lwjkngivfhgkliqiucwv`). Approval has been
requested and is not inferred from the request to review it or the earlier Home
catalog migration approval. No other project will be touched.

After approval: recheck project/migration state and current helper, apply this
function-only change with the approved Supabase migration tool, mirror the actual
returned migration version locally, then rerun SQL regression/safety checks,
read-only hosted checks and relevant Home tests. Preserve the original catalog
migration, seed and policies. No production changes or reset/reseed.

## Current recommendation

Final Home development approval remains pending approval/application and hosted
re-verification of the hours correction. Signed-in acceptance, real SDK refresh,
logout and fresh human login have now passed on the phone; see the resumed check
below. Natural expiry timing was not waited out. All catalog content remains demo
data; production readiness is not claimed. No Search development.

## Independent recheck — Claude, 4 November 2026 (evening)
Proposal unchanged (sha256 498f20ad…82f5). Hand review: same signature, return
type, default, STABLE, SECURITY INVOKER, empty search_path; CREATE OR REPLACE
only, no DROP, tables, policies, grants or data. Logic traced for weekly
overnight, holiday, special overnight evening/tail, previous-day exception
replacing the weekly tail, and time-zone conversion. Policy note: any exception
on today's date (including daytime special hours) also ends last night's weekly
overnight tail — consistent with the documented whole-date rule and with the
currently applied function, so not a regression; owner may confirm the policy.

Fresh disposable Postgres 17.11 container, `--network none`, removed after:
catalog suite 32/32 on the applied migration; migration-safety 18/18; exceptions
suite FAILS on the current function (bug confirmed) and passes 8/8 after 003;
catalog suite 32/32 again after 003. Log:
`artifacts/myoon_home_blockers/local_verify.log`. Not applied hosted.

## Signed-in acceptance — phone
Owner asked to use the physical phone (vivo V2117). Fresh debug build with the
approved dev config and `MYOON_HOME_BACKEND=true` installed with `adb install -r`
(app was not previously installed; no data cleared). The owner signed in
themselves with Google; no credentials were entered or read by the agent.
Evidence: dev edge logs (paths/status only) and in-app screenshots in
`docs/screenshots/myoon_home_signed_in/`.

| Check | Result |
|---|---|
| Config | Build used the approved dev config + `MYOON_HOME_BACKEND=true`; dev project only |
| Login → Home | `POST /auth/v1/token?grant_type=pkce` 200 at 14:22:19Z, then `POST /rest/v1/rpc/get_home` 200 at 14:22:21Z from the app (`Dart/3.13`). Home shows database order (Amethyst first), DEMO badges, "No reviews yet" (`01_after_signin`) |
| Tabs | Categories, Account, Home switch and return (`02`–`04`) |
| Store Details → back | Store card opened Amethyst Design House (live demo row, "Open now", 2 products); Android back returned to Home (`07`, `08`) |
| Background → resume | HOME key, relaunch: signed-in Home restored, no Login (`09`) |
| Cold restart | App process ended, relaunched: still signed in (`06_cold_restart`) |
| Idle | Earlier short window reported no calls; resumed logs show the existing ~60-second store-status refresh. This is the Home controller's status timer, not a separate test monitor. |
| Token refresh | Passed in the resumed phone check below: real in-app SDK refresh, new token, same identity, authenticated Home HTTP 200. Natural expiry was not waited out. |
| Logout | Passed through Account's actual Log Out control; session removed, protected routes denied, Login survives cold restart; fresh owner login also passed. |

Observations (not fixed; out of this task's scope):
- Store Details, Product Details and Search use `homeRepositoryProvider`, so with
  the backend enabled they read the live `get_home` payload (not preview
  fixtures as the end-to-end report says). Each screen load issues its own
  `get_home`; ~12 calls during a short navigation burst. Acceptable for demo
  volume; a shared cache or dedicated store/product RPCs belong to their phase.
- `PreviewStoreRepository` throws outside debug builds, so a release build with
  the live backend could not open Store Details. Tested build was debug.
- Back on the Home tab root exits the app (known, unchanged).
- The 60 s open-status refresh re-fetches the whole Home payload (one RPC per
  minute per open client). Fine for development; a status-only call or a
  next-transition time would be cheaper at scale.

## Resumed phone verification — Codex, 4 November 2026

Owner explicitly resumed the interrupted expiry check and requested the physical
phone. Device used: **vivo V2117**, not Pixel 8. No app installation, data clearing,
Google-account removal, auth source change, palette/layout change or Supabase Auth
configuration change occurred. The existing 699-test full suite and prior 123-test
focused run were preserved; neither was rerun wholesale.

### Session refresh evidence

At resumption, the phone's saved session belonged to the approved development
project. Its access token was issued at 14:22:20Z and expired at 15:22:20Z, so it
had **not** naturally expired. No completed refresh evidence was present in the
interrupted `refresh_window.log`; no matching timer/test process remained active.
Both phone and emulator were connected; only the phone was used.

Attached a bounded Flutter inspector to the existing debug process without hot
reload/restart or source changes. Runtime evaluation confirmed
`HomeBackendConfig.enabled == true`, the approved development project ref and a
valid SDK session. Invoked the running app's public
`Supabase.instance.client.auth.refreshSession()` once, with a 15-second timeout.
This used the real session and Supabase server; no session was fabricated, token
expiry edited, stored session injected or credentials entered. Only boolean
comparisons and issue/expiry timestamps were recorded, never token values,
refresh credentials, user IDs, profile details or IP addresses.

- Token endpoint HTTP **200**, 14:45:09Z.
- SDK refresh future completed **true**; access token changed, same user retained.
- New access token issued **14:45:10Z**, expires **15:45:10Z**; SDK session valid.
- Home remained at `/home`. A bounded call through the app's same Supabase client
  returned **3 banners / 7 categories / 4 stores / 6 products**.
- Hosted logs show `get_home` HTTP **200**, role **authenticated**, with the new
  token's issue timestamp (including 14:47:07Z). No login loop or unexpected
  logout occurred before the deliberate logout.

**Scope:** real explicit SDK token refresh passed. Natural-expiry timing and an
invalid/revoked refresh-token failure were not exercised. The owner requested
avoiding another unnecessary full expiry wait; no expiry timer, phone clock change
or indefinite monitoring was started. This is not a claim that a token was already
expired when refreshed. Reference: [Supabase Dart refreshSession](https://supabase.com/docs/reference/dart/auth-refreshsession).

### Actual logout and fresh login

After saving the refresh evidence, opened Account, scrolled to the existing
**Log Out** button and tapped it. Hosted logout returned HTTP **204** at
14:48:38Z. The SDK session and persisted auth session were absent, and Login was
visible. The running app's normal router redirected Home, Account, Orders, Cart,
Notifications, Product Details and Store Details to `/login`. Each observation
waited for route redirection to settle; an earlier immediate URI read briefly
showed the requested Account URI before the asynchronous redirect completed.
No guard was disabled and no private screen was observed after settlement.

Detached the inspector successfully, closed the app process and reopened it.
Login remained visible and no saved auth session existed. No app data was cleared.
The owner then manually signed in again: the new session is valid, belongs to the
same account and approved project, and Home is visible. Hosted logs show token
HTTP **200** at **14:51:11Z**, followed by authenticated `get_home` HTTP **200** at
**14:51:13Z**. The phone is left signed in. Authentication dialogs were completed
by the owner; agents did not enter/read account credentials or remove Google accounts.

Safe evidence: `artifacts/home_resume_20261104/session_refresh.json`, `logout.json`,
`fresh_login.json`, and `hosted_checkpoint_summary.json`. Temporary UI hierarchy
files were read in memory and removed immediately because Account can contain
personal information; no Account text dump or new personal screenshot was saved.
All earlier screenshots/logs remain intact. The debug inspector and this task's
ADB forwarding were detached/removed after use; no background monitor remains.

### Migration review and rollback plan

The exact proposal and hash above are unchanged. Fresh hosted read-only inspection
still shows only `create_profiles` and `home_catalog`; the old helper remains
applied. SECURITY INVOKER, empty search path, PUBLIC execution revoked and
anon/authenticated execution granted are intact.

**Change:** replace only `public.store_open_state(text,timestamptz)` using
CREATE OR REPLACE. Weekly overnight hours remain supported; today's explicit
holiday/special hours override the whole local date; yesterday's exception replaces
yesterday's weekly overnight tail. Timezone conversion uses the store's local
date/time, including DST. Existing tests cover weekly end boundaries, Sunday wrap,
IST/UTC, DST repeated hours, holiday overrides, special overnight evening/tail,
previous-day exceptions and missing hours.

**Risks:** Open/Closed badges can change for affected dates. The whole-date rule
means any explicit exception today suppresses last night's tail, including a
daytime special schedule. Missing weekly hours remain unknown outside known special
spans. Function replacement takes a brief database function lock; no tables, RLS,
ACLs, records, signatures or Home RPC response shapes change. Existing invalid
timezone data handling is not broadened by this fix. No production resource is in
scope.

**Rollback:** before application, capture the hosted helper's exact
`pg_get_functiondef`, owner, ACL and security metadata. Apply the reviewed proposal
transactionally through the Supabase migration tool to `wearnow-customer-dev` only,
then mirror its returned migration version locally. On migration failure, the
transaction rolls back. If a later regression appears, apply a new compensating
migration containing that captured original CREATE OR REPLACE definition; preserve
grants/owner and rerun the Home/permissions checks. Do not edit migration history,
drop the helper, restore/reset the database, alter policies or reseed. Rollback
restores the known exception defect, which must remain documented.

The prior disposable SQL evidence was inspected: original catalog **32/32**,
migration-safety **18/18**, focused exceptions **8/8** after the proposal (the current
helper fails the expected regression), and catalog **32/32** after replacement.
The proposal/test files are unchanged, so these completed SQL runs were not repeated.
**No hosted migration was approved or applied in this continuation.** Awaiting
explicit owner approval of proposal 003 for the development project, then SQL,
hosted behavior/permission and relevant Home regression checks must be rerun.

### Fresh focused checks and status

`flutter test --no-pub` on the Home RPC repository, RPC recovery widgets/controller,
Supabase auth and Google OAuth suites: **29 passed, 0 failed**. Log:
`artifacts/home_resume_20261104/focused_home_auth.log`. No application code changed,
so Flutter analysis/full suite were not unnecessarily repeated. Documentation
validation is recorded in `artifacts/home_resume_20261104/docs_validation.log`.

| Item | Result |
|---|---|
| Signed-in live Home | Prior phone pass preserved; refreshed/fresh-login live RPC reverified |
| Session refresh | Passed, real explicit SDK refresh; natural expiry timing not waited out |
| Logout | Passed, including guards, cold restart and fresh human login |
| Store-hours correction | Prepared/reviewed; not approved/applied hosted |
| Flutter tests | Fresh 29/29; prior 123/123 and full 699 preserved |
| Database tests | Prior 32 catalog + 18 safety + 8 exception checks inspected; unchanged proposal; fresh hosted metadata read-only |
| Home development status | Blocked pending hours migration approval/application/re-verification |

Only documentation/evidence changed in this continuation. Stop at Home; no Search
development. All catalog records remain demo data, so production readiness is not
claimed. Edit ownership released after documentation validation.

