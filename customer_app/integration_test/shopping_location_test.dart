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
  testWidgets('Shopping location manual preview selection and navigation', (
    tester,
  ) async {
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
    await tester.tap(find.text('Set shopping location'));
    await settle();
    await shot('01_location_selector');
    await tester.tap(find.text('T. Nagar, Chennai · Preview'));
    await settle();
    await tester.ensureVisible(find.text('Confirm Manual Location'));
    await settle();
    await shot('02_selected_preview_area');
    await tester.tap(find.text('Confirm Manual Location'));
    await settle();
    expect(find.text('T. Nagar, Chennai · Preview'), findsOneWidget);
    await shot('03_home_selection');
    for (final path in [
      '/search',
      '/categories',
      '/nearby-stores',
      '/nearby-products',
      '/home',
    ]) {
      container.read(appRouterProvider).go(path);
      await settle();
    }
    expect(find.text('T. Nagar, Chennai · Preview'), findsOneWidget);
    await tester.tap(find.text('T. Nagar, Chennai · Preview'));
    await settle();
    await tester.tap(find.text('Adyar, Chennai · Preview'));
    await settle();
    await tester.ensureVisible(find.text('Confirm Manual Location'));
    await settle();
    await tester.tap(find.text('Confirm Manual Location'));
    await settle();
    expect(find.text('Adyar, Chennai · Preview'), findsOneWidget);
    expect(container.read(authRepositoryProvider).currentUser, isNull);
  });
}
