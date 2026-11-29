import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/account/presentation/screens/account_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/notifications/notification_provider.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Notifications normal bells, local read filters and paged preview',
    (tester) async {
      Future<void> settle() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump(const Duration(milliseconds: 500));
      }

      var converted = false;
      Future<void> shot(String name) async {
        expect(tester.takeException(), isNull);
        if (!converted) {
          await binding.convertFlutterSurfaceToImage();
          converted = true;
        }
        await binding.reassembleApplication();
        await tester.pump(const Duration(milliseconds: 350));
        final timer = Timer.periodic(
          const Duration(milliseconds: 100),
          (_) => binding.scheduleFrame(),
        );
        try {
          await binding.takeScreenshot(name);
        } finally {
          timer.cancel();
        }
      }

      entry.main();
      await settle();
      await tester.tap(find.byKey(const Key('debug_explore_home_button')));
      await settle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(CustomerApp)),
      );
      await tester.tap(find.byIcon(LucideIcons.bell));
      await settle();
      expect(find.text('No notifications yet'), findsOneWidget);
      await shot('01_normal_empty_inbox');
      await tester.tap(find.byTooltip('Back'));
      await settle();
      await tester.tap(find.byKey(const ValueKey('nav-tab-account')));
      await settle();
      final account = tester.state(find.byType(AccountScreen));
      await tester.ensureVisible(find.text('Notifications'));
      await settle();
      await tester.tap(find.text('Notifications'));
      await settle();
      await tester.tap(find.byTooltip('Back'));
      await settle();
      expect(tester.state(find.byType(AccountScreen)), same(account));
      container.read(appRouterProvider).go('/notifications?preview=sample');
      await settle();
      await shot('02_explicit_sample_inbox');
      await tester.tap(find.text('Unread'));
      await settle();
      await shot('03_unread_filter');
      final before = container
          .read(notificationInboxProvider(true))
          .requireValue
          .items
          .values
          .where((entry) => !entry.read)
          .length;
      await tester.tap(find.text('Mark as read').first);
      await settle();
      expect(
        container
            .read(notificationInboxProvider(true))
            .requireValue
            .items
            .values
            .where((entry) => !entry.read)
            .length,
        before - 1,
      );
      await tester.tap(find.text('All'));
      await settle();
      await shot('04_all_filter_read_state');
      await tester.scrollUntilVisible(
        find.text('Load more history'),
        350,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
        maxScrolls: 40,
      );
      await settle();
      await shot('05_scrolled_history');
      await tester.tap(find.text('Load more history'));
      await settle();
      expect(
        container.read(notificationInboxProvider(true)).requireValue.ids,
        hasLength(50),
      );
      await tester.tap(find.textContaining('Mark all loaded as read'));
      await settle();
      await tester.tap(find.text('Unread'));
      await settle();
      expect(find.text('No unread notifications'), findsOneWidget);
      await shot('06_no_loaded_unread');
      expect(container.read(authRepositoryProvider).currentUser, isNull);
      container.read(appRouterProvider).go('/notifications');
      await settle();
      expect(find.text('No notifications yet'), findsOneWidget);
    },
  );
}
