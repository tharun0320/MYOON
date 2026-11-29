import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/app/navigation/customer_tabs.dart';
import 'package:wearnow_customer/app/navigation/original_bottom_navigation_bar.dart';
import 'package:wearnow_customer/core/widgets/app_search_bar.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/main.dart' as entry;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('restored ring rotates and follows all five tabs on Android', (
    tester,
  ) async {
    const indicatorKey = ValueKey('active-nav-indicator');
    const ringKey = ValueKey('active-nav-ring');
    const iconKey = ValueKey('active-nav-icon');
    final bar = find.byType(OriginalBottomNavigationBar);
    final indicator = find.byKey(indicatorKey);
    final icon = find.byKey(iconKey);
    var converted = false;

    // Continuous rotation keeps scheduling frames, even at rest.
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> shot(String name) async {
      expect(tester.takeException(), isNull, reason: name);
      if (!converted) {
        await binding.convertFlutterSurfaceToImage();
        converted = true;
      }
      await tester.pump();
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

    Finder tab(int index) =>
        find.byKey(ValueKey('nav-tab-${customerTabs[index].id}'));
    double centerX(Finder finder) => tester.getCenter(finder).dx;
    void checkSelection(int index) {
      expect(
        tester.widget<OriginalBottomNavigationBar>(bar).currentIndex,
        index,
      );
      expect(centerX(indicator), closeTo(centerX(tab(index)), 1));
      expect(tester.widget<Icon>(icon).icon, customerTabs[index].icon);
      expect(tester.getSize(indicator), const Size.square(40));
      for (var i = 0; i < customerTabs.length; i++) {
        final label = find.descendant(
          of: tab(i),
          matching: find.text(customerTabs[i].label),
        );
        final opacity = find.ancestor(
          of: label,
          matching: find.byType(AnimatedOpacity),
        );
        expect(
          tester.widget<AnimatedOpacity>(opacity).opacity,
          i == index ? 0 : 1,
        );
      }
    }

    await entry.main();
    await settle();
    final preview = find.byKey(const Key('debug_explore_home_button'));
    await tester.ensureVisible(preview);
    await tester.tap(preview);
    await settle();
    checkSelection(0);
    await shot('01_home');
    final turns = tester.widget<RotationTransition>(find.byKey(ringKey)).turns;
    final firstAngle = turns.value;
    final iconTransform = tester
        .renderObject<RenderBox>(icon)
        .getTransformTo(null);
    await tester.pump(const Duration(milliseconds: 550));
    expect(turns.value, isNot(closeTo(firstAngle, .02)));
    expect(
      tester.renderObject<RenderBox>(icon).getTransformTo(null),
      iconTransform,
    );
    await shot('02_home_ring_rotated');

    for (final index in [1, 2, 3, 4, 0]) {
      final from = centerX(indicator);
      final to = centerX(tab(index));
      await tester.tap(tab(index));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 70));
      final mid = centerX(indicator);
      expect(
        mid,
        inExclusiveRange(from < to ? from : to, from < to ? to : from),
      );
      await settle();
      checkSelection(index);
      if (index == 1) await shot('03_categories');
    }

    for (final index in [4, 1, 3, 2, 0]) {
      await tester.tap(tab(index));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 35));
    }
    await settle();
    checkSelection(0);

    await tester.tap(
      find
          .descendant(
            of: find.byType(HomeScreen),
            matching: find.byType(AppSearchBar),
          )
          .first,
    );
    await settle();
    expect(bar, findsNothing);
    await binding.handlePopRoute();
    await settle();
    checkSelection(0);

    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await settle();
    checkSelection(0);
    await shot('04_home_text_1_5x');
  });
}
