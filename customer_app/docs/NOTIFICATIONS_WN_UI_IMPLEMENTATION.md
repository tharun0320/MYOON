# Notifications inbox — 28 October 2026

## Source and visual design
Inspected read-only `C:/Users/Tharun/WN_UI/src/screens/AccountScreen.jsx`
and searched WN_UI's source inventory for notifications. No dedicated inbox
exists; Account's Notifications and Notifications & Drops actions are toast
placeholders. This native inbox therefore follows Account's purple/orange,
Plus Jakarta Sans, white rounded surfaces and soft lavender highlighting.
All/Unread controls and read actions are new inbox interactions, not a claimed
pixel-for-pixel port of an unavailable source screen.

## Implementation
- `lib/features/notifications/notification_repository.dart`: typed stable IDs,
  category, title, description, optional timestamp and typed product/order target;
  page/cursor contract and session-only memory repository.
- `notification_provider.dart`: one Riverpod controller family, separate explicit
  preview instance, immutable ID/map snapshots and serialized read mutations.
- `notifications_screen.dart`: root inbox, loading/retry/empty states, All/Unread,
  explicit mark-read and mark-all-loaded actions, lazy keyed rows, paged history.
- Minimal existing edits: root route and release guard, Account inbox callback,
  Home bell callback and accessible label. Notification preferences remain a
  separate unavailable action. No existing card, filter sheet or tab design changed.

Normal repository starts empty; no customer activity is invented. Read changes
last for this app session only. Timestamps render only when supplied. Ordering is
newest supplied timestamp first, then missing timestamps, with stable ID ties.
The header labels the count and bulk action as **loaded** history; unread filtering
also covers loaded records. More history can be loaded while that filter is empty.
Pages deduplicate IDs; read changes retain the ID list and unchanged row identities.
Rows subscribe to their own record; All does not rebuild the full list per read.

Account → Notifications → Back preserves Account state. Home's existing bell opens
the same route. Optional product/order references are checked against existing
repositories before opening existing detail paths. Unsupported or missing records
show feedback. No arbitrary URLs, Tracking routes or new detail pages are created.
Opening an unread item uses the surviving inbox context when its row disappears.

## Preview boundary
Only explicit debug navigation to `/notifications?preview=sample` supplies the
isolated layout fixtures. A visible DEVELOPMENT PREVIEW label is always shown.
These 60 generic layout items have no timestamps, destinations or fabricated
purchase/delivery/security activity. Normal entry points do not seed them.
Profile/release remain subject to the existing disconnected-session route guard;
the sample repository/controller also reject non-debug use. No package, permission,
push token, network, notification service or authenticated persistence was added.

## Verification
Evidence logs are under `artifacts/notifications_*`. Unit/widget coverage includes
default empty data, deterministic pages/order, duplicates, local read state,
bulk loaded scope, loading/error/retry, entry/back paths, valid product and invalid
order destinations, lazy fixtures, missing dates, 320 dp and 1×/2×/3× text.
Android driver: `integration_test/notifications_test.dart` with
`test_driver/notifications_driver.dart`. Captures are under
`docs/screenshots/notifications/`.

Final check results and screenshot inspection are recorded in the
[current handoff](ai/HANDOFF.md). Checkpoint: `backups/notifications_before/`.
Existing library hash audit limits modifications to routes, navigation access,
Account action and Home header label; other existing library files are unchanged.

## Future APIs
Require authenticated ownership and authorization, stable remote cursors and
ordering, typed payload validation, deleted-reference handling, idempotent read
updates with reconciliation and retry. Remote unread totals and mark-all semantics
must be distinct from loaded-page counts. Durable local history, push delivery,
permission consent, token lifecycle, preference APIs and validated external deep
links are future separately authorized work. None operates in this implementation.

Stop for owner visual review; no approval is inferred.

Final results: formatting checked, analysis clean, **489 tests passed** (11 inbox
checks plus the preserved 478), Android journey passed on WearNow_Pixel_8_API_36.
AI docs/skills validator passed under pwsh. Screenshots visually inspected:
[normal empty](screenshots/notifications/01_normal_empty_inbox.png),
[populated sample](screenshots/notifications/02_explicit_sample_inbox.png),
[unread](screenshots/notifications/03_unread_filter.png),
[All/read state](screenshots/notifications/04_all_filter_read_state.png),
[scrolled history](screenshots/notifications/05_scrolled_history.png),
[no loaded unread](screenshots/notifications/06_no_loaded_unread.png).

## Phase 1 extension
Category browsing and local display preferences were added after the original
inbox milestone. See [Advanced Notifications report](ADVANCED_NOTIFICATIONS_IMPLEMENTATION.md).
Delivery/subscriptions/account sync remain disconnected.
