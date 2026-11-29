import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/core/widgets/category_pill_selector.dart';
import 'package:wearnow_customer/features/home/presentation/providers/home_category_tabs.dart';

void main() {
  final items = [
    for (final tab in homeCategoryTabs)
      CategoryPillItem(id: tab.id, label: tab.label, iconSlug: tab.icon),
  ];

  Widget host(String selected, ValueChanged<String> onSelected) => MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: CategoryPillSelector(
          items: items,
          selectedId: selected,
          onSelected: onSelected,
        ),
      ),
    ),
  );

  testWidgets('rapid selection reveals only the final category', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host('all', (_) {}));
    await tester.pumpWidget(host('accessories', (_) {}));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pumpWidget(host('all', (_) {}));
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    expect(position.pixels, closeTo(position.minScrollExtent, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion uses immediate selection and reveal', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(host('all', (_) {}));
    await tester.pumpWidget(host('accessories', (_) {}));
    await tester.pump();
    for (final background in tester.widgetList<AnimatedContainer>(
      find.byType(AnimatedContainer),
    )) {
      expect(background.duration, Duration.zero);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancelled press returns to full size without selecting', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(host('all', (_) => taps++));
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('All Items')),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      tester
          .widget<ScaleTransition>(find.byType(ScaleTransition).first)
          .scale
          .value,
      closeTo(0.98, 0.001),
    );
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ScaleTransition>(find.byType(ScaleTransition).first)
          .scale
          .value,
      1,
    );
    expect(taps, 0);
  });

  Iterable<String> assetsOf(WidgetTester tester, String label) => tester
      .widgetList<SvgPicture>(
        find.descendant(
          of: find.ancestor(of: find.text(label), matching: find.byType(Row)),
          matching: find.byType(SvgPicture),
        ),
      )
      .map((svg) => (svg.bytesLoader as SvgAssetLoader).assetName);

  test(
    'every category maps to a bundled owner icon in both variants',
    () async {
      expect(homeCategoryTabs.map((t) => t.icon), [
        'all_items',
        'womenswear',
        'menswear',
        'streetwear',
        'footwear',
        'luxury',
        'accessories',
      ]);
      TestWidgetsFlutterBinding.ensureInitialized();
      for (final tab in homeCategoryTabs) {
        for (final selected in [false, true]) {
          final svg = await rootBundle.loadString(
            CategoryPillSelector.iconAsset(tab.icon, selected: selected),
          );
          // Owner artwork is unchanged; the default outline colour baked into
          // the file is overridden at render time by the theme tint.
          expect(svg, contains(selected ? '#FFFFFF' : '#3E2C23'));
        }
      }
    },
  );

  testWidgets('selected pill is purple with white icon and bold label', (
    tester,
  ) async {
    await tester.pumpWidget(host('all', (_) {}));
    await tester.pumpAndSettle();
    expect(
      assetsOf(tester, 'All Items'),
      contains('assets/icons/categories/all_items_on_primary.svg'),
    );
    expect(
      assetsOf(tester, 'Womenswear'),
      contains('assets/icons/categories/womenswear_default.svg'),
    );
    final selectedText = tester.widget<Text>(find.text('All Items'));
    expect(selectedText.style!.color, AppColors.onPrimary);
    expect(selectedText.style!.fontWeight, FontWeight.w700);
    final other = tester.widget<Text>(find.text('Womenswear'));
    expect(other.style!.color, AppColors.textPrimary);
    final bg = tester.widget<AnimatedContainer>(
      find.byKey(const ValueKey('category_bg_all')),
    );
    expect((bg.decoration as BoxDecoration).color, AppColors.primary);
    // Unselected: Pearl White surface, Silver border, chocolate-tinted icon.
    final otherBg = tester.widget<AnimatedContainer>(
      find.byKey(const ValueKey('category_bg_womenswear')),
    );
    final otherDecoration = otherBg.decoration as BoxDecoration;
    expect(otherDecoration.color, AppColors.surface);
    expect((otherDecoration.border! as Border).top.color, AppColors.border);
    final icons = tester.widgetList<SvgPicture>(find.byType(SvgPicture));
    for (final icon in icons) {
      final asset = (icon.bytesLoader as SvgAssetLoader).assetName;
      expect(
        icon.colorFilter,
        asset.endsWith('_default.svg') ? CategoryPillSelector.iconTint : null,
        reason: asset,
      );
    }
    expect(
      CategoryPillSelector.iconTint,
      const ColorFilter.mode(AppColors.textPrimary, BlendMode.srcIn),
    );
    // Compact 40 dp pill, 13 dp label, 20 dp icon, 48 dp tap target.
    expect(
      tester.getSize(find.byKey(const ValueKey('category_bg_all'))).height,
      40,
    );
    expect(selectedText.style!.fontSize, 13);
    expect(
      tester.getSize(find.byType(SvgPicture).first),
      const Size.square(20),
    );
    final tapTarget = find.ancestor(
      of: find.text('All Items'),
      matching: find.byWidgetPredicate((w) => w is SizedBox && w.height == 48),
    );
    // Nearest 48 dp box is the pill's own tap area, not the row.
    expect(tester.getSize(tapTarget.first).height, 48);
    expect(
      tester.getSize(tapTarget.first).width,
      tester.getSize(find.byKey(const ValueKey('category_bg_all'))).width,
    );
  });

  testWidgets('tapping reports the id and the selection scrolls into view', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.reset);
    String? tapped;
    await tester.pumpWidget(host('all', (id) => tapped = id));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All Items'));
    expect(tapped, 'all');
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    expect(position.pixels, 0);
    await tester.pumpWidget(host('accessories', (_) {}));
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(0));
    final pill = tester.getRect(find.text('Accessories & Bags'));
    expect(pill.right, lessThanOrEqualTo(360));
    expect(pill.left, greaterThanOrEqualTo(0));
  });

  testWidgets('one unwrapped row at 320 dp and 1.5x text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(host('all', (_) {}));
    await tester.pumpAndSettle();
    final first = tester.getRect(find.text('All Items'));
    final second = tester.getRect(find.text('Womenswear'));
    expect(second.top, closeTo(first.top, 1));
    expect(second.left, greaterThan(first.right));
    expect(tester.takeException(), isNull);
  });
}
