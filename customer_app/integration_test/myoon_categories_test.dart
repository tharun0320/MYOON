import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/core/widgets/category_pill_selector.dart';
import 'package:wearnow_customer/core/theme/app_dimensions.dart';
import 'package:wearnow_customer/features/home/presentation/providers/home_controller.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/main.dart' as entry;

/// Home category pills with the owner icon pack: selection, filtering,
/// horizontal scrolling and reveal. Preview catalog only.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Myoon category pills select, filter and scroll', (tester) async {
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
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    String selected() =>
        container.read(homeControllerProvider).selectedCategoryId;
    int products() =>
        container.read(homeControllerProvider).filteredProducts.length;
    final allCount = products();
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -260),
    );
    await settle();
    await shot('01_all_items');

    final row = find.byType(CategoryPillSelector);
    Future<void> pick(String label) async {
      final pill = find.descendant(of: row, matching: find.text(label));
      await tester.ensureVisible(pill);
      await settle();
      await tester.tap(pill);
      await settle();
    }

    await pick('Womenswear');
    expect(selected(), 'womenswear');
    expect(products(), lessThanOrEqualTo(allCount));
    debugPrint('MYOON_CAT all=$allCount womenswear=${products()}');
    await shot('02_womenswear');

    await pick('Accessories & Bags');
    expect(selected(), 'accessories');
    final reducedPill = tester.getRect(
      find.byKey(const ValueKey('category_bg_accessories')),
    );
    expect(
      reducedPill.right,
      lessThanOrEqualTo(
        tester.view.physicalSize.width / tester.view.devicePixelRatio -
            AppSpacing.screen +
            1,
      ),
    );
    debugPrint('MYOON_CAT accessories=${products()}');
    await shot('03_accessories_scrolled');

    await pick('All Items');
    expect(selected(), 'all');
    expect(products(), allCount);
    await shot('04_all_items_again');

    // Rapid asynchronous changes must leave the latest category/products visible.
    final controller = container.read(homeControllerProvider.notifier);
    for (final id in ['womenswear', 'menswear', 'accessories', 'all']) {
      controller.selectCategory(id);
      await tester.pump(const Duration(milliseconds: 40));
    }
    await settle();
    expect(selected(), 'all');
    expect(products(), allCount);
    await pick('All Items');
    await pick('All Items');
    expect(products(), allCount);

    // Partially hide the next pill, then let the selector reveal it itself.
    final scroll = tester
        .state<ScrollableState>(
          find.descendant(of: row, matching: find.byType(Scrollable)),
        )
        .position;
    final womenswear = find.descendant(
      of: row,
      matching: find.text('Womenswear'),
    );
    final label = tester.getRect(womenswear);
    scroll.jumpTo(
      (scroll.pixels + label.left + label.width / 2).clamp(
        scroll.minScrollExtent,
        scroll.maxScrollExtent,
      ),
    );
    controller.selectCategory('womenswear');
    await settle();
    final revealed = tester.getRect(womenswear);
    expect(revealed.left, greaterThanOrEqualTo(0));
    expect(
      revealed.right,
      lessThanOrEqualTo(
        tester.view.physicalSize.width / tester.view.devicePixelRatio,
      ),
    );

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    controller.selectCategory('accessories');
    await settle();
    expect(selected(), 'accessories');
    final lastPill = tester.getRect(
      find.byKey(const ValueKey('category_bg_accessories')),
    );
    expect(
      lastPill.right,
      lessThanOrEqualTo(
        tester.view.physicalSize.width / tester.view.devicePixelRatio -
            AppSpacing.screen +
            1,
      ),
    );
    for (final pill in tester.widgetList<AnimatedContainer>(
      find.descendant(of: row, matching: find.byType(AnimatedContainer)),
    )) {
      expect(pill.duration, Duration.zero);
    }
    expect(tester.takeException(), isNull);
    await shot('05_reduced_motion');
  });
}
