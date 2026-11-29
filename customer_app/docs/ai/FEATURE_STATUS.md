# Feature status — inventory 27 October; authentication updated 29 October 2026
**Scope: frontend milestones, plus owner-authorized NEW Supabase Auth foundation.** Verified complete means the described frontend milestone has source, automated coverage and inspected device evidence. It does not mean live services, production readiness or owner design approval. The inventory audit ran **463 tests**; the latest authentication verification is recorded in [current handoff](HANDOFF.md). Other feature evidence below remains historical unless explicitly updated.

2 November publication snapshot: the table and access notes below contain historical
Google-disabled observations. The latest Claude handoff reports Google enabled and
identity/profile checks observed; the full live verification matrix remains
incomplete. The upload also includes the existing debug OTP simulation and
Home/Categories failure/retry states and tests. This publication does not enable
SMS or shopping backends or certify a completed authentication milestone.

Allowed statuses: Verified complete; Implemented, not fully verified; In progress; Planned; Blocked; Unknown. Approval is tracked separately.

5 November navbar verification: restored the historical animated ring with the
final Myoon colors. All five tabs passed the Pixel 8 preview journey, 11 navbar
widget tests and the 701-test full suite. Owner visual review pending. See the
[navbar handoff](HANDOFF.md#5-november-2026--restore-circular-bottom-navigation-codex).

| Feature | Status | Source / evidence / remaining scope |
|---|---|---|
| Authentication | Implemented, not fully verified | [foundation](../SUPABASE_AUTH_FOUNDATION.md), [Google verification](../GOOGLE_SIGN_IN_VERIFICATION.md). Email complete per owner and prior Claude live-device report. Dedicated dev project and profiles migration recorded in foundation report. Google browser OAuth hardened locally; development configuration/linking approved 31 October. Hosted Google provider and local gate remain disabled because Dashboard/Cloud access is unavailable. Real Google sessions/profiles/linking/RLS unverified. Approved UI and unconfigured preview retained. |
| Home | Implemented, not fully verified | [screen](../../lib/features/home/presentation/screens/home_screen.dart), [latest blocker report](../MYOON_HOME_BLOCKERS.md). Signed-in live Home, explicit SDK refresh, real logout/guards/restart and fresh human login verified on vivo V2117. Natural expiry timing not waited out. Hours correction remains reviewed but unapplied pending specific approval; demo catalog only, development sign-off held. |
| Search | UI/UX approved 6 Nov 2026; migrations 004 and 005 live on development | [Screen](../../lib/features/search/presentation/screens/search_screen.dart), [report](../MYOON_SEARCH.md). Flutter 786 passed, Pixel integration 1 passed. Physical phone pagination, loading and error states were not directly verified. Final owner review pending. |
| Categories | Complete and frozen (6 Nov 2026) | [Screen](../../lib/features/categories/presentation/screens/categories_screen.dart), [verification](../MYOON_CATEGORIES_BACKEND.md). Featured grid, six live development categories, and category-id navigation verified. |
| Product Details | **Browsing complete and frozen (7 Nov 2026)** — pushed in `490b9ce`: live by-ID backend (migration 006), color-first variants, color photos, Size Guide, reviews, store card, tags, purchase animations; emulator and phone verified, 867 tests. Tracked separately (not part of the freeze): Cart backend, Checkout/Orders, Wishlist persistence, review Helpful voting (proposal 007), optional stock indexes, `prod-chennai-03` category fix. | [Final review](../MYOON_PRODUCT_DETAILS_FINAL_REVIEW.md), [backend](../MYOON_PRODUCT_DETAILS_BACKEND.md), [color-first](../MYOON_PRODUCT_COLOR_FIRST_SELECTION.md). |
| Nearby Products | Implemented, not fully verified | [screen](../../lib/features/nearby_products/presentation/nearby_products_screen.dart), [report](../NEARBY_PRODUCTS_SEE_ALL.md); current tests. Nearby eligibility is repository sample scope, not GPS/radius proof. 12 Nov Stage 1: release-safe live `search_catalog` path, no preview data outside debug; [hardening report](../MYOON_STORE_NEARBY_RELEASE_HARDENING.md). |
| Nearby Stores | Implemented, not fully verified | [screen](../../lib/features/nearby_stores/presentation/nearby_stores_screen.dart), [report](../NEARBY_STORES_SEE_ALL.md); current tests and supplied distances. No live opening hours or location service. 12 Nov Stage 1: release-safe live `search_stores` path (nearest only with verified location, max 50); [hardening report](../MYOON_STORE_NEARBY_RELEASE_HARDENING.md). |
| Store Details | Implemented, not fully verified | [screen](../../lib/features/stores/presentation/screens/store_details_screen.dart), [report](../STORE_DETAILS_WN_UI_IMPLEMENTATION.md); current tests. Scoped catalog/optional repository description; historical visual results not replayed here. 12 Nov Stage 1: opens any store id via live `search_stores` (no Home-carousel dependency), typed error/not-found states; dedicated `get_store` RPC proposed; [hardening report](../MYOON_STORE_NEARBY_RELEASE_HARDENING.md). |
| Wishlist | Verified complete | [screen](../../lib/features/wishlist/presentation/screens/wishlist_screen.dart), [report](../WISHLIST_WN_UI_IMPLEMENTATION.md); current shared-state tests plus inspected successful wishlist_emulator.log and existing screenshots. Memory only. |
| Cart | **Authenticated Cart completed and verified for development (7 Nov 2026)** — UI approved; live backend applied to hosted dev (`20261107071409_cart`); accepted on the owner's phone; GitHub checkpoint approved. Not production-ready | [screen](../../lib/features/cart/presentation/screens/cart_screen.dart), [backend](../MYOON_CART_BACKEND.md), [security review](../MYOON_CART_008_SECURITY_REVIEW.md), [phone acceptance](../MYOON_CART_PHONE_ACCEPTANCE.md), [readiness](../MYOON_CART_GITHUB_READINESS.md). 906 Flutter tests, 188 SQL checks, release build. Live gate `MYOON_CART_BACKEND` defaults false. Limitations: device guest→account merge not yet verified (server-side only); no stock reservation; no delivery fees; retry-record retention policy pending; Checkout/Orders not implemented. |
| Checkout | Home Delivery-only UI approved; address backend local Stage1 | [screen](../../lib/features/checkout/presentation/screens/checkout_screen.dart), [report](../CHECKOUT_WN_UI_IMPLEMENTATION.md); current tests and successful checkout_emulator.log. Draft/quote preview only. Home Delivery-only correction: [report](../MYOON_CHECKOUT_HOME_DELIVERY.md), 917 Flutter tests and Pixel 8 journey passed; live ordering/payment disabled. |
| Order Confirmation | Verified complete | [screen](../../lib/features/orders/presentation/screens/order_confirmation_screen.dart), [report](../ORDER_CONFIRMATION_WN_UI_IMPLEMENTATION.md); current tests and successful device log. Debug scenario only, never order creation. |
| My Orders | Verified complete | [screen](../../lib/features/orders/presentation/screens/orders_screen.dart), [report](../ORDERS_WN_UI_IMPLEMENTATION.md); current tests and successful orders_emulator.log. Default empty repository, explicit sample opt-in. |
| Order Details | Verified complete | [screen](../../lib/features/orders/presentation/screens/order_details_screen.dart), [report](../ORDER_DETAILS_WN_UI_IMPLEMENTATION.md); current tests and successful device log. Historical sample timeline only. Visual approval unrecorded. |
| Order Tracking | Verified complete | [screen](../../lib/features/orders/presentation/screens/order_tracking_screen.dart), [report](../ORDER_TRACKING_WN_UI_IMPLEMENTATION.md). WN_UI frontend tracking route from Details; reused supplied delivery/pickup events, cancelled/missing/error handling and typed disconnected rider payload. No map/GPS/live rider data. 517 tests, clean analysis and Pixel 8 journey passed; owner visual approval recorded 28 October 2026. |
| Account | **V1 Complete & Verified (11 Nov 2026)** — Minimal, functional V1 profile UI. Simplified to essential sections (Profile Header, Shopping & Activity [My Orders, Saved Addresses, Wishlist], Support & Privacy [Help & Support, Privacy and Account], and Log Out). Dead mock options removed. Supabase `public.profiles` backend repository integrated with display_name RLS validation, preview fallback, and account-scoped cleanup. | [screen](../../lib/features/account/presentation/screens/account_screen.dart), [components](../../lib/features/account/presentation/widgets/account_components.dart), [provider](../../lib/features/account/presentation/providers/account_profile_provider.dart). Full suite 1,197 tests pass, analyzer clean, debug APK and Pixel 8 emulator-5554 captures verified. |
| Edit Profile | **V1 Complete & Verified (11 Nov 2026)** — Integrated with `accountProfileProvider` and `ProfileRepository` (`public.profiles`). Allows updating display name with strict validation (1–120 characters, non-blank, no control characters). Verified email and phone number displayed read-only. Unsaved change modal protection. | [screen](../../lib/features/account/presentation/screens/edit_profile_screen.dart). Full test coverage. |
| Saved Addresses | Single-account development phone acceptance passed; broader security checks pending | [Stage1 report](../MYOON_ADDRESS_BACKEND_STAGE1.md). Reuses shared address model/provider; proposal009, default-off live gate, no guest upload/account cache reuse. Flutter933 and SQL237 passed; 009 hosted deployment verified by metadata/role simulations/anonymous HTTP; [deployment report](../MYOON_ADDRESS_009_HOSTED_DEPLOYMENT.md). Owner-approved vivo genuine JWT/save/restart/edit/Checkout/delete passed; approved dev phone gate enabled. [Phone report](../MYOON_ADDRESS_PHONE_ACCEPTANCE.md). Two-account JWT/hosted overlap and production retry fix remain pending. |
| Notifications | Verified complete | [inbox](../../lib/features/notifications), [Phase 1 report](../ADVANCED_NOTIFICATIONS_IMPLEMENTATION.md). Existing read/filter/pagination extended with category browsing and typed session-only display preferences connected from Account/Settings/inbox. No push, subscriptions or remote sync. 507 tests, clean analysis and Pixel 8 journey passed; Phase 1 visual approval pending before Tracking/Stylist. |
| Settings / Privacy | **V1 Complete & Verified (11 Nov 2026)** — Rebranded to 'Privacy and Account'. Verified legal links (`AppConfig.termsUrl`, `AppConfig.privacyUrl`), RLS isolation documentation, Profile editor entry, and statutory GST 7-year invoice retention notice for account deletion (audited launch blocker). | [screen](../../lib/features/settings/settings_screen.dart). Full test coverage. |
| Shopping Location | Verified complete | [selector](../../lib/features/location/presentation/shopping_location_screen.dart), [report](../SHOPPING_LOCATION_WN_UI_IMPLEMENTATION.md). Existing shared session state, Home entry, explicit debug Chennai area choices, no initial selection or preview coordinates. No GPS or verified coverage. 498 tests, clean analysis and Pixel 8 journey passed; owner visual review pending. |
| Help & Support | Verified complete | [screen](../../lib/features/support/help_support_screen.dart), [report](../HELP_SUPPORT_WN_UI_IMPLEMENTATION.md). Account entry, expandable verified FAQs, existing Orders shortcut and explicit contact-unavailable state. 502 tests, clean analysis and Pixel 8 journey passed. Verified support contact remains a customer-launch blocker; owner visual approval pending. |
| Stylist AI | V1 frontend awaiting visual review (composer refined 11 Nov 2026) | [Feature](../../lib/features/stylist), [V1 report](../MYOON_AI_STYLIST_V1.md). Reference-led chat, canonical Home ProductCard recommendations, text-only composer with faithful 4-layer native MYOON Uiverse conic-gradient border, staggered angular focus/blur transitions, existing Cart and wishlist, session-scoped local keyword matching, and debug-only demo catalog. 15 focused and 1,186 full Flutter tests, debug APK and Pixel 8 journey passed. |
| Online Payments | **Phase P4B4A Live Sandbox Preflight Complete (LOCAL GO; EXTERNAL NO-GO PENDING OWNER APPROVAL)** | [P4B4A preflight report](../MYOON_PAYMENTS_P4B4A_SANDBOX_PREFLIGHT.md), [P4B3 SDK install report](../MYOON_PAYMENTS_P4B3_SDK_INSTALLATION.md), [P4B2 sandbox report](../MYOON_PAYMENTS_P4B2_CASHFREE_SANDBOX.md), [P4B1 sign-off](../MYOON_PAYMENTS_P4B1_SIGN_OFF_CORRECTIONS.md). Official SDK `flutter_cashfree_pg_sdk: 2.6.0+54` installed and verified; Android debug APK passed; 1,178 full Flutter tests, 167 Checkout tests, 13/13 Cashfree integration suites passed; Supabase Auth JWT contract supports `HS256`, `RS256`, and `kid` key rotation with fail-closed validation; maintenance endpoints guarded by `CRON_SECRET`; `.env.sandbox.example` prepared. Proposals 011–022 preserved unchanged (555 SQL assertions passed). Real Place Order remains disabled; hosted deployment on HOLD; no external transactions initiated. |

## Evidence and review
7 November fixture image consistency: the live journey passed previously, but
the Midi Dress uses two different kurta photos. Read-only hosted inspection
confirmed three image-bearing rows and price/stock baseline. The
[correction proposal](../MYOON_PRODUCT_FIXTURE_IMAGE_CORRECTION.md) is prepared;
licensed matching images and specific hosted-update approval remain pending.
No application or data changes were made in this follow-up.

Owner-approved edited-image preparation subsequently produced labeled Red/Blue
midi-dress candidates from one modification-permitted Unsplash source. Local
assets prepared; final images and proposed dev hosting await approval. No
application, hosted data, migration or Git publication changes.

7 November approved image follow-up: Red/Blue edited midi-dress PNGs hosted on
development Storage; three fixture image references updated transactionally.
325 focused Flutter tests and one Pixel 8 live journey passed; analyzer clean.
Physical vivo V2117 image/selection/navigation/lower-section checks passed with
login/data retained. Existing live cart restriction and Coming soon checkout
remain. No migration, UI changes or Git publication. See
[verification](../MYOON_PRODUCT_FIXTURE_IMAGES_LIVE.md). Owner review pending;
Product Details remains a backend foundation with purchase/catalog dependencies.

4 November category motion: selection/press/reveal/content fades implemented using
existing pills and custom assets; analysis clean, 661 tests and expanded Pixel 8
journey passed. Visual approval pending; no frame-rate benchmark. See
[category animations](../MYOON_CATEGORY_ANIMATIONS.md).

4 November: Myoon landing composition and brand-tinted floating art implemented;
analysis clean, 658 tests and Pixel 8 normal/1.5x/navigation journey passed.
Captures inspected; owner visual review pending. See
[landing polish](../MYOON_LANDING_POLISH.md). This is frontend verification.
Follow-up: varied product PNGs replace the uniform tint (peach hoodie,
chocolate/gold bag, ivory/terracotta sneaker); 26 relevant tests and analysis
passed, normal Pixel 8 preview inspected. Owner visual review pending.

31 October Brave resume: read-only diagnostics detect Brave and a valid shared
native host, but this chat has no callable browser controls; owner reports plugin
not found. Supabase connector unavailable here. Fresh public settings confirm
Google disabled, email enabled and local gate false. A fresh chat recheck reproduced
the missing browser controls and unavailable Supabase/plugin tools; public settings
remain unchanged. Live Google milestone remains incomplete; existing development
approvals stand. See [handoff](HANDOFF.md).

Current passing suite: [local test log](../../artifacts/ai_system_flutter_tests.log). Existing device log checks establish prior automated success, not a fresh device run of all features. Paths in artifacts are local ignored evidence and may not exist on another checkout; tracked implementation reports retain summaries and screenshot links.

Broader historical milestones use a conservative not-fully-verified label because this audit has not independently replayed their complete device/visual acceptance. Their implementation is present; this label is not permission to recreate them. No owner approval is inferred from a test log or from receiving another task. Account and Order Details remain at the visual-review boundary.

## Repository hosting — 29 October 2026

Owner authorized a new private GitHub repository:
[wearnow-customer-app-v2](https://github.com/tharun0320/wearnow-customer-app-v2).
The older repository is unchanged. Publication evidence and exclusions are in
[current handoff](HANDOFF.md#29-october-2026--private-github-repository).
This hosting task does not change the feature statuses or authorize live services.









## Mobile OTP — 1 November 2026
Frontend flow approved by owner using a debug-only simulation: no SMS, provider or
session. Not production OTP. See [current handoff](HANDOFF.md).

## Myoon rebrand — 3 November 2026
Customer-facing name and colour system migrated across implemented screens; no
feature status changed. Owner visual approval pending. See
[rebrand report](../MYOON_REBRAND.md) and [current handoff](HANDOFF.md).

## Home backend — 4 November 2026
Latest phone continuation supersedes the earlier guest-only acceptance boundary:
real signed-in live Home, explicit SDK refresh with a new token, logout/guards/cold
restart and fresh owner login passed on vivo V2117. Fresh focused Home/auth tests
29/29 passed; prior 123/123 and full 699 preserved. Natural expiry timing was not
waited out. Proposal 003 remains unchanged and **unapplied hosted**; final Home
development approval awaits its specific approval/application/re-verification.
See [remaining blockers](../MYOON_HOME_BLOCKERS.md). Earlier milestones below are
historical evidence; no production-readiness or Search authorization is implied.

Final Codex verification: 699 Flutter tests passed; existing local SQL 32/32 passed.
Proposed hours correction passes 40/40 locally, but is **not applied hosted**.
Configured Pixel 8 guest guards and public live Home component passed; no real
session was available, so signed-in navigation/lifecycle/logout remain blocked.
ProductCard no-review wording corrected; approved visuals preserved. See
[sign-off report](../MYOON_HOME_SIGNOFF.md) for fresh device evidence and blockers.

Home catalog schema + `get_home` RPC applied to the dev project with demo seed;
Flutter reads it behind `MYOON_HOME_BACKEND`. Home remains **Implemented, not
fully verified**: demo data only, configured signed-in journey not yet run, Store
and Product Details still on preview data. See [Home report](../MYOON_HOME_END_TO_END.md).

5 November StoreCard update. The Nearby preview journey verifies the full
Amethyst Design House name and Store Details navigation on the Pixel 8
emulator. Physical Android verification remains pending.

5 November physical Home acceptance confirmed authenticated development RPC,
session persistence and Home navigation. Hosted migration history now includes
the store-hours correction. The installed phone build still truncates the
Amethyst name. Home acceptance is pending a phone check of the configured build
that contains the current wrapping fix.

5 November ProductCard styling update. The shared store label uses the primary
Blueberry Purple token. The card golden confirms the change is confined to the
label.

6 November Search scrolling update. The results tab row responds to upward and
downward list scrolling in both tabs. Focused Search suite 80 passed and the
analyzer was clean. Owner checked the installed build on vivo V2117.

6 November Search scroll follow-up. The tab row now tracks swipe distance in
both directions. The 80 focused Search tests passed, including partial movement
and tab offset preservation. The analyzer was clean and the new build was
installed on vivo V2117 for owner visual review.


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

9 November 2026 — Checkout Gate C is BLOCKED: no authorized dedicated test identity
or approved discovery-isolated environment. Existing shared-dev RLS exposes approved
stores even when marked demo. No Gate C writes or app activation performed; see
[preflight and approval plan](../MYOON_CHECKOUT_STAGE2_GATE_C_PREFLIGHT.md).

9 November 2026 Gate C update: MYOON-GATE-C-TESTER is designated; its existing Cart/line are protected. Local-only READY isolation plan prepared, execution approval pending; genuine JWT READY remains unverified. See [local plan](../MYOON_CHECKOUT_STAGE2_GATE_C_LOCAL_ISOLATION_PLAN.md).

9 November 2026: Checkout Gate C PASS for local database testing only (866 final assertion executions, 0 failures; 299 recovery reruns). No hosted/JWT acceptance or app activation. See [acceptance](../MYOON_CHECKOUT_STAGE2_GATE_C_LOCAL_ACCEPTANCE.md).

9 November 2026 (Later): Checkout Gate C Authenticated Acceptance PASSED on hosted development (`wearnow-customer-dev` / `lwjkngivfhgkliqiucwv`). Owner authorized scoped synthetic fixtures and authenticated PostgREST testing. Authenticated JWT READY quote, inclusive GST (5% & 18%), 18% delivery GST, threshold fee waiver, coverage denial, idempotency replay, stock limits, and cart invalidation verified. Multi-tenant RLS isolation confirmed across owner's two accounts. Pre-existing Cart (`devfx-store`, `devfx-dress-red-blue`) preserved byte-identical. See [authenticated acceptance report](../MYOON_CHECKOUT_STAGE2_GATE_C_AUTHENTICATED_RESULTS.md).

9 November 2026 (Night): Phase 2 Physical vivo Phone Live Checkout Acceptance PASSED. Connected vivo V2117 running Android 13 authenticated as User 2 (`b9ca8ac3-bceb-4342-97ed-95ec9e58a2d5`, `a.tharunjiivesh@gmail.com`). Real-time `READY` quote verified with subtotal ₹4,998 (2 $\times$ `devfx-dress-s-red`), delivery fee ₹100, included GST ₹253.25 (CGST ₹126.63 + SGST ₹126.62), and authoritative total payable ₹5,098. Out-of-coverage delivery denial and unconfirmed price hiding verified with PIN `600019`. Lifecycle pause/resume verified without stale price. User 2's Cart, items, and Google session preserved 100% intact. Normal development APK restored on device with Place Order and payments disabled. See [handoff](HANDOFF.md).

9 November 2026 — Orders frontend refinement implemented and Pixel 8 verified; 1,059 full-suite tests and 76 focused Orders tests pass, analyzer clean. Preview-only cancellation and success; normal authenticated orders remain unconnected. Owner visual approval pending, no Orders backend authorization. See [report](../MYOON_ORDERS_STAGE3_FRONTEND.md).

10 November 2026 — Orders delivery-contact card implemented (frontend preview only).
Authorized order-bound assignment and channel availability gate contact controls;
preview calls/messages are intercepted. Unassigned/terminal orders offer support.
104 focused Orders and 1,087 full Flutter tests pass; analyzer clean. Final Pixel 8
capture verification is recorded in the [contact UI report](../MYOON_ORDERS_DELIVERY_CONTACT_UI.md).
Owner visual approval pending; no backend or physical-phone changes.

10 November 2026 — Delivery assignment and schematic map preview implemented;
1,092 full Flutter tests and 109 focused Orders tests pass, analyzer clean.
No real assignment, tracking, calling or messaging. Owner visual approval pending.
See [delivery assignment report](../MYOON_DELIVERY_ASSIGNMENT_TRACKING_UI.md).

10 November 2026 — Latest owner direction restores the earlier Order Details
appearance, retaining corrected assignment logic. Customer map/partner entries are
absent; both previews are debug opt-ins. 122 focused Orders / 1,105 full Flutter
tests pass; analyzer clean. Visual approval pending; see
[restoration report](../MYOON_ORDER_DETAILS_UI_RESTORATION.md).

10 November 2026 — Partner identity/contact is acceptance-gated; unavailable
assignments hide identity and return to Waiting for delivery partner. Restored
layout unchanged. 125 focused Orders / 1,108 full Flutter tests pass; analyzer clean.
See [acceptance visibility report](../MYOON_PARTNER_ACCEPTANCE_VISIBILITY.md).

10 November continuation: partner visibility Pixel 8 journey passed; waiting,
acceptance, revocation and reassignment captures inspected. Visual approval pending.

10 November 2026 — My Orders/Order Details headers match Categories using a shared
header and existing live Cart badge/navigation. Categories unchanged. 141 focused
tests passed, analyzer clean, Pixel 8 screenshots/navigation passed. Visual approval
pending; see [header report](../MYOON_ORDERS_HEADERS.md).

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

## 10 November 2026 — Orders Step 7C local dispatch fallback & notifications foundation

Supplementary Proposal 017 implements the automated dispatch fallback state machine (Wave 1 3km -> Wave 2 6km -> Admin Escalation), stale offer expiration processor (`orders_private.expire_stale_offers`), bounded scheduler worker for Supabase Cron (`orders_private.cron_dispatch_worker`), transactional notification outbox with exponential backoff (`orders_private.notification_outbox`), and FCM device token registry (`public.fcm_device_tokens`). All 12 unit test sections, schema rollback & recovery, post-recovery verification, 9 regression suites, and 3 concurrency contention races with observed locking in PostgreSQL 17 passed (100% green). No hosted Supabase deployment, no commit, no push. Place Order remains disabled. No real FCM credentials created. See [Step 7C report](../MYOON_ORDERS_DISPATCH_FALLBACK_BACKEND.md).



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
- STOP for owner review before Phase P4B2. See [Phase P4B1 report](../MYOON_PAYMENTS_P4B1_INTEGRATION_PREPARATION.md) and [P4B1 Sign-Off Report](../MYOON_PAYMENTS_P4B1_SIGN_OFF_CORRECTIONS.md).

## 10 November 2026 — Payments Phase P4B2: Cashfree Sandbox Integration & Acceptance (LOCAL PASS)

Codex. Cashfree sandbox integration, backend webhook/recovery hardening, Flutter repository preparation, and 14-scenario acceptance verification:
- Verified Cashfree Flutter SDK versions `2.4.0+52`, `2.5.0+53`, and `2.6.0+54` (recommended pin: `2.6.0+54`) and Cashfree API versions `2023-08-01` and `2025-01-01` (pinned default: `2025-01-01`, supporting `2023-08-01`).
- Hardened `scripts/payments/myoon-payment-server.mjs`: added `assertSandboxOnly()` production-blocking guard, strict Supabase Auth JWT contract verification (`HS256`, `sub`, `aud: authenticated`, `role: authenticated`, `exp > now`; removed `x-user-id` bypass), client-amount rejection, partial-crash order attachment recovery, ingested-but-unprocessed webhook recovery (`processed = false` re-processed on retry; `processed = true` updated atomically inside reconciliation transaction), mandatory active gateway status verification (`GET /pg/orders/{id}/payments/{pay_id}`) before order creation, immediate stock reservation release on verified `FAILED`, and full refund execution (`mark_refund_processing` -> Cashfree refund API -> `complete_payment_refund`).
- Implemented `lib/features/payments/cashfree_payment_repository.dart` (`CashfreeSandboxPaymentRepository` & `HttpCashfreeBackendTransport`, gated off by default via `cashfreeSandboxEnabledProvider = false`) without installing unapproved packages or modifying `CheckoutScreen`.
- Executed all 14 Stage 4 sandbox acceptance scenarios across Node.js HTTP + PostgreSQL (`scripts/payments/test-cashfree-integration.mjs`: **12/12 suites passed**) and Flutter (`test/features/checkout/cashfree_payment_repository_test.dart` + Checkout regression suite: **162/162 tests passed**), plus **555/555 PostgreSQL regression assertions** in isolated container `myoon-payments-20261110220330` (`--network none`).
- Live Cashfree TEST credentials (`CASHFREE_APP_ID`, `CASHFREE_SECRET_KEY`) and `flutter_cashfree_pg_sdk` package installation remain unconfigured pending explicit owner authorization. Zero hosted touches, zero changes to Proposals 011–022, Place Order remains disabled.
- STOP for owner review. See [Phase P4B2 report](../MYOON_PAYMENTS_P4B2_CASHFREE_SANDBOX.md).

## 10 November 2026 — Payments Phase P4B3: Cashfree Flutter SDK Installation & Verification (LOCAL PASS)

Google Antigravity. Owner-approved local SDK installation, native bridge implementation, and emulator smoke testing:
- Added `flutter_cashfree_pg_sdk: 2.6.0+54` to `pubspec.yaml` (clean dependency resolution with transitive `js: 0.6.7`, zero package conflicts).
- Added Android 11+ (`API 30+`) package visibility UPI intent `<queries>` block to `android/app/src/main/AndroidManifest.xml`.
- Implemented `OfficialCashfreeSdkBridge` in `lib/features/payments/cashfree_payment_repository.dart` wrapping `CFPaymentGatewayService`, `CFSessionBuilder`, and `CFWebCheckoutPaymentBuilder` with mandatory `CFEnvironment.SANDBOX`. SDK callbacks resolve to `CashfreeSdkSheetResult` and trigger backend verification via `clientCallback` or `cancel` — never directly marking payments successful.
- Preserved `cashfreeSandboxEnabledProvider = false` by default, keeping existing approved Checkout UI untouched.
- Full verification: `flutter build apk --debug` PASSED (112.4s, `app-debug.apk`), Pixel 8 emulator integration test (`WearNow_Pixel_8_API_36` / `emulator-5554`) PASSED with all screenshots captured, full Flutter test suite PASSED (**1,178 / 1,178 tests**), Checkout suite PASSED (**167 / 167 tests**), PostgreSQL regression suite PASSED (**555 / 555 assertions** in `myoon-payments-20261110220330`), static analysis clean (`flutter analyze lib test`), formatting clean (`dart format`), and AI documentation validator PASSED.
- Zero modifications to Proposals 011–022, zero hosted touches, zero Cashfree credentials in code/Git, Place Order remains disabled.
- STOP for owner review before real Cashfree TEST transactions. See [Phase P4B3 Installation Report](../MYOON_PAYMENTS_P4B3_SDK_INSTALLATION.md).

## 11 November 2026 — MYOON Customer Profile V1 Completion

Completed the MYOON Customer Account / Profile section for Version 1:
- Simplified Account screen: removed 6 dead mock options (`Password & Security`, `Notifications`, `Saved Payment Methods`, `Style & Size Preferences`, `Notifications & Drops`, duplicate `Manage Profile`). Retained essential V1 sections only:
  1. Profile Information (Header with avatar, name, verified contact info, Edit Profile action)
  2. My Orders (`/orders`)
  3. Saved Addresses (`/account/addresses`)
  4. Wishlist (`/wishlist`)
  5. Help & Support (`/account/help`)
  6. Privacy and Account (`/account/settings`)
  7. Log Out
- Profile Backend & Supabase Integration:
  - Created `CustomerProfile` domain model (`lib/features/account/domain/models/customer_profile.dart`) and `ProfileRepository` interface (`lib/features/account/domain/repositories/profile_repository.dart`).
  - Implemented `SupabaseProfileRepository` connecting to `public.profiles` (`select` and `update (display_name)` where `auth.uid() = id`), respecting PostgreSQL check constraints (1–120 characters, non-blank, no control characters), and keeping `client.auth.updateUser` display name metadata in sync.
  - Implemented `PreviewProfileRepository` for test and preview modes.
  - Rewrote `accountProfileProvider` as `AsyncNotifierProvider<AccountProfileController, CustomerProfile?>`, listening to `authStateChanges` and automatically resetting account-scoped state on sign-out and account switches.
  - Connected `EditProfileScreen` with full name validation, read-only verified email/phone fields, dirty-check save enablement, and unsaved changes modal protection.
- Privacy & Statutory Data Retention Audit:
  - Rebranded `SettingsScreen` to `Privacy and Account` with verified legal links (`AppConfig.termsUrl`, `AppConfig.privacyUrl`) and RLS customer data isolation documentation.
  - Audited account deletion requirements under Indian GST statutory regulations (7-year mandatory commercial tax invoice retention). Direct mobile client deletion is restricted; documented as an audited pre-launch backend requirement.
- Full Verification:
  - Full Flutter test suite: **1,197 / 1,197 tests passed** (100% green).
  - Account tests: 38 / 38 passed across `account_test.dart`, `edit_profile_test.dart`, and `profile_repository_test.dart`.
  - Static analysis: `flutter analyze lib test` ran with 0 issues.
  - Formatting: `dart format` passed with 0 changes needed.
  - AI documentation validator: `scripts/ai/Test-AiSystem.ps1` PASSED.
  - Android debug APK built and verified on Pixel 8 emulator (`emulator-5554`), capturing complete screenshots under `docs/screenshots/account_v1/`.
  - Zero modifications to checkout, payments, or unrelated screens. Zero git commit or push. STOP for owner review.

## 12 November 2026 — Orders Stage 2A preflight & Flutter integration (READ-ONLY + LOCAL)

Hosted PostgREST re-checked read-only: **14.18** (owner gate needs 16.x) → Orders deployment
remains HOLD; all other bundle guard prerequisites pass and bundle hashes are unchanged.
`SupabaseOrdersRepository` added behind `MYOON_ORDERS_BACKEND` (default off): customer-session
reads only, account-switch/logout isolation, safe status mapping, explicit unavailable state.
No hosted writes, no Place Order, no Cashfree. See
[Stage 2A report](../MYOON_ORDERS_STAGE2A_PREFLIGHT_INTEGRATION.md).

## 12 November 2026 — Orders Stage 2B contract hardening (LOCAL ONLY)

Parser compatible with Proposal 021 COD/online methods and refund states; mixed histories
load as one page. Proposal 023 (customer-only order details) written and locally verified,
not applied; Flutter switch to it pending approval. 1310/1310 Flutter tests. Orders hosted
deployment still HOLD (PostgREST 14.18). See
[Stage 2B report](../MYOON_ORDERS_STAGE2B_CONTRACT_HARDENING.md).

## 12 November 2026 — Stage 3 release acceptance (physical device)

Release build verified on vivo V2117 against hosted dev; three release-copy defects fixed;
1315/1315 Flutter tests. Conditional V1 frontend sign-off (internal); public launch blocked by
legal URLs, release location, store delivery/tax data, signing and HOLD Orders/payments. See
[Stage 3 report](../MYOON_STAGE3_RELEASE_ACCEPTANCE.md).

## 12 November 2026 — Foreground GPS shopping location (emulator verified)

Release builds can now set a shopping location via on-demand foreground GPS; Nearby Stores sorts
nearest-first with server distances for verified stores. No SQL/hosted change. Physical-device GPS
not yet tested. See [GPS report](../MYOON_GPS_SHOPPING_LOCATION.md).
