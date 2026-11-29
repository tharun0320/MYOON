import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/features/categories/presentation/screens/categories_screen.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';
import 'package:wearnow_customer/features/stores/presentation/screens/store_details_screen.dart';
import 'package:wearnow_customer/main.dart' as entry;

/// Login → Home → Categories → Store Details → Back → Product Details, at
/// normal and larger text. Runs on whichever Home repository the build
/// selects (preview unless MYOON_HOME_BACKEND is enabled).
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Home end-to-end journey', (tester) async {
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
    expect(find.text('Myoon.'), findsOneWidget);
    await shot('01_login');
    await tester.tap(find.byKey(const Key('debug_explore_home_button')));
    await settle();
    await settle();
    expect(find.byType(HomeScreen), findsOneWidget);
    await shot('02_home');

    await tester.tap(find.byKey(const ValueKey('nav-tab-categories')));
    await settle();
    expect(find.byType(CategoriesScreen), findsOneWidget);
    await shot('03_categories');
    await tester.tap(find.byKey(const ValueKey('nav-tab-home')));
    await settle();

    final store = find.descendant(
      of: find.byType(HomeScreen),
      matching: find.byType(StoreCard),
    );
    await tester.ensureVisible(store.first);
    await settle();
    await tester.tap(store.first);
    await settle();
    await settle();
    expect(find.byType(StoreDetailsScreen), findsOneWidget);
    expect(find.text('Store not found'), findsNothing);
    await shot('04_store_details');
    await binding.handlePopRoute();
    await settle();
    expect(find.byType(StoreDetailsScreen), findsNothing);

    final product = find.descendant(
      of: find.byType(HomeScreen),
      matching: find.byType(ProductCard),
    );
    await tester.ensureVisible(product.first);
    await settle();
    await tester.tap(product.first);
    await settle();
    await settle();
    expect(find.byType(ProductDetailsScreen), findsOneWidget);
    await shot('05_product_details');
    await binding.handlePopRoute();
    await settle();

    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    await settle();
    await shot('06_home_text_1_3x');
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await settle();
  });
}
