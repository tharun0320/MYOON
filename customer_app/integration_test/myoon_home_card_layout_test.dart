import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/core/widgets/store_logo.dart';
import 'package:wearnow_customer/features/home/data/fixtures/home_preview_fixtures.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/home/data/models/product_model.dart';

// Isolated, visibly labelled QA fixtures. This does not enter the configured
// app, replace auth, or assert a real store's name, logo, hours or distance.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('approved cards fit 320dp at 1.5x with failed store images', (
    t,
  ) async {
    final store = StoreModel.fromJson({
      ...HomePreviewFixtures.stores.first.toJson(),
      'name': 'An Exceptionally Long Independent Boutique Name Chennai',
      'imageUrl': 'https://example.invalid/cover.png',
      'logoUrl': 'https://example.invalid/logo.png',
      'ratingSummary': null,
      'rating': null,
      'reviewCount': null,
    });
    final product = HomePreviewFixtures.products.first.toJson()
      ..['ratingSummary'] = null
      ..remove('rating')
      ..remove('reviewCount');
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: Center(
            child: SizedBox(
              width: 320,
              child: Scaffold(
                body: SafeArea(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        const Text('QA FIXTURES • 320 dp • 1.5x'),
                        StoreCard(store: store, onTap: () {}),
                        SizedBox(
                          width: 164,
                          child: ProductCard(
                            data: ProductCardData.fromCatalog(
                              ProductModel.fromJson(product),
                            ),
                            onTap: () {},
                          ),
                        ),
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
    final initial = t.getSize(find.byType(StoreCard));
    for (var i = 0; i < 10; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(t.getSize(find.byType(StoreCard)), initial);
    expect(t.getSize(find.byType(StoreCardCover)).height, 136);
    expect(t.getSize(find.byType(StoreLogo)), const Size.square(38));
    expect(find.byKey(const ValueKey('store-logo-fallback')), findsOneWidget);
    expect(find.text('Photo unavailable'), findsOneWidget);
    expect(find.text('No reviews yet'), findsNWidgets(2));
    expect(t.takeException(), isNull);
    await binding.convertFlutterSurfaceToImage();
    await t.pump(const Duration(milliseconds: 300));
    final frames = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => binding.scheduleFrame(),
    );
    try {
      await binding
          .takeScreenshot('01_cards_320dp_1_5x')
          .timeout(const Duration(seconds: 30));
    } finally {
      frames.cancel();
    }
  });
}
