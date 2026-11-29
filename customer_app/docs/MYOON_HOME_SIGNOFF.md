# Myoon Home verification — 4 November 2026 (Codex)

Later continuation: [remaining Home blockers](MYOON_HOME_BLOCKERS.md). Signed-in
Home, real explicit SDK refresh, logout/guards/restart and fresh human login now
pass on vivo V2117; natural expiry timing was not waited out. The hours correction
still awaits specific approval/application/re-verification. The results below
retain the earlier sign-off's verification boundary as historical evidence.

**Status: partially complete; final development sign-off blocked.** The UI can
be reviewed, but Home is not development-complete or production-ready. A real
signed-in acceptance journey is unavailable, and date exceptions combined with
overnight store hours have a confirmed database defect. Search development has
not started. All hosted work in this verification was read-only.

## Work performed

- ProductCard requests “No reviews yet” for a null summary or trusted zero-review
  summary through an optional HomeRating label. Invalid/untrusted summaries keep
  their unavailable state. Card dimensions, images, prices and navigation stay
  unchanged; other HomeRating callers keep their existing wording.
- SupabaseHomeRepository now rejects missing/wrong section arrays instead of
  silently presenting an unexpected object as empty Home. Parse/transport errors
  become safe typed AppErrors at the repository boundary.
- Added deterministic RPC-to-controller/widget tests for offline, timeout,
  PostgREST and malformed failures, working retry, empty sections, shared requests,
  stale filtering responses and completion after disposal. No hosted outage was
  induced. Cancellation ignores obsolete results; it does not abort the underlying
  Supabase HTTP request.
- Added device guest-guard and narrow-card acceptance checks; extended public RPC
  captures for no-review products/large text and navigation for Notifications.
- Prepared an **unapplied** hours correction with regression tests. No hosted
  schema, policy, provider, account, seed or settings changes were made.

## Authentication acceptance

The normal debug APK was built with the existing ignored
`config/supabase.dev.local.json` and `MYOON_HOME_BACKEND=true`, installed with
`adb install -r` (no app data clearing), and launched on Pixel 8. It settled at
Login. The subsequent configured device check confirmed no SDK session, selection
of SupabaseHomeRepository and redirect to Login for Home, Categories, Account,
Orders, Cart, Notifications, Product Details and Store Details.

**BLOCKED:** real Login → live Home, session persistence through navigation,
background/resume/relaunch, refresh/expiry and real logout. A human must sign in to
the development app using their existing account, then these journeys must be
replayed. No credentials were read/entered, fake session supplied or guard bypassed.
The public RPC/component test below is not a signed-in acceptance pass. Existing
Google/OTP/auth application files were not edited. The full suite includes mocked
SDK email/OTP/session/logout/restore and Google flow regressions, which do not prove
real provider login or real session lifecycle.

## Data sources and routes

| Destination | Actual source / verification boundary |
|---|---|
| Home, configured | SupabaseHomeRepository → `public.get_home`; live dev demo records. 3 banners / 7 categories / 4 stores / 6 products. No reviews. |
| Home, unconfigured | PreviewHomeRepository and explicitly labelled demo fixtures, including sample ratings/distances. Debug Explore is preview access only. |
| Home category pills | Approved fixed presentation/filter controls. The RPC category array is loaded into state; an empty array does not synthesize backend categories. |
| Categories page | PreviewCategoriesRepository. |
| Store Details | Debug PreviewStoreRepository over the shared HomeRepository; configured mode can read live catalog identity. Store catalog uses the local search adapter. No dedicated store backend milestone. |
| Product Details | Debug PreviewProductRepository over HomeRepository plus CatalogProductDetailsFixtures enrichment (sample variants/descriptions/availability). No dedicated product/inventory backend milestone. |
| Search / nearby listings | Existing PreviewSearchRepository adapter over HomeRepository; local querying, no dedicated search backend. Navigation verification only; no Search development. |
| Cart | Existing session-memory, store-scoped cart; no server cart or order submission. |
| Notifications | MemoryNotificationRepository, empty by default; explicit samples separate. No delivery backend. |
| Bottom tabs | Existing Home / Categories / Stylist AI / Orders / Account routes; original custom icons and liquid animation preserved. Orders default empty, Stylist disconnected; Account projects auth when configured. |

## Database and store information

