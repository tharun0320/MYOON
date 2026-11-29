import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/main.dart' as entry;

/// Home header: location + cart + wishlist heart (no bell). Preview data.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  var converted = false;
  testWidgets('header shows heart, routes work, text scales', (t) async {
    Future<void> settle() async {
      await t.pump();
      await t.pump(const Duration(milliseconds: 650));
      await Future<void>.delayed(const Duration(milliseconds: 700));
      await t.pump(const Duration(milliseconds: 500));
    }

    Future<void> shot(String name) async {
      expect(t.takeException(), isNull, reason: name);
      if (!converted) {
        await binding.convertFlutterSurfaceToImage();
        converted = true;
      }
      await t.pump(const Duration(milliseconds: 300));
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

    final router = (() =>
        ProviderScope.containerOf(t.element(find.byType(CustomerApp)))
            .read(appRouterProvider));
    String path() =>
        router().routerDelegate.currentConfiguration.last.matchedLocation;
    Future<void> openHome() async {
      router().go('/login');
      await settle();
      await t.tap(find.byKey(const Key('debug_explore_home_button')));
      await settle();
      await settle();
    }

    entry.main();
    await settle();
    await openHome();
    final header = find.byType(HomeScreen);
    expect(
      find.descendant(of: header, matching: find.byIcon(LucideIcons.bell)),
      findsNothing,
    );
    final heart = find.descendant(
      of: header,
      matching: find.byIcon(LucideIcons.heart),
    );
    expect(heart, findsWidgets); // header first; product cards add more
    expect(t.widget<Icon>(heart.first).color, AppColors.secondary);
    await shot('01_header');

    await t.tap(find.bySemanticsLabel('Wishlist'));
    await settle();
    expect(path(), '/wishlist');
    expect(find.text('Nothing saved yet'), findsOneWidget);
    expect(find.text('Continue browsing'), findsOneWidget);
    await shot('02_wishlist_empty');
    await t.tap(find.text('Continue browsing'));
    await settle();
    expect(path(), '/home');

    await t.tap(find.bySemanticsLabel(RegExp('Shopping Cart')));
    await settle();
    expect(path(), '/cart');
    await shot('03_cart');
    router().go('/home');
    await settle();
    await t.tap(find.bySemanticsLabel(RegExp('Set shopping location')).first);
    await settle();
    expect(path(), '/shopping-location');
    await shot('04_location');
    router().go('/home');
    await settle();

    for (final scale in [1.3, 1.5]) {
      t.platformDispatcher.textScaleFactorTestValue = scale;
      await settle();
      await shot('05_header_${scale.toString().replaceAll('.', '_')}x');
    }
    t.platformDispatcher.clearTextScaleFactorTestValue();
  });
}
