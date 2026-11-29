# Current handoff
Current continuation: fresh Brave recheck on 31 October still exposes no callable
browser controls; Supabase/plugin discovery return tool unavailable. Google and
local gate remain disabled. Existing development approvals stand. See the end.
Latest task: **31 October 2026 — Google Sign-In**, Codex. See the final section
and [configuration/verification report](../GOOGLE_SIGN_IN_VERIFICATION.md).
Older foundation setup boundaries below are historical; the dedicated dev project
and profiles application are recorded in the foundation report. The owner declared
Email Authentication complete at the start of the Google milestone.

28–29 October 2026 · Codex · NEW Supabase Auth foundation only.

## Setup / approval boundary
Connected inventory has no dedicated new-dev project visible; only the legacy
compatibility project. No legacy keys/schema/data read or reused. No remote
resources, hosted users, provider configuration or schema changed. Proposed
wearnow-customer-dev (Mumbai) requires owner organization/plan/cost approval.
SQL proposal needs review and separate approval before remote application.

## Local result
SDK initialization is explicitly configuration gated; blank example template
keeps preview adapter. Real Supabase repository implements existing auth methods.
Riverpod observes sessions; real-mode routing denies guest/debug bypass and
restricts recovery sessions. Root provider container resets on identity changes,
preventing cross-customer local cache reuse. Approved layouts preserved; only
action/session wiring, necessary truthful copy and Google linking consent added.
Google remains gated until provider/linking review. Password update requires SDK
recovery event, not an arbitrary reset code. Android SDK callback handling enabled.

Profiles are PROPOSED only: id FK auth.users, display name/timestamps, owner-only
RLS SELECT/UPDATE, display-name-only client updates and server creation trigger.
Local SQL tests are unexecuted because Docker daemon is unavailable. No real
registration/email/SMS/OAuth/profile/RLS verification is claimed.

See [foundation report](../SUPABASE_AUTH_FOUNDATION.md), blank config template and
supabase/proposals/001_profiles.sql. Previous [Tracking handoff](handoffs/2026-10-28-tracking.md).
Checkpoint backups/supabase_auth_before; current auth UI/Stylist edits discovered
from intervening work were preserved. Do not restore older auth UI from history.

## Verification
Eight new HTTP-mocked SDK/guard tests passed. Full suite: all 571 tests passed.
Actual hosted-provider tests and database RLS tests remain blocked/unexecuted.
Android unconfigured regression and final analyzer results are recorded below.

## Next action
Owner approves creation of a NEW dedicated development project and provider setup;
review/test the SQL proposal locally before requesting remote application. No
Home backend integration, old-project migration or another feature authorized.

## Executed local results
- Flutter analysis: no issues. Full unit/widget suite: all 571 tests passed,
  including eight new Supabase transport/guard tests. No live provider calls.
- Formatting check: 327 files, zero changes.
- AI documentation/skills validation passed (20 skills, local links).
- Android: WearNow_Pixel_8_API_36 / emulator-5554 unconfigured preview journey
  PASSED on 29 October (artifacts/supabase_android_unconfigured.log). Existing
  stale Back/Google finders now use tooltips/stable key. Earlier finder failures
  and a host ADB interruption were resolved; no assertions removed or UI redesign.
  Sixteen fresh screenshots are in artifacts/auth_migration/emulator. Email/OTP
  captures inspected; these prove preview UI/navigation only, not live providers.
- Normal lib/main.dart preview app relaunched successfully on emulator-5554
  after the journey (artifacts/supabase_preview_launch.log); no real defines used.
- Local Docker engine unavailable: proposed profile SQL and RLS tests not executed.
  No hosted registration/login, verification email, Google OAuth, SMS, real restart
  restoration, profile creation or cross-account database verification claimed.
- Library hash audit limits existing lib changes to main/bootstrap, routes and
  auth repository contract/controller/action/copy. Shopping backend untouched.

Read-only project cost estimate returned amount 0/monthly for the connected org.
No confirm_cost/create_project call was made. Next approval proposal is a NEW
wearnow-customer-dev project in Mumbai/ap-south-1, with plan/org/cost reconfirmed.
Schema approval remains separate after local SQL execution and review.

## 29 October 2026 — private GitHub repository

