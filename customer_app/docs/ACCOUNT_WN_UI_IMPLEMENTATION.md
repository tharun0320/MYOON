# Account landing — WN_UI implementation

## Source and supported scope

Read-only design sources inspected: `C:/Users/Tharun/WN_UI/src/screens/AccountScreen.jsx`,
`src/components/ui/AppIcon.jsx`, `src/components/ui/ProfileAvatar.jsx`, and
the existing shell's Account tab registration. AccountScreen defines its own
avatar, group card and row; the inspector's ProfileAvatar is not substituted.
No standalone Edit Profile interface exists: both Edit Profile and Manage Profile
are toast-only in WN_UI. Their future navigation contract is a profile editor
opened above Account and returning to its preserved landing state; no editor
route is registered until that page is implemented.

The prior milestone is Order Details, verified with 441 passing tests and Pixel 8
integration. A separate live Order Tracking screen has deliberately not been
implemented. This Account landing has no dependency on live tracking.

## Component mapping and design

`AccountScreen` reproduces the centered sticky Profile heading, bare profile
hero, purple circular avatar with white/purple rings and radial glow, source
font sizes/weights, four white 20 dp group cards, 36 dp lavender icon tiles,
Lucide icons, subtle dividers/shadows, and centered red Log Out presentation.
`AccountProfileHeader`, `AccountGroupCard` and `AccountSettingRow` map directly
to the source's inline components. Existing Plus Jakarta Sans and brand tokens
are reused. Exact Account-only source tones are scoped in `AccountStyle`.
The hero uses a 250 ms entrance and rows use a 0.98 press scale; reduced motion
is honored. Rows have a minimum 60 dp target, semantic button labels and
keyboard activation. Text wraps naturally without fixed-height rows.

Account content is tested at 320/412/800 dp widths and 1×/2×/3× text. The existing
fixed-height bottom bar overflows at text scales above 1.5×; it is unchanged by
this scoped task. Full-shell baseline coverage and Android verification use up
to 1.5×. Higher-scale Account content is therefore verified independently of
that existing bar; full-app support above 1.5× requires a separate approved
bottom-navigation accessibility change.

The existing floating bottom navigation already reserves its own clearance;
Account adds 32 dp final scroll padding instead of duplicating the source's
120 dp browser-overlay allowance. No bottom-navigation styling is changed.

## Profile and session handling

`accountProfileProvider` is a read-only projection of the existing
`AuthRepository.currentUser` and `authStateChanges` contract. It owns no customer
record or authentication state. It subscribes before emitting the current value
to avoid losing an immediate broadcast session event. The current
`PreviewAuthRepository` always has no authenticated user.

The source's hardcoded Alex Vance, sample US phone and unsupported VIP status
are replaced with a user icon, Signed out, No authenticated profile and an
explicit Development preview badge in the same hero. No fake customer is seeded.
Supplied future AuthUser name, phone, email and photo are supported; missing
name/contact/photo use neutral fallback UI and failed photos fall back safely.
No membership claim, payment card, size preferences or notification opt-in is
invented. Signed-in data in widget tests is isolated test data only.

## Menu and navigation

All original entries retain their source order:

| Group | Entry | Current action |
|---|---|---|
| Hero | Edit Profile | Honest coming-soon feedback |
| Account | Manage Profile | Honest coming-soon feedback |
| Account | Password & Security | Honest coming-soon feedback; does not reuse the password-reset flow as account settings |
| Account | Notifications | Honest coming-soon feedback |
| Account | Delivery Locations | Honest coming-soon feedback; a shopping location is not a saved delivery address |
| Shopping | Wishlist & Saved Items | Existing `/wishlist`; live count from shared wishlist ID set |
| Shopping | Orders | Existing `/orders` branch; count from existing non-sample order repository |
| Shopping | Saved Payment Methods | Honest coming-soon feedback; no fictional Visa |
| Preferences | Style & Size Preferences | Honest coming-soon feedback |
| Preferences | Notifications & Drops | Honest coming-soon feedback; no opt-in claim |
| Support | WearNow Support & FAQ | Honest coming-soon feedback; no message sent |
| Support | App Settings & Privacy | Honest coming-soon feedback |
| Footer | Log Out | Leaves signed-out preview for `/login`, retaining local carts/wishlist; no remote sign-out claim |

