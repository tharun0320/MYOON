# Advanced Notifications — Phase 1

## Existing behavior preserved
The inbox already implemented All/Unread, individual reads, mark-all-loaded,
loading/error/empty states, safe product/order navigation and lazy paged lists.
These were extended, not rebuilt. No changes to Tracking or Stylist AI.

## Additions
- Category dropdown uses existing NotificationCategory values: General, Order,
  Product, Account. Filters combine with Unread and cover loaded pages. Empty
  category feedback is explicit; pagination remains accessible when no match
  exists. Bulk reads still explicitly affect all loaded records, not just matches.
- NotificationPreferencesScreen at /notifications/preferences, accessible from
  inbox toolbar, Account Notifications & Drops and existing Settings row.
- Typed InboxPreferences/inboxPreferencesProvider own only display settings:
  Start with Unread applies on new inbox visits; Show supplied timestamps affects
  existing rows immediately. Session-only; restart restores defaults.
- These controls do not change OS permissions, push/SMS delivery, subscriptions,
  incoming events or remote account state. The UI says so explicitly.

## Architecture and visual source
notification_preferences.dart holds a minimal Riverpod Notifier and the preference
screen. Existing notification repository/controller retain sole ownership of
records and read state. No additional inbox, service or persistence package.
Category filtering retains the original ID list on unfiltered All. Item-level
subscriptions remain; changing read state does not eagerly build all history.
PageStorage keys distinguish category/read/sample views.

No dedicated notification/preferences design exists in read-only WN_UI. Followed
existing native inbox and AccountScreen.jsx rounded white/lavender card patterns,
Plus Jakarta Sans and AppColors. Existing cards/layout retained; additions are
one dropdown and toolbar action, plus two native accessible preference switches.
Account and Settings changes are callback/description only.

## Preview data
Normal repository stays empty. Existing explicit debug layout fixtures now vary
category metadata for visual testing. Titles/descriptions remain generic layout
samples with no delivered event, purchase, timestamp, account claim or destination.
Sample labels stay visible. Categories describe fixture metadata, not real events.
Profile/release preview guards remain unchanged. No network, push SDK, permission
request or backend synchronization was added.

## Files and verification
Changed notifications_screen.dart, notification_repository.dart, Account and
Settings preference actions, app/routes.dart. New notification_preferences.dart,
advanced_notifications_test.dart and Android test/driver. Existing Settings and
Account tests updated for supported preference navigation; other coverage retained.
Checkpoint backups/advanced_notifications_before contains previous sources/hashes.
Evidence artifacts/advanced_notifications_*; final results in
[current handoff](ai/HANDOFF.md).

[Categories](screenshots/advanced_notifications/01_categories.png) ·
[Product filter](screenshots/advanced_notifications/02_product_category.png) ·
[Preferences](screenshots/advanced_notifications/03_local_preferences.png) ·
[Changed preferences](screenshots/advanced_notifications/04_changed_preferences.png).

## Remaining
Real notification preferences need agreed categories, authenticated ownership,
remote persistence/consent, reconciliation and delivery infrastructure. Durable
local display settings would require separately chosen storage; session reset is
explicitly disclosed. No such capability is implied here. Stop after Phase 1 for
owner visual approval. Phase 2 and Phase 3 must wait for that approval.

Final results: clean analysis; all **507 tests passed**; Pixel 8 journey passed.
Category and preference screenshots manually inspected. Existing read-state,
long-list, missing-data and responsive tests remain passing.