Owner explicitly authorized creation and upload of this project. Codex owns only
the repository publication and its documentation; app behavior is unchanged.
Destination: [wearnow-customer-app-v2](https://github.com/tharun0320/wearnow-customer-app-v2),
created private under tharun0320. The older WearNow-Customer-App repository was
left untouched. Local origin points to the new repository; master is retained.

Snapshot 74d668e preserves the current project and its six existing commits,
including previously uncommitted owner work. Before publication, high-confidence
credential patterns were checked across candidate files, the staged index and
all existing Git revisions. No matches were found; two generic password matches
were classified as synthetic tests. Private local configuration, build outputs,
logs, artifacts and backups are excluded. Standard environment/signing-material
ignore rules were added; no private environment file was read or modified. Local recovery
copies and a pre-publication Git bundle are in backups/github_private_repo_before.

Upload completed: remote master exactly matched local snapshot
74d668eeda66a97d26a1ec122734f962d516b8e3, and the GitHub API confirmed private
visibility. Large HTTPS transfers encountered connection resets; smaller
checkpoint/file batches completed with an exact project-tree comparison. The
temporary remote transfer branch was deleted after master verification. No force
push or rewrite of the original master history was needed. Local transfer helpers
and diagnostic logs remain in ignored artifacts.

Documentation validation passed: 20 skill mirrors, 40 frontmatters and 475 local
links. Flutter and Android checks were not rerun because
this task changes only Git configuration, ignore rules and project documentation.
The existing authentication verification above remains historical evidence.
Next feature/integration authorization remains the authentication approval above.

## Create New Password design + auth field focus fix (Claude, 30 October 2026)
Root cause: the `brandOutline` style added in the email polish set the base border colour to orange, so every field stayed orange whatever its focus. `auth_text_field.dart` and `password_field.dart` now share `authFieldDecoration()`, which uses Flutter's InputDecoration states only: enabledBorder neutral 1 dp, focusedBorder #FF6B4A 1.8 dp, errorBorder/focusedErrorBorder red, disabledBorder muted. Removed `brandOutline`, `isPhone`, focus listeners and the outer Container. Tapping outside clears focus (`onTapOutside`); the show/hide toggle sits in a TextFieldTapRegion so it keeps focus. Screens: Email Login, Create Account, Reset Password, Create New Password. Phone and OTP use their own widgets and were not changed by the field fix. `set_new_password_screen.dart` rebuilt to the owner reference; validation, recovery logic and success state unchanged; back arrow does the same as Back to login. `AuthFlowBackground` now sizes to screen height so an open keyboard cannot move shapes (shared with Phone/OTP/email; no change without a keyboard). No Supabase, repository, provider, router or database files changed. Tests: new `auth_field_focus_test.dart` (16); see lightweight handoff for totals. Pixel 8 emulator journey `integration_test/auth_focus_test.dart` + `test_driver/auth_focus_driver.dart`, captures in docs/screenshots/auth_focus (before-*, after-*), run unconfigured (preview). Not re-run against hosted Supabase. Backups: backups/auth_focus_before. Owner approved 30 October 2026.

## 31 October 2026 — Google Sign-In (Codex)

Scope: Google only, existing approved UI. Pre-existing Claude email focus/screen
edits and tests preserved. Checkpoint: `backups/google_auth_before` (auth repository,
controller and both handoffs); no automatic restore/commit/push.

Changed: SupabaseAuthRepository adds account chooser query, external browser launch,
duplicate-flight guard, Google-identity check on completion, testable launcher and
bounded timeout, safe typed Google errors. AuthController maps those errors through
existing state. New domain failure type, five mocked Google tests, existing gate
assertion updated, configured Android gate journey/driver, Google setup report,
feature status and both handoffs. No auth screen/layout changes in this delta.

Read-only public hosted Auth settings: Google disabled, email enabled. Private
development config points to the requested project; Google gate false. Config and
remote settings unchanged. SQL connector returned "tool not available"; cannot
independently verify hosted profiles/RLS or Google identities this turn. Cloud
consent screen/client credentials not accessible for inspection. Manual exact
configuration proposal and linking/security limits are in the Google report.

Executed: format check 334 files / zero changes; final analysis no issues; full
unit/widget suite **592 passed**, including five new mocked Google cases. Final
Google-only rerun **5 passed** after style cleanup. Initial stalled Flutter upstream
version fetch bypassed with supported `--no-version-check`; initial analyzer style
notices corrected. Test fixtures never call Google. Task-file high-confidence
credential scan: zero matches (not an exhaustive credential audit).
AI documentation validation passed: 20 matching skill mirrors, 40 frontmatters,
477 local links. `git diff --check` passed. Normal configured `lib/main.dart`
build reinstalled/launched after the integration test; Google remains gated off.

Android: emulator-5554 Pixel 8, Google Play Services present; installed callback
resolves to MainActivity. Configured disabled-gate journey result recorded below.
`flutter --no-version-check drive --driver=test_driver/google_auth_gate_driver.dart
--target=integration_test/google_auth_gate_test.dart
--dart-define-from-file=config/supabase.dev.local.json -d emulator-5554` **passed**:
existing consent-dialog Cancel returns to Login; Continue with local gate false
shows safe configuration feedback and stays on Login. Log:
`artifacts/google_auth_20261031/android_gate.log`. This is a real Android negative
path, with no Google provider authentication or consent-screen cancellation.
No real Google chooser, cancellation, successful account/session, restart, logout,
profile creation/retrieval/count, linking, cross-customer RLS or real email regression
is claimed. Existing profile trigger only uses display_name (Google name can be
NULL). Existing app account projection uses Auth metadata, not profiles retrieval.

Browser-close cancellation without a callback currently times out after three
minutes. Late valid callbacks may still authenticate; no revocation on timeout.
Do not describe this as immediate cancellation handling or fully verified Google.

Next: owner reviews/approves the Google Web client/consent settings, exact hosted
callback and Supabase provider enablement, and documented automatic verified
same-email identity linking. Keep gate false until review. Then execute all real
provider/profile/isolation/restart tests with authorized Google accounts. No schema
changes, Phone, Firebase or Home backend. Editing ownership released on completion.

## 31 October 2026 — approved Google configuration continuation

The owner explicitly approved the Google Web client, development consent screen,
credential configuration in Supabase, Google enablement and automatic verified
same-email linking. The previous approval-pending next action is superseded.
No further approval is needed for those exact development settings. First verify
the Dashboard callback and ownership/environment of the Cloud project/client.

Computer-use failed with unavailable native pipe (OS error 2); retry and full
JavaScript kernel reset/reinitialization did not recover it. Supabase get_project
connector returned "tool not available". No callable browser connector or gcloud
CLI available. Public Auth settings can be read: Google disabled, email enabled,
correct local project ref, local Google gate false. These settings do not expose
the Dashboard callback or confirm Google client ownership.

Configuration, credentials, accounts, schemas, RLS and application code unchanged
this continuation. Approval recorded in both handoffs, feature status and Google
report. Existing uncommitted work preserved; documentation checkpoint is
`backups/google_oauth_approval_before`. Do not enable the local gate before the
required hosted/Cloud checks. Do not mark this milestone complete.

Flutter analysis freshly passed; final full-suite result recorded below. No real
Google authentication, consent/account selection, cancellation, persistence,
logout, linking, UUID/profile preservation, duplicates, RLS isolation or real
Email Login regression tested this continuation. Earlier Pixel 8 negative-path
and mocked results remain historical. Artifacts:
`artifacts/google_auth_approved_20261031/`.

Next: restore computer-use/Dashboard and Supabase access, verify preconditions,
perform already-approved development configuration, run real test matrix. No
additional provider/schema/production authorization inferred. Ownership released.

Final continuation checks: `flutter --no-version-check analyze` passed with no
issues; `flutter --no-version-check test --no-pub --reporter expanded` passed all
**592 tests**. These are unit/widget/mocked checks, not live Google OAuth tests.
AI documentation validation passed (20 mirrors, 40 frontmatters, 477 local links).

## 31 October 2026 — Brave resume attempt (Codex)

Read AGENTS.md and this handoff first, inspected Git status and preserved existing
app/tests/docs, including Claude's continuation. Checkpoint:
`backups/google_brave_resume_20261031_114405` (four task documents, initial status,
hashes of pre-existing changed/untracked files).

This chat exposes no callable browser-control/JavaScript runtime tool despite
bundled plugin files being present. No Brave connection could be verified and no
other browser was substituted. Owner reports "plugin is not found" in setup.
Bundled read-only diagnostics (`installed-browsers.js --json` and
`check-native-host-manifest.js --json`) detect Brave and report its shared native
host manifest/registry correct. This does not prove extension communication.
Supabase get_project and plugin search both return tool unavailable in this chat.
Claude's reported connector access in another session does not establish access here.

Fresh read-only public Auth settings confirmed the expected development host,
Google disabled, email enabled and local Google gate false; no credentials printed.
No app, private configuration, provider, schema or account changes. No real OAuth,
callback, persistence, cancellation, linking, profiles, RLS or email regression
executed. No Flutter/Android rerun for this documentation-only continuation.

Official browser extension troubleshooting recommends updating the desktop app,
restarting Brave/app, checking Computer Use shows Manage, and retrying a fresh chat
with Brave selected; reinstall through Settings if still disconnected. Resume the
already-approved Google setup and real matrix after browser control is callable.
Retain Claude's recorded owner-only OAuth secret handling. Milestone incomplete;
edit ownership released.

Continuation validation: Test-AiSystem.ps1 passed (20 matching skills, 40
frontmatters, 478 local links); git diff --check passed. SHA-256 preservation
check confirms all checkpointed non-document files are unchanged.

## 31 October 2026 — fresh Brave connection recheck (Codex)

Read AGENTS.md and HANDOFF first; inspected existing Git delta, auth source and
tests. No browser-control/JavaScript tool is exposed in this chat; Brave connection
cannot be verified. Fresh Supabase get_project and plugin search calls both return
tool unavailable. Public Auth settings freshly confirm expected dev project,
Google false, email true; private local Google gate false. No real OAuth testing
could start. No app, private config, account or remote setting changed.
Checkpoint: `backups/google_brave_recheck_1793429238` (four task documents,
initial Git status, existing changed/untracked file hashes and safe public result).
Official recovery remains Settings > Computer Use > Brave showing Manage, then a
new chat selecting Brave from the @ menu. Existing configuration/linking approvals
and documented owner-only secret handling stand. Documentation-only continuation;
Flutter/Android checks not rerun. Test-AiSystem.ps1 passed (20 matching skills,
40 frontmatters, 478 local links); git diff --check passed. SHA-256 comparison
confirmed all checkpointed non-document files unchanged. Edit ownership released;
Google milestone remains incomplete.

## 31 October 2026 — Brave resume attempt (Claude)

Read AGENTS.md and this handoff first. Brave is running, but Claude in Chrome lists
no connected browsers and a fresh connection request found none; the Brave Default
profile has no folder for the extension ID checked and no Claude native-host registry
entry was found. Public Auth settings rechecked; see the milestone report. Brave is not
needed for the emulator OAuth tests, only for Dashboard/Cloud setup, and agents still
do not enter the Google client secret. No app, private config, account or remote
setting changed. No real OAuth test ran; no Flutter/Android rerun (documentation only).

## 31 October 2026 — Google configuration live; moving to phone (Claude)

Owner created a dedicated Google Cloud project `wearnow-customer-dev` (Testing,
External, one test user, no added scopes) with Web client; owner entered credentials
in Supabase. Public settings: google true; `/authorize` reaches Google with the exact
callback and client from that project, no secret. Private local gate now true.
Pixel 8 real results: Google page reached; back from it returned to Login with
"Google sign-in did not finish" and recovered; no user, identity or session created.
Still unrun: real sign-in, linking, session, logout, RLS, email regression. Site URL
still localhost (dashboard session expired). Second test Google account not supplied.
Owner redirected device testing to the physical phone; phone not yet attached.

## 1 November 2026 — Mobile OTP frontend and development simulation (Claude)

Existing phone/OTP screens and SupabaseAuthRepository phone calls were reused.
Added debug-only DevOtpSimulationRepository, enabled by
`--dart-define=WEARNOW_DEV_OTP_SIMULATION=true` when Supabase is unconfigured: no SMS,
no service call, no session. 123456 opens Home; 000000 expired; others incorrect.
Fixed duplicate error snackbar from covered Login and lost OTP focus after a failed
attempt. Added phone_provider_disabled message. Tooltip now "Change mobile number".
Executed: analyze clean; 600 tests passed before the final journey; emulator journey
passed (artifacts/otp_simulation/emulator_journey_final.log; 8 captures in
docs/screenshots/otp_simulation). Build launched on vivo V2117; owner phone walk not
reported. Release-build string check stopped by owner before completing: isolation is
source inspection only. Hosted phone provider remains off; no real SMS was tested.
Google: database shows existing user keeps UUID with email and google identities, one
profile; a second Google-only user has one profile. Logout, persistence, RLS and email
regression not independently rerun here. Site URL still localhost when last read.

## 2 November 2026 — GitHub upload snapshot (Codex)

Owner requested upload of the current customer_app to GitHub. Target is existing
origin `tharun0320/wearnow-customer-app-v2`, branch master. No force push or remote
configuration change is intended. Preserved and staged the existing authentication,
debug OTP simulation, shared errors/feedback, Home/Categories failure recovery,
tests, integration drivers and fixture screenshots. No application behavior was
changed for publication. Documentation checkpoint: `backups/github_upload_20261102`.

Executed independently: read-only Dart format check (355 files, no changes), Flutter
analysis (no issues), full unit/widget suite (650 passed). Local evidence is under
`artifacts/github_upload_20261102/`. Credential-pattern scan of eligible text files
found zero matches; ignored private configuration, signing files, artifacts, build
outputs and backups are excluded. Screenshot inputs inspected are preview fixtures.
Git fetch succeeded; connector repository lookup returned 404, so bulk publication
uses the existing Git remote. Android build and documentation checks are recorded
below before committing. No real OAuth, SMS, profile or RLS tests were run for this
upload; previous milestone limits remain. Release isolation and live authentication
completion are not established by these checks. Publication is a source snapshot.

Final pre-publication checks: debug Android APK build passed (no device journey),
AI documentation validation passed (20 matching skills, 40 frontmatters, 479 local
links). Existing SDK/Java build warnings did not fail compilation. No release APK
or local credentials are included. See Git history for the resulting upload commit;
confirm remote master matches it after push. Edit ownership is released at task end.

## 3 November 2026 — Myoon rebrand (Claude)

Owner request: customer brand renamed to Myoon with the fixed palette #C8553D /
#F8DDD0 / #F4EDE4 / #3E2C23 / #FFF9F4; theme migration, not a redesign. Starting
point: clean tree at 8c79b73 (recovery checkpoint). Report and token/contrast
tables: [MYOON_REBRAND.md](../MYOON_REBRAND.md).

Changed: AppColors rewritten as the single colour source (five fixed values plus
derived AA, neutral, semantic and shadow tokens); AppTheme maps an explicit Material
3 ColorScheme plus colour-only component themes. 393 raw hex/RGBO values in 58
files replaced with tokens; 77 opaque whites became ivory surface or cream
background; terracotta text uses primaryDark (5.2:1). Feature-local palettes
(filter sheet, auth chrome, Login, Account, Product Details) reference tokens.
Filters: peach selected chip, terracotta border, brown label. Orders tracking hero
is deep terracotta with peach status/steps; wishlist hearts are terracotta, not
error crimson. User-visible WearNow strings → Myoon; AppConfig.appName "Myoon";
Android label, iOS display name and Android launch background updated. Layouts,
locked-component structure, routes, providers, auth and business logic unchanged.
Tests updated only for renamed tokens/literals and brand text; approved-cards golden
regenerated after inspection.

Executed: dart format (no remaining changes); flutter analyze — no issues; flutter
test — 650 passed (`artifacts/myoon_rebrand/flutter_test.log`). Pixel 8 emulator
(emulator-5554), preview builds via new shared driver
`test_driver/myoon_rebrand_driver.dart` so earlier evidence folders stay intact:
new 24-screen `myoon_rebrand_tour_test` passed with no framework exceptions;
login_polish, phone_otp, otp_simulation (`WEARNOW_DEV_OTP_SIMULATION=true`),
email_auth, auth_focus and order_tracking journeys passed. Captures:
docs/screenshots/myoon_rebrand/<journey>; logs: artifacts/myoon_rebrand/.

Not run / limits: `google_auth_gate_test` failed in unconfigured mode by design (the
consent dialog only exists when Supabase is configured). Its configured mode now
has the private Google gate enabled, so the journey's "not configured" expectation
is stale and running it would open real Google OAuth; not run without owner
go-ahead. Google button/controller widget tests pass. No real Google sign-in, SMS,
iOS build or release build. Large-text sweep beyond existing tests not repeated.
White on #C8553D is 4.35:1 (owner decision listed in report). No Myoon logo or
launcher icon supplied; Login hero raster art keeps orange/purple product colours.
Owner visual approval pending. Edit ownership released at task end.

## 3 November 2026 — Myoon Home audit and bottom navigation (Claude)

Owner request with a bottom-navigation reference. Added AppSpacing/AppRadius/
AppIconSize and AppTypography tokens; AppTheme maps heading roles only. Rebuilt the
bar visuals to the reference (ivory pill, peach highlight, terracotta active, brown
inactive, labels clamped at 1.3×); tabs, routes and branch state unchanged. Home:
token gaps, 20/700 section headings, 48 dp "See all" and header targets, Lucide
header/search/hero icons; approved carousel gap and cards kept. Analyze clean,
651 tests, Pixel 8 navigation journey and tour passed. Details, remaining
design-system debt and limits: [report](../MYOON_HOME_NAVIGATION.md). Owner visual
approval pending. Edit ownership released.

## 3 November 2026 — Myoon category pills (Claude)

Owner icon pack installed at assets/icons/categories (unchanged SVGs) and Home
category row rebuilt as reusable CategoryPillSelector to the owner reference. Pack
has no sparkle (all_items is a grid). Analyze clean, 658 tests, Pixel 8 category
journey passed. Concurrent editor noticed: home_header.dart and location files
changed at 22:36 and an untracked home_header_test.dart plus Home/location
screenshots appeared that this session did not create; this task did not edit
them except `dart format` re-wrapping home_header_test.dart. Details:
[report](../MYOON_HOME_NAVIGATION.md#category-pills-with-owner-icon-pack--3-november-2026-claude).

## 4 November 2026 — Myoon landing polish completed for review (Codex)

Resumed the owner's landing-page refinement from 3 November. Existing changes in
login_screen.dart reduce top/header gaps, show branding/actions immediately, bound
and top-align the model composition, align floating cards/badges, use ivory cards
and subtle brown shadows, and render bag/hoodie terracotta and sneaker brown/cream.
Original images are preserved: whole-image luminance tint retains shading/alpha;
independent trim/hardware recolouring requires masked or replacement artwork.
AppColors and bundled Plus Jakarta Sans are reused. Auth behavior is unchanged.

Task code: lib/features/auth/presentation/screens/login_screen.dart and
test/features/auth/login_reference_hero_test.dart (first-frame visibility and
hero proportions). Details/files/limits: [landing report](../MYOON_LANDING_POLISH.md).
Original checkpoint backups/myoon_hero; continuation docs checkpoint
backups/myoon_hero_resume. Preserved all other editors' rebrand/Home/category work.

Fresh checks: formatting check passed; flutter analyze --no-pub clean; full suite
658 passed. Pixel 8 emulator-5554: existing login_polish journey via
myoon_rebrand_driver passed, including Mobile/Email entry navigation and normal,
1.5x and scrolled screenshots. All three images manually inspected: balanced hero,
readable labels, warm images, controls visible at normal size and footer reachable
at enlarged text. Captures: docs/screenshots/myoon_hero/review_20261104; logs:
artifacts/myoon_hero_resume. Previous stalled driver is historical; this run passed.
Normal preview app relaunched for owner review. No live auth/backend tests, release
build, commit or push performed. Owner visual review pending; stop at this page.
Edit ownership released after final documentation checks.

## 4 November 2026 — varied landing product colours (Codex)

Owner requested different product image colours. Generated three transparent PNG
colour edits of the original cutouts using the imagegen skill: peach_hoodie.png,
chocolate_handbag.png and terracotta_sneaker.png in assets/images/auth. Original
WebP files preserved. Bag gold hardware and sneaker panel colours are now distinct;
the previous whole-image ColorFiltered rendering was removed. Only image references
and the product image rendering changed in login_screen.dart; hero asset test
references updated. Model, composition and sign-in behavior preserved.

Checkpoint: backups/myoon_product_colors. Formatting and analysis clean; all 26
landing/hero tests passed. Full suite not repeated for this asset-only follow-up
(658 previously passed). Three images inspected; transparent corners verified.
Normal preview build installed/launched on Pixel 8; displayed colours inspected in
docs/screenshots/myoon_hero/product_colors/after.png. Evidence:
artifacts/myoon_product_colors. [Landing report](../MYOON_LANDING_POLISH.md) updated.
Owner visual review pending; no commit/push or remote changes. Edit ownership released.

## 4 November 2026 — category micro-animations (Codex)

Owner requested motion only for existing custom-icon category pills. Implemented
200 ms easeInOut fill/border/shadow and synchronized label/icon colour, whole-pill
0.98 press at 100 ms down/up, 280 ms easeOutCubic bounded reveal with drag/stale
callback protection, and 200 ms keyed section fade without slide. Kept approved
dimensions/typography/assets, existing filtering and request revision guards.

Files: core/widgets/category_pill_selector.dart, core/widgets/press_effect.dart
(optional releaseDuration, existing callers retain their default), Home's
home_content_transition.dart; category_pill_selector_test.dart and expanded
integration_test/myoon_categories_test.dart. Checkpoint backups/category_animation.
Details/timings/limits: [report](../MYOON_CATEGORY_ANIMATIONS.md).

Fresh final full suite: 661 passed; analysis clean. Pixel 8 journey passed: rapid
switching, repeated taps, partial visibility/reveal with preserved gutters, reduced
motion and filtering (all 6 / Womenswear 3 / Accessories 2). Cancellation recovery
and stale responses verified in widget/provider tests. Captures under
docs/screenshots/category_animation/final inspected; no overflow exceptions.
Logs artifacts/category_animation. Debug frame pacing not profiled (driver logs
include skipped frames). Normal preview app relaunched for review. Documentation
validation recorded at task end. No backend/auth/database/package changes, commit
or push. Owner visual approval pending; stop at this scope. Edit ownership released.

- 4 Nov (Claude): category pills made compact (40/48 dp, 13 dp labels, 20 dp icons, 8 dp gaps, 20/700 heading). Analyze clean, 658 tests, Pixel 8 journey passed. See [report](../MYOON_HOME_NAVIGATION.md#compact-category-pills--4-november-2026-claude).

## 4 November 2026 — store logos and identity (Claude)

Optional StoreModel `logoUrl`/`isVerified`; shared StoreLogo on StoreCard, Store Details and Search store rows (Search rows now open Store Details). No logos or verification invented; fixtures show the storefront mark. Analyze clean, 671 tests, Pixel 8 journey passed. Details: [report](../MYOON_STORE_LOGOS.md). Owner visual approval pending.
- 4 Nov (Claude): store distance/status badge colours refined (styles only). 672 tests, Pixel 8 journey passed. See [report](../MYOON_STORE_LOGOS.md#badge-refinement--4-november-2026).

## 4 November 2026 — liquid bottom navigation (Claude)

Single custom-painted peach liquid with leading/trailing springs replaces per-tab backgrounds; colours follow liquid coverage. Analyze clean, 679 tests, Pixel 8 liquid + navigation journeys passed. Details: [report](../MYOON_LIQUID_NAVIGATION.md). Owner visual approval pending.
- 4 Nov (Claude): liquid nav switched to owner dual-spring model (ω₀ 19/ζ .55 lead, ω₀ 11/ζ .72 trail, velocity-carrying redirects, proximity colours). 681 tests, Pixel 8 journeys passed. See [report](../MYOON_LIQUID_NAVIGATION.md#dual-spring-update--4-november-2026-owner-reference).

## 4 November 2026 — Home end to end, phase 1 (Claude)

Audit: no backend server; hosted dev DB has only `profiles`. Prepared
`supabase/proposals/002_home_catalog.sql` (catalog tables, RLS, open-state logic,
`get_home` RPC) and dev-only demo seed; verified 32/32 on a disposable local
Postgres 17.11 container (mutations detected; container removed). Flutter
`SupabaseHomeRepository` behind `MYOON_HOME_BACKEND` + approved Supabase config;
"No reviews yet" store state. Analyze clean, 685 tests, Pixel 8 Home journey
passed on preview data. NOT applied to hosted: awaiting owner approval. Home is
not complete. Details: [report](../MYOON_HOME_END_TO_END.md).
- 4 Nov (Claude): owner approved; `home_catalog` v20261104060738 applied to wearnow-customer-dev unchanged + dev demo seed; hosted anon checks and advisors clean (pre-existing Auth warning only); Pixel 8 live RPC → HomeScreen test passed. Signed-in configured journey not run (no credentials entered). See [report](../MYOON_HOME_END_TO_END.md).

## 4 November 2026 — final Home verification (Codex)

Owner scope: Home sign-off only; no Search development or auth redesign. Existing
dirty tree preserved; checkpoint `backups/home_signoff_20261104`. Three app files
changed: ProductCard opts into “No reviews yet” via HomeRating, and
SupabaseHomeRepository validates RPC section arrays and maps parsing/transport
failures to safe AppErrors. Added regression/device tests and a separate SQL
proposal. Full file list and evidence: [sign-off report](../MYOON_HOME_SIGNOFF.md).

Fresh checks: full Flutter suite 699 passed, existing local SQL 32/32 passed.
Configured normal Pixel 8 APK launches at Login; configured guest guard test
confirms no session, live Home adapter and protected-route redirects. Public live
RPC/component test passes with 3/7/4/6 demo records and normal/1.5x captures;
preview Home/detail/Back journey passes. Real signed-in Home/navigation/lifecycle/
logout/expiry remain **BLOCKED: human login required**. Auth code untouched; no
credentials read/entered and no auth bypass. Mock auth regressions are not live
acceptance.

Confirmed opening-hours defect: closed yesterday exception leaks weekly overnight
tail; overnight special exception opens before its evening start, and yesterday's
special tail is not consulted. Hosted function inspected read-only; no hosted
changes. Proposal `supabase/proposals/003_store_hours_exception_fix.sql` passes
32 existing + 8 new local SQL checks; requires owner approval before application
and hosted re-verification. Current dev demo ordinary hours are unaffected cases.

Status: Home partially complete, ready for visual review with final development
sign-off held for these blockers; not production-ready. Store/Product Details
remain debug preview adapters over the shared (potentially live) catalog, with
preview detail/variant enrichment. Do not label them independent live backends.
Remaining device results and final validation are in the linked report. Stop at
Home for owner review; no commit/push/deploy authorized by this verification.

Final device checks: five-tab/Search/Cart/Notifications/Store navigation and Back
passed, Home at 1.3x/1.5x passed, isolated 320 dp / 1.5x long-name/failed-image
card check passed. Selected screenshots inspected. Final format 378 files / zero
changes, analyzer clean, AI docs validation passed (20 skills / 40 frontmatters /
504 links). Local task container removed; normal configured APK restored at Login
for human sign-in. Evidence under `artifacts/home_signoff_20261104` and
`docs/screenshots/home_signoff_20261104`. Edit ownership released; final blockers
and the unapplied SQL proposal remain explicit.

## 4 November 2026 — resumed Home refresh/logout on phone (Codex)

Owner resumed the interrupted expiry process and requested their physical phone.
Inspected previous reports/logs and running processes; did not repeat completed
699/123 Flutter or SQL runs. No matching expiry monitor remained active. Used vivo
V2117 only; existing valid dev session remained stored. Runtime inspection confirmed
the approved project and MYOON_HOME_BACKEND=true. A single bounded in-app SDK
refreshSession call returned a new real token, same identity, valid session; hosted
token endpoint 200 and authenticated get_home 200 with the new token (3/7/4/6 demo
records). No tokens/credentials/personal account details recorded. Natural expiry
timing was not waited out; do not claim the token had expired or auto-refresh timing
was observed. Existing ~60-second Home status refresh explains idle RPC traffic.

After preserving refresh evidence, actual Account Log Out returned hosted 204;
SDK/persisted session absent, Login visible, seven protected route destinations
redirected after settling. Cold restart kept Login/session absent. Owner then signed
in manually again; same account, valid approved dev session, Home visible, token
200 at 14:51:11Z and authenticated get_home 200 at 14:51:13Z. Phone left signed in.
Inspector detached; no app data cleared, Google account removed, auth/source/theme
or hosted settings changed. Temporary personal UI hierarchy was not logged/saved.

Proposal 003 unchanged (498f20ad…82f5). Rechecked its function-only replacement,
whole-date policy, timezone/overnight behavior and prior 32 catalog + 18 safety +
8 focused SQL evidence. Hosted read-only history still has only create_profiles
and home_catalog; invoker/search_path/grants intact. Risks and exact compensating
rollback workflow documented in [blocker report](../MYOON_HOME_BLOCKERS.md).
**Not approved or applied hosted**. Final Home development approval remains held
for specific migration approval, application and re-verification; no production
claim or Search development.

Fresh focused Home repository/recovery + Supabase auth/Google tests: 29 passed.
No app code changed; analyzer/full suite not repeated. Docs validation/evidence:
`artifacts/home_resume_20261104`. Recovery doc copies:
`backups/home_resume_20261104`. Detailed report supersedes earlier guest-only
acceptance statements. Edit ownership released after docs validation.

## 5 November 2026 — restore circular bottom navigation (Codex)

Owner requested the original ring in the final Myoon palette. Inspected the
historical `WearNow-Development/frontend/lib/features/home/presentation/screens/main_screen.dart`
read-only and restored its transferred component from customer-app commit
`83c3b48`. Both sources use a 320 ms ease-out cubic slide, 180 ms icon pop and
four-second rotating sweep ring. Kept that timing. The ring and icon are siblings,
so only the gradient rotates. Retargeting the tween starts from the current
position. Reduced motion stops rotation and snaps selection.

The shared bar uses a 70 dp shell, 14 dp screen insets, 28 dp corners, and
40 dp inner circle with a 2 dp ring. It reuses Pearl White, Silver, Blueberry
Purple, Turquoise, the purple intermediate token and chocolate text. Selected
tab uses its original icon alone; inactive tabs show icons and labels. Label
scaling remains capped at 1.3× for the fixed-height bar. Existing tap keys,
semantics, shared tab definitions and optional Orders badge are retained.

Files: `lib/app/navigation/original_bottom_navigation_bar.dart`,
`test/app/bottom_navigation_test.dart`, and `integration_test/myoon_ring_nav_test.dart`
(replaces the liquid-specific journey). Previous files and starting status saved
in `backups/navbar_ring_20261105`. The shell, router, feature state, auth and
backend files were outside the change. No goldens changed.

Fresh checks: 11 navbar widget tests and full suite 701 passed; analyzer clean.
Pixel 8 preview integration verified all five tabs, an intermediate position
during each slide, rotation with a stationary icon, active/inactive labels,
rapid taps, Back from standalone Search, and 1.5× text. Widget tests cover 320 dp,
landscape, safe-area insets and reduced motion. Screenshots inspected:
[Home](../screenshots/myoon_ring_nav/02_home_ring_rotated.png),
[Categories](../screenshots/myoon_ring_nav/03_categories.png),
[1.5× text](../screenshots/myoon_ring_nav/04_home_text_1_5x.png).
The archived [liquid capture](../screenshots/myoon_liquid_nav/00_home_rest.png)
uses an earlier palette. Logs are under `artifacts/navbar_ring_20261105`.
Owner visual review pending. Stop at the navbar.

## 5 November 2026 — general icon accent (Codex)

General action icons use the existing AppColors.secondary (#00A8A8) token.
AppTheme supplies the default and AppBar icon color. Shared controls and
screen-owned overrides now use the same accent, including search, location,
cart, remove, share, filter and wishlist actions. Disabled controls, status
colors, navigation selection, white glyphs on dark buttons and logo artwork
retain their existing roles. Source checkpoints are in backups/icon_turquoise_20261105.

Analyzer clean. Full suite 703 passed before the final stepper color adjustment.
The final focused Cart, Product and Home-header run passed 120 tests. The Pixel 8
preview tour completed 24 captures. Inspected Store Details, Cart and Search,
including the white checkout arrow and the colored action glyphs. The approved
card golden diff affected only the ProductCard heart and location pin. Turquoise
on Pearl White measures 2.77:1, so exact palette use has a contrast limitation
on light surfaces. Logs are in artifacts/icon_turquoise_20261105. Captures:
[Store Details](../screenshots/myoon_turquoise_icons/18_store_details.png),
[Cart](../screenshots/myoon_turquoise_icons/21_cart.png), and
[Search](../screenshots/myoon_turquoise_icons/16_search_results.png).
Owner visual review pending.

## 5 November 2026 — inline rating presentation (Codex)

StoreCard keeps its rating slot and padding, with no decorative fill,
border or shadow. Shared HomeRating uses ratingStar #F5B301, chocolate
value and slate count. Product Details and review ratings use the same
palette. Missing counts in the product header are omitted, and existing
“No reviews yet” states are preserved. Rating filters use the semantic
star token. The approved card golden diff was confined to the rating rows.

Flutter analysis clean, 140 focused tests passed, and the Pixel 8 preview
tour passed. Inspected [Nearby Stores](../screenshots/myoon_rating_ui/19_nearby_stores.png),
[Search](../screenshots/myoon_rating_ui/16_search_results.png),
[Store Details](../screenshots/myoon_rating_ui/18_store_details.png) and
[Product Details](../screenshots/myoon_rating_ui/17_product_details.png).
Evidence: artifacts/rating_ui_20261105. Recovery copies:
backups/rating_ui_20261105. Owner visual review pending.

## 5 November 2026 — Nearby StoreCard names

Fill-width cards now use their measured width to give long names room to wrap.
The rating moves below the address when the name needs the space. Flutter
analysis was clean, 53 focused tests passed, and both Nearby Stores preview
integration tests passed on the Pixel 8 emulator. Physical phone verification
is pending because ADB detected only the emulator.

## 5 November 2026 — signed-in Home physical acceptance

Used the existing installation on vivo V2117, with no rebuild or reinstall.
The signed-in session persisted on resume and after cold restart. Home banners,
categories, Nearby Stores and New Arrivals displayed. Home opened Wishlist,
Cart, Store Details and Product Details, and Android Back returned to Home.
The installed build still visually truncates Amethyst Design House. Current
workspace tests pass for full-name wrapping, which needs a configured phone
build containing the fix before visual acceptance can close.

The development edge logs showed authenticated get_home HTTP 200 responses.
The first banner, store and product matched a read-only authenticated query.
The active configuration was verified through that behavior and the live-only
source gate. The compiled defines were not independently inspected.

Hosted history now lists 20261105085901_store_hours_exception_fix, superseding
older unapplied notes. The local mirror matches proposal 003 by SHA-256.
Hosted read-only checks found RLS on all eight catalog tables, no anon or
authenticated table writes, and restricted review columns. A disposable
network-isolated Postgres run passed 32 catalog and RLS, 18 migration-safety
and 8 exception checks. No hosted changes were made in this acceptance run.

Flutter analyze was clean and 109 focused Flutter tests passed. Controlled
error paths were checked by automated tests. Previous live refresh evidence
was reused. Logout, live invalid-session injection and phone-wide network
changes were skipped to preserve the owner's session and connectivity.

## 5 November 2026 — shared ProductCard store label

The shared ProductCard store label now uses the primary Blueberry Purple
token. Its existing typography metrics and layout are unchanged. The combined
golden changed only within the ProductCard label glyphs. Flutter analysis
was clean and 43 focused tests passed.
The Pixel 8 layout test stopped at a pre-existing StoreCard cover expectation (136 dp expected, 140 dp rendered). The StoreCard and its test were outside the label change.

## 6 November 2026 — Search results tab scrolling

Only the Search screen layout and focused Search UI test were edited in this
turn. The Products and Stores row now contracts with native scroll updates and
returns on downward movement, while the search toolbar stays fixed. The
existing IndexedStack retains the separate results lists and their offsets.
The Search focused suite passed 80 tests and Flutter analysis was clean.
A configured debug build was installed over the existing app on vivo V2117
without clearing data. The owner checked the behavior on the phone. Automated
phone screenshots of both tab states were inconclusive because the keyboard
and route changed during ADB gestures, so no device visual claim is based on
them. No backend or migration was changed.

## 6 November 2026 — Search tabs follow the swipe

The follow-up replaces the prior one-gesture hide/show behavior. The Search
results tabs now change visible height in proportion to each user scroll update
in either direction. The top search toolbar, existing IndexedStack, offsets,
query, filters and loading controls remain in place. The selected tab still
animates its background and text color. A regression test covers partial swipes,
full hiding, reverse movement, both result lists and preserved Products offset.
All 80 focused Search tests passed and Flutter analyze was clean. The configured
debug APK was reinstalled over the existing app on vivo V2117 without clearing
its data. Manual owner visual review of this follow-up remains pending.

## 6 November 2026 — Search Store RPC deployed to development

Owner authorized proposal 005. Applied unchanged to wearnow-customer-dev as
20261106053715_search_stores. See [Search verification](../MYOON_SEARCH.md) for
hosted permissions, SQL and Flutter counts, and physical phone coverage.
Development catalog size prevents phone pagination. Awaiting final owner review.

## 6 November 2026 — Search push and Categories audit

GitHub origin/main verified at 67f4068a5953742ebea0e174ee923c3b5302827e.
Categories remains preview-backed. It opens Search with the display label as
free text and uses static counts and a boutique distance fallback. Audit
only. Existing Categories and pill tests 41 passed, product navigation 1
passed, Pixel 8 journeys 2 passed. No physical phone was connected.
Owner review is pending before Categories corrections or backend work.

## 6 November 2026 — Final Categories frontend cleanup

Removed the obsolete Boutiques failure target and updated the Android recovery
test to use Categories. The Featured + Grid Hybrid is present and was checked
on the vivo V2117. Enabled live Search in the ignored dev launch config and
installed in place. Women opened live Search with three demo products, and
Footwear returned one. Categories still hands off a free-text label.
Flutter analyze clean and focused tests 135 passed. The Android recovery
test was updated and analyzed. It was not rerun for this cleanup.

## 6 November 2026 — Categories complete and frozen

Owner approved the Featured + Grid UI, including the Turquoise cart icon,
and live Supabase development catalog integration. All six categories and
stable category-id navigation into Search were verified on the owner phone.
Automated tests passed. See [Categories verification](../MYOON_CATEGORIES_BACKEND.md).
Categories development is frozen.

## 6 November 2026 — Product Details tags and preview Helpful

Product Details now shows up to four genuine Search terms and uses an isolated
Search route for tag navigation. Sample reviews are explicitly marked and can
toggle Helpful locally. Published reviews have no voting control. Live catalog
mode shows no sample reviews. The preview Product Details adapter still resolves
products from Home's catalog and has no dedicated hosted details or reviews API.

Flutter analyze was clean, and 164 focused Product Details and Search tests
passed. One Pixel 8 preview journey verified Helpful on and off. On vivo V2117,
the final ARM64 dev build installed in place. Categories to Women to Saree
opened Product Details. Sarees opened one matching product with no inherited
filter. Back restored the Product Details scroll position and the original
Women results. Screenshots and logs are in artifacts/product_details_tags_helpful.
Awaiting owner review.

## 6 November 2026 — Complete Product Details UI demo

The Product Details gallery now uses top-biased cover inside the bounded,
full-width viewport; the zoom viewer still contains the complete photograph.
The purchase bar no longer shows the long session-cart disclaimer when Add
to Cart is available. Buy Now remains visibly disabled.

Build with MYOON_PRODUCT_DETAILS_DEMO=true in debug to launch the dedicated
Silk-Blend Festive Kurta fixture. The ordinary authentication guard applies.
The fixture is resolved only by its explicit route ID. It provides a labeled
demo size guide, related tags, variants, two fictional reviews and local
Helpful, cart and wishlist interactions. The existing live catalog lookup
continues without enrichment or demo fallback. No database changes.

Full Flutter regression: 812 passed after the gallery and demo changes.
Final purchase-bar polish: 165 focused Product Details and Search tests
passed and analysis was clean. Flagged fixture suite: 7 passed. Phone
screenshots and test logs: artifacts/product_details_complete_preview.
Awaiting Product Details UI approval.

## 6 November 2026 — Buy Now motion preview

Product Details uses the existing selection checks before a separate 800 ms
Buy Now animation. It is available only in the complete debug demo and ends
at Checkout Preview in place. Normal products keep Coming Soon. Reduced
motion skips the decorative sequence. No cart, payment, order or backend
call is made. Add to Cart is unchanged.

Flutter analyze was clean. The focused Product Details and cart animation
suite passed 81 tests and the demo-only screen tests passed 2. The vivo V2117
was updated in place and verified with its session retained. The Pixel 8
preview build also reached Checkout Preview. Evidence is in
artifacts/buy_now_preview. Awaiting owner approval.

## 6 November 2026 — Product Details backend checkpoint

Backend foundation implemented and hosted-dev verified. Final catalog population, variant/image tests, purchase-flow dependencies and physical-phone acceptance pending.

Migration 20261106175528 matches approved proposal 006 and is already applied
to wearnow-customer-dev. See [backend verification](../MYOON_PRODUCT_DETAILS_BACKEND.md).


## 7 November 2026 — Pixel 8 live fixture verification

The previous stalled process was not running when this audit started and no
emulator was attached. A fresh cold boot showed a System UI ANR, dismissed
without clearing data. The exact earlier stall cannot be proven. The test had
also converted the screenshot surface before mounting its first screen.
Conversion now follows rendering and is optional. Diagnostic checkpoints,
20-second IO/render/capture deadlines, a 3-minute test limit and a 4-minute
external runner limit make failures bounded. Reaching the first data frame
needed two more pumps for post-frame default selection; description checks
now scroll to lazily rendered content.

Final verification: live smoke journey 1 passed; full fixture journey 1 passed;
Home/Search/Categories plus fixture widget regression 224 passed; analyzer clean.
Remote Red and Blue Pexels photos decoded and were inspected visually. The
Blue photo is aqua-blue and both depict kurta outfits despite the fixture
Midi Dress title. Source imagery/catalog naming still needs owner review.

Full test checked S defaults, color gallery changes, variant price, blocked
sold-out combinations, no-options product, source-labeled size guide, rendered
description/care and live Home/Search/Categories repository responses. Host
widget tests cover existing screen/navigation behavior. No hosted data changed.

Logs and six screenshots: artifacts/product_fixtures_emulator.
Awaiting owner review.

## 7 November 2026 — Fixture image correction proposal

Read-only hosted checks reconfirmed the demo dress's main image, two gallery
rows and price/stock baseline in wearnow-customer-dev. No licensed, visually
verified same-style Red/Blue midi-dress pair was established. See the
[image correction proposal](../MYOON_PRODUCT_FIXTURE_IMAGE_CORRECTION.md) for
exact IDs/old URLs, alternatives, three-row scope and rollback plan. Replacement
URLs and owner approval remain pending. No hosted writes, app changes, image
generation, device testing, migrations, commit or push in this follow-up.

Owner then approved Option 2 image preparation. A licensed Fuu J Unsplash
midi-dress photo was used for two visibly labeled AI-assisted Red/Blue
candidates. Both are saved locally in artifacts/product_fixture_image_proposal,
with source, prompts and hashes. Final image approval is pending. Proposed dev
Storage URLs are documented, but no bucket exists and no upload/hosted change
was made. See the updated image correction proposal. No app tests rerun.

## 7 November 2026 — Approved images hosted and verified

Owner approved the pair, dev-only Storage and exact fixture update. Reused the
public PNG-only 5 MiB dev-fixture-images bucket; uploaded the two approved
files through the admin Dashboard and verified exact SHA-256 matches on public
downloads. A guarded transaction committed the three fixture image references.
All ten catalog/security fingerprints and six variant stock/price values
remain unchanged after device testing. No migration, 007 or production change.

Fresh checks: analyzer clean, 325 focused Flutter tests passed, 16 hosted SQL
checks passed, both SQL-role/RLS checks passed, one bounded Pixel 8 live fixture
journey passed. Normal ARM64 APK installed in place on vivo V2117; login/data
retained. Phone verified Red/Blue, prices, blocked combinations, lower sections,
tags/Search/Back, store navigation and full-screen image disclosure. Buy Now
remains Coming soon; existing live-mode Add to Cart restriction kept cart empty.
Dress has no chart; emulator verified the sourced kurta chart. No UI changes.

See [live image verification](../MYOON_PRODUCT_FIXTURE_IMAGES_LIVE.md) and
artifacts/product_details_hosted_images for screenshots, logs, before/after
snapshots and rollback. Phone left on S/Red. Await owner Product Details review;
do not mark the screen fully complete/frozen or start another screen. No commit
or push. Unrelated local changes preserved.

## 7 November 2026 — Cart local backend implementation

Owner authorized Cart backend locally after approving Cart UI. Added proposal008
(007 remains unrelated), own-store carts, optional-variant offer lines, locked
10/50 limits and idempotent requests. Public invoker wrappers retain Product
Details RLS; scoped private definers enforce own mutations. Guest persistence
uses existing SharedPreferences with account-bound merge/mutation journals;
server snapshots stay memory-only. CartController remains sole UI state.

Live Cart gate MYOON_CART_BACKEND defaults false. Main enables guest persistence;
guest public discovery/Cart route exception is gated by live Cart approval and
does not expose Account/Orders/Checkout/Wishlist or bypass recovery. Existing
Cart geometry, 200ms numbers/skeleton and purchase animations preserved. Domain
offer metadata and mechanical nullable compatibility changes only outside Cart.

Fresh checks: 188 local SQL assertions passed (82 behavior,82 recovery,2 rollback,
22 checks across5 actual concurrent-session races). Full Flutter906 passed,
analyzer clean. Pixel8 native preferences add/quantity/remove/Undo/reload scenario
passed with isolated key and screenshots. Actual SQL cart_get JSON parser tested.
No hosted changes, migrations, proposal007, physical phone, commit or push.

See [Cart backend report](../MYOON_CART_BACKEND.md), artifacts/cart_backend for
baseline/evidence and supabase/proposals/008_cart.sql. Review final report and
approve exact hosted migration before generating a versioned migration or
enabling dev launch gate. Real JWT/PostgREST/hosted phone acceptance remains
pending. Preserve uncommitted shared status colors and approved Cart UI; exclude
unrelated ProductCard distance work from any future focused commit. Do not start
Checkout or another screen.


## 7 November 2026 — Checkout Home Delivery only

Owner-authorized frontend correction removes pickup selection/instructions and
makes Home Delivery fixed. Legacy enum remains for historical compatibility;
stale pickup is rejected by capabilities/draft review/pricing. A sole valid
saved address auto-selects, multiple addresses preserve selection or require
choice; Add/Edit/Cancel retained, optional Home/Work/Other chips reuse local model.
Live payments and ordering remain disabled; preview Online/COD labelled honestly.
Analyzer clean, full Flutter 917 passed, Pixel 8 preview journey 1 scenario passed;
10 screenshots captured. See docs/MYOON_CHECKOUT_HOME_DELIVERY.md (root-relative)
and artifacts/checkout_delivery. Unrelated local work preserved, no phone,
hosted changes, migration, commit or push. Stop for owner visual approval.


## 7 November 2026 — Checkout address backend Stage1, local only

Owner approved Checkout UI and authorized persistent delivery addresses locally.
Proposal009 creates customer_addresses with owner RLS, default uniqueness and
controlled invoker/private-definer RPCs. FreshPG17.11 suite237 passed; existing
001006008 preserved, 007 excluded. Supabase address adapter is default-off behind
MYOON_ADDRESS_BACKEND + existing auth approval gate; guest memory never uploads.
Identity changes/errors clear address book and Checkout draft snapshots; save
RPC asserts initiating UID to prevent changed-session dispatch. No PII disk cache.
Analyzer clean; full Flutter933 passed. Bounded Pixel8 preview/evidence status in
[Stage1 report](../MYOON_ADDRESS_BACKEND_STAGE1.md) (resolve from docs/ai; the root
lightweight handoff can use docs/MYOON_ADDRESS_BACKEND_STAGE1.md). Exact proposal
hash, files, SQL recovery, retry limitations and hosted approval checklist there.
No hosted changes, phone, quotes, Orders/payments, commit or push. Stop for owner
review before versioned migration generation or wearnow-customer-dev application.

Stage1 Pixel8 retry passed1 preview scenario and captured10 synthetic-data screenshots;
initial driver attachment timed out and was stopped. Final account guards are
verified by Flutter933/SQL237, not by the prebuilt guest-preview APK.


## 7 November2026 — Address009 deployed, activation held

Owner-approved exactSHA BEC0179C5DD391815C51BB0B0E4ADBB48E30496336BED0E6721C51BFA07D7DE4 applied only to wearnow-customer-dev (lwjkngivfhgkliqiucwv), version20261107135333_customer_addresses. Hosted stored-SQL checksum matches; baseline001006008 unchanged and007 absent. RLS/grants/paths audited;28 role-simulation assertions+8 default transitions+3 anonymous HTTP checks passed, all rolled back; address table empty and base data fingerprints unchanged. No new advisor findings. Genuine JWT/PostgREST and actual overlapping hosted race remain pending; connector did not demonstrate overlap. Gate remains off, phone untouched. Required pre-production follow-up: prevent delayed-create replay resurrecting deleted addresses; no exact-once claim across deletion/restart. See [deployment/activation report](../MYOON_ADDRESS_009_HOSTED_DEPLOYMENT.md). No commit/push or checkout commercial integration. Stop after deployment report.


## 7 November2026 — Address final acceptance awaiting manual sign-in
Fresh read-only dev safety/checksum/data fingerprints passed; gate remains disabled. No genuine sessions/authorized second account supplied; no account or records created, no phone interaction. Hosted overlap remains unsupported by current connector. See [acceptance handoff](../MYOON_ADDRESS_FINAL_ACCEPTANCE.md) for manual steps, exact future vivo plan and cleanup safeguards. Keep feature off pending these checks; no migration/code/commit/push in this task.



## 7 November2026 — Vivo address acceptance preflight
Owner opened MYOON on vivo1603639821001LD after initial launcher safety stop. No taps/writes/install/signout. Live009 and Cart/profile/catalog fingerprints verified unchanged. Existing app debug attachment could not expose VMservice. Separate read-only dev diagnostic APK prepared, gateOFF, same package/code/signer; no shopping providers or writes. Relevant146 tests passed. Genuine session/address RPC not yet verified. See [phone preflight/fixture proposal](../MYOON_ADDRESS_PHONE_PREFLIGHT.md). Await owner approval for gate-off diagnostic in-place update (sequence exception) and one synthetic fixture before any hosted write. No emulator/commit/push.



## 7 November2026 — Vivo single-account address acceptance PASSED

Owner approved diagnostic+exactfixture+devactivation. Genuine phone JWT getUser/address_list passed before activation; same-package/signer adb install-r preserved login/data. One fixture d9de259c-df46-4894-92b9-27d765c6ea97 created viaUI, default/freshread/realrestart/editline2/Checkout HomeDeliveryonly+disabledPlaceOrder verified, then exactfixture confirmed/deleted viaUI after requests settled. Fresh authenticated/hosted reads show absent and addresscount0; existingCartcount1 and Cart-line/profile/product/offer hashes unchanged. Final NORMAL enabled dev APK restored; no emulator/uninstall/signout/phone/network disruption. Analyzerclean,146 relevanttests,2 physicalUIphases,3 anonHTTP passed. No migrations/commit/push. Two-account JWT and real hosted overlap pending; delayed-create replay remains production blocker. See [phone acceptance](../MYOON_ADDRESS_PHONE_ACCEPTANCE.md). Stop for owner review.


## 8 November 2026 — Checkout Stage 2 contract corrections, local only

Owner-approved F1–F5 fixes and F6 regressions/documentation are implemented locally.
See [contract-fixes verification report](../MYOON_CHECKOUT_STAGE2_CONTRACT_FIXES_LOCAL.md) for current
executed checks and limitations; the pre-correction audit remains historical.
Proposal 010 is unversioned and undeployed, quote flag stays off by default,
and live Place Order remains disabled. No device action, stage/commit/push,
hosted mutation, Orders/payments or Stage 3 work. Preserve unrelated local edits.

## 9 November 2026 — Local backup hardening, dummy only

The four PC-only backup scripts now fail closed on unsafe archives, source drift,
remote Docker, warning/timeout and incomplete payloads. Focused regression suite
and a new isolated dummy recovery passed; see
[security-fixes report](../MYOON_LOCAL_BACKUP_SECURITY_FIXES.md).
No hosted connection/export, real restore, migrations, app edits or Git checkpoint.
Real export still needs explicit approval, approved source inventory, private
credentials/TLS, live storage-protection checks and source/service compatibility.
Gate A remains HOLD; no Stage 3. Preserve existing Docker data and private runs.

## 9 November 2026 — Checkout Gate C preflight (Codex)

Gate B deployed; Gate C remains BLOCKED. Owner confirms no dedicated developer
test account is authorized and forbids use of personal/customer accounts.
Live discovery RLS exposes approved stores despite demo labels. Recommend a clean,
separately approved isolated test environment; no current RLS changes or shared-dev
READY activation. See [Gate C preflight](../MYOON_CHECKOUT_STAGE2_GATE_C_PREFLIGHT.md).
Prepared hidden/rollback-default SQL, retirement SQL and 18 request contracts only.
20 local static checks passed; 87 fixture columns verified read-only against hosted
schema. No fixtures, accounts, migrations, quote RPCs or app activation executed.

## 9 November 2026 — Gate C designated identity and local isolation plan

Owner now authorizes the existing Google identity ending 9e58a2d5 as
MYOON-GATE-C-TESTER. Read-only check confirms 1 existing Cart and 1 line; preserve
both. Earlier no-designated-account statements are superseded. Do not bypass the
hidden seed's empty-account guard. Recommend a new network-none local PostgreSQL
container with fictional actors for database-only READY evidence, without copying
or impersonating this real identity. Genuine Google JWT READY remains a separate
unapproved integration step. No container, fixture, account or checkout mutation
was created/executed. See
[local isolation plan](../MYOON_CHECKOUT_STAGE2_GATE_C_LOCAL_ISOLATION_PLAN.md).
Documentation validation passed; migration checksum remains unchanged.

## 9 November 2026 — Gate C local database acceptance PASS

Owner-approved local-only run completed in the new retained container
myoon-gate-c-local-20261109183149: 866 final assertion executions passed, 0 failed,
including 299 recovery reruns. Actual READY/GST, real 60-second expiry, local RLS
role simulations, regressions and observed independent-session blocking passed.
No hosted connections or Google account use, app activation, commits or pushes.
All 25 prior containers, one named volume and persistent dummy record preserved.
Inherited TCP healthcheck labels retained container unhealthy while deliberately
TCP-disabled; Unix-socket checks/tests pass. See
[local acceptance evidence](../MYOON_CHECKOUT_STAGE2_GATE_C_LOCAL_ACCEPTANCE.md).
Genuine JWT/hosted acceptance remains separately unapproved. Do not start Gate D
or Stage 3; no automatic cleanup of retained container/data.


## 9 November 2026 — Shared-dev Gate C continuation
Owner cancels the separate-project plan and authorizes scoped shared-dev tests with both owner accounts. Primary Cart/item protected. Phone-only testing requested; USB device disappears after authorization, so genuine acceptance is blocked. Diagnostic arm64 APK built, not installed on phone; fixture catalog and primary/secondary harness prepared, not executed. Existing Cart/line/address/history fingerprints unchanged, zero fixture stores/quotes. See [progress](../MYOON_GATE_C_SHARED_DEV_PROGRESS.md). No retained Docker changes, staging, commits or pushes.

## 9 November 2026 — Checkout Gate C Authenticated Acceptance PASS (Hosted Dev)
Owner authorized scoped synthetic test fixtures and authenticated PostgREST testing in `wearnow-customer-dev` (`lwjkngivfhgkliqiucwv`). Authenticated testing executed successfully:
1. Baseline recorded: 2 auth users, 2 profiles, 1 cart, 1 cart line (`devfx-store` / `offer-devfx-dress-red-blue`), 0 addresses, 0 quotes.
2. Store-scoped cart architecture verified: `(user_id, store_id)` unique constraint allows isolated test carts without collision.
3. Synthetic fixtures inserted: store `store-stage2-tn`, tax profile (`33AABCM1234F1Z4`), policy, zones, PINs, HSN rules (`6204`, `4202`), synthetic catalog items (`prod-apparel-low`, `prod-apparel-high`, `prod-accessory`).
4. Security & PostgREST verified: anonymous 401 rejection; authenticated 403 on private delivery config table; address creation (`600018`); cart mutation.
5. READY quote verified: subtotal ₹1,500.00, delivery ₹100.00, total ₹1,600.00; 5% GST on kurti (CGST ₹35.72, SGST ₹35.71) + 18% GST on delivery (CGST ₹7.63, SGST ₹7.62) = informational tax ₹86.68.
6. Acceptance tests passed: idempotency replay, status revalidation, out-of-coverage denial (`600019`), quote invalidation on cart change, free delivery threshold waiver (₹5,000 $\ge$ ₹3,000 threshold $\implies$ ₹0 delivery fee), and stock limit enforcement (quantity 20 rejected).
7. Cross-user RLS verified: User 1 cannot see or modify User 2 carts or quotes. Native PostgreSQL role simulation confirms zero cross-user quote visibility.
8. User 2 original Cart (`a3ea1bb0-2291-4dc7-927d-a4e35e566527`) and item (`46a6746d-8c1d-42a4-90e8-fc7a76db30dc`) verified 100% byte-identical and untouched.
9. Connected vivo phone (`1603639821001LD`) preserved undisturbed (Chrome in foreground, zero app-data or session modifications).
See full evidence in [authenticated results report](../MYOON_CHECKOUT_STAGE2_GATE_C_AUTHENTICATED_RESULTS.md). No Git stage/commit/push or destructive cleanup without separate authorization.

## 9 November 2026 — Checkout Integration (Screens 1, 2, 3) & Emulator Acceptance PASS

Screen 1 (Cart), Screen 2 (Address), and Screen 3 (Checkout) integration complete and verified:
1. Checkout UI updates: Included GST row rendered with `CGST ₹XX.XX + SGST ₹XX.XX` (or `IGST ₹XX.XX`) breakdown; unauthorized quote banner added; `previewCheckout()` sets `activeStoreId: storeId`.
2. Regression & Static Analysis: `flutter test` 1,051 / 1,051 passed (100% green); `flutter analyze` 0 warnings, 0 errors.
3. Emulator Integration Test: `flutter test integration_test/checkout_test.dart -d emulator-5554` executed on Pixel 8 AVD (`WearNow_Pixel_8_API_36`, Android 16 API 36) and PASSED (2m 08s, 0 exceptions).
4. Complete Customer Journey: Verified Home -> Product Details -> Cart -> Address -> Checkout Summary -> Payment -> Review disclaimer -> Back to Cart intact -> Re-enter Checkout.
5. All 16 quote states, lifecycle invalidation, back navigation, and resume tested.
6. Safe dev gates preserved: `CheckoutQuoteBackendConfig.enabled` requires explicit `--dart-define=MYOON_CHECKOUT_QUOTE_BACKEND=true` and `--dart-define=WEARNOW_NEW_DEV_AUTH_APPROVED=true`. Place Order and payments remain disabled.
7. Device & Account Protection: Connected vivo phone (`1603639821001LD` / `192.168.1.3:40755`) preserved 100% untouched. User 2's session, Cart, and ₹2,499.00 item preserved in hosted dev. User 1 owns Gate C synthetic fixtures. Stopped for owner review before Phase 2.

## 9 November 2026 — Phase 2 Physical vivo Phone Live Checkout Acceptance PASS

Owner authorized Option A: Scoped development-only checkout configuration for `devfx-store` in `wearnow-customer-dev` (`lwjkngivfhgkliqiucwv`).
Live on-device verification executed on connected physical phone (vivo V2117 / `1603639821001LD` / `192.168.1.3:40755`, Android 13):
1. **Hosted DB Configuration & RPC Validation:**
   - Synthetic GSTIN for `devfx-store` resolved to valid Luhn mod-36 checksum (`33AABCM9876F1Z8`).
   - Store delivery policy (base fee 10,000 paise / ₹100, zone Tamil Nadu, allowlist PIN `600018`), product tax classification (`6204`, 5% GST), and tax profile verified.
   - Tested `checkout_quote` RPC directly in PostgreSQL with User 2's authenticated JWT: returned `READY` with subtotal ₹4,998, delivery fee ₹100, included GST ₹253.25 (goods CGST ₹119.00 + SGST ₹119.00; delivery CGST ₹7.63 + SGST ₹7.62), total payable ₹5,098.
2. **Authenticated Phone Verification (User 2):**
   - User 2 (`b9ca8ac3-bceb-4342-97ed-95ec9e58a2d5`, `a.tharunjiivesh@gmail.com`) signed in with Google Auth on physical vivo phone.
   - User 2's original Cart loaded from Supabase: 2 items of `devfx-dress-s-red` (₹4,998 subtotal).
   - Saved address (`7e7e4079-eb36-4f49-b5bb-3a087518cea2`, PIN `600018`, Suite 4B) selected in Checkout.
3. **Live Authoritative Quote Rendering:**
   - Real-time `READY` quote received from Supabase and rendered:
     - Items subtotal (2 items): ₹4,998
     - Delivery fee: ₹100
     - Included GST: ₹253.25 (CGST ₹126.63 + SGST ₹126.62)
     - Total payable: ₹5,098
   - Place Order button remained strictly disabled with lock icon and clear notice: "Ordering is not available yet · orders and payments are not connected".
4. **Coverage & Unconfirmed Total Protection:**
   - Out-of-coverage delivery check tested with PIN `600019`: total payable hidden; status banner displayed "Total payable appears once delivery fees and taxes are confirmed."
   - Re-selection of PIN `600018` revalidated quote back to `READY` with ₹5,098.
5. **App Lifecycle & Data Integrity:**
   - Paused and resumed app on device: state and quote restored without stale price or crash.
   - Back navigation to Cart verified: User 2's Cart and items completely intact.
6. **Device Restoration:**
   - Normal development APK (with `MYOON_CHECKOUT_QUOTE_BACKEND=false`) recompiled and installed in-place via `adb install -r`.
   - Google login session, app data, and Cart preserved intact on device.
7. **Verification Evidence:**
   - Screenshots: `docs/screenshots/myoon_checkout_phone_10.png` through `28.png`.
   - Tests: 264 focused feature tests passed (0 failures); `flutter analyze` 0 warnings, 0 errors; AI link system validation 100% green.
   - Zero Git commits, zero pushes, no destructive cleanup performed.



## 9 November 2026 — Orders Stage 3 frontend refinement

Owner attachment authorizes Orders frontend implementation; no backend work.
Audit/reuse completed, consistent INR preview cards, embedded tracking, guarded
success preview and full-order cancellation/review/failure/retry implemented.
Configured Auth cannot load fictional Orders. Preview state resets on restart.
Final full suite 1,059 passed, 0 failed; focused Orders 76 passed, analyzer clean.
Pixel 8 screenshot/navigation journey passed; nine captures inspected. Circular
ring navbar and frozen screens unchanged. No hosted calls, phone installation,
packages, migrations, branch, staging, commit or push. Existing edits preserved.
Owner visual approval is pending. Do not start the Orders backend.
See [audit, exact files and evidence](../MYOON_ORDERS_STAGE3_FRONTEND.md).

## 10 November 2026 — Orders delivery partner contact frontend

Added the reusable contact card, order-bound assignment/contact contract and future
launcher interface without native implementation. Purple Call and Turquoise Message
controls require authorized available contact; debug samples explicitly simulate actions.
Legacy tracking contact row delegates to the guarded card. Unassigned/completed/cancelled
orders use Help & Support. No live assignment, chat, dialer, SMS, payments or order creation.
Existing six-stage timeline/statuses/cancellation and circular navigation preserved.
104 focused Orders tests, 1,087 full Flutter tests and analyzer pass. Pixel 8 journey and
final screenshot evidence: [contact UI report](../MYOON_ORDERS_DELIVERY_CONTACT_UI.md).
No hosted connections, phone interaction, staging, commits or pushes. Unrelated edits
preserved, with an ignored pre-edit Orders checkpoint. Owner visual review pending;
do not start backend integration or another screen.

## 10 November 2026 — Delivery assignment and tracking preview

Owner authorized a frontend-only two-partner assignment demo and schematic map.
Reused the guarded contact card; in-memory assignment is limited to MY-PREVIEW-002.
Order Details observes assignment/revocation and gates Track Delivery. Purple floating
map card supports expansion and no-GPS fallback. No routes, coordinates or ETAs invented.
Full Flutter suite: 1,092 passed; focused Orders: 109 passed; analyzer clean.
Pixel 8 evidence and remaining backend requirements are in
[delivery assignment report](../MYOON_DELIVERY_ASSIGNMENT_TRACKING_UI.md).
No physical-phone, hosted, database, dependency, commit or push changes. Owner visual
approval pending. Do not start assignment/location backend or another feature.

## 10 November 2026 — Restore earlier Order Details appearance (latest owner direction)

Supersedes the preceding Order Tracking heading/customer map-entry refinement.
Restored previous timeline labels and timeline → Pearl White contact card → outlined
Cancel Order composition. Kept new authorized assignment/revocation logic, domain
models and all tests. Removed customer map action; map route is debug-only with
MYOON_DELIVERY_MAP_PREVIEW=true, default false. Partner preview remains separately
opt-in and absent from customer navigation. No changes to My Orders, Success screen,
status colors, cancellation logic, historical prices or unrelated features.
122 focused Orders / 1,105 full Flutter tests pass; analyzer clean.
Pixel 8 evidence and reference limitations: [restoration report](../MYOON_ORDER_DETAILS_UI_RESTORATION.md).
No hosted access, phone interaction, staging, commit or push. Owner visual approval
pending. Do not start backend development.

## 10 November 2026 — Partner visibility after acceptance

Removed pre-authorized partner from base Orders fixtures. Shared contact card now
rejects unavailable assignments before exposing name/avatar; waiting copy is
Waiting for delivery partner. Restored visual tree unchanged. Existing mock
acceptance/revocation/reassignment remains the only preview assignment source.
125 focused Orders and 1,108 full Flutter tests pass; analyzer clean.
Device evidence/status: [visibility report](../MYOON_PARTNER_ACCEPTANCE_VISIBILITY.md).
No backend, Auth, phone, layout, navigation, commit or push changes. Owner visual
approval pending; do not start backend development.

10 November continuation — Pixel 8 acceptance visibility journey PASSED after
restarting the existing stopped emulator without a data wipe. Four screenshots
verified: waiting, A assigned, unassigned, B reassigned. Preview Call/Message
interception passed on emulator. No app-code changes during continuation;
completed 125/1,108 test results retained. See visibility report and emulator_resume log.
Owner visual approval remains pending; no backend, phone, commit or push work.

## 10 November 2026 — Orders headers unified with Categories

Added shared CenteredPageHeader for My Orders and Order Details; Categories code
unchanged (hash verified). Reused CartButton/live cart provider/default cart route.
Titles match Categories' 20px/700 Chocolate typography, 78dp normal height and
centerline. Details Back has a 48dp target. Large text wraps without badge overlap.
Restored Orders content and assignment/cancellation logic unchanged; debug preview
controls remain in scrolling content. 141 focused tests pass (131 Orders, 10 Categories),
analyzer clean. Pixel 8 comparison, Details Back and Cart navigation passed; captures
inspected. See [header report](../MYOON_ORDERS_HEADERS.md). No backend, phone, staging,
commit or push. Stop for owner visual approval.

## 10 November 2026 — Sprint B Step 4: Order History & Details Backend

Implemented read-only, store-scoped `public.orders_list()` and `public.order_details(p_order_id)`
in proposal `supabase/proposals/012_order_history_and_details.sql`.
- Strictly authenticated: anonymous/PUBLIC calls rejected with 42501.
- Complete customer ownership isolation: customers can only view their own orders (`auth.uid() = user_id`).
- Unauthorized/missing orders safely return `{"order": null}` to prevent enumeration.
- Boutique staff can view their store orders; admins have dispute oversight.
- Delivery partner contact information is masked and projected ONLY when order status is
  `ready_for_delivery` or `out_for_delivery` with an active assignment.
- Zero write-lock contention: STABLE functions with standard read isolation.
- Verified in disposable PostgreSQL 17: 574 local test passes, 0 failures (27 Proposal 012 tests,
  2 rollback/recovery tests, 27 post-recovery retests, and 518 regression checks).
- Flutter 133 Orders tests pass; analyzer clean (0 issues).
- See [backend report](../MYOON_ORDERS_HISTORY_DETAILS_BACKEND.md).
- LOCAL-ONLY. No hosted Supabase deployment, no commit, no push. Place Order remains disabled.

## 10 November 2026 — Sprint B Step 5: Order Cancellation Backend

Implemented secure order cancellation, packing-stage cancellation review, and exactly-once stock restoration in proposal `supabase/proposals/013_order_cancellation.sql`.
- Strictly authenticated: anonymous/PUBLIC calls rejected with 42501.
- Immediate customer cancellation for `placed` and `confirmed` orders.
- Packing-stage cancellation requests require store staff/admin review (`approve`, `reject`, `escalate`).
- Terminal stages (`ready_for_delivery`, `out_for_delivery`, `delivered`) reject customer cancellation.
- Idempotent repeated cancellations return `ALREADY_CANCELLED` without duplicate stock changes or duplicate event logs.
- Pending COD payments transitioned to `voided`; cancellation rejected on `collected` payments.
- Atomic, exactly-once inventory restoration for variant (`offer_variant_stock`) and variantless (`product_offers`) items.
- Row-level lock concurrency verified with genuine overlapping sessions:
  - Race 1: Two concurrent cancellation requests; Worker 2 blocked on Worker 1's lock; Worker 1 cancelled with `stock_restored = true`; Worker 2 safely unblocked and returned `ALREADY_CANCELLED` with `stock_restored = false`.
  - Race 2: Concurrent customer cancellation and seller advancement to packing; Worker 4 blocked on Worker 3's lock; Worker 4 unblocked, detected `order_status = 'cancelled'`, and safely aborted advancement.
- Verified in disposable PostgreSQL 17: 30 Proposal 013 unit tests, 2 rollback/recovery tests, 30 post-recovery retests, 518 regression checks (Orders Foundation: 32, Cart: 82, Address: 105, Quotes: 299).
- Flutter: 133 Orders tests pass; analyzer clean (0 issues); AI system check passed (20 skills, 40 frontmatters, 565 local links).
- See [cancellation report](../MYOON_ORDERS_CANCELLATION_BACKEND.md).
- LOCAL-ONLY. No hosted Supabase deployment, no commit, no push. Place Order remains disabled.

## 10 November 2026 — Sprint B Step 6: Seller Fulfillment & Status Advancement

Implemented secure seller fulfillment and status advancement in proposal `supabase/proposals/014_seller_fulfillment.sql`.
- Strictly authenticated: anonymous/PUBLIC calls rejected with 42501.
- Strict sequential progression enforced: `placed -> confirmed -> packing -> ready_for_delivery`.
- Skipped stages and backwards transitions strictly rejected with 40001.
- Active boutique staff authorization verified via `auth.uid()` and `orders_private.is_store_staff(order.store_id)`.
- Customers, unauthenticated users, and sellers of other boutiques rejected with 42501.
- Pending or escalated packing cancellation requests block advancement to `ready_for_delivery` with 40001.
- Rejected cancellation requests permit advancement; approved cancellations transition to cancelled and permanently refuse advancement.
- Ready for Delivery boundary preserved: no automatic delivery assignments, no driver contact exposure, no transit advance.
- Idempotent retry returns `ALREADY_IN_TARGET_STATUS` without duplicate status events.
- Financial snapshots, prices, taxes, addresses, items, and COD payment state remain strictly immutable; stock unmodified during preparation.
- Row-level lock concurrency verified with genuine overlapping sessions:
  - Race 1: Two concurrent seller advancements; Worker 2 blocked on Worker 1's lock; Worker 1 committed with SUCCESS; Worker 2 safely unblocked and returned ALREADY_IN_TARGET_STATUS; exactly 1 audit event.
  - Race 2: Seller lock first vs Customer cancel (Lock Order A); Worker 4 blocked on Worker 3's lock; Worker 3 confirmed order; Worker 4 unblocked and successfully cancelled confirmed order.
  - Race 3: Customer lock first vs Seller advancement (Lock Order B); Worker 6 blocked on Worker 5's lock; Worker 5 cancelled order; Worker 6 unblocked and was rejected with 40001 (Cannot advance cancelled order).
- Verified in disposable PostgreSQL 17: 22 Proposal 014 unit tests, 2 rollback/recovery tests, 22 post-recovery retests, 575 regression checks (Cancellation: 30, History: 27, Foundation: 32, Cart: 82, Address: 105, Quotes: 299).
- Flutter: 133 Orders tests pass; analyzer clean (0 issues); AI system check passed (20 skills, 40 frontmatters, 567 local links).
- See [seller fulfillment report](../MYOON_ORDERS_SELLER_FULFILLMENT_BACKEND.md).
- LOCAL-ONLY. No hosted Supabase deployment, no commit, no push. Place Order remains disabled.

## 10 November 2026 — Sprint B Step 7A: Zone + Nearest Driver Dispatch Foundation

Implemented secure delivery zones and nearest-driver dispatch foundation in proposal `supabase/proposals/015_dispatch_foundation.sql`.
- Strictly authenticated: anonymous/PUBLIC calls rejected with 42501.
- Delivery zones: `public.delivery_zones` with PostGIS `extensions.geography(polygon, 4326)` boundary and GIST spatial index.
- Pilot dispatch rules: `public.delivery_dispatch_config` with Wave 1 (3000m, 30s TTL, max 5 riders), Wave 2 (6000m), freshness (60s).
- Rider presence contract: `public.rider_presence` with PostGIS `extensions.geography(point, 4326)` location, GIST spatial index, 60s freshness gate, heading/speed/battery telemetry, online toggle, and strict self-only updates (`auth.uid() = user_id`).
- Driver availability & eligibility: verified against 7 gates (active, verified, online, fresh <= 60s, non-busy via `delivery_assignments`, inside active zone polygon via `st_contains`, within wave radius via `st_dwithin`).
- Targeted delivery offers: `public.delivery_offers` records rider-specific offers; customer phone number and street address are strictly masked for privacy.
- Collinear ascending geodesic proof: Wave 1 correctly dispatches offers to 5 nearest riders in strict ascending distance order (498m, 1051m, 1604m, 2157m, 2710m).
- Zone containment: riders outside active polygon boundary excluded even if within radius distance (e.g., rider at 1160m excluded by southern zone boundary).
- Wave progression: Wave 2 expands radius to 6000m, filters out previously offered riders, and successfully reaches next-tier riders (Rider 6 at 4370m); wave 3 triggers `ADMIN_ESCALATION_REQUIRED`.
- RLS isolation: riders only view their own presence and offers; customers and unrelated riders cannot read driver GPS coordinates or offer lists.
- Row-level lock concurrency verified with genuine overlapping sessions:
  - Race 1: Two concurrent dispatch requests on the same order; Worker 2 blocked on Worker 1's lock in `pg_stat_activity`; Worker 1 dispatched 5 offers; Worker 2 safely unblocked and returned `WAVE_ALREADY_ACTIVE` with 0 duplicate offers.
  - Race 2: Concurrent dispatch vs customer cancellation; Worker 4 blocked on Worker 3's lock in `pg_stat_activity`; Worker 3 completed dispatch; Worker 4 unblocked and was properly rejected with `Order is ready or out for delivery and cannot be cancelled by customer`.
- Verified in disposable PostgreSQL 17: 21 Proposal 015 unit tests, 2 rollback/recovery tests, 21 post-recovery retests, 597 regression checks (Seller Fulfillment: 22, Cancellation: 30, History: 27, Foundation: 32, Cart: 82, Address: 105, Quotes: 299).
- Flutter: 133 Orders tests pass; analyzer clean (0 issues); AI system check passed.
- See [dispatch foundation report](../MYOON_ORDERS_DISPATCH_FOUNDATION_BACKEND.md).
- LOCAL-ONLY. No hosted Supabase deployment, no commit, no push. Place Order remains disabled. Rider claim/acceptance deferred to Step 7B.

## 10 November 2026 — Orders Step 7B local rider acceptance

Supplementary Proposal 016 implements atomic rider claims, broadcast conversion,
per-order/per-rider assignment uniqueness, withdrawal/admin revocation, generation-based
redispatch, immutable assignment audit and current-rider contact masking. Acceptance
keeps ready_for_delivery and does not add a primary timeline event. 817 recorded SQL
verification checks passed (84 focused, 32 concurrency assertions across eight observed
blocking races, 701 regressions); 0 failed in final runs. SQL-role simulation only,
not genuine JWT/PostgREST. Pre-existing SQL source hashes and retained Docker container
identities/states preserved. No Flutter edits, hosted access, phone use, staging/commit/push.
Step 7C not started; hosted deployment and Flutter integration require separate approval.
See [Step 7B report](../MYOON_ORDERS_RIDER_ACCEPTANCE_BACKEND.md).

## 10 November 2026 — Sprint B Step 7C: Automatic Dispatch Fallback & Notifications Foundation

Proposal 017 (`supabase/proposals/017_dispatch_fallback_and_notifications.sql`) implements the automated dispatch fallback state machine, stale offer expiration processor, bounded scheduler worker for Supabase Cron, transactional notification outbox, and FCM device token registry.
- Expiration processor (`orders_private.expire_stale_offers`): Bounded batch execution with `FOR UPDATE SKIP LOCKED`, sets status to `expired`, sets `responded_at`, and triggers notification outbox enqueueing.
- Fallback state machine (`orders_private.process_order_dispatch_fallback`): Wave 1 (3 km, 30s) -> Wave 2 (6 km, excludes Wave 1 riders) -> Admin Escalation (`public.delivery_admin_escalations`) with resolution state `pending`.
- Scheduler worker (`orders_private.cron_dispatch_worker`): Bounded `SKIP LOCKED` worker for Supabase Cron execution with transaction-scoped internal caller verification.
- Notification outbox (`orders_private.notification_outbox`) and worker (`orders_private.process_notification_outbox`): Transactional enqueueing, exponential backoff retry schedule (`(2 ^ retries) * 5s`), and abandoned status transition after 5 attempts.
- Device token registry (`public.fcm_device_tokens`): Rider/user registration and unregistration with strict self-only updates and active rider verification.
- Row-level lock concurrency verified in PostgreSQL 17 with genuine lock contention in `pg_stat_activity`:
  - Race 1: Expiration processor vs late offer claim; Worker 2 blocked on Worker 1's lock; Worker 1 committed expiration; Worker 2 safely unblocked and returned `OFFER_INACTIVE`; zero orphaned assignments.
  - Race 2: Wave 2 escalation vs late Wave 1 acceptance; Worker 4 blocked on Worker 3's lock; Worker 3 created Wave 2; Worker 4 safely unblocked and received `OFFER_EXPIRED`/`OFFER_INACTIVE`.
  - Race 3: Concurrent cron workers; `FOR UPDATE SKIP LOCKED` partitioned orders without lock collision or deadlock.
- Local verification in disposable PostgreSQL 17: 12 Proposal 017 unit test sections, 1 rollback/recovery test, 12 post-recovery retests, 9 regression suites (011, 012, 013, 014, 015, 016 fixtures/main/edge, Cart, Address, Quotes) all passed with 0 failures.
- Flutter: 133 Orders tests pass; analyzer clean (0 issues); AI system check passed (20 skills, 40 frontmatters, 570 local links).
- LOCAL-ONLY. No hosted Supabase deployment, no commit, no push. Place Order remains disabled. No real FCM credentials created. See [dispatch fallback report](../MYOON_ORDERS_DISPATCH_FALLBACK_BACKEND.md).



## 10 November 2026 — Orders Step 7D verified boutique handover (LOCAL ONLY)

Proposal 018 adds distinct boutique/rider acknowledgment with a five-minute verification
window, immutable pickup receipt and one ready_for_delivery -> out_for_delivery event.
COD, GST, totals and stock remain unchanged; ordinary post-pickup release is blocked.
A reproduced 017 scheduler GUC spoof was fixed through a separately ungranted engine
and authenticated staff guard. 918 recorded checks passed, 0 failed: 77 new focused
checks, 32 assertions across eight observed blocking races, 809 prior regressions.
SQL-role simulation only; not JWT/PostgREST acceptance. Existing SQL and containers
preserved. Notification-client permission gaps and scheduler/outbox follow-ups are
explicitly documented; no live notification readiness claim. No Flutter, phone,
hosted access, live Cron, delivery completion, COD collection, staging/commit/push.
Separate approval required before hosted deployment or delivery completion.
See [Step 7D report](../MYOON_ORDERS_VERIFIED_HANDOVER_BACKEND.md).


## 10 November 2026 — Orders Step 7E verified delivery/COD (LOCAL ONLY)

Proposal 019 adds customer-only short-lived hashed delivery codes, independent customer
cash-tender attestations, exact-amount rider confirmation, immutable COD receipts,
atomic Delivered/assignment release/contact masking, read-only receipt recovery and
append-only exception requests. No settlement/reconciliation or real cash handling.
1,055 recorded checks passed, 0 failed: 129 new focused checks, 40 assertions across
ten observed overlapping-session cases, 886 prior Orders/Pickup/Dispatch/Checkout/
Cart/Address regressions. Authentication is SQL-role simulation, not JWT/PostgREST.
Proposals 011-018, existing migrations, containers and unrelated changes preserved.
Known notification permissions, FCM ownership, scheduler lock inversion, future-dated
presence and legacy 40001 findings remain documented; no hosted/live readiness claim.
No Flutter, phone, hosted access, live Cron/FCM, Place Order activation, staging/commit/push.
Stopped after local verification. Hosted deployment/live integration require separate approval.
See [Step 7E report](../MYOON_ORDERS_VERIFIED_DELIVERY_COD_BACKEND.md).


## 10 November 2026 — Orders Step 7F security/reliability hardening (LOCAL ONLY)

Proposal 020 fixes notification/helper authorization, token ownership and explicit
one-time account transition, order-first expiration/fallback locking, shared GPS/time
validation, permanent 55000 business errors, stable sanitized outbox IDs and audited
admin abandonment recovery. No broad client worker/private-table grants.
Baseline tests reproduced a real expiration/claim 40P01 deadlock; final fourteen genuine
overlap scenarios passed without deadlocks. 1,161 recorded checks passed, 0 failed:
90 new focused checks, 56 concurrency assertions, 1,015 prior regressions (four explicit
compatibility variants preserve historical tests). Actual JWT/PostgREST remains pending.
Prior proposals/migrations, containers and unrelated local work preserved. No hosted
access/deployment, Cron/FCM activation, Flutter/phone changes, staging/commit/push.
Local hardening PASS; hosted deployment HOLD pending exact artifact approval, preflight,
private API configuration, genuine authenticated acceptance and secure client/transport
integration. No production or exactly-once external-delivery readiness claim.
See [Step 7F report](../MYOON_ORDERS_SECURITY_RELIABILITY_HARDENING.md).


## 10 November 2026 — Orders Step 7G genuine local JWT/PostgREST acceptance

Fresh isolated PostgreSQL + GoTrue + PostgREST services issued actual synthetic Auth
JWTs and exercised the six-stage COD order lifecycle over HTTP. 207 API-phase checks
passed (including supporting SQL integrity observations); 2 transient HTTP-envelope
checks remain blocked: PostgREST 14.18 internally retries genuine 40001/40P01 conflicts
and returns HTTP 200. Bounded client retry acceptance is therefore NOT verified.
Separate network-none SQL regressions: 1,105 assertions passed, 0 failures.
Customer/seller/rider/admin authorization, ownership, contact masking, token capability
transfer and admin-only recovery passed. Customer notification isolation used explicit
synthetic outbox fixtures; it is not proof of automatic customer notification generation.
31 existing migration/proposal hashes and 31 prior container identities/running states
were preserved. All new services/evidence retained. No hosted access, Flutter/phone edits,
staging, commit or push. CONDITIONAL PASS; complete Step 7G/hosted activation remains HOLD.
See [Step 7G report](../MYOON_ORDERS_LOCAL_JWT_POSTGREST_ACCEPTANCE.md).

## 10 November 2026 — Orders Step 7H PostgREST conflict & retry compatibility (LOCAL ONLY)

Upstream PostgREST PR #4222 (released in v16.0+, tested on pinned v16.5) switches
transaction execution to SQL.transactionNoRetry, fixing internal retries for both
40001 and 40P01 with no new config flags. In a fresh isolated local stack running
PostgREST 14.18 and 16.5 side-by-side against identical Proposals 011–020, 131 checks
passed: v14.18 reproduced internal server retries (HTTP 200, multi-wave unbounded retry
proven), while v16.5 immediately returned HTTP 500 JSON envelopes for genuine 40001 and
40P01 conflicts with clean rollback and verified bounded client retry (max 2 retries),
HTTP timeout recovery and p_request_id UUID reuse idempotency. Step 7G acceptance gates
are PASS on PostgREST 16.5 and BLOCKED BY RUNTIME on 14.18; historical Step 7G artifacts
(92 files), 31 SQL hashes and 35 prior containers preserved unchanged. Hosted deployment
and Flutter Place Order remain HOLD pending hosted runtime preflight and owner approval.
See [Step 7H report](../MYOON_ORDERS_POSTGREST_COMPATIBILITY.md).

## 10 November 2026 — Orders Step 7I PostgreSQL 18 compatibility validation (LOCAL ONLY)

Evaluated official PostgreSQL 18.6 (Debian 18.6-1.pgdg13+2, image digest sha256:e3d24f6906...)
in a fresh isolated container environment. Docker volume mount breaking change in 18+ (PR #1259)
was accommodated by mounting tmpfs to /var/lib/postgresql instead of /var/lib/postgresql/data.
Supabase registry search confirmed 0 PostgreSQL 18 distributions exist (latest is 17.11.0.018);
evaluation used official community 18.6 with PostGIS 3.7.0, pg_cron 1.6 and local Supabase shim.
All 9 baseline migrations (001–009) and 11 proposals (011–020) applied with 100% success. Full
SQL regression suite passed: 1,105 assertions across 24 suites, 0 failures. Concurrency validated:
genuine 40001 serialization conflict detected, genuine 40P01 deadlock detected, and concurrent
customer cancellation restored stock exactly once (50 -> 52). PostgREST 16.5 and GoTrue v2.197.0
ecosystem connectivity verified (OpenAPI root, authenticated orders_list, and 75 GoTrue migrations
passed with HTTP 200). Performance benchmarks showed parity (~150-250 ms across spatial and JSON
queries). Target recommendation: stay on Supabase PostgreSQL 17.11 with PostgREST 16.5 for hosted
production; PostgreSQL 18 is 100% forward-compatible for future upstream Supabase releases. All
39 prior containers, 31 SQL migration/proposal hashes and 120 prior evidence files were preserved
untouched. Hosted deployment and Flutter Place Order remain HOLD.
See [Step 7I report](../MYOON_ORDERS_PG18_COMPATIBILITY.md).

## 10 November 2026 — Orders Step 7J hosted preflight & migration packaging (READ-ONLY + LOCAL)

Claude. Owner authorized read-only hosted inspection (metadata + SELECT-only) in chat. Hosted
wearnow-customer-dev: PostgreSQL 17.11 (17.11.0.003), **PostgREST 14.18** (from the authenticator
connection name; OpenAPI root version UNKNOWN), exposed schemas public/graphql_public, 9 migrations
matching the repository, no Orders objects or name collisions, pg_cron/pg_net not installed, Free
plan with restorable backups UNKNOWN. Proposed bundle supabase/deployments/orders_stage3_v1
(sha256 82c6387c…e70968): proposals 011–020 byte-identical in one guarded transaction with a
post-check; guarded emergency rollback script. Local verification in two fresh network-none
17.11.0.006 containers: 33/33 checks, 24 suites / 1,105 assertions / 0 failures, schema equal to
individually applied proposals, 631 baseline objects unchanged, failure and rollback paths proven.
Note: 15 orders_private helper/trigger functions keep default PUBLIC EXECUTE (not API-reachable).
Recommendation: NO-GO until owner decides on PostgREST 14.18 retry behaviour, a manual logical
backup and the deployment channel; COD, Cron, FCM and Flutter Place Order remain HOLD. No hosted
writes, Flutter/phone changes, commits or pushes; 31 SQL hashes and 43 prior containers preserved.
See [Step 7J report](../MYOON_ORDERS_HOSTED_PREFLIGHT_PACKAGING.md).
Owner decision (10 Nov 2026, chat): wait for hosted PostgREST 16.x; Orders hosted deployment stays HOLD until a repeat read-only preflight shows 16.x. No upgrade is to be attempted by agents.

## 10 November 2026 — Step 7K offline Flutter Orders verification complete (PASS)

Step 7K verification concluded with zero test or analysis failures:
- 42-file checkpoint under artifacts/orders_flutter_offline_7k/checkpoint/ and worktree preserved.
- Focused test suite: 418 passed, 0 failed across test/features/orders, checkout, cart, app.
- Static analysis: flutter analyze --no-pub lib test clean (0 issues, 13.5s).
- Full Flutter test suite: 1,146 passed, 0 failed (03:09).
- Direct detail loading during history failure & tracking retry invalidation verified (13/13 passed).
- Preview isolation (!kDebugMode, !isConfigured, account == null) and account-switch generation guards verified.
- 31/31 SQL migration/proposal files bit-for-bit identical; 39 Docker containers preserved.
- Pixel 8 emulator-5554 screenshots captured under docs/screenshots/myoon_orders_headers/ (3 files).
- Documentation validator: scripts/ai/Test-AiSystem.ps1 PASS (20 skills, 40 frontmatters, 588 links).
- Play Store release-readiness gaps audited (7 gaps documented; no release config changed).
- Place Order remains disabled; hosted Supabase deployment remains on HOLD.
See [Step 7K verification report](../MYOON_ORDERS_OFFLINE_7K_VERIFICATION.md).

## 10 November 2026 — Payments Phase P1: Online Payment Architecture (AUDIT & DESIGN ONLY)

Architecture proposal for MYOON digital payment gateway (UPI, Cards, Net Banking, COD):
- Provider evaluation: Razorpay recommended (Route marketplace split, mature Flutter SDK, seamless test mode); Cashfree supported as hot-standby secondary.
- Decoupled server-authoritative lifecycle: 10-step flow separating payment authorization from order creation without distributed database transactions.
- Critical race resolution: Bounded stock reservations (12 min TTL) protect inventory during user payment; automated compensating refund engine immediately voids/refunds charges if stock is lost due to post-expiry authorization.
- Security architecture: Zero gateway secrets in Flutter/public tables; cryptographically verified webhook inbox (HMAC-SHA256); strict idempotency on client request_id and provider_order_id.
- Roadmap: P2 (Backend SQL & state machine), P3 (Flutter integration), P4 (Sandbox testing), P5 (Settlement/reconciliation).
- Restrictions honored: Zero database modifications, zero hosted Supabase calls, zero Flutter changes, zero Git commits or pushes.
- Stopped for owner review before starting Phase P2.
See [Phase P1 report](../MYOON_ONLINE_PAYMENTS_ARCHITECTURE.md).

## 10 November 2026 — Payments Phase P2: Secure Online Payment Backend Complete (LOCAL PASS)

Codex. Local-only backend implementation and database verification of Proposal 021 (`supabase/proposals/021_online_payments_foundation.sql`):
- Reconciled P1 design defects: nullable initial `provider_order_id` on `payment_attempts` with partial unique index, allowing pre-order attempt initialization before provider calls.
- Bounded inventory reservations: `orders_private.stock_reservations` with 12-minute default TTL; `orders_private.create_cod_order` updated to account for active reservations, preventing inventory sniping and race conditions between online and COD checkout.
- Failsafe compensation path: if payment confirmation arrives after reservation expiration and item stock was lost to another customer, system strictly refuses to create an unfulfillable order, sets attempt to `reconciliation_failed`, and automatically enqueues a full refund in `public.payment_refunds` with reason `INVENTORY_UNAVAILABLE_AFTER_PAYMENT`.
- Webhook inbox: `orders_private.payment_webhooks` with `(provider, event_id)` deduplication and strict cryptographic signature enforcement.
- Online order cancellation: cancelling an online-paid order in early stages enqueues a refund in `public.payment_refunds`, updates `order_payments` to `refund_pending`, and restores stock with exactly-once idempotency.
- Marketplace settlements: `orders_private.store_settlements` computes platform commission (10%) and net boutique payouts.
- Local verification: isolated container `myoon-payments-20261110194531` (`--network none`, tmpfs, PostgreSQL 17.11). 80 online payment assertions across 12 test suites and 445 regression assertions across 5 core suites (total 525 assertions) passed with 100% success and 0 failures.
- Zero hosted touches, zero client secrets, no Flutter UI changes, Place Order remains disabled, hosted deployment on HOLD.
See [Phase P2 verification report](../MYOON_ONLINE_PAYMENTS_P2_VERIFICATION.md).

## 10 November 2026 — Payments P3 offline Flutter integration

Provider-neutral PaymentRepository and isolated offline scenarios added. Existing Checkout
Payment section presents UPI/card/net banking/COD only in authorized debug preview; configured
or signed-in sessions retain unavailable integration. Client callbacks remain pending verification;
fictional verification/refund states never mutate Cart, Orders, server quotes or real money.
Full Flutter: 1,160 passed; analyzer clean. Fourteen new payment tests cover scenarios, UUID replay,
account switching and narrow layouts. All 123 existing SQL files unchanged. No hosted/phone/database
operations, SDK, packages, real Place Order, Git commit or push. Cashfree Easy Split is the owner's
conditional first sandbox candidate; do not silently activate P2's Razorpay default.
STOP for owner UI review before P4. See [P3 report](../MYOON_PAYMENTS_P3_OFFLINE.md).

## 10 November 2026 — Payments P3 requested UI polish

Distinct QR/card/bank icons; turquoise selected border/fill/radio; fixture amount removed
from status copy. Place Order is grey, locked and genuinely disabled; prior demo-only
validation remains on a clearly named preview-review link. No payment/backend behavior
or totals changed. Payment tests 14/14; Checkout regressions 149/149; analyzer clean.
Owner visual approval still pending before P4. See [polish report](../MYOON_PAYMENTS_P3_UI_POLISH.md).

## 10 November 2026 — Payments Phase P4A: Cashfree Readiness & Backend Hardening (LOCAL PASS)

Codex. Local-only backend hardening and database verification of Proposal 022 (`supabase/proposals/022_online_payments_cashfree_hardening.sql`):
- Authoritative audit of Cashfree PG Orders API, `payment_session_id`, `flutter_cashfree_pg_sdk`, HMAC-SHA256 Base64 webhook signatures, refund idempotency and cumulative caps, and Easy Split marketplace settlements.
- Additive Proposal 022 implemented: dedicated `payment_session_id` storage with customer access, cumulative refund cap trigger (`orders_private.validate_refund_amount_limit`) preventing over-refunding, terminal status reconciliation protection (`failed`, `cancelled`, `manual_review_required`), and multi-gateway provider configuration (Cashfree preferred, Razorpay retained).
- 4 genuine multi-session concurrency contention scenarios verified via background `psql` processes (Online vs COD final item contention, 2 simultaneous online checkouts for 1 item, duplicate concurrent webhook race, failed transaction rollback & lock release).
- Regression suite: 536 passed SQL assertions across 7 test suites (80 online payments foundation, 14 hardening, 55 atomic COD, 29 cancellation, 27 history, 32 foundation, 299 checkout quotes) with 0 failures in container `myoon-payments-20261110194531` (`--network none`).
- Zero hosted touches, zero Flutter changes, zero historical migrations/proposals modified. Place Order remains disabled, hosted deployment on HOLD.
- GO confirmed for Phase P4B sandbox integration upon owner authorization. See [Phase P4A report](../MYOON_PAYMENTS_P4A_CASHFREE_READINESS.md).

## 10 November 2026 — Payments Phase P4B1: Final Sign-Off Corrections & Hardening (COMPLETE)

Codex. Local mock provider, trusted backend adapter, webhook validation, and advanced security/concurrency suite sign-off corrections:
- Cashfree Flutter SDK Comparison: evaluated `flutter_cashfree_pg_sdk` v2.1.9 vs currently active `v2.4.0+52`. Recommended pinned version `^2.4.0+52` for Dart 3, Android 16, 16 KB memory page compatibility, and iOS 13+. Package not added to `pubspec.yaml` pending owner authorization.
- Pinned Cashfree API Version: officially pinned `2023-08-01` across order creation, status polling, and webhook delivery to avoid breaking settlement changes in `2026-01-01`.
- Corrected Cancellation Contract: eliminated client-side fabricated `customerCancelled`. The repository now preserves authoritative database status (`order_created` / `completed` -> `verifiedSuccess`, `failed` -> `failed`, `expired` -> `timedOut`, `initiated` / `pending` preserved as `awaitingAction` / `pendingVerification`).
- Bearer JWT & Security Hardening: enforced HS256/RS256 Bearer JWT authentication on all payment endpoints (`/api/payments/create-order`, `/api/payments/status/:id`, `/api/payments/reconcile-status/:id`). Enforced RLS account-scoped authorization, server-only credentials (`CASHFREE_CLIENT_ID` / `CASHFREE_CLIENT_SECRET`), and 12-minute payment session TTL.
- Delayed Webhooks & Safe Recovery: replaced fixed 300-second drop policy with Active Gateway Verification Fallback. Retried webhooks (> 300s old) with valid HMAC signatures trigger direct authenticated gateway queries (`GET /pg/orders/{order_id}/payments/{payment_id}`) before reconciliation, safely handling retries after server downtime without weakening replay protection.
- Mock Server Schema Alignment: updated `scripts/payments/cashfree-mock-server.mjs` with official Cashfree entity structures (`order`, `payment`, nested `payment_method.upi`).
- Sandbox & Production KYC Onboarding: documented official prerequisites (instant sandbox simulation vs RBI Payment Aggregator compliance: COI, GSTIN, Company PAN, Director KYC, bank proof, website policies, Easy Split merchant onboarding).
- Automated Test Suite Evidence:
  - Node.js Integration Suite (`scripts/payments/test-cashfree-integration.mjs`): **11 / 11 suites passed**.
  - PostgreSQL Regression Suite (`supabase/tests/online_payments_run_local_only.ps1`): **555 passed assertions across 8 SQL suites**, 0 failures in container `myoon-payments-20261110220330` (`--network none`).
  - Flutter Analyzer: **No issues found** in `lib` and `test`.
  - Flutter Checkout Test Suite (`test/features/checkout`): **149 / 149 tests passed**.
  - AI System Documentation Validator (`scripts/ai/Test-AiSystem.ps1`): **Passed** (20 skills, 40 frontmatters, 604 links).
- Zero modifications to Proposals 011–022. Place Order remains disabled, hosted deployment on HOLD.
- STOP for owner approval before Phase P4B2. See [Phase P4B1 Sign-Off Report](../MYOON_PAYMENTS_P4B1_SIGN_OFF_CORRECTIONS.md).

## 10 November 2026 — Payments Phase P4B2: Cashfree Sandbox Integration & Acceptance (LOCAL PASS)

Codex. Cashfree sandbox integration, backend webhook/recovery hardening, Flutter repository preparation, and 14-scenario acceptance verification:
- Stage 1 Preflight: verified `flutter_cashfree_pg_sdk` versions `2.4.0+52`, `2.5.0+53`, and `2.6.0+54` (recommended pin: `2.6.0+54`) and Cashfree Payments API versions `2023-08-01` and `2025-01-01` (pinned default: `2025-01-01`, backward-compatible with `2023-08-01`). Confirmed no live Cashfree sandbox credentials are configured in the workspace; documented minimum server-only env vars (`CASHFREE_APP_ID`, `CASHFREE_SECRET_KEY`, `CASHFREE_API_VERSION`, `SUPABASE_JWT_SECRET`), webhook endpoint (`POST /api/webhooks/cashfree`), and Android/iOS UPI `<queries>` / `LSApplicationQueriesSchemes`.
- Stage 2 Trusted Backend Hardening (`scripts/payments/myoon-payment-server.mjs` & `scripts/payments/cashfree-mock-server.mjs`):
  - Enforced `assertSandboxOnly()` blocking `api.cashfree.com` and `cfsk_ma_prod_` credentials.
  - Enforced actual Supabase Auth JWT verification (`HS256`, `typ: JWT`, UUID `sub`, `aud: authenticated`, `role: authenticated`, numeric `exp > now`, `nbf <= now`) and removed unauthenticated `x-user-id` fallback.
  - Fixed ingested-but-unprocessed webhook bug: `orders_private.ingest_verified_webhook` inserts rows with `processed = false`. `myoon-payment-server.mjs` now only treats `ALREADY_PROCESSED` as completed when `recordRes.processed === true`, re-processes ingested-but-unprocessed events on retry, and atomically updates `processed = true` inside the reconciliation transaction.
  - Enforced active gateway verification (`GET /pg/orders/{id}/payments/{cf_payment_id}`) before calling `orders_private.reconcile_captured_payment`, immediate stock reservation release on verified `FAILED`, reservation expiry (`POST /api/payments/expire-reservations`), and gateway refund execution (`POST /api/payments/refunds/:attempt_id`).
- Stage 3 Flutter Preparation (`lib/features/payments/cashfree_payment_repository.dart`):
  - Implemented `CashfreeSandboxPaymentRepository` and `HttpCashfreeBackendTransport` conforming to `PaymentRepository` without adding packages to `pubspec.yaml` or modifying `CheckoutScreen`.
  - Kept live sandbox adapter disabled by default (`cashfreeSandboxEnabledProvider = false`).
  - Enforced that `clientCallback` never directly sets `verifiedSuccess` without server confirmation (`order_created`) and `cancel` (customer closing sheet) never fabricates `customerCancelled` or `failed`.
- Stage 4 Acceptance & Regression Verification:
  - Node.js P4B2 Sandbox Acceptance Suite (`scripts/payments/test-cashfree-integration.mjs`): **12 / 12 suites passed** (covering all 14 required Stage 4 scenarios).
  - Flutter Checkout & Payment Test Suite (`test/features/checkout`): **162 / 162 tests passed** (including 13 new `cashfree_payment_repository_test.dart` tests).
  - Local PostgreSQL Regression Suite (`supabase/tests/online_payments_run_local_only.ps1 -Regression`): **555 / 555 assertions passed** in isolated container `myoon-payments-20261110220330` (`--network none`).
  - Static Analysis & Formatting: `flutter analyze lib test` clean (0 issues); `dart format` clean (0 changes).
- Zero hosted touches, zero changes to Proposals 011–022, Place Order remains disabled.
- STOP for owner review and authorization of live Cashfree TEST credentials and SDK package installation. See [Phase P4B2 Report](../MYOON_PAYMENTS_P4B2_CASHFREE_SANDBOX.md).

## 10 November 2026 — Payments Phase P4B3: Cashfree Flutter SDK Installation & Verification (LOCAL PASS)

Google Antigravity. Owner-approved local SDK installation, native bridge implementation, and emulator smoke testing:
- Added `flutter_cashfree_pg_sdk: 2.6.0+54` to `pubspec.yaml` (clean dependency resolution with transitive `js: 0.6.7`, zero package conflicts).
- Added Android 11+ (`API 30+`) package visibility UPI intent `<queries>` block to `android/app/src/main/AndroidManifest.xml`.
- Implemented `OfficialCashfreeSdkBridge` in `lib/features/payments/cashfree_payment_repository.dart` wrapping `CFPaymentGatewayService`, `CFSessionBuilder`, and `CFWebCheckoutPaymentBuilder` with mandatory `CFEnvironment.SANDBOX`. SDK callbacks resolve to `CashfreeSdkSheetResult` and trigger backend verification via `clientCallback` or `cancel` — never directly marking payments successful.
- Preserved `cashfreeSandboxEnabledProvider = false` by default, keeping existing approved Checkout UI untouched.
- Full verification: `flutter build apk --debug` PASSED (112.4s, `app-debug.apk`), Pixel 8 emulator integration test (`WearNow_Pixel_8_API_36` / `emulator-5554`) PASSED with all screenshots captured, full Flutter test suite PASSED (**1,178 / 1,178 tests**), Checkout suite PASSED (**167 / 167 tests**), PostgreSQL regression suite PASSED (**555 / 555 assertions** in `myoon-payments-20261110220330`), static analysis clean (`flutter analyze lib test`), formatting clean (`dart format`), and AI documentation validator PASSED.
- Zero modifications to Proposals 011–022, zero hosted touches, zero Cashfree credentials in code/Git, Place Order remains disabled.
- STOP for owner review before real Cashfree TEST transactions. See [Phase P4B3 Installation Report](../MYOON_PAYMENTS_P4B3_SDK_INSTALLATION.md).

## 10 November 2026 — Payments Phase P4B4A: Cashfree Live Sandbox Preflight & Security Audit (LOCAL PASS)

Codex / Google Antigravity. Preflight preparation and security verification for real Cashfree TEST-environment acceptance:
- Supabase Auth JWT Verification Contract:
  - Supported verified signature algorithms: `HS256` (HMAC-SHA256) and `RS256` (RSA-SHA256 with 2048-bit key) using native Node.js crypto.
  - Implemented dynamic key rotation supporting `{ [kid]: publicKey }` mapping in `myoon-payment-server.mjs`.
  - Enforced fail-closed validation on mismatched algorithms (algorithm confusion defense), unknown `kid`, expired tokens (`exp`), not-before tokens (`nbf`), issuer mismatch (`iss`), non-UUID `sub`, and non-authenticated `aud`/`role`.
- HTTP Endpoint Authorization & Replay Defense:
  - `/api/payments/create-order`: strictly authenticated, sets PostgreSQL `request.jwt.claim.sub`, validates quote ownership, rejects client-supplied amounts, enforces `request_id` idempotency.
  - `/api/payments/status/:id` and `/api/payments/reconcile-status/:id`: account-scoped, debounces terminal states, actively queries gateway before order creation.
  - `/api/payments/expire-reservations`: guarded by `CRON_SECRET` (`x-cron-secret` or `Authorization: Bearer <secret>`), loopback fallback, forbidden to external callers.
  - `/api/payments/refunds` and `/api/payments/refunds/:attempt_id`: account-scoped refund execution and cross-account isolation.
  - `/api/webhooks/cashfree`: byte-level raw buffer HMAC-SHA256 signature verification, `x-webhook-timestamp` freshness check, deduplicated via `orders_private.payment_webhooks` `(provider, event_id)`, recovers unhandled events.
- Sandbox Isolation & Environment Configuration:
  - Prepared `.env.sandbox.example` with sanitized placeholders. Updated `.gitignore` to track example while keeping actual `.env.sandbox` files strictly ignored. Zero credentials in Git or logs.
  - Confirmed database container `myoon-payments-20261110220330` runs isolated with `--network none` via Unix socket `/var/run/postgresql`. Zero traffic to hosted Supabase.
- Webhook Tunnel & Client Platform Compatibility:
  - Restricted HTTPS webhook tunneling plan designed (tunneling strictly `POST /api/webhooks/cashfree` with zero management port exposure).
  - Pinned `flutter_cashfree_pg_sdk: 2.6.0+54` and `js: 0.6.7` in `pubspec.lock`.
  - Android verified (`compileSdk 36`, `minSdk 24`, Java 17, UPI intent `<queries>` declared).
  - iOS requirements documented (iOS 13.0+, `LSApplicationQueriesSchemes`).
- Automated Verification & Regression Evidence:
  - Cashfree Integration Test Suite (`scripts/payments/test-cashfree-integration.mjs`): **13 / 13 suites passed** (100%), including RS256, key rotation, algorithm confusion defense, and maintenance cron secret protection.
  - Flutter Analysis: `flutter analyze lib test` ran in 5.2s: **0 issues found**.
  - Flutter Checkout Test Suite (`test/features/checkout`): **167 / 167 tests passed**.
  - PostgreSQL Regression Suite (`supabase/tests/online_payments_run_local_only.ps1 -Regression`): **555 / 555 assertions passed** across Proposals 021 and 022 and core regressions.
  - AI Documentation Validator (`scripts/ai/Test-AiSystem.ps1`): **PASSED** (20 skills, 40 frontmatters, 610 links).
- Restrictions Strictly Maintained:
  - No external Cashfree services contacted.
  - No merchant credentials stored or requested.
  - Place Order remains disabled in the Flutter customer app.
  - Hosted Supabase deployment remains on HOLD.
  - No changes to historical Proposals `011`–`022`.
- GO/NO-GO Recommendation:
  - **LOCAL ARCHITECTURE & CODE READINESS: GO**
  - **EXTERNAL CONNECTIVITY: NO-GO PENDING OWNER AUTHORIZATION**
- STOP for owner review before Phase P4B4B. See [Phase P4B4A Preflight Report](../MYOON_PAYMENTS_P4B4A_SANDBOX_PREFLIGHT.md).







## MYOON AI Stylist V1

The reference-led Stylist frontend is ready for owner visual review. Existing Cart, wishlist and Product Details navigation are reused. Stylist recommendations now use the canonical Home ProductCard in a horizontal carousel. On 11 November 2026, `StylistMessageComposer` was refined to feature continuous idle rotation immediately upon screen mount (asynchronous multi-cycle: 8s primary Layer 2, 11s secondary Layers 0/1, 9.5s inner Layer 3), vivid saturated brand colors (`#433B88` Blueberry Purple and `#00A8A8` Turquoise with `#B7B9E6` Soft Lavender transitions), crisp 2dp border, and decoupled 400ms focus/unfocus intensity bloom without phase resets (15/15 focused tests, 0 analyzer issues, debug APK and Pixel 8 captures/recordings verified). The local repository matches catalog items and the conversation resets when the account changes. Real AI integration requires separate approval. See [implementation and verification](../MYOON_AI_STYLIST_V1.md).

## MYOON Customer Account / Profile V1

Completed on 11 November 2026. Minimal, functional Profile section aligned with owner requirements:
1. **Simplified UI**: 6 dead mock items removed. Retained only: Profile Header, My Orders (`/orders`), Saved Addresses (`/account/addresses`), Wishlist (`/wishlist`), Help & Support (`/account/help`), Privacy and Account (`/account/settings`), and Log Out.
2. **Supabase Profile Backend**: Connected to existing Supabase session and `public.profiles` (`20261029172036_create_profiles.sql`). Domain model `CustomerProfile`, repository interface `ProfileRepository`, `SupabaseProfileRepository` (RLS `update (display_name)` where `auth.uid() = id`, 1–120 chars constraint), and `PreviewProfileRepository`.
3. **State Management**: `accountProfileProvider` refactored as `AsyncNotifierProvider<AccountProfileController, CustomerProfile?>`, listening to `authStateChanges` with cache teardown on account switch / logout.
4. **Edit Profile**: `EditProfileScreen` wired to `updateDisplayName`, read-only verified email/phone, unsaved change discard protection.
5. **Privacy & Account**: Rebranded `SettingsScreen` with verified legal URLs (`AppConfig.termsUrl`, `AppConfig.privacyUrl`), RLS customer isolation documentation, and statutory GST 7-year invoice retention notice for account deletion (audited launch blocker).
6. **Verification**: 1,197 / 1,197 full test suite passed (100%), 0 analyzer issues, debug APK and Pixel 8 emulator-5554 captures verified under `docs/screenshots/account_v1/`. Zero modifications to checkout, payments, or hosted deployment. STOP for owner visual review.

## 12 November 2026 — Store & Nearby release hardening (Stage 1)

Claude. Evidence, root causes, files and backend blockers: [report](../MYOON_STORE_NEARBY_RELEASE_HARDENING.md); lightweight summary in [AI_HANDOFF](../AI_HANDOFF.md). STOP for owner review before Stage 2.

## 12 November 2026 — Orders Stage 2A preflight & Flutter integration

Claude. Read-only hosted preflight: PostgREST **14.18** (authenticator `application_name`),
all other Orders bundle prerequisites pass; owner 16.x gate fails, so hosted Orders stays HOLD.
Local `SupabaseOrdersRepository` (read-only `orders_list`/`order_details`, flag
`MYOON_ORDERS_BACKEND`, default off) with explicit unavailable state. Nothing deployed,
nothing committed; Place Order and Cashfree untouched. See
[Stage 2A report](../MYOON_ORDERS_STAGE2A_PREFLIGHT_INTEGRATION.md). STOP before deployment.

## 12 November 2026 — Orders Stage 2B contract hardening (LOCAL ONLY)

Claude. Flutter Orders parser now accepts Proposal 021 payment methods/refund states
(unknown values never read as paid; malformed still fails closed). New LOCAL Proposal 023
`customer_order_details` (owner-only details; `order_details` seller/admin access unchanged),
21-assertion suite passed twice in a no-network container. 1310/1310 Flutter tests, analyze
clean. Nothing deployed or committed; flag still off. See
[Stage 2B report](../MYOON_ORDERS_STAGE2B_CONTRACT_HARDENING.md). STOP for review.

## 12 November 2026 — Stage 3 release acceptance on physical device

Claude. Release APK (dev config + Home/Product/Cart/Address/Quote flags, Orders off) on the
owner's vivo V2117: 21 flows passed (quote READY with GST, coverage denial, display name,
logout/restart; email and Google sign-in owner-reported). Fixed 3 preview-copy defects (Store
Details footer, Home and Product Details cart labels). 1315/1315 tests, analyze clean. Conditional
V1 frontend sign-off for internal use. See [Stage 3 report](../MYOON_STAGE3_RELEASE_ACCEPTANCE.md).

## 12 November 2026 — Foreground GPS shopping location

Claude. "Use Current Location" (geolocator 14.1.2, foreground coarse/fine only) feeds the existing
`LocationSelected` → live catalog RPCs; distances stay server-side for verified stores only.
Coordinates rounded (~110 m), memory-only, reset on identity change. Emulator: granted, approximate,
denied, services-off passed with live `search_stores` nearest-first ordering; timeout unit-tested.
1345/1345 tests, analyze clean, release APK built. Phone not used. See
[GPS report](../MYOON_GPS_SHOPPING_LOCATION.md). STOP for review.
