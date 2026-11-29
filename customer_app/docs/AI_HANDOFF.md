# Lightweight agent handoff

Template: fill for a substantive task or agent switch, not every command.
This is a brief resume pointer; detailed milestone evidence remains in
[current detailed handoff](ai/HANDOFF.md). Do not duplicate that narrative.

- Current feature / agent / date: MYOON Stage 0B — Customer App relocation / Claude / 12 November 2026.
- Stage 0B relocation (Claude, 12 Nov, owner approved the new path): the primary development location is now `C:/Users/Tharun/MYOON/customer_app`, and the old `C:/Users/Tharun/customer_app` is a frozen recovery copy. Copy verified by SHA-256 (13,023 files) and Git (branch, HEAD `a9e6e31`, refs, remotes, 1,064 working-tree entries). From the new path: analyze clean, 1,345/1,345 tests passed, debug and release APKs built. Nothing committed. The latest GPS shopping-location work (Codex, 12 Nov) came across, still uncommitted. Seller Portal, Admin Panel and Rider App were not started. See [decision](ai/DECISIONS.md).
- MYOON AI Stylist — Recreate Original Uiverse Animation (Google Antigravity, 11 Nov): Faithfully recreated the original Uiverse CSS animation by Lakshay-art for the AI Stylist composer border in Flutter. Replaced the 10-second continuous perpetual rotating gradient with 4 layered conic gradients (.glow, .darkBorderBg, .border, .white) mapped to the MYOON palette (Blueberry Purple #433B88, Turquoise #00A8A8, Soft Lavender #B7B9E6, Pearl White #F8F8FC, Background #E9EDF8). Animation is interaction-driven via AnimationController (4s focus transition with Cubic(0.25, 0.1, 0.25, 1) easing, 2s blur transition returning to resting state, hover shift; no continuous perpetual loop). Composer layout preserved: pill shape, Pearl White surface, "Ask about outfits or styles..." placeholder, stationary circular 48dp send button with centered paper plane, no camera icon. Automated evidence: 15/15 focused stylist tests passed, 1,186/1,186 full test suite passed, flutter analyze clean (0 issues), Android debug APK built, Pixel 8 emulator visual verification passed (resting, focus start, halfway, focused, blur, and 06_composer_focus_and_blur.mp4 recording). Stopped for owner visual review. See [Stylist documentation](MYOON_AI_STYLIST_V1.md) and [detailed handoff](ai/HANDOFF.md).
- Online Payments Phase P4B4A Live Sandbox Preflight (Codex & Google Antigravity, 10 Nov): Preflight security audit and preparation complete for real Cashfree TEST transactions: verified Supabase Auth JWT contract (`HS256`, `RS256`, `kid` key rotation, fail-closed validation, alg confusion defense); audited HTTP endpoints (quote ownership, client amount rejection, account RLS, cron secret guard on `/api/payments/expire-reservations`); verified server-only credentials and integer paise matching; prepared `.env.sandbox.example` and updated `.gitignore`; designed restricted HTTPS webhook tunnel plan; confirmed database container `myoon-payments-20261110220330` runs isolated with `--network none` (zero hosted traffic). Automated evidence: 13/13 Node.js Cashfree integration suites passed, 167/167 checkout tests passed, flutter analyze clean (0 issues), 555 SQL assertions passed (Proposals 021-022 preserved unchanged), AI docs validator passed. LOCAL READINESS: GO | EXTERNAL CONNECTIVITY: NO-GO PENDING OWNER AUTHORIZATION. Place Order remains disabled, hosted deployment on HOLD. See [P4B4A preflight report](MYOON_PAYMENTS_P4B4A_SANDBOX_PREFLIGHT.md).
- Online Payments Phase P4B1 Sign-Off Corrections (Codex, 10 Nov): Complete local hardening of Cashfree integration: evaluated SDK v2.1.9 vs active v2.4.0+52 (v2.4.0+52 recommended, not yet installed); pinned API version 2023-08-01; corrected cancellation contract to preserve authoritative DB state (zero client-side cancellation fabrication); enforced Bearer JWT auth, account RLS, server credentials, and 12m session TTL; resolved 300s webhook rejection by implementing Active Gateway Verification Fallback for delayed retries; aligned mock server with Cashfree entity schemas; documented sandbox vs production KYC/RBI PA requirements. Automated evidence: 11/11 Node.js integration tests, 555 passed SQL assertions across 8 suites in container myoon-payments-20261110220330, Flutter analyze clean, 149/149 checkout Flutter tests passed, AI docs validator passed. Place Order disabled, hosted deployment on HOLD. Stopped for owner review before Phase P4B2. See [P4B1 sign-off report](MYOON_PAYMENTS_P4B1_SIGN_OFF_CORRECTIONS.md).
- Checkout UI/UX (Claude, 7 Nov, frontend only, uncommitted): existing screen restyled in place — Cart-style header + debug pill, compact delivery/payment cards, single store card (verified badge, pickup note), saved-address-first selection with Add/Edit form (session only, same validation), Cart-style items, subtotal-led summary ("Calculated at checkout", Total only with a complete quote), sticky Place Order (preview-labelled; disabled for a live server cart), Checkout skeleton + retry, 200 ms motion / reduced motion. analyze clean; 914 full suite + 196 related after final fix; Pixel 8 journey passed, captures in docs/screenshots/myoon_checkout_ui. No Supabase/Orders/payment changes. Awaiting owner visual approval before database work. See [report](MYOON_CHECKOUT_UI.md).
- Checkout audit (Claude, 7 Nov, audit only): Checkout is an honest preview (preview capabilities, null quote, session-only addresses, no orders/payments); live Cart cannot open it; hosted has no address/quote/order/payment objects. 10 UI corrections + 7 implementation stages proposed; tests pass; Pixel 8 captures in docs/screenshots/myoon_checkout_audit. Awaiting owner approval. See [audit](MYOON_CHECKOUT_AUDIT.md).
- Cart GitHub readiness (Claude, 7 Nov): 906 tests, analyze clean, 188 SQL checks, release APK; two-commit plan (A store-status colours, B Cart) validated in a clean worktree (904 / 298 tests). Excludes 007, distance experiment, phone captures. Owner approved; committed and pushed as A (store-status colours) then B (Cart). Authenticated Cart completed and verified for development (not production). See [readiness](MYOON_CART_GITHUB_READINESS.md).
- Cart phone acceptance (Claude, 7 Nov): vivo V2117, existing session kept; live add, Cart contents, quantity/stock limit, persistence after relaunch, remove + Undo all verified against hosted rows; guest merge verified server-side only (device merge pending). Test rows (1 line, 1 cart, 12 retry records) deleted with owner approval; hosted carts empty. See [report](MYOON_CART_PHONE_ACCEPTANCE.md).
- Cart 008 applied (Claude, 7 Nov, owner approved): hosted dev now `20261107071409_cart` (mirrored in supabase/migrations; proposal marked applied); grants/RLS/function modes verified, rolled-back two-user smoke test passed, advisors INFO only; cart runner updated to the versioned file and re-passed 188/188. `MYOON_CART_BACKEND` not enabled; hosted sign-in/merge acceptance still pending. See [review](MYOON_CART_008_SECURITY_REVIEW.md).
- Cart migration 008 security review (Claude, 7 Nov, review only): fresh local DB — project suite 188/188 (82 behaviour, 2 rollback, 82 recovery, 22 concurrency races) + 92 independent probes, 0 failures; hosted still 001–006 and free of 008 objects. Recommendation: safe to apply; notes: FK RESTRICT blocks catalog hard-deletes of carted items, cart reads must be read-write, retry journal retention. NOT applied — awaiting owner approval. See [review](MYOON_CART_008_SECURITY_REVIEW.md).
- Cart UI/UX (Claude, 7 Nov, frontend only): reusable AnimatedNumber (rolling digits, 200 ms), Skeleton/SkeletonSwitcher, AppMotion tokens; compact "Your Stores" row, StoreLogo + approved status pill, clear-store in menu, item tags/discount/item total/"Only N left", remove + Undo, subtotal-led summary ("Delivery calculated at checkout"), checkout reason, skeleton/error/empty states. 890 tests, analyze clean, Pixel 8 captures + recording. Backend not started. See [report](MYOON_CART_UI.md).
- Approval: owner approved the Cart UI/UX (rolling numbers, skeleton loading, cleaned-up Cart) on 7 November 2026 (chat). Next per workflow: Cart backend/database — needs its own go-ahead, the four proposed backend decisions confirmed, and approval before any hosted migration.
- Cart audit (Claude, 7 Nov, audit only): local in-memory demo cart (debug + demo data only; live products refused), no cart tables/RPCs on hosted; 11 UI/UX corrections and a server cart architecture proposed; 100 Cart/Add to Cart tests pass; emulator captures in docs/screenshots/myoon_cart_audit. Awaiting owner UI approval. See [audit](MYOON_CART_AUDIT.md).
- Product Details pushed and frozen (Claude, 7 Nov): `490b9ce` fast-forwarded to origin/main (https://github.com/tharun0320/MYOON-Customer-App/commit/490b9cefafcd7271e9875c5918a57a2b12ce0387); remote tip verified. Product Details browsing is frozen; Cart backend, Checkout/Orders, Wishlist persistence and review voting (007) are tracked separately. Do not modify Product Details browsing without owner approval.
- Product Details final review (Claude, 7 Nov): 16-point review, variant/image and accessibility checks (new Size Guide 320 dp/2× test), 867 tests, analyze clean, release APK built; included file set validated in a clean worktree of c375c5a (864 tests). Nothing committed; awaiting owner approval. See [final review](MYOON_PRODUCT_DETAILS_FINAL_REVIEW.md).
- Color-first size selection (Claude, 7 Nov): sizes judged from the selected color's stock; size taps never switch color; color taps keep size → S → first available; sold-out sizes faded Slate Gray + slash, disabled; color with no purchasable size disables purchase. 866 tests, analyze clean, Pixel 8 live fixture test + phone (install -r, session kept) verified. See [report](MYOON_PRODUCT_COLOR_FIRST_SELECTION.md).
- Approval: owner approved color-first size selection and the sold-out size style on 7 November 2026 (chat).
- Product catalog data / variant verification (Claude, 6 Nov): hosted audit (6 products, no details/variants/reviews; prod-chennai-03 category mismatch); local-only fixture seed + 23 SQL checks; 13 Flutter tests for color→image switching, size/stock, variant price, no-options, size guide and reviews; 865 tests, analyze clean. Owner approved the hosted data proposal: run on hosted dev 7 Nov (dedicated `devfx-store` + 3 DEV FIXTURE products, variants, stock, Pexels photos, fixture size chart; no reviews; not featured). Cleanup block in `supabase/proposals/data_hosted_dev_product_fixtures.sql`. See [report](MYOON_PRODUCT_CATALOG_DATA.md).
- Product Details backend (Claude, 6 Nov): proposals 006 (details/variants/stock/size guide/review text, `get_product_details`, `get_product_reviews`) and 007 (helpful votes) written and tested locally (55 + 10 + 5 rollback checks, all earlier SQL suites pass). NOT applied hosted (still 001–005). `SupabaseProductRepository` behind `MYOON_PRODUCT_BACKEND`; category tag → structured Search filter. 852 tests, analyze clean, release APK built. Owner approved 006: applied to hosted dev as `20261106175528_product_details` (mirrored in supabase/migrations), verified by grants/RLS/anon RPC checks, advisors (no new security findings) and Pixel 8 emulator live test (`myoon_product_details_live_test`, captures in docs/screenshots/myoon_product_details_live). 007 not applied. See [report](MYOON_PRODUCT_DETAILS_BACKEND.md).
- Home header (Claude, 5 Nov): bell replaced by turquoise Lucide heart (same circle, 42/48 dp, size, spacing) opening existing /wishlist; `HomeHeader.onOpenWishlist` replaces `onNotifications`; Wishlist empty copy "Nothing saved yet" / "Continue browsing". Notifications remain Account → Notifications. 703 tests, Pixel 8 `myoon_home_header_wishlist_test` + captures in docs/screenshots/myoon_header_wishlist. Approved by owner 5 Nov 2026 (chat).
- Final StoreCard (Claude, 5 Nov, owner reference; supersedes the 4 Nov StoreCard design): turquoise accents (address pin, star, logo ring, Open now dot/outline with AA #007373 text; StoreCard only, Store Details keeps green), purple distance capsule with turquoise pin (3.2:1) and Pearl text, lavender rating pill, 46 dp ringed logo, 16 sp name; rating moves under the name on cards < 296 dp or text > 1.15x. Home card width = screen - 72 clamped 260–300 (82 dp peek on 412 dp). HomeRating gained optional star/count colours (defaults unchanged). 703 tests, golden regenerated, Pixel 8 captures `docs/screenshots/myoon_store_card_final/`, live Supabase Home test passed. NOTE: `original_bottom_navigation_bar.dart` + its test were replaced at 11:29 on 5 Nov by another editor (pre-Myoon ringed-circle bar); not changed by this task, owner to confirm.
- Approval: owner approved the final StoreCard on 5 November 2026 (chat). It is now the locked StoreCard design.
- Final palette (Claude, 5 Nov, client-approved): Blueberry Purple / Turquoise / Chocolate system applied through AppColors + AppTheme only; peach tint role renamed to lavender tokens; colour-only, no layout/auth/backend change. Format/analyze clean, 705 tests, golden regenerated, Pixel 8 tour (24 screens) + StoreCard capture passed. See [palette report](MYOON_PALETTE_PURPLE.md).
- Approval: owner approved the final palette implementation on 5 November 2026 (chat).
- StoreCard reference polish (Claude, 4 Nov, owner request; overrides the StoreCard lock for this change only): `lib/core/widgets/store_card.dart` restyled to the owner's reference (inset 136 dp photo, 24 radius card, ivory status / dark distance pills, category + DEMO, 40 dp logo beside a two-line name with rating on the right, wrapping address; rating moves under the name above 1.15x text). Home carousel equal-height cards + matching skeleton. Same models/APIs/keys. Format/analyze clean, 700 tests pass, approved-cards golden regenerated (old copy in `backups/store_card_reference_before/`), Pixel 8 captures in `docs/screenshots/myoon_store_card_reference/`. Also affects the Nearby Stores list (shared card).
- Approval: owner approved the reference-matched StoreCard on 4 November 2026 (chat). It is now the locked StoreCard design.
- Latest phone continuation: [remaining blockers](MYOON_HOME_BLOCKERS.md). Prior signed-in Home/navigation/persistence preserved; real SDK refresh, authenticated Home after refresh, actual logout/guards/restart and fresh owner login passed on vivo V2117. Fresh focused tests 29/29; no app/auth changes. Natural expiry timing not waited out. Proposal 003 reviewed, unchanged, not approved/applied hosted; Home approval held for migration and re-verification. Stop at Home.
- Latest outcome: [Home sign-off](MYOON_HOME_SIGNOFF.md): 699 Flutter tests, 32 existing local SQL checks passed; public live Home and configured guest guards verified on Pixel 8. Real signed-in acceptance blocked on human login. Hours/date-exception defect has an unapplied proposal with 40 local checks passing. Final development approval held; owner visual review pending. No Search development or hosted writes. Earlier entries below are preserved history.
- Progress: local SDK/session implementation; dedicated new DEV project and hosted-provider/database verification await approval. See the detailed handoff for current evidence. Earlier frontend milestones below are preserved history.
- Relevant files: lib/features/stylist; lib/app/routes.dart; lib/app/navigation/customer_tabs.dart; backups/stylist_before.
- Decisions: preview repository returns demo catalog products only; no fabricated AI, stores or availability; photo upload unavailable; Orders/Account branch indexes shifted to 3/4.
- Tests performed: flutter analyze clean; 524 tests pass (7 new); Pixel 8 journey passed (artifacts/stylist_emulator.log, screenshots in docs/screenshots/stylist).
- Known issues: no live AI; test "unimplemented taps keep Home..." in bottom_navigation_test now loops over zero tabs (vacuous).
- Approval: owner approved Stylist AI visually on 28 October 2026 (chat).
- Login/Welcome (Claude, 28 Oct): rebuilt to the owner reference from WearNow_Login_Asset_Pack (assets in assets/images/auth/); supersedes the earlier collage polish. 530 tests, clean analysis, Pixel 8 journey passed; captures in docs/screenshots/login_reference. Sneaker art needs trademark review before release. Details in the detailed handoff.
- Decision (owner, 28 Oct): AppConfig.appName default stays neutral ("Customer App"); the Login wordmark shows "WearNow." per the owner reference (LoginScreen.appName default).
- Login brand polish (Claude, 28 Oct): copy de-localised per client ("Find Your Next / Favourite Look", new subtitle, badges "Discover New Styles" (hanger icon) and "Style Inspiration"); layout and art unchanged. 531 tests, clean analysis/format. Subtitle measure 310 (two lines), gradient stops 0.62/0.66 so "Look" is fully orange. 531 tests; Pixel 8 journey passed; captures docs/screenshots/login_reference/brand-*.
- Approval: client approved the updated Login screen on 28 October 2026 (owner, chat).
- Phone Login + OTP redesign (Claude, 28 Oct): full-screen OTP replaces the modal; custom keypad; 546 tests, Pixel 8 journey passed; captures in docs/screenshots/phone_otp. Details in the detailed handoff.
- Approval: owner approved Phone Login + OTP verification on 28 October 2026 (chat).
- Email Login / Create Account / Reset polish (Claude, 28 Oct): restyled to owner reference; 563 tests, Pixel 8 journey passed; captures docs/screenshots/email_auth. Details in the detailed handoff.
- Approval: owner approved Email Login, Create Account and Reset Password on 28 October 2026 (chat).
- Current auth result: existing repository/provider/routes reused; approved auth layouts preserved. SQL profile/RLS proposal unapplied. No legacy project keys/data reused and no remote changes made. See [foundation report](SUPABASE_AUTH_FOUNDATION.md).
- Supabase dev project (Claude, 29 Oct): created `wearnow-customer-dev` (ref lwjkngivfhgkliqiucwv, ap-south-1, Free, $0); private git-ignored config/supabase.dev.local.json holds the publishable key only. No schema/RLS/provider changes. See docs/SUPABASE_AUTH_FOUNDATION.md.
- Profiles SQL (Claude, 29 Oct): revised and verified on a disposable LOCAL Supabase (16 test groups pass, lint/advisors clean, mutation checks fail as expected). Hosted project untouched. Details in docs/SUPABASE_AUTH_FOUNDATION.md.
- Profiles schema applied to wearnow-customer-dev (Claude, 29 Oct): migration create_profiles v20261029172036; hosted catalogue checks match; security/performance advisors 0 lints; no test identities on hosted. Mirrored at supabase/migrations/.
- Email auth live test (Claude, 30 Oct, vivo V2117 against wearnow-customer-dev): register, confirmation link/callback, one profile, session restore, logout, wrong password, login, Forgot Password, Set New Password, old password refused and new password accepted all passed. Cross-customer denial proven at database level only (one real account). Reused reset link NOT yet tested. Logs suggest Site URL may still be localhost; owner to check. Test credentials are in git-ignored config/email_e2e.local.json.
- Create New Password + focus fix (Claude, 30 Oct): only the focused auth field is orange; Create New Password matches owner reference; 587 tests, clean analysis/format; Pixel 8 emulator journey passed in preview mode; captures docs/screenshots/auth_focus. Details in the detailed handoff.
- Approval: owner approved Create New Password and the auth focus outlines on 30 October 2026 (chat).
- Google milestone (Codex, 31 Oct): owner declared Email Authentication complete and authorized Google only. Browser OAuth repository hardened; existing UI/controller/session/guards retained. Hosted public auth settings show Google disabled; local gate remains false. Configuration review/approval needed before enabling. See [Google report](GOOGLE_SIGN_IN_VERIFICATION.md) and latest detailed handoff for executed checks. Real Google/profile/linking/RLS tests remain blocked. Historical email follow-ups above were not independently repeated. No Home backend, Phone or database changes. Edit ownership released at end of this task.

Never include credentials or customer personal information. Inspect Git status
before continuing; preserve existing work. This template does not authorize a new feature.

- Google configuration approval (owner, 31 Oct): development Web client, consent
  testing, Supabase credentials/provider and verified same-email linking approved.
  Do not ask again. Continuation blocked by unavailable computer-use native helper
  and Supabase connector. Dashboard callback/Google Cloud client cannot be verified;
  hosted Google and local gate remain false. See latest detailed handoff and Google
  report. Restore tool access to resume; no remote settings or accounts changed.

- Google continuation (Claude, 31 Oct): Supabase connector works in this session; hosted Google still false; owner is doing the Google Cloud/Supabase steps. No secret passes through agents. Then verify endpoints, set private gate, run real matrix. See Google report.

- Brave resume (Codex, 31 Oct): Brave installed and shared native-host check passes,
  but browser controls are absent in this chat; owner reports plugin not found.
  Supabase connector unavailable here. Fresh settings: Google false, email true,
  local gate false. Existing work preserved; checkpoint
  `backups/google_brave_resume_20261031_114405`. No app/config/account changes or
  real Google tests. Existing approvals stand; see latest detailed handoff for
  setup recovery and pending matrix. Edit ownership released.

- Fresh Brave recheck (Codex, 31 Oct): browser controls still absent; Supabase and
  plugin discovery calls return tool unavailable. Public Google false/email true,
  local gate false. No live OAuth or app/config/remote changes. Checkpoint
  `backups/google_brave_recheck_1793429238`; see the detailed handoff.

- Mobile OTP (Claude, 1 Nov): frontend complete with debug-only simulation, not a real provider; no SMS. Details and limits in the detailed handoff.
- Approval: owner approved the simulated Mobile OTP flow on 1 November 2026 (chat, after phone build). Real SMS, release-build isolation check and remaining Google checks stay open.

- GitHub upload (Codex, 2 Nov): owner requested publishing the current snapshot to
  existing origin/master. Formatting and analysis passed; 650 unit/widget tests
  passed. Private config/build/log/backup files excluded. Existing Google/OTP and
  Home/Categories failure recovery changes preserved; live auth remains incomplete.
  Publication details and final checks: [detailed handoff](ai/HANDOFF.md).

- Myoon rebrand (Claude, 3 Nov): customer brand and five-colour palette applied
  through AppColors/AppTheme across implemented screens; identifiers unchanged.
  Analyze clean, 650 tests, Pixel 8 tour and auth journeys passed; Google gate
  journey not rerun (live OAuth). Owner visual approval pending. See
  [rebrand report](MYOON_REBRAND.md) and the detailed handoff.

- Myoon Home + bottom nav (Claude, 3 Nov): reference bar, layout/type tokens, Home
  spacing/target/icon fixes. Analyze clean, 651 tests, Pixel 8 journeys passed.
  Visual approval pending. See [report](MYOON_HOME_NAVIGATION.md).

- Myoon landing polish (Codex, 4 Nov): spacing/composition refined, immediate
  branding/actions, ivory cards, terracotta bag/hoodie and warm neutral sneaker
  via render-time tint. Analyze clean, 658 tests, Pixel 8 normal/1.5x/navigation
  journey passed and captures inspected. Source images retained; independent
  material recolouring needs masks/new artwork. [Report](MYOON_LANDING_POLISH.md).
  Owner visual review pending; stop at this page.

- Landing product colour follow-up (Codex, 4 Nov): new transparent peach hoodie,
  chocolate/gold bag and ivory/terracotta sneaker assets replace render-time tint.
  Layout preserved. Analysis clean, 26 relevant tests passed; Pixel 8 screenshot
  inspected. Original assets kept. See [report](MYOON_LANDING_POLISH.md).

- Category motion (Codex, 4 Nov): 200 ms selection/fade, 100 ms 0.98 press, 280 ms
  reveal; custom icons and pill geometry preserved. Analysis clean, 661 tests and
  expanded Pixel 8 category journey passed, including rapid/repeated selection,
  partial reveal, filtering and reduced motion. Frame pacing not profiled. See
  [report](MYOON_CATEGORY_ANIMATIONS.md). Owner visual review pending.

- Store logos (Claude, 4 Nov): optional logo/verified fields, shared StoreLogo on cards, Search and Store Details. 671 tests, Pixel 8 journey passed. Approved logo assets needed. See [report](MYOON_STORE_LOGOS.md).

- Liquid nav (Claude, 4 Nov): one Bézier liquid shape, two-spring stretch/flow/settle, redirect-safe. 679 tests, Pixel 8 journeys passed. See [report](MYOON_LIQUID_NAVIGATION.md).

- Home backend (Claude, 4 Nov): catalog migration + get_home RPC verified locally (32/32), Flutter adapter gated off; awaiting approval to apply to wearnow-customer-dev. See [report](MYOON_HOME_END_TO_END.md).
- Home backend applied to dev (Claude, 4 Nov): migration v20261104060738 + demo seed; live device test passed. See [report](MYOON_HOME_END_TO_END.md).
- Home final phone check (Claude, 5 Nov, vivo V2117): owner signed in with Google
  (token 200, get_home 200). Live DEMO data, store/product cards, Product and Store
  Details, header Wishlist/Cart, Categories tab, ring animation, Back, background
  and cold restart (session kept, get_home 200) passed; no Flutter errors in
  logcat. Captures `docs/screenshots/myoon_home_final_phone/`. Observed extra
  get_home calls when returning to Home (one 0.4 s duplicate), plus the known
  60 s status refresh. 003 still unapplied. Owner Home approval pending.
- 003 applied to dev (Claude, 5 Nov, owner approved): migration
  20261105085901_store_hours_exception_fix (unchanged, sha256 498f20ad…);
  rolled-back hosted scenarios correct, grants unchanged, get_home 200 on phone.
  Recovery copy `backups/store_open_state_before_003.sql`.
- StoreCard full names (Claude, 5 Nov): phone had a 13:11 build with the old
  2-line ellipsis name. Current card shows the whole name; rating now also
  moves below when a word would split beside it ("Kalanikethan Studio").
  Analyze clean, 141 widget/Home/store tests; phone captures
  `docs/screenshots/myoon_storecard_name_phone/`. Only a single word wider than
  the column (2x text) still breaks, shown in full.
- Rectangular StoreCard (Claude, 5 Nov): owner's rectangular reference. 140 dp
  cover, 60 dp ringed logo overlapping its lower-left (16 dp overhang), distance
  bottom-right, category+DEMO left / rating right, full-width name, address.
  Home carousel card = screen − 56 (260–560 dp, 26 dp peek). Golden updated;
  analyze clean, 706 tests passed; phone captures
  `docs/screenshots/myoon_storecard_rectangular_phone/`. Backup
  `backups/store_card_rectangular_before/`. Owner approved 5 Nov 2026.
- Dev area coordinates (Claude, 5 Nov, owner approved): the three debug-only
  shopping areas keep their "· Preview" label but now carry approximate public
  locality centres (T. Nagar 13.0418,80.2341; Anna Nagar 13.0850,80.2101;
  Adyar 13.0012,80.2565); `hasCoordinates` no longer ignores Preview
  locations. Distances are from the area centre, not the customer. 707 tests
  passed; phone shows the bottom-right distance badge (0 m / 2.1 km / 5.4 km)
  from live get_home. Captures `docs/screenshots/myoon_storecard_distance_phone/`.
- Distance wording (Claude, 5 Nov, owner approved): under 100 m reads
  "Under 100 m" (label start) / "under 100 m" mid-sentence via
  `DistanceFormatter.formatInline` (ProductCard "Store under 100 m away").
  710 tests passed; phone shows "Under 100 m away" on Nalli.
- Home approved by owner (5 Nov 2026). Local checkpoint commit e28b75c on
  master (203 files; screenshots, local config, build output excluded).
  NOT pushed: owner said "Don't push yet". Search not started.
- Search stages 1–4 (Claude, 5 Nov, owner approved plan): 10 UI fixes, persistent
  recent searches, `SupabaseSearchRepository` (gated `MYOON_SEARCH_BACKEND`),
  proposal `004_search_catalog.sql` 57/57 locally. 730 tests pass. Hosted apply
  awaiting owner approval. See [report](MYOON_SEARCH.md).
- Search 004 applied to dev (Claude, 6 Nov, owner approved): migration
  20261105183422_search_catalog; hosted checks and phone verification passed
  (offline/large-text not run). Search checkpoint not yet committed.
- Search header polish (Claude, 6 Nov): one toolbar on the page background — 44 dp
  turquoise back, 8 dp gap, 48 dp Pearl White field with Silver outline
  (additive `AppSearchBar.borderColor`; Home/Nearby/Store Details unchanged).
  "Local preview" label removed from under the header; preview-only label now
  sits beside the result count. 738 tests pass; phone captures
  `docs/screenshots/myoon_search_header_phone/`. Owner approved the header 6 Nov 2026.
- Search tabs (Claude, 6 Nov, UI only): Products (default) / Stores rounded tabs
  fixed under the header; Stores tab = compact `SearchStoreRow` list from the
  existing results (no backend change); stores no longer mixed into Products.
  749 tests pass; phone captures `docs/screenshots/myoon_search_tabs_phone/`.
- Stores tab = one full-width approved StoreCard per row (owner request, 6 Nov);
  count + shared Filters button above; Products stay two columns. 752 tests
  pass; captures `docs/screenshots/myoon_search_stores_cards_phone/`.
- Store Filters sheet (Claude, 6 Nov, frontend only): Sort/Category/Distance/
  Rating/Open Stores Only over the returned stores, live "Show Results (n)",
  separate from product filters. 761 tests pass; captures
  `docs/screenshots/myoon_search_store_filters_phone/`. Owner approval pending.
- Stores filter chips = Products chips (Claude, 6 Nov, UI only): shared
  `SearchActiveFilterChips` row (16 dp inset, wrap, "Clear all" link) used by
  both tabs; Stores Clear all resets store filters only and the row hides when
  none are active. Analyze clean, 86 Search / 767 total tests pass; phone
  captures `docs/screenshots/myoon_search_store_chips_phone/`. Approval pending.
- Store status colours (Claude, 6 Nov, UI only): `StoreOpenStatusBadge` is the
  one pill for Home/Search/Nearby/Store Details: Open #237A52 on #E8F5EC,
  Closed #A04545 on #FBECEC, Unknown #5F6B7A on #EEF0F4 (AppColors.status*
  tokens; old StoreCard turquoise accent and `statusClosedDot` removed). Store
  Details "Hours unavailable" and Search suggestion rows now use the pill. Same
  status logic. Analyze clean, 768 tests, StoreCard golden regenerated; phone
  captures `docs/screenshots/myoon_store_status_phone/` (dev data is all open).
  Cart header and Categories cards untouched. Approved by owner 6 Nov 2026 (chat).
- Search final UX audit (Claude, 6 Nov, frontend only): 3 small fixes in
  `search_results_view.dart` / `search_active_filter_chip.dart` (keyboard
  dismiss on drag, chips kept on empty/failed Products, chip remove labels);
  new `search_ux_audit_test.dart`. Analyze clean, Search 97, full 779 pass;
  phone captures `docs/screenshots/myoon_search_ux_audit_phone/`. Details and
  open minor items in docs/MYOON_SEARCH.md. Awaiting owner approval before
  any backend work.
- Approval: owner approved Search UI/UX as complete on 6 November 2026 (chat);
  Search is ready for backend integration. No backend work started yet.
- Search Stage 2 (Claude, 6 Nov): store search gap closed locally. Proposal
  `supabase/proposals/005_search_stores.sql` (`search_stores` RPC) PREPARED,
  NOT APPLIED to hosted dev; 55/55 local SQL + regressions pass. Flutter
  Stores tab now uses `searchStores` (server filters/paging). Analyze clean,
  786 tests pass. Do NOT install a live build before 005 is applied (Stores
  tab would show an error). Awaiting owner approval to apply 005 to dev.
- Categories grid (Claude, 6 Nov, UI only, owner reference): Featured + grid
  layout in `category_card.dart` (`CategoryFeaturedGrid`, `CategoryCardCopy`):
  Women/Men tall photo cards with Blueberry gradient, the other 4 as photo +
  Pearl panel (Chocolate title, Slate subtitle), Turquoise arrows; no item
  counts. Skeleton matches. Same route, taps (search by category name), states
  and header. Analyze clean, Categories 34, full 786 pass; phone captures
  `docs/screenshots/myoon_categories_grid_phone/`. Phone build currently has
  Search backend OFF (005 not applied). Owner visual approval pending.
- Categories without stores (Claude, 6 Nov, owner request): Nearby Boutiques
  section removed from Categories (heading, list, boutique card widget,
  skeleton, Categories-only `getNearbyBoutiques`, controller/state fields and
  the route's `onBoutiqueTap`). Shared StoreCard, Home/Search/Nearby store
  repositories and backend untouched. A failed load with nothing to show now
  uses the existing full-screen error + Try Again. Analyze clean, 782 tests
  pass; phone captures `docs/screenshots/myoon_categories_no_stores_phone/`.
- Categories backend (Claude, 6 Nov): live categories from `public.categories`
  (no new SQL) and stable-id navigation into Search's existing category filter.
  005 `search_stores` found applied to dev (05:37 UTC, not by this session);
  mirrored as `supabase/migrations/20261106053715_search_stores.sql`. 792 tests,
  emulator failure-recovery 1/1, phone live check of all six cards. See
  [Categories backend](MYOON_CATEGORIES_BACKEND.md). Owner approval pending.
- Product Details audit (Claude, 6 Nov, read-only): no code changes. Data is
  debug-only `PreviewProductRepository` (Home featured list + authored
  fixtures); release builds cannot open products. Emulator captures in
  `docs/screenshots/myoon_product_details_audit/` (temporary audit test and
  driver deleted). 56 Product/Cart/Wishlist tests pass. Phone check stopped:
  the phone was in an active call (Phone app); no MYOON screens captured.
  Awaiting owner decisions on the prioritised fixes.
- Product Details UI corrections (Claude, 6 Nov, frontend only): solid titled
  collapsed header, no gallery gap, filled Turquoise saved heart, shared
  HomeRating + filled review stars, one "No reviews yet" state, no Helpful
  action, "Sold by" store row (StoreLogo + status pill), one PREVIEW note,
  options hidden when none, Buy Now disabled "Coming soon", MYOON status
  screens. Live catalog (`HomeBackendConfig`) attaches no sample fixtures
  (`PreviewProductRepository(enrich: false)` → `ProductDetails.catalog`).
  Fixed review-header overflow at large text. 797 tests pass. Emulator
  before/after: `docs/screenshots/myoon_product_details_audit/` and
  `.../myoon_product_details_after/`. Owner visual approval pending.
- Product Details round 1 (Claude, 6 Nov, UI only): automatic S-first
  selection (`ProductSelectionDefaults`, preview/real variant data only),
  size-led combination availability (sizes sold out only when no color has
  them; colors judged for the selected size), muted slashed sold-out options
  with "sold out" semantics, Select Size + Turquoise Size Guide sheet
  (`ProductSizeGuide`, honest unavailable state), compact store card
  (logo/fallback, name, category, View Store), 12 dp gallery spacing. 809
  tests pass. Emulator captures `docs/screenshots/myoon_product_details_round1/`.
  Owner approval pending.
- Animated Add to Cart (Claude, 6 Nov, UI only): reusable
  `lib/core/widgets/animated_add_to_cart_button.dart` (AnimationController,
  1100 ms movement + 700 ms "Added!" hold = 1800 ms; reduced motion skips
  movement) used only by Product Details' purchase bar. `onAdd` returns true
  only on a confirmed cart change (`CartResult.changed`); pending spinner,
  busy taps ignored, dispose-safe. 827 tests pass. Emulator recording/frames
  `docs/screenshots/myoon_add_to_cart_animation/`. Phone (live): failure path
  verified — live catalog products report stock unknown, so nothing adds.
  Owner approval pending.
- Buy Now microinteraction (Claude, 6 Nov, UI only, owner request): replaced
  the shopping-bag/line/"Checkout Preview" animation in
  `animated_buy_now_button.dart` with "Buy Now →": 0.98 press + 7 dp arrow
  nudge, 360 ms easeInOutCubic, label never changes; preview only, shows
  "Checkout is coming soon. Nothing was ordered or charged."; live stays
  disabled "Coming soon". 838 tests. Emulator recording
  `docs/screenshots/myoon_buy_now_microinteraction/`; phone (demo build,
  installed in place) verified. Owner review pending.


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
[Stage1 report](MYOON_ADDRESS_BACKEND_STAGE1.md) (resolve from docs/ai; the root
lightweight handoff can use docs/MYOON_ADDRESS_BACKEND_STAGE1.md). Exact proposal
hash, files, SQL recovery, retry limitations and hosted approval checklist there.
No hosted changes, phone, quotes, Orders/payments, commit or push. Stop for owner
review before versioned migration generation or wearnow-customer-dev application.

Stage1 Pixel8 retry passed1 preview scenario and captured10 synthetic-data screenshots;
initial driver attachment timed out and was stopped. Final account guards are
verified by Flutter933/SQL237, not by the prebuilt guest-preview APK.


## 7 November2026 — Address009 deployed, activation held

Owner-approved exactSHA BEC0179C5DD391815C51BB0B0E4ADBB48E30496336BED0E6721C51BFA07D7DE4 applied only to wearnow-customer-dev (lwjkngivfhgkliqiucwv), version20261107135333_customer_addresses. Hosted stored-SQL checksum matches; baseline001006008 unchanged and007 absent. RLS/grants/paths audited;28 role-simulation assertions+8 default transitions+3 anonymous HTTP checks passed, all rolled back; address table empty and base data fingerprints unchanged. No new advisor findings. Genuine JWT/PostgREST and actual overlapping hosted race remain pending; connector did not demonstrate overlap. Gate remains off, phone untouched. Required pre-production follow-up: prevent delayed-create replay resurrecting deleted addresses; no exact-once claim across deletion/restart. See [deployment/activation report](MYOON_ADDRESS_009_HOSTED_DEPLOYMENT.md). No commit/push or checkout commercial integration. Stop after deployment report.


## 7 November2026 — Vivo single-account address acceptance PASSED

Owner approved diagnostic+exactfixture+devactivation. Genuine phone JWT getUser/address_list passed before activation; same-package/signer adb install-r preserved login/data. One fixture d9de259c-df46-4894-92b9-27d765c6ea97 created viaUI, default/freshread/realrestart/editline2/Checkout HomeDeliveryonly+disabledPlaceOrder verified, then exactfixture confirmed/deleted viaUI after requests settled. Fresh authenticated/hosted reads show absent and addresscount0; existingCartcount1 and Cart-line/profile/product/offer hashes unchanged. Final NORMAL enabled dev APK restored; no emulator/uninstall/signout/phone/network disruption. Analyzerclean,146 relevanttests,2 physicalUIphases,3 anonHTTP passed. No migrations/commit/push. Two-account JWT and real hosted overlap pending; delayed-create replay remains production blocker. See [phone acceptance](MYOON_ADDRESS_PHONE_ACCEPTANCE.md). Stop for owner review.


## 8 November 2026 — Checkout Stage 2 contract corrections, local only

Owner-approved F1–F5 fixes and F6 regressions/documentation are implemented locally.
See [contract-fixes verification report](MYOON_CHECKOUT_STAGE2_CONTRACT_FIXES_LOCAL.md) for current
executed checks and limitations; the pre-correction audit remains historical.
Proposal 010 is unversioned and undeployed, quote flag stays off by default,
and live Place Order remains disabled. No device action, stage/commit/push,
hosted mutation, Orders/payments or Stage 3 work. Preserve unrelated local edits.

## 9 November 2026 — Checkout Integration (Screens 1, 2, 3) & Emulator Acceptance PASS

Screen 1 (Cart), Screen 2 (Address), and Screen 3 (Checkout) integration complete and verified:
- Checkout UI: Included GST rendered with CGST/SGST (or IGST) breakdown; unauthorized quote banner added; activeStoreId retained on checkout preview.
- Full automated test suite: 1,051 / 1,051 passed (100% green). Static analysis: 0 warnings, 0 errors.
- Pixel 8 Android Emulator (WearNow_Pixel_8_API_36, emulator-5554): integration_test/checkout_test.dart executed and PASSED (2m 08s, 0 exceptions).
- Customer journey verified on emulator: Home -> Product Details -> Cart -> Address -> Checkout summary -> Payment -> Review disclaimer -> Back to Cart intact -> Re-enter Checkout.
- Physical vivo phone preserved untouched. Awaiting owner approval for Phase 2 phone acceptance.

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

## 10 November 2026 — Sprint B Step 7A: Delivery Zones & Nearest Driver Dispatch Foundation

Implemented and locally verified delivery dispatch foundation in `supabase/proposals/015_dispatch_foundation.sql`:
- PostGIS spatial delivery zones (`public.delivery_zones`) with geography polygon boundary and GIST index.
- Pilot dispatch rules (`public.delivery_dispatch_config`): Wave 1 (3000m, 30s TTL, max 5 riders), Wave 2 (6000m), 60s freshness gate.
- Driver presence and telemetry (`public.rider_presence`) with self-only RLS updates and privacy shielding.
- 7 eligibility gates: active, verified, online, fresh <= 60s, non-busy, in-zone polygon (`st_contains`), in wave radius (`st_dwithin`).
- Collinear ascending geodesic proof: Wave 1 correctly dispatches offers to 5 nearest riders in ascending distance order (498m, 1051m, 1604m, 2157m, 2710m).
- Zone containment and wave progression: out-of-zone rider at 1160m excluded by polygon boundary; Wave 2 expands to 6000m and offers to Rider 6 at 4370m; Wave 3 triggers admin escalation.
- Customer privacy masking in offers (phone and street address suppressed).
- Genuine concurrency verified in `pg_stat_activity`:
  - Race 1: Overlapping dispatch calls; Worker 2 blocked on Worker 1's lock; Worker 1 dispatches; Worker 2 safely returns `WAVE_ALREADY_ACTIVE` with 0 duplicates.
  - Race 2: Concurrent dispatch vs customer cancellation; Worker 4 blocked on Worker 3's lock; Worker 4 properly rejected from cancelling order in `ready_for_delivery` stage.
- Local verification in disposable PostgreSQL 17: 21 Proposal 015 unit tests, 2 rollback/recovery tests, 21 post-recovery retests, 597 regression checks all passed (0 failures).
- Flutter: 133 Orders tests pass; analyzer clean (0 issues); AI system check passed.
- LOCAL-ONLY. No hosted Supabase deployment, no commit, no push. Place Order remains disabled. Rider claim/acceptance deferred to Step 7B. See [dispatch report](MYOON_ORDERS_DISPATCH_FOUNDATION_BACKEND.md).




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
See [Step 7B report](MYOON_ORDERS_RIDER_ACCEPTANCE_BACKEND.md).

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
- Flutter: 133 Orders tests pass; analyzer clean (0 issues); AI system check passed.
- LOCAL-ONLY. No hosted Supabase deployment, no commit, no push. Place Order remains disabled. No real FCM credentials created. See [dispatch fallback report](MYOON_ORDERS_DISPATCH_FALLBACK_BACKEND.md).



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
See [Step 7D report](MYOON_ORDERS_VERIFIED_HANDOVER_BACKEND.md).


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
See [Step 7E report](MYOON_ORDERS_VERIFIED_DELIVERY_COD_BACKEND.md).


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
See [Step 7F report](MYOON_ORDERS_SECURITY_RELIABILITY_HARDENING.md).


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
See [Step 7G report](MYOON_ORDERS_LOCAL_JWT_POSTGREST_ACCEPTANCE.md).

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
See [Step 7H report](MYOON_ORDERS_POSTGREST_COMPATIBILITY.md).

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
See [Step 7I report](MYOON_ORDERS_PG18_COMPATIBILITY.md).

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
See [Step 7J report](MYOON_ORDERS_HOSTED_PREFLIGHT_PACKAGING.md).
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
See [Step 7K verification report](MYOON_ORDERS_OFFLINE_7K_VERIFICATION.md).

## 10 November 2026 — Payments Phase P1: Online Payment Architecture (AUDIT & DESIGN ONLY)

Architecture proposal for MYOON digital payment gateway (UPI, Cards, Net Banking, COD):
- Provider evaluation: Razorpay recommended (Route marketplace split, mature Flutter SDK, seamless test mode); Cashfree supported as hot-standby secondary.
- Decoupled server-authoritative lifecycle: 10-step flow separating payment authorization from order creation without distributed database transactions.
- Critical race resolution: Bounded stock reservations (12 min TTL) protect inventory during user payment; automated compensating refund engine immediately voids/refunds charges if stock is lost due to post-expiry authorization.
- Security architecture: Zero gateway secrets in Flutter/public tables; cryptographically verified webhook inbox (HMAC-SHA256); strict idempotency on client request_id and provider_order_id.
- Roadmap: P2 (Backend SQL & state machine), P3 (Flutter integration), P4 (Sandbox testing), P5 (Settlement/reconciliation).
- Restrictions honored: Zero database modifications, zero hosted Supabase calls, zero Flutter changes, zero Git commits or pushes.
- Stopped for owner review before starting Phase P2.
See [Phase P1 report](MYOON_ONLINE_PAYMENTS_ARCHITECTURE.md).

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
See [Phase P2 verification report](MYOON_ONLINE_PAYMENTS_P2_VERIFICATION.md).

## 10 November 2026 — Payments P3 offline Flutter integration

Provider-neutral PaymentRepository and isolated offline scenarios added. Existing Checkout
Payment section presents UPI/card/net banking/COD only in authorized debug preview; configured
or signed-in sessions retain unavailable integration. Client callbacks remain pending verification;
fictional verification/refund states never mutate Cart, Orders, server quotes or real money.
Full Flutter: 1,160 passed; analyzer clean. Fourteen new payment tests cover scenarios, UUID replay,
account switching and narrow layouts. All 123 existing SQL files unchanged. No hosted/phone/database
operations, SDK, packages, real Place Order, Git commit or push. Cashfree Easy Split is the owner's
conditional first sandbox candidate; do not silently activate P2's Razorpay default.
STOP for owner UI review before P4. See [P3 report](MYOON_PAYMENTS_P3_OFFLINE.md).

## 10 November 2026 — Payments P3 requested UI polish

Distinct QR/card/bank icons; turquoise selected border/fill/radio; fixture amount removed
from status copy. Place Order is grey, locked and genuinely disabled; prior demo-only
validation remains on a clearly named preview-review link. No payment/backend behavior
or totals changed. Payment tests 14/14; Checkout regressions 149/149; analyzer clean.
Owner visual approval still pending before P4. See [polish report](MYOON_PAYMENTS_P3_UI_POLISH.md).

## 10 November 2026 — Payments Phase P4A: Cashfree Readiness & Backend Hardening (LOCAL PASS)

Codex. Local-only backend hardening and database verification of Proposal 022 (`supabase/proposals/022_online_payments_cashfree_hardening.sql`):
- Authoritative audit of Cashfree PG Orders API, `payment_session_id`, `flutter_cashfree_pg_sdk`, HMAC-SHA256 Base64 webhook signatures, refund idempotency and cumulative caps, and Easy Split marketplace settlements.
- Additive Proposal 022 implemented: dedicated `payment_session_id` storage with customer access, cumulative refund cap trigger (`orders_private.validate_refund_amount_limit`) preventing over-refunding, terminal status reconciliation protection (`failed`, `cancelled`, `manual_review_required`), and multi-gateway provider configuration (Cashfree preferred, Razorpay retained).
- 4 genuine multi-session concurrency contention scenarios verified via background `psql` processes (Online vs COD final item contention, 2 simultaneous online checkouts for 1 item, duplicate concurrent webhook race, failed transaction rollback & lock release).
- Regression suite: 536 passed SQL assertions across 7 test suites (80 online payments foundation, 14 hardening, 55 atomic COD, 29 cancellation, 27 history, 32 foundation, 299 checkout quotes) with 0 failures in container `myoon-payments-20261110194531` (`--network none`).
- Zero hosted touches, zero Flutter changes, zero historical migrations/proposals modified. Place Order remains disabled, hosted deployment on HOLD.
- GO confirmed for Phase P4B sandbox integration upon owner authorization. See [Phase P4A report](MYOON_PAYMENTS_P4A_CASHFREE_READINESS.md).

## 10 November 2026 — Payments Phase P4B1: Cashfree Backend Integration Preparation (LOCAL PASS)

Codex. Local mock provider, trusted backend adapter, webhook validation, and advanced security/concurrency suite:
- Cashfree Mock Service (`scripts/payments/cashfree-mock-server.mjs`) and Trusted MYOON Adapter (`scripts/payments/myoon-payment-server.mjs`) implemented in Node.js.
- Explicit API version decision: Pinned Cashfree `2023-08-01` as primary baseline for `flutter_cashfree_pg_sdk` v2.1.x compatibility, with `2025-01-01` forward compatibility.
- Trusted webhook ingress validates byte-level raw body using constant-time HMAC-SHA256 signature verification over `timestamp + rawBody` with 300-second freshness window. Rejects tampered payloads and forged signatures with 401; rejects expired timestamps with 400.
- Safe integer-paise to decimal-rupee conversion eliminating IEEE 754 precision drift.
- End-to-end HTTP integration test suite (`scripts/payments/test-cashfree-integration.mjs`): 8/8 test blocks passed cleanly.
- Advanced SQL security suite (`supabase/tests/online_payments_p4b1_security_concurrency_local_only.sql`): 19/19 assertions passed.
- Discrepancy investigation: Resolved 445 vs 442 baseline regression count; original `MYOON_ORDERS_ATOMIC_LOCAL.md` baseline was 55 assertions, P2 doc had a clerical typo writing 58. Core regressions total 442 assertions (100% passed). Total SQL regression suite across 8 suites: 555 passed assertions.
- Checkout Flutter tests: 149/149 passed. Zero historical migrations or proposals modified.
- STOP for owner review before Phase P4B2. See [Phase P4B1 report](MYOON_PAYMENTS_P4B1_INTEGRATION_PREPARATION.md) and [P4B1 Sign-Off Report](MYOON_PAYMENTS_P4B1_SIGN_OFF_CORRECTIONS.md).

## 10 November 2026 — Payments Phase P4B2: Cashfree Sandbox Integration & Acceptance (LOCAL PASS)

Codex. Cashfree sandbox integration, backend webhook/recovery hardening, Flutter repository preparation, and 14-scenario acceptance verification:
- Verified `flutter_cashfree_pg_sdk` (`2.4.0+52`, `2.5.0+53`, `2.6.0+54`; recommended pin `2.6.0+54`) and Cashfree API versions (`2025-01-01` default, `2023-08-01` supported).
- Hardened `scripts/payments/myoon-payment-server.mjs`: `assertSandboxOnly()` guard, strict Supabase Auth JWT verification (`HS256`, `sub`, `aud: authenticated`, `role: authenticated`, `exp`), client-amount rejection, partial-crash order attachment recovery, ingested-but-unprocessed webhook recovery (`processed = false` re-processed on retry; `processed = true` updated atomically), active gateway payment verification before order creation, immediate stock reservation release on `FAILED`, and full refund execution.
- Added `lib/features/payments/cashfree_payment_repository.dart` (`cashfreeSandboxEnabledProvider = false` by default) and `test/features/checkout/cashfree_payment_repository_test.dart` without modifying `pubspec.yaml` or `CheckoutScreen`.
- Verification: **12/12 Node.js HTTP suites** (all 14 scenarios), **162/162 Flutter Checkout tests**, **555/555 PostgreSQL assertions**, `flutter analyze lib test` clean.
- STOP for owner review and authorization of live Cashfree TEST credentials & SDK installation. See [Phase P4B2 report](MYOON_PAYMENTS_P4B2_CASHFREE_SANDBOX.md).

## 10 November 2026 — Payments Phase P4B3: Cashfree Flutter SDK Installation & Verification (LOCAL PASS)

Google Antigravity. Owner-approved local SDK installation, native bridge implementation, and emulator smoke testing:
- Added `flutter_cashfree_pg_sdk: 2.6.0+54` to `pubspec.yaml` and UPI `<queries>` to `android/app/src/main/AndroidManifest.xml`.
- Implemented `OfficialCashfreeSdkBridge` with mandatory `CFEnvironment.SANDBOX`. SDK callbacks trigger backend verification without directly marking payments successful.
- Preserved `cashfreeSandboxEnabledProvider = false` by default.
- Verification: `flutter build apk --debug` PASSED (112.4s, `app-debug.apk`), Pixel 8 emulator integration test PASSED, full Flutter test suite PASSED (**1,178 / 1,178 tests**), Checkout suite PASSED (**167 / 167 tests**), PostgreSQL regressions PASSED (**555 / 555 assertions**), `flutter analyze lib test` clean.
- STOP for owner review before real Cashfree TEST transactions. See [Phase P4B3 Installation Report](MYOON_PAYMENTS_P4B3_SDK_INSTALLATION.md).






## MYOON AI Stylist V1

The reference-led Stylist frontend is ready for owner visual review. Existing Cart, wishlist and Product Details navigation are reused. Stylist recommendations now use the canonical Home ProductCard in a horizontal carousel. On 11 November 2026, `StylistMessageComposer` was refined to feature continuous idle rotation immediately upon screen mount (asynchronous multi-cycle: 8s primary Layer 2, 11s secondary Layers 0/1, 9.5s inner Layer 3), vivid saturated brand colors (`#433B88` Blueberry Purple and `#00A8A8` Turquoise with `#B7B9E6` Soft Lavender transitions), crisp 2dp border, and decoupled 400ms focus/unfocus intensity bloom without phase resets (15/15 focused tests, 0 analyzer issues, debug APK and Pixel 8 captures/recordings verified). The local repository matches catalog items and the conversation resets when the account changes. Real AI integration requires separate approval. See [implementation and verification](MYOON_AI_STYLIST_V1.md).

## Store & Nearby catalog release hardening (Stage 1, 11–12 November 2026)

Claude, frontend only; nothing committed; no hosted changes. Store Details, Nearby Stores and Nearby Products no longer reach the debug-only preview adapters (`UnsupportedError`) outside debug: live `search_stores` / `search_catalog` when `MYOON_SEARCH_BACKEND` + `WEARNOW_NEW_DEV_AUTH_APPROVED`, preview only in debug (`catalogPreviewAllowedProvider`), otherwise typed unavailable states. `searchRepositoryProvider` got the same release fallback. Store Details resolves any id by paging `search_stores` (not the Home carousel), shows typed errors without Riverpod's ~40 s hidden auto-retry, and its error/not-found states are centred with the existing back button. "Preview" labels appear only over the preview adapter. 17 new tests; analyze clean; 1258/1258 full suite; debug + release APKs built; Pixel 8 profile-mode (non-debug) live journey passed with captures in `docs/screenshots/myoon_store_nearby_release/`; release APK launches without crash. Pending: owner visual review, signed-in release walkthrough, proposed `get_store` RPC (owner approval). STOP before Stage 2. See [report](MYOON_STORE_NEARBY_RELEASE_HARDENING.md).

## Email auth on physical phone (11 November 2026)

"Frontend preview: registration is unavailable" is emitted only by `PreviewAuthRepository` (`auth_provider.dart` `_preview`, `isConfigured == false`), i.e. a build without `WEARNOW_NEW_DEV_AUTH_APPROVED` + `--dart-define-from-file=config/supabase.dev.local.json`; the configured `SupabaseAuthRepository` email sign-up/sign-in path was already correct. Fix: Supabase codes `user_already_exists`/`email_exists`, `email_address_invalid`, `signup_disabled`/`email_provider_disabled` now map to customer messages (`test/features/auth/email_auth_error_mapping_test.dart`). Phone builds must include the dev config, `SUPABASE_GOOGLE_LINKING_REVIEWED=true` and the backend flags. A configured debug APK is installed on the V2117. Hosted email-provider/confirmation settings are unverified (plan in SUPABASE_AUTH_FOUNDATION.md, "PROPOSED, not applied"); no live sign-up was performed.

## Orders Stage 2A — preflight & Flutter integration (12 November 2026)

- Claude. Hosted `wearnow-customer-dev` read-only: PostgREST 14.18 → owner 16.x gate fails; Orders deployment HOLD. Other prerequisites pass.
- New `lib/features/orders/data/supabase_orders_repository.dart` (flag `MYOON_ORDERS_BACKEND`, default off), wired into `ordersRepositoryProvider`; unavailable-state copy in existing Orders/Details error slots; 40 new tests.
- Nothing deployed or committed. Place Order disabled, Cashfree untouched. Details: [Stage 2A report](MYOON_ORDERS_STAGE2A_PREFLIGHT_INTEGRATION.md).

## Orders Stage 2B — contract hardening (12 November 2026, local only)

- Claude. `orders_api_contract.dart` handles 021 online methods + refund states (matrix in report); unknown never shown as paid.
- New LOCAL `supabase/proposals/023_customer_order_details.sql` + tests/runner; 42/42 SQL assertions, existing functions fingerprint-identical. Not applied.
- 1310/1310 Flutter, analyze clean, Stage 1 catalog 197/197. Nothing deployed/committed. [Report](MYOON_ORDERS_STAGE2B_CONTRACT_HARDENING.md).

## Stage 3 — release acceptance on physical device (12 November 2026)

- Claude. Release APK on vivo V2117; 21/23 flows pass (location unusable in release by design; account switch not run). Quote ₹2,599 with GST ₹134.25 verified.
- Fixed: Store Details "Frontend preview" footer over live data; Home and Product Details cart labels said "preview". 1315/1315 tests, analyze clean. [Report](MYOON_STAGE3_RELEASE_ACCEPTANCE.md).

## Foreground GPS shopping location (12 November 2026)

- Claude. New `lib/features/location/data/current_location_service.dart` + `current_location_controller.dart`; screen gains "Use Current Location". Android: LocationManager path (avoids GMS accuracy dialog), 15 s limit, recent-fix fallback.
- Emulator scenarios pass; 1345/1345 tests; release APK built. [Report](MYOON_GPS_SHOPPING_LOCATION.md).
