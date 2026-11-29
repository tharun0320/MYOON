import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/app/navigation/navigation_access.dart';
import 'package:wearnow_customer/features/notifications/notification_repository.dart';
import 'package:wearnow_customer/features/notifications/notification_provider.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';

class _FailingRepository implements NotificationRepository {
  bool fail = true;
  Completer<NotificationPage>? pending;
  @override
  Future<NotificationPage> fetchPage({String? cursor, int limit = 25}) async {
    if (pending != null) return pending!.future;
    if (fail) throw StateError('Test failure');
    return NotificationPage(const []);
  }

  @override
  Future<void> markRead(Set<String> ids) async {
    throw StateError('Test write failure');
  }
}

void main() {
  test('default has no history, no delivery and no persistence across repository instances', () async {
    expect((await MemoryNotificationRepository().fetchPage()).entries, isEmpty);
    expect(
      navigationPreviewRedirect('/notifications', isDebugBuild: false),
      '/login',
    );
    expect(
      navigationPreviewRedirect(
        Uri.parse('/notifications?preview=sample').path,
        isDebugBuild: false,
      ),
      '/login',
    );
  });
  test('pagination, supplied timestamp ordering, stable ties, missing times and duplicate rejection', () async {
    final repo = MemoryNotificationRepository([
      const InboxNotification(
        id: 'missing',
        title: 'Missing time',
        description: 'No time supplied',
      ),
      InboxNotification(
        id: 'old',
        title: 'Older',
        description: 'Test',
        timestamp: DateTime.utc(2020),
      ),
      InboxNotification(
        id: 'new',
        title: 'Newer',
        description: 'Test',
        timestamp: DateTime.utc(2021),
      ),
    ]);
    final page = await repo.fetchPage(limit: 2);
    expect(page.entries.map((entry) => entry.id), ['new', 'old']);
    expect(
      (await repo.fetchPage(cursor: page.nextCursor)).entries.single.id,
      'missing',
    );
    expect(
      () => MemoryNotificationRepository([
        page.entries.first,
        page.entries.first,
      ]),
      throwsArgumentError,
    );
  });
  test('local read state survives pagination; mark loaded only and keep ID list identity', () async {
    final repo = notificationPreviewRepository();
    final container = ProviderContainer(
      overrides: [notificationRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    final initial = await container.read(
      notificationInboxProvider(false).future,
    );
    final ids = initial.ids;
    await container
        .read(notificationInboxProvider(false).notifier)
        .markRead(ids.toSet());
    expect(
      container.read(notificationInboxProvider(false)).requireValue.ids,
      same(ids),
    );
    expect(
      container
          .read(notificationInboxProvider(false))
          .requireValue
          .items
          .values
          .every((entry) => entry.read),
      isTrue,
    );
    await container.read(notificationInboxProvider(false).notifier).loadMore();
    expect(
      container.read(notificationInboxProvider(false)).requireValue.ids,
      hasLength(50),
    );
    expect(
      container
          .read(notificationInboxProvider(false))
          .requireValue
          .items
          .values
          .any((entry) => !entry.read),
      isTrue,
    );
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<ProviderContainer> mount(
    WidgetTester tester, {
    NotificationRepository? repo,
    String path = '/notifications',
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (repo != null)
            notificationRepositoryProvider.overrideWithValue(repo),
        ],
        child: const CustomerApp(),
      ),
    );
    await settle(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CustomerApp)),
    );
    container.read(appRouterProvider).go(path);
    await settle(tester);
    return container;
  }

  testWidgets('Notifications route, empty state and Back; Home has no bell', (
    tester,
  ) async {
    final container = await mount(tester, path: '/notifications');
    expect(find.text('No notifications yet'), findsOneWidget);
    container.read(appRouterProvider).go('/home');
    await settle(tester);
    expect(find.byIcon(LucideIcons.bell), findsNothing);
    expect(find.bySemanticsLabel('Wishlist'), findsOneWidget);
  });
  testWidgets('unread filter, read-all loaded and missing timestamp', (
    tester,
  ) async {
    await mount(
      tester,
      repo: MemoryNotificationRepository(const [
        InboxNotification(
          id: 'test',
          title: 'Test inbox item',
          description: 'Supplied test text',
        ),
      ]),
    );
    expect(find.text('Test inbox item'), findsOneWidget);
    expect(find.textContaining('ago'), findsNothing);
    await tester.tap(find.text('Unread'));
    await settle(tester);
    await tester.tap(find.textContaining('Mark all loaded as read'));
    await settle(tester);
    expect(find.text('No unread notifications'), findsOneWidget);
    await tester.tap(find.text('All'));
    await settle(tester);
    expect(find.text('Test inbox item'), findsOneWidget);
  });
  testWidgets('safe product destination and invalid destination feedback', (
    tester,
  ) async {
    final container = await mount(
      tester,
      repo: MemoryNotificationRepository(const [
        InboxNotification(
          id: 'a',
          title: 'Open product fixture',
          description: 'Test reference',
          target: NotificationTarget.product,
          targetId: 'prod-chennai-01',
        ),
        InboxNotification(
          id: 'b',
          title: 'Unavailable target fixture',
          description: 'No valid destination',
          target: NotificationTarget.order,
          targetId: 'missing-order',
        ),
      ]),
    );
    expect(
      await tester.runAsync(
        () => container
            .read(productRepositoryProvider)
            .getById('prod-chennai-01'),
      ),
      isNotNull,
    );
    await tester.tap(find.text('Unread'));
    await settle(tester);
    await tester.runAsync(() async {
      await tester.ensureVisible(find.text('Open product fixture'));
      await tester.tap(find.text('Open product fixture'));
      await tester.pump();
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await settle(tester);
    expect(
      find.byType(ProductDetailsScreen),
      findsOneWidget,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .join(' | '),
    );
    container.read(appRouterProvider).pop();
    await settle(tester);
    await tester.runAsync(() async {
      await tester.tap(find.text('Unavailable target fixture'));
      await tester.pump();
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await settle(tester);
    expect(find.textContaining('No available destination'), findsOneWidget);
  });
  testWidgets('loading, error and retry remain honest', (tester) async {
    final repo = _FailingRepository()..pending = Completer<NotificationPage>();
    final container = await mount(tester, repo: repo);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    repo.pending!.completeError(StateError('Test'));
    await settle(tester);
    expect(find.text('Notifications unavailable · Retry'), findsOneWidget);
    repo.pending = null;
    repo.fail = false;
    await tester.tap(find.text('Notifications unavailable · Retry'));
    await settle(tester);
    expect(container.read(notificationInboxProvider(false)).hasError, isFalse);
    expect(find.text('No notifications yet'), findsOneWidget);
  });
  testWidgets(
    'debug sample is explicit and normal route stays empty; large list stays lazy',
    (tester) async {
      final container = await mount(
        tester,
        path: '/notifications?preview=sample',
      );
      expect(find.text('DEVELOPMENT PREVIEW · SAMPLE INBOX'), findsOneWidget);
      expect(find.text('Sample layout item 25'), findsNothing);
      expect(tester.widgetList(find.byType(Material)).length, lessThan(30));
      await tester.tap(find.text('Unread'));
      await settle(tester);
      container.read(appRouterProvider).go('/notifications');
      await settle(tester);
      expect(find.text('No notifications yet'), findsOneWidget);
      expect(find.textContaining('Sample layout item'), findsNothing);
    },
  );
  for (final scale in [1.0, 2.0, 3.0]) {
    testWidgets('320 dp long content, scrolling and $scale text', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await mount(tester, path: '/notifications?preview=sample');
      await tester.drag(find.byType(ListView), const Offset(0, -350));
      await settle(tester);
      expect(tester.takeException(), isNull);
    });
  }
}
