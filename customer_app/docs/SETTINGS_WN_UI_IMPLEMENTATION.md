# Settings — WN_UI implementation

## Source and scope
Read-only WN_UI `src/screens/AccountScreen.jsx` is the source. Its
AccountGroupCard and AccountSettingRow define white 20dp cards, 60dp rows,
36dp lavender icon surfaces, purple icons, slate text and subtle dividers.
No dedicated Settings screen or functioning preference controls exist in WN_UI.
The new landing groups are an adaptation of those components, not an exact
Settings screen port. Existing Flutter AccountGroupCard/AccountSettingRow are
reused without modification; global typography remains Plus Jakarta Sans.

## Architecture and behavior
`lib/features/settings/settings_screen.dart` contains the stateless landing and
scrollable information dialogs. `/account/settings` is a root overlay under the
existing disconnected-session route guard. Account's App Settings & Privacy
opens it; Back preserves Account's tab and scroll state. Existing inbox and
Edit Profile routes are reused. No new tab or unrelated screen was added.

Supported actions: view Notification inbox, open the local preview profile
editor, read frontend/local-data information. Notifications & Drops and Password
& Security open explicit unavailable-service explanations, without collecting
passwords or changing security or device permissions. About describes the
frontend build truthfully. No Help & Support implementation was started.

No usable dark theme, translations, preference repository or persistence package
was found. No switches, locale choices, fake saved preferences or duplicate
Riverpod service were added. There is no state to restore across restarts.
Version and legal links are omitted: no runtime version source or approved legal
destinations are configured. The local-data explanation is not a privacy policy.
Notification preferences remain unavailable; the inbox design is unchanged.

## Verification
Unit/widget coverage: Account entry/back, inbox and profile navigation,
unavailable actions, absence of security inputs or switches, no profile-data
requirement, 320dp scrolling/dialogs at 1x/2x/3x text. Existing Account tests remove
only Settings from their unsupported-action expectations, preserving menu order.
Logs: artifacts/settings_{analyze,tests,android,format}.log. Android journey and
captures use integration_test/settings_test.dart and test_driver/settings_driver.dart.
Screenshots: docs/screenshots/settings. Final results are in the
[current handoff](ai/HANDOFF.md).

Checkpoint: backups/settings_before with existing lib hashes and source copies.
Existing library changes are limited to routes.dart and Account's callback.
No backend, push, permissions, security simulation, dependencies or WN_UI edits.

## Future integration
Require approved preference capabilities and typed contracts before adding
controls. Durable local settings need a supported store, migration and restore
coverage. Remote preferences/security need authenticated ownership, verification,
error handling and server APIs. Push consent/token handling is separate work.
An approved privacy policy, terms and runtime version source can be connected
later. Stop for owner visual review.

Final results: analysis clean; all **493 tests passed**; Android driver passed.
Formatting check: 287 files, zero changes. AI documentation validator passed.
[Settings main](screenshots/settings/01_from_account.png) ·
[Unavailable preference feedback](screenshots/settings/03_unavailable_preferences.png) ·
[Full content after scroll attempt](screenshots/settings/04_scrolled_settings.png).
The Pixel 8 fits all rows; narrow-screen tests exercise actual scrolling.
