# New WearNow Supabase authentication foundation — 28–29 October 2026

## Setup status and approval boundary
Connected-account inventory exposed only the inactive legacy compatibility project.
No dedicated NEW development project was visible. No legacy keys/schema/data were
read or reused. No project, hosted user, provider configuration or schema created.
Proposed next resource: `wearnow-customer-dev`, Mumbai/ap-south-1, dedicated to this
new app. Owner must approve organization/plan/cost and creation first. Schema
application requires separate explicit approval of the reviewed SQL proposal.

## Local implementation
- supabase_flutter 2.18.3 SDK and HTTP mock-test dependency only. No Firebase.
- main.dart initializes SDK only with an approved new-project configuration.
  No configuration means the existing disconnected preview adapter remains.
- core/config/supabase_config.dart validates HTTPS/project-ref matching and an
  sb_publishable_ key, rejects the known legacy project and all secret/JWT keys.
  No real configuration/credentials are checked in. Config errors fail closed.
- config/supabase.dev.example.json is a blank template; copy outside version
  control, populate only AFTER approval, and run:
  `flutter run --dart-define-from-file=<private-new-dev-json> -d emulator-5554`.
  Never put secret/service-role keys or SMS/Google/SMTP secrets in this file.
- SupabaseAuthRepository implements the existing AuthRepository: email registration,
  password login, SMS OTP send/verify, OAuth browser launch, recovery and logout.
  A returned signup user without a session never becomes AuthAuthenticated.
- Riverpod AuthController observes SDK sessions, supplies loading/sanitized errors,
  and preserves preview behavior when unconfigured. Account already reads the
  repository stream and uses its signOut. The real-mode root ProviderScope resets
  on identity changes to prevent cross-customer reuse of local cached app data.
- Auth router refreshes on repository events. Connected-mode guests cannot enter
  shopping, including debug Home access. Recovery sessions are restricted to the
  existing password screen. Signed-in users leave login for Home. Reset requires
  a recovery event plus a valid session; arbitrary legacy oobCode is ignored.
- SDK supplies persistent session storage/refresh and PKCE callback handling.
  Android callback: com.wearnow.customer.dev://auth/callback, Flutter built-in
  deep-link routing disabled so SDK handles auth codes. INTERNET permission added;
  Android backups disabled to avoid backing up session storage. iOS/web callback
  setup is NOT configured/tested by this Android phase.
- Approved screen layouts remain intact. Only action/session wiring and necessary
  truthful OTP/recovery text changed. Google adds explicit same-email linking
  consent and remains gated until SUPABASE_GOOGLE_LINKING_REVIEWED is enabled.
  No app-level merge or linkIdentity calls. Supabase's automatic linking behavior
  must be accepted/reviewed before enabling Google. Already-signed-in OAuth is denied.

## Profiles proposal — not applied
supabase/proposals/001_profiles.sql creates public.profiles: UUID FK to auth.users
with cascade deletion, optional display_name <=120 characters, created_at and
updated_at timestamps. RLS owner SELECT/UPDATE use auth.uid() = id, including
WITH CHECK. Authenticated clients can update only display_name; no insert/delete
permission. Anonymous clients have no table access. A locked-search-path,
SECURITY DEFINER auth.users insert trigger creates the profile; clients cannot
execute it. Metadata is used only for display text, never roles/authorization.
Updated-at trigger uses server time. No passwords or OTPs are stored in profiles.
No existing new schema is assumed; CREATE fails rather than overwriting a table.
App profile editing remains its existing local draft; remote profile editing is
not silently enabled. Initial display name comes from registration metadata.

supabase/tests/profiles_local_only.sql checks creation, own reads/writes,
cross-account denial, identity mutation denial and anonymous denial in a rollback.
LOCAL DISPOSABLE SUPABASE ONLY; never load these synthetic auth.users into hosted
projects. Local Docker daemon was unavailable: SQL/RLS checks are UNEXECUTED.
This proposal needs actual local database verification and review before applying.

## Changed files
- Bootstrap/config: [main.dart](../lib/main.dart),
  [SupabaseDevelopmentConfig](../lib/core/config/supabase_config.dart),
  [blank defines template](../config/supabase.dev.example.json), pubspec.yaml/lock.
- Auth: [repository contract](../lib/features/auth/domain/repositories/auth_repository.dart),
  [SDK adapter](../lib/features/auth/data/repositories/supabase_auth_repository.dart),
  [controller](../lib/features/auth/presentation/providers/auth_provider.dart),
  [guard policy](../lib/features/auth/domain/auth_redirect.dart),
  [router](../lib/app/routes.dart). Existing Login, Email Login, OTP, Reset and
  Set New Password screens change only actions or necessary auth feedback/copy.
- Android: [manifest](../android/app/src/main/AndroidManifest.xml).
- Database proposals: [profiles SQL](../supabase/proposals/001_profiles.sql),
  [local-only RLS assertions](../supabase/tests/profiles_local_only.sql).
- Verification: [SDK mock tests](../test/features/auth/supabase_auth_test.dart),
  [existing Android journey](../integration_test/auth_migration_flow_test.dart)
  (stale Back/Google finders updated to existing controls).
