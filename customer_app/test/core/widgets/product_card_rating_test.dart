import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/home/data/models/home_metadata.dart';
import 'package:wearnow_customer/features/home/data/models/product_model.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final summary in <RatingSummary?>[
    null,
    const RatingSummary(ratingCount: 0, source: HomeDataSource.verified),
  ]) {
    testWidgets('ProductCard has honest no-review text for $summary', (
      t,
    ) async {
      var taps = 0;
      await t.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: SizedBox(
                width: 164,
                child: ProductCard(
                  data: ProductCardData.fromCatalog(
                    ProductModel(
                      id: 'no-reviews',
                      name: 'Test product',
                      imageUrl: '',
                      brand: 'Test',
                      price: 100,
                      currency: 'INR',
                      isWishlisted: false,
                      category: '',
                      subCategory: '',
                      store: const StoreSnippet(id: 'test', name: 'Test'),
                      ratingSummary: summary,
                    ),
                  ),
                  onTap: () => taps++,
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('No reviews yet'), findsOneWidget);
      expect(find.text('Rating unavailable'), findsNothing);
      expect(find.byIcon(Icons.star_rounded), findsNothing);
      expect(find.text('(0)'), findsNothing);
      await t.tap(find.text('Test product'));
      await t.pumpAndSettle();
      expect(taps, 1);
      expect(t.takeException(), isNull);
    });
  }
}