Fresh read-only inspection of `wearnow-customer-dev` confirmed migration
`20261104060738_home_catalog`, `public.get_home` and security-invoker helpers with
empty search paths. All nine public application tables have RLS enabled. Catalog
policies read active categories/products/offers, approved stores/their hours,
published reviews and windowed active banners. Neither anon nor authenticated has
catalog insert/update/delete grants; neither can read review `author_id`. Hosted
role-level checks are not a real authenticated-user journey.

Both database roles read 4 stores / 6 products. Anon RPC checks returned the expected
3/7/4/6 counts, all demo; no reviews/ratings; null distances without coordinates;
T. Nagar fixture coordinates give its seeded store 0 km. Latitude, longitude,
partial coordinate pairs and unknown fashion groups were rejected. Limit 1 works;
large requested limits stay within 30 stores / 50 products (only 4/6 records exist;
the cap expressions were also inspected). Ratings aggregate published reviews only.
Hosted demo stores use Asia/Kolkata and verified **demo** coordinates. Manual shopping
locations still have no verified customer coordinates, so live distance is hidden.

StoreCard preserves its 148 dp cover, contained 34 dp logo/default storefront,
cover fallback, cocoa/peach distance pill bottom-left and ivory status pill top-right.
Unknown hours/status stay hidden. Existing widget tests verify `800 m away`, known
open/closed/unknown, review honesty, logos and long names at 280 dp / 1.5x.
No real store logos/reviews were supplied or invented. The only security-advisor
finding is the pre-existing Auth leaked-password-protection warning; no setting was
changed. See [Supabase's password-security guidance](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection).

### Hours defect and approval proposal

The current helper passes basic weekly/overnight/timezone/date-closure tests but
does not compose date exceptions correctly with overnight spans:

1. Weekly Monday 22:00–02:00 plus a closed Monday exception returns **open** on
   Tuesday 01:00; expected closed.
2. A Monday 20:00–02:00 special exception returns **open** Monday 01:00, before
   its evening start; expected closed.
3. Previous-day special hours are not consulted for the next morning's tail.

These were reproduced only using disposable local fixtures. Hosted function
inspection confirms the same defective branches. Today's four demo stores have
ordinary 10:00–21:00 hours; their displayed ordinary status is not evidence that
the exception cases work.

[Proposed correction](../supabase/proposals/003_store_hours_exception_fix.sql)
replaces only `store_open_state`, preserving invoker/search-path behavior and
existing permissions. Today's explicit exception wins for the date; an overnight
special starts that evening, and yesterday's exception replaces its weekly tail.
The [new local regressions](../supabase/tests/home_hours_exceptions_local_only.sql)
fail against the current helper. After the proposal is applied **locally only**,
all 32 existing checks plus 8 new checks pass. Hosted application requires the
owner's explicit approval and subsequent read-only re-verification. The historical
migration was not edited and no new migration was applied.

## Executed checks

| Check | Fresh result / evidence |
|---|---|
| Full Flutter unit/widget suite | **699 passed, 0 failed**; includes Home, auth, routing, cards and unchanged approved-card golden. `artifacts/home_signoff_20261104/flutter_test.log`. |
| Focused new rating/repository checks | 9 passed; `focused.log`. |
| RPC recovery/controller/widget checks | 9 passed; `rpc_recovery.log` (also in the full suite). |
| Formatting / analyzer | **378 files, 0 formatting changes; analyzer clean** after all device-test edits. `format_final.log`, `analyze_final.log`. |
| Existing local SQL suite | **32/32 passed** on the current migration; `database_tests_rerun.log`. |
| Proposed helper SQL | New regression fails current helper as expected; **40/40 passed** with proposed helper locally. `hours_before.log`, `hours_proposal_local.log`. |
| Hosted SQL | Read-only metadata, RLS/grants, anon/authenticated-role RPC and invalid-parameter checks passed within the limits above. No hosted writes. |
| Configured guest guards | Passed; `configured_guards.log`; signed-in requirement explicitly BLOCKED. |
| Public live RPC/Home component | Passed; `live_rpc_device.log`; normal and 1.5x products/stores/header captured. No authenticated app route tested here. |
| Preview Home/detail journey | Passed; `preview_journey.log`; Categories, Store/Product Details, Android Back, 1.3x Home. |
| Preview navigation | Passed; `navigation_device.log`; all five tabs, Search, Cart, Notifications, Store Details and Back; Home at 1.3x/1.5x. |
| Narrow Android card surface | Passed; `cards_device.log`; labelled 320 dp / 1.5x QA surface, long store name, failed cover/logo, 148 dp cover and 34 dp logo retained, no layout shift, both cards show “No reviews yet”. |
| Documentation validation | Passed; 20 matching skills, 40 frontmatters, 504 local links; `docs_validation.log`. |

Database tooling: a new isolated `myoon-home-signoff-20261104` Docker container,
cached Supabase PostgreSQL 17.11 image, network disabled and no published ports.
Only that disposable database received the migration/seed/test fixtures. The first
local attempt stopped at 16 checks because the minimal harness lacked the usual
Supabase `extensions` usage grant; after correcting the harness locally, the
unchanged existing suite passed all 32. This was not a hosted schema failure.

Device: existing WearNow_Pixel_8_API_36, `emulator-5554`, Android x86_64. Debug
builds only. All journeys use `test_driver/myoon_rebrand_driver.dart` and separate
`MYOON_SHOT_DIR` directories under
[screenshots](screenshots/home_signoff_20261104). Logs have existing Java/SDK
warnings and skipped debug frames; no performance or release certification is
claimed. Screenshots are manual visual evidence, not owner approval.

Inspected live normal/1.5x captures, preview Home/detail/1.3x captures,
navigation Home/Notifications/1.5x and the narrow-card image. Header/search/banner,
category pills, image clipping, store identity/badges, no-review products and the
bottom bar remain readable with bounded text truncation and scroll access. No
verified visual defect required a layout or palette change; the current colours
remain temporary. The first narrow-card run failed because its test fixture still
contained a legacy store rating despite a null summary. Both legacy fixture
fields were cleared, the assertion retained, and the rerun passed. The initial
failure log is retained as `cards_initial_fixture_failure.log`. An unused test
import warning was resolved by asserting the actual logo dimensions; final
analysis is clean.

The disposable local database container was stopped and removed by its exact
task-owned name after verification. Shared containers/data were untouched. The
normal configured APK was reinstalled without clearing app data and left at Login
for human authentication; it contains no integration-test harness.

## Task files

Application changes:

- `lib/core/widgets/home_rating.dart`
- `lib/core/widgets/product_card.dart`
- `lib/features/home/data/repositories/supabase_home_repository.dart`

Tests and proposal:

- `test/core/widgets/product_card_rating_test.dart` (new)
- `test/features/home/data/supabase_home_repository_test.dart`
- `test/features/home/presentation/screens/home_rpc_recovery_test.dart` (new)
- `integration_test/myoon_home_auth_acceptance_test.dart` (new)
- `integration_test/myoon_home_card_layout_test.dart` (new)
- `integration_test/myoon_home_live_test.dart`
- `integration_test/myoon_navigation_test.dart`
- `supabase/proposals/003_store_hours_exception_fix.sql` (new, unapplied)
- `supabase/tests/home_hours_exceptions_local_only.sql` (new, local only)

Documentation: this report, `docs/ai/FEATURE_STATUS.md`, `docs/ai/HANDOFF.md`,
`docs/AI_HANDOFF.md`, and the verification pointer in `docs/MYOON_HOME_END_TO_END.md`.
New captures are confined to `docs/screenshots/home_signoff_20261104/`; the final
artifact manifest lists every task file and capture. All earlier uncommitted work
was preserved; recovery checkpoint `backups/home_signoff_20261104` contains the
starting status, tracked/index patches and affected existing-file copies.

Commands: `flutter test --no-pub --reporter expanded`,
`dart format --output=none --set-exit-if-changed lib test integration_test test_driver`,
`flutter analyze --no-pub`, `./scripts/ai/Test-AiSystem.ps1`.
Each device command used `flutter drive --no-pub` with the shared driver and the
target named by its matching log. The configured guest/live targets additionally
used `--dart-define-from-file=config/supabase.dev.local.json`
`--dart-define=MYOON_HOME_BACKEND=true`; preview/navigation/card targets did not.
Full logs, read-only hosted summary and `task_files.txt` are in
`artifacts/home_signoff_20261104/` (ignored local evidence).

## Recommendation

Ready for **owner visual review**, with final Home approval held for a real signed-in
journey and approval/application/re-verification of the hours correction. Demo
catalog records, placeholder photography, unverified production identities and
preview detail/commerce adapters prevent a production-ready claim. Stop at Home;
do not begin Search without owner approval.