- Continuity: AGENTS.md, CLAUDE.md, docs/AI_HANDOFF.md and docs/ai shared rules,
  architecture, backend plan, decisions, status and current/archived handoff.
  Existing unrelated work remains uncommitted and preserved.

## Provider configuration required
- Email: enable password auth and email confirmation; production-capable custom
  SMTP, sender domain verification, confirmation/reset templates, rate limits and
  exact redirect allowlist. Signup/reset feedback is deliberately non-enumerating.
- Google: create a NEW OAuth application/configuration for this app, supply client
  credentials to Supabase only, configure its provider callback/consent screen,
  allowlist the Android return URI. Review same-email automatic identity linking;
  app consent is explicit, different customer accounts are never merged locally.
- Phone: configure an approved SMS vendor in Supabase, six-digit OTP length to
  match existing UI, rate limits/CAPTCHA and expiry. Vendor/owner must verify
  applicable India TRAI DLT entity/header/template requirements and registrations.
  No claims of SMS delivery or DLT compliance are made by the app.
- Recovery: allowlist the exact return URI; test cold-start/warm-start links,
  expiry, reuse, PKCE verifier loss and Android session restoration on the NEW
  project. An absent recovery session fails closed. Cold callback behavior remains
  an integration gate, not proven by mock recovery events.

## Verification matrix
Eight new SDK/HTTP mock tests: config/legacy/secret rejection, registration without
session, login/logout, invalid credentials, OTP challenge boundary, Google gate,
SDK session serialization/restoration, recovery update/signout, pure route policy.
These do NOT send email/SMS, launch a real OAuth provider or verify hosted RLS.
Full-suite, analyzer and Android unconfigured results are recorded in
[current handoff](ai/HANDOFF.md). Prior application edits were preserved; checkpoint
backups/supabase_auth_before. No Home/catalog backend connection was introduced.

