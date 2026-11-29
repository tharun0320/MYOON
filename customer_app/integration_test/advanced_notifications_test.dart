import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';

import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Advanced notifications categories and session display preferences',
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
      final router = container.read(appRouterProvider);
      router.go('/notifications?preview=sample');
      await settle();
      await shot('01_categories');
      await tester.tap(find.byType(DropdownButton<String>));
      await settle();
      await tester.tap(find.text('Product').last);
      await settle();
      await shot('02_product_category');
      expect(find.text('Sample layout item 3'), findsOneWidget);
      await tester.tap(find.byTooltip('Inbox preferences'));
      await settle();
      await shot('03_local_preferences');
      await tester.tap(find.text('Start with Unread'));
      await settle();
      await tester.tap(find.text('Show supplied timestamps'));
      await settle();
      await shot('04_changed_preferences');
      await tester.tap(find.byTooltip('Back'));
      await settle();
      router.go('/account');
      await settle();
      await tester.ensureVisible(find.text('Notifications & Drops'));
      await settle();
      await tester.tap(find.text('Notifications & Drops'));
      await settle();
      expect(find.text('Local display settings only'), findsOneWidget);
      router.go('/notifications');
      await settle();
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Unread'))
            .selected,
        isTrue,
      );
      expect(find.text('No unread notifications'), findsOneWidget);
      await shot('05_normal_empty_unread');
      expect(container.read(authRepositoryProvider).currentUser, isNull);
    },
  );
}
