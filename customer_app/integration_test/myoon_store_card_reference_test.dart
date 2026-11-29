import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/features/home/data/fixtures/home_preview_fixtures.dart';
import 'package:wearnow_customer/features/home/data/models/home_metadata.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/main.dart' as entry;

/// StoreCard reference polish: labelled QA fixtures at 320/360/390 dp and
/// 1.0/1.3/1.5x text, then the real Home carousel (preview data, no backend).
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  var converted = false;

  Future<void> shot(WidgetTester t, String name) async {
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

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await t.pump(const Duration(milliseconds: 150));
    }
  }

  StoreModel variant(Map<String, Object?> changes) => StoreModel.fromJson({
    ...HomePreviewFixtures.stores.first.toJson(),
    ...changes,
  });

  testWidgets('StoreCard reference polish across widths and text scales', (
    t,
  ) async {
    final reference = HomePreviewFixtures.stores.first;
    final edge = variant({
      'id': 'qa-edge',
      'name': 'An Exceptionally Long Independent Boutique Name Chennai',
      'address':
          'Door 14, Second Cross Street, Khader Nawaz Khan Road, '
          'Nungambakkam, Chennai 600006',
      'logoUrl': null,
      'ratingSummary': null,
      'rating': null,
      'reviewCount': null,
      'distanceKm': null,
    });
    final closed = StoreModel.fromJson({
      ...HomePreviewFixtures.stores[1].toJson(),
      'id': 'qa-closed',
      'openStatus': const StoreOpenStatus(
        status: StoreOpenState.closed,
        source: HomeDataSource.demo,
      ).toJson(),
    });

    for (final (width, scale) in [
      (320.0, 1.0),
      (360.0, 1.0),
      (390.0, 1.0),
      (320.0, 1.3),
      (320.0, 1.5),
      (390.0, 1.5),
    ]) {
      t.platformDispatcher.textScaleFactorTestValue = scale;
      await t.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              backgroundColor: AppColors.background,
              body: SafeArea(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: width,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('QA FIXTURES • ${width.toInt()} dp • ${scale}x'),
                          const SizedBox(height: 8),
                          for (final store in [reference, edge, closed]) ...[
                            StoreCard(
                              store: store,
                              onTap: () {},
                              // Same width rule as the Home carousel.
                              width: (width - 72).clamp(260.0, 300.0),
                            ),
                            const SizedBox(height: 16),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await settle(t);
      final label =
          '${width.toInt()}dp_${scale.toString().replaceAll('.', '_')}x';
      expect(find.text('No reviews yet'), findsWidgets);
      expect(find.text('Open now'), findsNWidgets(2));
      expect(find.text('Closed'), findsOneWidget);
      await shot(t, '01_cards_$label');
    }
    t.platformDispatcher.clearTextScaleFactorTestValue();

    // The real Home carousel through the app entry (preview mode).
    entry.main();
    await settle(t);
    await t.tap(find.byKey(const Key('debug_explore_home_button')));
    await settle(t);
    final card = find.descendant(
      of: find.byType(HomeScreen),
      matching: find.byType(StoreCard),
    );
    await t.ensureVisible(card.first);
    await t.drag(find.byType(Scrollable).first, const Offset(0, 260));
    // ensureVisible also scrolls the carousel; return it to its 16 dp start.
    final carousel = find.byKey(const ValueKey('home-stores-carousel'));
    t
        .state<ScrollableState>(
          find.descendant(of: carousel, matching: find.byType(Scrollable)),
        )
        .position
        .jumpTo(0);
    await settle(t);
    expect(t.getRect(card.first).left, 16);
    final heights = t
        .widgetList<StoreCard>(card)
        .map((w) => t.getSize(find.byWidget(w)).height)
        .toSet();
    debugPrint('MYOON_STORECARD home card heights $heights');
    expect(heights.length, 1, reason: 'carousel cards share one height');
    await shot(t, '02_home_carousel');
  });
}