## Official sources used
[Changelog](https://supabase.com/changelog) (markdown index reviewed; no relevant
Flutter breaking entry found), [Flutter initialization](https://supabase.com/docs/reference/dart/initializing),
[Signup/session semantics](https://supabase.com/docs/reference/dart/auth-signup),
[Recovery](https://supabase.com/docs/reference/dart/auth-resetpasswordforemail),
[Mobile callbacks](https://supabase.com/docs/guides/auth/native-mobile-deep-linking),
[Identity linking](https://supabase.com/docs/guides/auth/auth-identity-linking),
[Phone/India configuration](https://supabase.com/docs/guides/auth/phone-login),
[Profiles/RLS](https://supabase.com/docs/guides/auth/managing-user-data).
Installed SDK source inspected to confirm publishableKey, PKCE and session behavior.

Stop before remote creation/schema application and before another feature.

Final local unit/widget suite: **571 passed**, including eight new SDK/HTTP-mocked
and route-policy tests. Analysis clean. Database/RLS and live provider integration
remain unverified. SDK session serialization test is not a real restart test.
Formatting check: 327 files, zero changes. AI docs/skills validator passed.
Pixel 8 API 36 unconfigured preview journey passed on 29 October; 16 fresh
captures in artifacts/auth_migration/emulator. [Email form capture](../artifacts/auth_migration/emulator/06_email_login.png)
and [OTP capture](../artifacts/auth_migration/emulator/04_otp_verification.png)
were inspected. Earlier stale control finders and a host ADB interruption were
resolved before the passing run. This is not configured-provider verification.
Verify Data API table exposure settings after an approved migration; grants/RLS
alone are not a guarantee that the project exposes a REST endpoint.

Read-only Supabase cost lookup for a new project in the connected organization
returned amount 0, monthly recurrence, at this check. This is not a plan change or
cost acceptance. Confirm organization/free-tier availability again before creation.

## Development project created — 29 October 2026
Owner approved creating a dedicated development project at $0.
- Organization: a.tharunme@gmail.com's Org (`jdieaycztjsjlfjhdmyk`), plan **free**.
  Quoted cost for a new project: **$0/month** (confirmed before creation).
- Project: `wearnow-customer-dev`, ref **`lwjkngivfhgkliqiucwv`**, region
  ap-south-1 (Mumbai), Postgres 17, status ACTIVE_HEALTHY at creation.
  API URL `https://lwjkngivfhgkliqiucwv.supabase.co`.
- Legacy `wearnow-compat-20261017` (`cwqglcjymkdkpyqyovxp`, INACTIVE) untouched.
- Local config: `config/supabase.dev.local.json` (git-ignored via
  `config/*.local.json`) holds the project ref, URL and the `sb_publishable_` key
  only; `WEARNOW_NEW_DEV_AUTH_APPROVED` true, Google linking false. No secret,
  service-role or legacy anon JWT key is stored. Validated by the app's
  `SupabaseDevelopmentConfig.validate()`. Run with
  `flutter run --dart-define-from-file=config/supabase.dev.local.json -d <device>`.
- NOT done (needs separate approval): profiles SQL/migrations, RLS, auth
  provider settings (email/SMTP, Google, SMS/DLT), redirect allowlist,
  production deployment.

## Profiles SQL revised and verified locally — 29 October 2026
Owner approved Option A (local first). Hosted `wearnow-customer-dev` untouched.
- `supabase/proposals/001_profiles.sql`: no explicit BEGIN/COMMIT (the migration
  runner supplies the transaction); EXECUTE on both trigger functions revoked from
  PUBLIC, anon and authenticated (Supabase default grants otherwise leave them
  executable); `profiles_display_name_valid` allows NULL or 1–120 characters with
  at least one non-whitespace character; signup trigger trims all leading/trailing
  whitespace (tabs/newlines too), caps at 120, blank -> NULL so signup never fails
  the check. Owner-only RLS, column-level `update(display_name)` and cascade kept.
- `supabase/tests/profiles_local_only.sql`: 16 assertion groups in one rolled-back
  transaction with example.test identities, run as postgres/authenticated/anon:
  auto-creation + name normalisation, ownership, own read, other hidden, own update,
  cross-account update blocked (other row verified unchanged), id and updated_at
  writes blocked, direct insert/delete blocked, >120 rejected / 120 accepted,
  empty/spaces/tab-newline rejected, NULL allowed, updated_at refreshed, trigger
  functions not executable by anon/authenticated/PUBLIC, locked search_path,
  SECURITY DEFINER only where needed, RLS on, minimal grants, cascade on delete.
- Local run (Supabase CLI 2.122.0 via npx, Docker 29.8.2, disposable project in the
  session scratchpad, db + auth only, `db reset --local` from clean): migration
  applied; all 16 groups PASS; rollback left 0 profiles / 0 auth users;
  `db lint --local` no errors; `db advisors --local --type all --level info` no
  issues. Mutation checks: weakening the function revokes or removing the table
  revoke each made the suite fail, so the tests detect those regressions. Local
  stack stopped with `--no-backup`. No hosted credentials, link, push or remote reset.
- Remaining before hosted apply: owner approval; then apply via migration tool,
  run hosted security advisors; do NOT load the synthetic test identities there.

## Profiles schema applied to wearnow-customer-dev — 29 October 2026
Owner approved applying the locally verified SQL.
- Pre-check: project ACTIVE_HEALTHY, no migrations, no public tables, no security
  advisories.
- Applied `supabase/proposals/001_profiles.sql` unchanged (sha256 34a6c9cd…7af8)
  as migration `create_profiles`, version **20261029172036**. Mirrored in the repo
  as `supabase/migrations/20261029172036_create_profiles.sql` so local history
  matches the hosted project.
- Read-only hosted verification: RLS enabled; 0 profile rows; policies
  `profiles_select_own` (SELECT) and `profiles_update_own` (UPDATE); constraints
  display-name check, FK to auth.users, PK; anon has no SELECT/UPDATE;
  authenticated has SELECT and UPDATE(display_name) only (no INSERT/DELETE/id/
  updated_at); neither trigger function executable by anon/authenticated; both
  have `search_path=""`; signup trigger SECURITY DEFINER; both triggers present.
- Hosted advisors after apply: security 0 lints, performance 0 lints.
- No synthetic test identities were created on the hosted project. RLS behaviour
  tests ran only on the disposable local database.
- Still not done: auth provider configuration (email/SMTP, Google, SMS/DLT),
  redirect allowlist, app reading/writing `profiles`, production deployment.

## Email sign-in configuration plan — PROPOSED, not applied (29 October 2026)
Hosted auth settings are unchanged. The Supabase connector cannot read or change
auth settings; they are set in Dashboard > Authentication (or the Management API
with the owner's own token).
- Phase 1 (dev, $0, built-in email): Email provider on; Confirm email on; Secure
  email change on; minimum password length 8 (app validator only checks
  non-empty, `weak_password` is already mapped to a friendly message); Site URL
  and the only additional redirect = `com.wearnow.customer.dev://auth/callback`
  (exact, no wildcards); default templates and rate limits. Built-in email only
  delivers to organization team members and has a low hourly limit: test-only.
- Phase 1 test (owner's team-member email, physical phone/emulator with
  config/supabase.dev.local.json): signup -> no session + confirmation email ->
  link opens app -> login; unconfirmed login shows "Verify your email";
  reset email -> link opens Set New Password -> update -> login; one profile row
  with trimmed display_name; test user deleted afterwards if owner wants.
- Phase 2 (before any non-team users): custom SMTP on a verified domain the
  owner controls (SPF/DKIM/DMARC), branded templates, raised email rate limit,
  CAPTCHA (needs a separate app change). Provider choice and cost need approval.
- Paid-only items skipped: leaked-password protection (Pro plan).

## Home catalog schema applied to wearnow-customer-dev — 4 November 2026
Owner approved. Migration `home_catalog` v20261104060738 (catalog tables, RLS,
`store_open_state`, `get_home`), PostGIS in `extensions`; dev-only demo seed
loaded. No auth settings, providers or profiles changed. Details:
[Home report](MYOON_HOME_END_TO_END.md#hosted-apply--4-november-2026-owner-approved).
