import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/core/widgets/app_search_bar.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/core/widgets/store_logo.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/stores/presentation/screens/store_details_screen.dart';
import 'package:wearnow_customer/main.dart' as entry;

/// Store logos on Home cards, Search store rows and Store Details. Preview
/// fixtures carry no approved logos, so the storefront mark is expected.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('store identity across Home, Search and Store Details', (
    tester,
  ) async {
    var converted = false;
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      await Future<void>.delayed(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> shot(String name) async {
      expect(tester.takeException(), isNull, reason: name);
      if (!converted) {
        await binding.convertFlutterSurfaceToImage();
        converted = true;
      }
      await binding.reassembleApplication();
      await tester.pump(const Duration(milliseconds: 300));
      final frames = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => binding.scheduleFrame(),
      );
      try {
        await binding.takeScreenshot(name).timeout(const Duration(seconds: 30));
      } finally {
        frames.cancel();
      }
    }

    entry.main();
    await settle();
    await tester.tap(find.byKey(const Key('debug_explore_home_button')));
    await settle();
    await settle();

    final cards = find.descendant(
      of: find.byType(HomeScreen),
      matching: find.byType(StoreCard),
    );
    await tester.ensureVisible(cards.first);
    await settle();
    expect(
      find.descendant(of: cards.first, matching: find.byType(StoreLogo)),
      findsOneWidget,
    );
    await shot('01_home_store_card');

    // Horizontal Nearby Stores scrolling keeps cards intact.
    await tester.drag(cards.first, const Offset(-300, 0));
    await settle();
    await shot('02_home_store_scrolled');

    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, 2000),
    );
    await settle();
    await tester.tap(
      find.descendant(
        of: find.byType(HomeScreen),
        matching: find.byType(AppSearchBar),
      ),
    );
    await settle();
    await tester.enterText(find.byType(TextField).first, 'Moksha');
    await settle();
    final row = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('search-store-'),
    );
    expect(row, findsWidgets);
    await shot('03_search_store_row');

    await tester.tap(row.first);
    await settle();
    await settle();
    expect(find.byType(StoreDetailsScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('store-profile-logo')), findsOneWidget);
    await shot('04_store_details_logo');
  });
}