Unlike WN_UI's Wishlist-to-Categories placeholder, Wishlist opens its implemented
destination. Orders opens its implemented tab rather than displaying a false
opened toast. The fifth visible tab maps to branch 3 in the stateful shell
(Stylist AI still has no branch). No sixth tab is added. Account uses a
PageStorageKey and remains mounted across tab changes. Existing debug-only
navigation guards already cover `/account` and its descendants. Release/profile
builds continue to deny shopping access without supported authentication.

When a connected authentication repository eventually exists, the existing
signOut contract is called only if that repository actually has a current user;
errors retain the page and show retry feedback. This task does not connect one.
No cart, wishlist, profile, inventory or checkout data is cleared by Account.

## Verification

Pre-change baseline: **441 tests passed** (`artifacts/account_baseline_tests.log`).
Recoverable checkpoint: `backups/account_before/`, containing existing edited
source copies, Git status and a complete pre-edit library SHA-256 manifest.

Formatting passed (266 Dart files, no remaining changes); `flutter analyze`
reports no issues. All **463 tests passed**, including 22 new Account tests.
The new coverage includes source structure/order, typed supplied/missing profile
fields and failed-photo fallback, existing auth stream updates, signed-out/release
restrictions, shared counts, Wishlist/Orders routing, every unavailable action,
safe preview exit and supported repository signout failures, tab state/scroll,
semantic/keyboard controls, and responsive Account content.

The SHA-256 checkpoint audit confirms the only existing library files changed
are `lib/app/routes.dart` and `lib/app/navigation/customer_tabs.dart`.
The existing tab-map test expectation is updated to the implemented Account
branch; previous test coverage is retained. Locked components, all other
completed screens and auth implementation retain their checkpoint hashes.
Logs: `artifacts/account_format.log`, `account_analyze.log`,
`account_all_tests.log`, `account_focused_tests.log` and
`account_changed_existing_lib.txt`.

Android integration passed on **WearNow_Pixel_8_API_36 / emulator-5554**:
`integration_test/account_test.dart`, `test_driver/account_driver.dart`, log
`artifacts/account_emulator.log`. The journey uses the normal debug Home entry
and Account tab, checks every original menu action, opens existing Wishlist and
Orders, retains Home/Orders/Account state and Account scroll, confirms Stylist AI
remains unavailable, captures 1.5× text, and verifies preview exit/reentry without
an authenticated user or cart data loss. The test clears the temporary preview
exit notice before tapping Login's debug entry, which that notice overlays.

Screenshots in `docs/screenshots/account/` were visually reviewed against
AccountScreen.jsx's actual styling and menu order:

- `01_account_profile_and_selected_tab.png`: source hero, signed-out fallback,
  original Account group and fifth-tab selection.
- `02_account_and_shopping_menu.png`: Shopping, Preferences and Support; together
  with the top capture, covers the full scrollable layout.
- `03_preferences_support_and_logout.png`: lower menu, Log Out and selected tab.
- `04_large_text_profile.png`: header/hero/Account rows at 1.5×.
- `05_large_text_lower_content.png`: lower rows and Log Out at 1.5×.
- `06_normal_app_account.png`: regular `lib/main.dart` debug app restored to
  Account, outside the integration harness (`artifacts/account_normal_launch.log`).

The emulator initially required a cold boot because its saved state stalled;
the complete integration run subsequently passed. Normal app verification also
confirmed the signed-out Account profile and fifth-tab selection.

No backend, image upload, notification service or profile write
is integrated. Future authenticated persistence must be implemented in the
existing auth/repository contracts with authoritative profile, membership,
saved-address, preference and payment metadata; those subpages are separate work.
