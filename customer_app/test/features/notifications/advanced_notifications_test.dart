import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/notifications/notification_repository.dart';
import 'package:wearnow_customer/features/notifications/notification_provider.dart';
import 'package:wearnow_customer/features/notifications/notification_preferences.dart';

Future<void> settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(seconds: 1));
}

void main() {
  test('typed local preferences preserve other fields and reset with a new container', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final controller = c.read(inboxPreferencesProvider.notifier);
    controller.setStartUnread(true);
    controller.setShowTimestamps(false);
    expect(c.read(inboxPreferencesProvider).startUnread, isTrue);
    expect(c.read(inboxPreferencesProvider).showTimestamps, isFalse);
    final fresh = ProviderContainer();
    addTearDown(fresh.dispose);
    expect(fresh.read(inboxPreferencesProvider).startUnread, isFalse);
    expect(fresh.read(inboxPreferencesProvider).showTimestamps, isTrue);
  });
  testWidgets(
    'category filtering composes with unread without changing read records',
    (t) async {
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            notificationRepositoryProvider.overrideWithValue(
              MemoryNotificationRepository(const [
                InboxNotification(
                  id: 'a',
                  title: 'Product fixture',
                  description: 'Test',
                  category: NotificationCategory.product,
                ),
                InboxNotification(
                  id: 'b',
                  title: 'General fixture',
                  description: 'Test',
                  read: true,
                ),
              ]),
            ),
          ],
          child: const CustomerApp(),
        ),
      );
      await settle(t);
      final c = ProviderScope.containerOf(t.element(find.byType(CustomerApp)));
      c.read(appRouterProvider).go('/notifications');
      await settle(t);
      await t.tap(find.byType(DropdownButton<String>));
      await settle(t);
      await t.tap(find.text('Product').last);
      await settle(t);
      expect(find.text('Product fixture'), findsOneWidget);
      expect(find.text('General fixture'), findsNothing);
      await t.tap(find.text('Unread'));
      await settle(t);
      await t.tap(find.text('Mark as read'));
      await settle(t);
      expect(find.text('No unread notifications'), findsOneWidget);
      expect(
        c.read(notificationInboxProvider(false)).requireValue.items.length,
        2,
      );
    },
  );
  testWidgets(
    'preferences navigate, hide supplied dates and initialize next inbox filter',
    (t) async {
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            notificationRepositoryProvider.overrideWithValue(
              MemoryNotificationRepository([
                InboxNotification(
                  id: 'date',
                  title: 'Dated fixture',
                  description: 'Test',
                  timestamp: DateTime(2026, 1, 1),
                ),
              ]),
            ),
          ],
          child: const CustomerApp(),
        ),
      );
      await settle(t);
      final c = ProviderScope.containerOf(t.element(find.byType(CustomerApp)));
      final r = c.read(appRouterProvider)..go('/notifications');
      await settle(t);
      expect(find.textContaining('1 Jan 2026'), findsOneWidget);
      await t.tap(find.byTooltip('Inbox preferences'));
      await settle(t);
      await t.tap(find.text('Start with Unread'));
      await settle(t);
      await t.tap(find.text('Show supplied timestamps'));
      await settle(t);
      await t.tap(find.byTooltip('Back'));
      await settle(t);
      expect(find.textContaining('1 Jan 2026'), findsNothing);
      r.go('/notifications/preferences');
      await settle(t);
      expect(find.byType(NotificationPreferencesScreen), findsOneWidget);
      expect(c.read(inboxPreferencesProvider).startUnread, isTrue);
      r.go('/notifications');
      await settle(t);
      expect(
        t
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Unread'))
            .selected,
        isTrue,
      );
    },
  );
  for (final scale in [2.0, 3.0]) {
    testWidgets('preferences 320dp at $scale', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 568);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      await t.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: const NotificationPreferencesScreen(),
            ),
          ),
        ),
      );
      await t.scrollUntilVisible(find.text('Show supplied timestamps'), 200);
      await settle(t);
      expect(t.takeException(), isNull);
    });
  }
}
