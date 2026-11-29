import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/home/data/models/product_model.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> pump(WidgetTester t, double? distanceKm, double width) =>
      t.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: width,
                  child: ProductCard(
                    data: ProductCardData.fromCatalog(
                      ProductModel(
                        id: 'p',
                        name: 'Test product',
                        imageUrl: '',
                        brand: 'Test',
                        price: 100,
                        currency: 'INR',
                        isWishlisted: false,
                        category: '',
                        subCategory: '',
                        distanceKm: distanceKm,
                        store: const StoreSnippet(id: 'test', name: 'Test'),
                      ),
                    ),
                    onTap: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  testWidgets('very short distances read "Store 100 m away", uncut', (t) async {
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    // Card widths of a two-column grid on 320, 360 and 412 dp phones. The very
    // short wording is no longer than the regular "Store 2.1 km away", so it
    // fits wherever that does (the narrowest card is tight at 10 sp).
    for (final width in [138.0, 158.0, 182.0]) {
      for (final scale in [1.0, 1.15]) {
        final reason = '$width dp at ${scale}x';
        t.platformDispatcher.textScaleFactorTestValue = scale;
        await pump(t, 2.1, width);
        await t.pumpAndSettle();
        final regularCut = t
            .renderObject<RenderParagraph>(find.text('Store 2.1 km away'))
            .didExceedMaxLines;
        await pump(t, 0, width);
        await t.pumpAndSettle();
        final text = find.text('Store 100 m away');
        expect(text, findsOneWidget, reason: reason);
        final shortCut = t
            .renderObject<RenderParagraph>(text)
            .didExceedMaxLines;
        // Never worse than the regular wording.
        expect(shortCut && !regularCut, isFalse, reason: reason);
        if (width >= 158) expect(shortCut, isFalse, reason: reason);
        expect(t.takeException(), isNull);
      }
    }
  });

  testWidgets('other distances keep their wording; none shows nothing', (
    t,
  ) async {
    await pump(t, 2.1, 158);
    expect(find.text('Store 2.1 km away'), findsOneWidget);
    await pump(t, .0999, 158);
    expect(find.text('Store 100 m away'), findsOneWidget);
    await pump(t, .1, 158);
    expect(find.text('Store 100 m away'), findsOneWidget);
    await pump(t, .101, 158);
    expect(find.text('Store 101 m away'), findsOneWidget);
    await pump(t, .8, 158);
    expect(find.text('Store 800 m away'), findsOneWidget);
    await pump(t, null, 158);
    expect(find.textContaining('away'), findsNothing);
  });
}
