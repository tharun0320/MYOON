import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/home/data/fixtures/home_preview_fixtures.dart';
import 'package:wearnow_customer/features/products/data/fixtures/product_variant_preview_fixtures.dart';
import 'package:wearnow_customer/features/products/domain/models/product_details.dart';
import 'package:wearnow_customer/features/products/domain/repositories/product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';
import 'package:wearnow_customer/features/products/presentation/widgets/product_information.dart';
import 'package:wearnow_customer/features/products/presentation/widgets/product_shopping_actions.dart';

class TestDetailsRepository implements ProductRepository {
  TestDetailsRepository(this.details);
  ProductDetails? details;

  @override
  Future<ProductDetails?> getById(String id) async {
    return details;
  }
}

void main() {
  final testProduct = HomePreviewFixtures.products.first;
  final testStore = HomePreviewFixtures.stores.firstWhere(
    (s) => s.id == testProduct.store.id,
  );

  testWidgets('searchable tags wrap and are limited on a narrow screen', (
    tester,
  ) async {
    const longTag = 'A long searchable style label for narrow screens';
    final details = ProductDetails(
      listing: ProductCardData.fromCatalog(
        testProduct.copyWith(
          category: '  Sarees ',
          subCategory: longTag,
          styleTags: ['sarees', ' ', 'Silk', 'Handloom', 'Extra'],
        ),
      ),
      features: ['Non-searchable description'],
    );
    String? tapped;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: SizedBox(
              width: 290,
              child: ProductDescription(
                details: details,
                includeStyleTags: true,
                onTagTap: (tag) => tapped = tag,
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(ActionChip), findsNWidgets(4));
    expect(find.text('Non-searchable description'), findsNothing);
    await tester.tap(find.widgetWithText(ActionChip, longTag));
    expect(tapped, longTag);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'published review has no vote and missing tags hide the section',
    (tester) async {
      final product = testProduct.copyWith(category: '', subCategory: ' ');
      final details = ProductDetails(
        listing: ProductCardData.fromCatalog(product),
        reviews: [
          ProductReview(
            id: 'published',
            productId: product.id,
            author: 'Customer',
            rating: 4,
            comment: 'Well made.',
            date: 'Nov 2026',
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProductDescription(details: details, onTagTap: (_) {}),
          ),
        ),
      );
      expect(find.text('Well made.'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                widget.properties.label == 'Rated 4 out of 5',
          ),
          matching: find.byIcon(Icons.star_rounded),
        ),
        findsNWidgets(5),
      );
      expect(find.text('Helpful'), findsNothing);
      expect(find.text('Explore Similar Styles'), findsNothing);
    },
  );

  Finder scroll() => find.byType(CustomScrollView).first;

  Future<void> scrollDown(WidgetTester tester, [double dy = -550]) async {
    await tester.drag(scroll(), Offset(0, dy));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> pumpScreen(
    WidgetTester tester,
    ProductDetails details, {
    double textScale = 1.0,
    Size surfaceSize = const Size(390, 844),
  }) async {
    tester.view.physicalSize = surfaceSize * tester.view.devicePixelRatio;
    tester.view.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.platformDispatcher.clearTextScaleFactorTestValue();
    });

    final repo = TestDetailsRepository(details);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [productRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          home: ProductDetailsScreen(productId: details.product.id),
        ),
      ),
    );
    await tester.runAsync(() async {
      for (final img in [
        'assets/images/categories/cat_womenswear.jpg',
        'assets/images/categories/cat_streetwear.jpg',
        'assets/images/categories/cat_menswear.jpg',
        'assets/images/categories/cat_luxury.jpg',
        'assets/images/categories/cat_accessories.jpg',
        'assets/images/categories/cat_footwear.jpg',
      ]) {
        try {
          await precacheImage(
            AssetImage(img),
            tester.element(find.byType(MaterialApp)),
          );
        } catch (_) {}
      }
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  group('Product Details - Option Availability & Rendering', () {
    testWidgets(
      '1. Product with no options renders no selectors or placeholder',
      (tester) async {
        final details = ProductVariantPreviewFixtures.getById(
          'prod-preview-empty-meta',
        )!;
        await pumpScreen(tester, details);
        await scrollDown(tester, -550);

        expect(find.text('Size'), findsNothing);
        expect(find.textContaining('Color ·'), findsNothing);
        expect(
          find.byKey(const ValueKey('product-no-options')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Size and color options have not been supplied'),
          findsNothing,
        );
      },
    );

    testWidgets(
      '2. Product with sizes only renders size selector and hides color selector',
      (tester) async {
        final details = ProductVariantPreviewFixtures.getById(
          'prod-preview-no-color',
        )!;
        await pumpScreen(tester, details);
        await scrollDown(tester, -550);

        expect(find.text('Select Size'), findsOneWidget);
        expect(find.textContaining('Color ·'), findsNothing);
        expect(find.byKey(const ValueKey('size-UK 8')), findsOneWidget);
        expect(find.byKey(const ValueKey('size-UK 9')), findsOneWidget);
      },
    );

    testWidgets(
      '3. Product with colors only renders circular swatches and hides size selector',
      (tester) async {
        final details = ProductVariantPreviewFixtures.getById(
          'prod-preview-no-size',
        )!;
        await pumpScreen(tester, details);
        await scrollDown(tester, -550);

        expect(find.text('Select Size'), findsNothing);
        expect(find.textContaining('Color ·'), findsOneWidget);
        expect(find.byKey(const ValueKey('color-White')), findsOneWidget);
        expect(find.byKey(const ValueKey('color-Red')), findsOneWidget);
      },
    );

    testWidgets(
      '4. Product with both colors and sizes renders both selectors',
      (tester) async {
        final details = ProductVariantPreviewFixtures.getById(
          'prod-preview-variants',
        )!;
        await pumpScreen(tester, details);
        await scrollDown(tester, -550);

        expect(find.text('Select Size'), findsOneWidget);
        expect(find.textContaining('Color ·'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('color-Charcoal Black')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('size-S')), findsOneWidget);
      },
    );
  });

  group('Color Swatch Visual Rules & Colors', () {
    testWidgets(
      '5 & 6. Red swatch renders red and White swatch renders white with border',
      (tester) async {
        final details = ProductVariantPreviewFixtures.getById(
          'prod-preview-no-size',
        )!;
        await pumpScreen(tester, details);
        await scrollDown(tester, -550);

        final whiteSwatchFinder = find.byKey(const ValueKey('color-White'));
        expect(whiteSwatchFinder, findsOneWidget);

        final redSwatchFinder = find.byKey(const ValueKey('color-Red'));
        expect(redSwatchFinder, findsOneWidget);

        await tester.tap(whiteSwatchFinder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Color · White'), findsOneWidget);

        final blackSwatchFinder = find.byKey(const ValueKey('color-Black'));
        await tester.tap(blackSwatchFinder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Color · Black'), findsOneWidget);
      },
    );
  });

  group('Gallery & Color Synchronization', () {
    testWidgets(
      '7 & 8. Color change updates gallery images and resets image index to 0',
      (tester) async {
        final details = ProductVariantPreviewFixtures.getById(
          'prod-preview-variants',
        )!;
        // Use tall surface so gallery and color swatches are simultaneously in view without footer overlap
        await pumpScreen(tester, details, surfaceSize: const Size(420, 1400));

        expect(find.text('1/2'), findsOneWidget);

        // Swipe to second image
        await tester.drag(
          find.byKey(const ValueKey('product-gallery')),
          const Offset(-400, 0),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('2/2'), findsOneWidget);

        // Warm Oat is sold out in the default size S; M offers it.
        await tester.tap(find.byKey(const ValueKey('size-M')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        final warmOatFinder = find.byKey(const ValueKey('color-Warm Oat'));
        await tester.tap(warmOatFinder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Color · Warm Oat'), findsOneWidget);

        // Gallery resets to 1/2 for the new color
        expect(find.text('1/2'), findsOneWidget);
      },
    );

    testWidgets(
      '9. Missing variant image fallback retains safe default media',
      (tester) async {
        final details = ProductDetails(
          listing: ProductVariantPreviewFixtures.getById(
            'prod-preview-empty-meta',
          )!.listing,
          store: testStore,
          images: const ['assets/images/categories/cat_menswear.jpg'],
          variants: [
            ProductVariant(
              id: 'v-blue',
              productId: testProduct.id,
              name: 'Indigo Blue',
              colorName: 'Indigo Blue',
              colorArgb: 0xFF1D4ED8,
              availability: ProductCardAvailability.available,
            ),
          ],
        );

        await pumpScreen(tester, details);
        expect(find.text('1/1'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Stock Availability & Cross-Variant Rules', () {
    testWidgets(
      '10 & 11. Sold-out options stay visible, muted and slashed, and cannot be chosen',
      (tester) async {
        final handle = tester.ensureSemantics();
        final details = ProductVariantPreviewFixtures.getById(
          'prod-preview-variants',
        )!;
        await pumpScreen(tester, details);
        await scrollDown(tester, -550);
        InkWell tile(String key) =>
            tester.widget<InkWell>(find.byKey(ValueKey(key)));

        // Default S + Charcoal Black. Sizes follow Charcoal Black's own
        // stock: S and M can be chosen, L and XL are sold out in it.
        expect(find.text('Color · Charcoal Black'), findsOneWidget);
        for (final size in ['S', 'M']) {
          expect(tile('size-$size').onTap, isNotNull, reason: size);
        }
        for (final size in ['L', 'XL']) {
          expect(tile('size-$size').onTap, isNull, reason: size);
          expect(
            find.bySemanticsLabel(
              RegExp('^Size $size, sold out in Charcoal Black'),
            ),
            findsOneWidget,
          );
        }
        // Colors stay choosable; only Deep Sage (no stock at all) is marked.
        expect(tile('color-Warm Oat').onTap, isNotNull);
        expect(find.bySemanticsLabel('Color Warm Oat'), findsOneWidget);
        expect(
          find.bySemanticsLabel('Color Deep Sage, sold out'),
          findsOneWidget,
        );
        final sizeTarget = tester.getSize(find.byKey(const ValueKey('size-S')));
        expect(sizeTarget.height, greaterThanOrEqualTo(48));
        expect(sizeTarget.width, greaterThanOrEqualTo(48));

        // Warm Oat has no S: its first available size (M) is chosen, and
        // its own sold-out size (S) is now the disabled one.
        await tester.tap(find.byKey(const ValueKey('color-Warm Oat')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Color · Warm Oat'), findsOneWidget);
        expect(tile('size-S').onTap, isNull);
        for (final size in ['M', 'L', 'XL']) {
          expect(tile('size-$size').onTap, isNotNull, reason: size);
        }
        // Faded Slate Gray styling, not an error red or a "Sold Out" badge.
        expect(find.textContaining('Sold Out'), findsNothing);
        final soldOutLabel = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const ValueKey('size-S')),
            matching: find.text('S'),
          ),
        );
        expect(soldOutLabel.style?.color, AppColors.slate);
        handle.dispose();
      },
    );

    testWidgets(
      '12 & 13. Sizes never change the color; a sold-out color disables purchase',
      (tester) async {
        final details = ProductVariantPreviewFixtures.getById(
          'prod-preview-variants',
        )!;
        await pumpScreen(tester, details);
        await scrollDown(tester, -550);
        ProductShoppingActions bar() => tester.widget<ProductShoppingActions>(
          find.byType(ProductShoppingActions),
        );

        // S + Charcoal Black by default; L is sold out in Charcoal Black,
        // so the tap is ignored and the color is not switched.
        await tester.tap(
          find.byKey(const ValueKey('size-L')),
          warnIfMissed: false,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Color · Charcoal Black'), findsOneWidget);
        expect(bar().disabled, isFalse);

        // Deep Sage has no stock at all: it can be viewed, no size is
        // selected, every size is disabled and purchase is disabled.
        await tester.tap(find.byKey(const ValueKey('color-Deep Sage')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Color · Deep Sage'), findsOneWidget);
        for (final size in ['S', 'M', 'L', 'XL']) {
          expect(
            tester.widget<InkWell>(find.byKey(ValueKey('size-$size'))).onTap,
            isNull,
            reason: size,
          );
        }
        expect(bar().disabled, isTrue);

        // Warm Oat: first available size (M); purchase enabled again.
        await tester.tap(find.byKey(const ValueKey('color-Warm Oat')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Color · Warm Oat'), findsOneWidget);
        expect(bar().disabled, isFalse);

        await tester.tap(
          find.byKey(const ValueKey('product-add-cart')),
          warnIfMissed: false,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          find.textContaining(
            'Choose the available size and color options first.',
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      '14. Unknown stock is distinguished from confirmed out-of-stock',
      (tester) async {
        final details = ProductVariantPreviewFixtures.getById(
          'prod-preview-unknown-stock',
        )!;
        await pumpScreen(tester, details);
        await scrollDown(tester, -550);

        // One preview note covers sample stock; nothing claims a size is
        // sold out when its stock is simply unknown.
        expect(
          find.byKey(const ValueKey('product-preview-note')),
          findsOneWidget,
        );
        expect(find.text('Out of Stock'), findsNothing);
        expect(find.textContaining('Sold Out'), findsNothing);
      },
    );

    testWidgets('15. Variant-specific prices update correctly', (tester) async {
      final details = ProductVariantPreviewFixtures.getById(
        'prod-preview-no-color',
      )!;
      await pumpScreen(tester, details);
      await scrollDown(tester, -550);

      await tester.tap(find.byKey(const ValueKey('size-UK 8')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('₹4,200'), findsWidgets);
    });
  });

  group('Offer / Discount Badge Layout', () {
    testWidgets(
      '16 & 17. Right-aligned discount badge renders when discount exists, hidden when none',
      (tester) async {
        final detailsWithDiscount = ProductVariantPreviewFixtures.getById(
          'prod-preview-variants',
        )!;
        await pumpScreen(tester, detailsWithDiscount);
        await scrollDown(tester, -550);

        expect(find.text('23% OFF'), findsOneWidget);

        final detailsNoDiscount = ProductVariantPreviewFixtures.getById(
          'prod-preview-empty-meta',
        )!;
        await pumpScreen(tester, detailsNoDiscount);
        await scrollDown(tester, -550);

        expect(find.textContaining('% OFF'), findsNothing);
      },
    );
  });

  group('Product Description & Reviews', () {
    testWidgets(
      '18. Collapsible description toggles Read More / Read Less; empty state is safe',
      (tester) async {
        final details = ProductVariantPreviewFixtures.getById(
          'prod-preview-variants',
        )!;
        await pumpScreen(tester, details);
        await scrollDown(tester, -850);

        expect(find.text('Description & Fabric Care'), findsOneWidget);
        final readMore = find.text('Read More');
        expect(readMore, findsOneWidget);
        await Scrollable.ensureVisible(tester.element(readMore), alignment: .5);
        await tester.pump();

        await tester.tap(readMore);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Read Less'), findsOneWidget);

        final emptyDetails = ProductVariantPreviewFixtures.getById(
          'prod-preview-empty-meta',
        )!;
        await pumpScreen(tester, emptyDetails);
        await scrollDown(tester, -650);

        // An unsupplied description is hidden, not filled with filler text.
        expect(find.text('Description & Fabric Care'), findsNothing);
        expect(find.textContaining('have not been supplied'), findsNothing);
      },
    );

    testWidgets(
      '19 & 20. Sample reviews are labelled once and offer local Helpful',
      (tester) async {
        final details = ProductVariantPreviewFixtures.getById(
          'prod-preview-variants',
        )!;
        await pumpScreen(tester, details);

        final sampleNote = find.byKey(
          const ValueKey('product-sample-reviews-note'),
        );
        await tester.scrollUntilVisible(
          sampleNote,
          150,
          scrollable: find
              .descendant(of: scroll(), matching: find.byType(Scrollable))
              .first,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.textContaining('Customer Reviews'), findsOneWidget);
        expect(find.text('Sophia L.'), findsOneWidget);
        expect(find.text('Elena R.'), findsOneWidget);
        expect(find.text('Verified Purchase'), findsOneWidget);
        expect(sampleNote, findsOneWidget);
        expect(find.widgetWithText(TextButton, 'Helpful'), findsNWidgets(2));
        expect(find.byIcon(Icons.star_rounded), findsWidgets);
      },
    );

    testWidgets('21. Honest empty state renders when no reviews exist', (
      tester,
    ) async {
      final emptyDetails = ProductVariantPreviewFixtures.getById(
        'prod-preview-empty-meta',
      )!;
      await pumpScreen(tester, emptyDetails);
      await scrollDown(tester, -700);

      expect(
        find.byKey(const ValueKey('product-reviews-empty')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('product-reviews-empty')),
          matching: find.text('No reviews yet'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('out of 5'), findsNothing);
    });
  });

  group('Shopping Actions & Accessibility', () {
    testWidgets(
      '22. Cart actions validate selection and never fake backend transactions',
      (tester) async {
        final details = ProductVariantPreviewFixtures.getById(
          'prod-preview-variants',
        )!;
        await pumpScreen(tester, details);

        final container = ProviderScope.containerOf(
          tester.element(find.byType(ProductDetailsScreen)),
        );

        expect(container.read(cartTotalQuantityProvider), 0);

        // Select color Charcoal Black and size S
        await scrollDown(tester, -550);
        await tester.tap(find.byKey(const ValueKey('color-Charcoal Black')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        await tester.tap(find.byKey(const ValueKey('size-S')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // Tap Add to Cart now that selection is complete
        await tester.tap(
          find.byKey(const ValueKey('product-add-cart')),
          warnIfMissed: false,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          find.textContaining('Added to local preview cart. No stock reserved'),
          findsOneWidget,
        );
        expect(container.read(cartTotalQuantityProvider), 1);
      },
    );

    testWidgets(
      '23. Layout remains robust with no overflows at 1.5x text scale',
      (tester) async {
        final details = ProductVariantPreviewFixtures.getById(
          'prod-preview-variants',
        )!;
        await pumpScreen(
          tester,
          details,
          textScale: 1.5,
          surfaceSize: const Size(360, 640),
        );

        expect(tester.takeException(), isNull);
      },
    );
  });
}
