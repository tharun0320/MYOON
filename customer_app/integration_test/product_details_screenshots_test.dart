import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_selection_controller.dart';
import 'package:wearnow_customer/features/products/presentation/widgets/product_shopping_actions.dart';
import 'package:wearnow_customer/main.dart' as entry;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Capture 9 Product Details emulator screenshots', (tester) async {
    entry.main();
    await tester.pumpAndSettle();
    await binding.convertFlutterSurfaceToImage();

    Future<void> settle([int milliseconds = 600]) async {
      await tester.pump();
      await tester.pump(Duration(milliseconds: milliseconds));
      await tester.pumpAndSettle();
    }

    Future<void> capture(String name) async {
      await settle(800);
      expect(tester.takeException(), isNull);
      await binding.takeScreenshot(name);
    }

    Future<void> reveal(Finder target) async {
      if (target.hitTestable().evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          target,
          100,
          scrollable: find
              .descendant(
                of: find.byType(CustomScrollView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await Scrollable.ensureVisible(tester.element(target), alignment: .55);
      }
      await settle(200);
    }

    // Precache preview assets so images are immediately available
    final scaffold = tester.element(find.byType(Scaffold).first);
    final container = ProviderScope.containerOf(scaffold);
    final router = container.read(appRouterProvider);

    for (final asset in [
      'assets/images/categories/cat_womenswear.jpg',
      'assets/images/categories/cat_streetwear.jpg',
      'assets/images/categories/cat_menswear.jpg',
      'assets/images/categories/cat_luxury.jpg',
      'assets/images/categories/cat_footwear.jpg',
      'assets/images/categories/cat_accessories.jpg',
    ]) {
      await precacheImage(AssetImage(asset), scaffold);
    }

    // -------------------------------------------------------------------------
    // 1. Initial Product Details view (prod-preview-variants)
    // -------------------------------------------------------------------------
    router.go('/product/prod-preview-variants');
    await settle(1200);
    expect(find.byType(ProductDetailsScreen), findsOneWidget);
    expect(find.text('Oversized Double-Breasted Wool Blazer'), findsOneWidget);
    expect(find.text('23% OFF'), findsOneWidget);
    expect(find.text('1/2'), findsOneWidget);
    // Overview with the photo counter, price, options and boutique in view.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -180));
    await settle(300);
    await capture('01_initial_product_details');

    // -------------------------------------------------------------------------
    // 2. Offer badge right-aligned view (scrolled slightly up)
    // -------------------------------------------------------------------------
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -180));
    await settle(500);
    expect(find.text('23% OFF'), findsOneWidget);
    await capture('02_offer_badge_right_aligned');
    final offer = tester.getRect(
      find.byKey(const ValueKey('product-discount-badge')),
    );
    final price = tester.getRect(find.byKey(const ValueKey('product-price')));
    expect(offer.left, greaterThan(price.right));
    expect(
      offer.right,
      closeTo(
        tester.view.physicalSize.width / tester.view.devicePixelRatio - 16,
        1,
      ),
    );

    // -------------------------------------------------------------------------
    // 3. Red color selected (on prod-preview-no-size)
    // -------------------------------------------------------------------------
    router.go('/product/prod-preview-no-size');
    await settle(1200);
    expect(find.text('Structured Minimalist Leather Tote'), findsOneWidget);

    // Scroll slightly so swatches are in the center
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -180));
    await settle(500);

    // Tap Red swatch
    final redSwatch = find.byKey(const ValueKey('color-Red'));
    expect(redSwatch, findsOneWidget);
    await reveal(redSwatch);
    await tester.tap(redSwatch);
    await settle(600);
    expect(
      container.read(productSelectionProvider('prod-preview-no-size')).color,
      'Red',
    );
    expect(find.text('Color · Red'), findsOneWidget);
    expect(find.text('1/1'), findsOneWidget);
    await capture('03_red_color_selected');

    // -------------------------------------------------------------------------
    // 4. White color selected with visible outline
    // -------------------------------------------------------------------------
    final whiteSwatch = find.byKey(const ValueKey('color-White'));
    expect(whiteSwatch, findsOneWidget);
    await tester.tap(whiteSwatch);
    await settle(600);
    expect(
      container.read(productSelectionProvider('prod-preview-no-size')).color,
      'White',
    );
    expect(find.text('Color · White'), findsOneWidget);
    await capture('04_white_color_selected');

    // -------------------------------------------------------------------------
    // 5. Available and sold-out sizes (Charcoal Black on prod-preview-variants)
    // -------------------------------------------------------------------------
    router.go('/product/prod-preview-variants');
    await settle(1200);

    // Ensure Charcoal Black is selected
    final blackSwatch = find.byKey(const ValueKey('color-Charcoal Black'));
    await reveal(blackSwatch);
    await tester.tap(blackSwatch);
    await settle(400);

    // Scroll to display size buttons clearly
    expect(
      tester.widget<InkWell>(find.byKey(const ValueKey('size-L'))).onTap,
      isNull,
    );
    expect(
      tester.widget<InkWell>(find.byKey(const ValueKey('size-XL'))).onTap,
      isNull,
    );
    expect(find.text('S'), findsOneWidget);
    expect(find.text('M'), findsOneWidget);
    expect(find.text('L · unavailable'), findsOneWidget);
    expect(find.text('XL · unavailable'), findsOneWidget);
    final sizeTarget = tester.getSize(find.byKey(const ValueKey('size-S')));
    expect(sizeTarget.height, greaterThanOrEqualTo(48));
    expect(sizeTarget.width, greaterThanOrEqualTo(48));
    await capture('05_available_and_sold_out_sizes');

    // -------------------------------------------------------------------------
    // 6. Product description expanded (Read More -> Read Less)
    // -------------------------------------------------------------------------
    // Scroll to Description & Fabric Care
    final readMoreButton = find.text('Read More');
    await reveal(readMoreButton);
    await tester.tap(readMoreButton);
    await settle(600);
    await Scrollable.ensureVisible(
      tester.element(find.text('Description & Fabric Care')),
      alignment: .15,
    );
    await settle(300);
    expect(find.text('Read Less'), findsOneWidget);
    expect(find.textContaining('100% Australian Merino Wool'), findsWidgets);
    await capture('06_product_description_expanded');

    // -------------------------------------------------------------------------
    // 7. Customer reviews with Verified Purchase badge & Helpful counter
    // -------------------------------------------------------------------------
    // Scroll down to reviews
    await reveal(find.text('Helpful (14)'));
    expect(find.text('Customer Reviews (84)'), findsOneWidget);
    expect(find.text('Sophia L.'), findsOneWidget);
    expect(find.text('Verified Purchase'), findsOneWidget);
    expect(
      find.textContaining('Preview reviews · fictional examples'),
      findsOneWidget,
    );

    // Tap helpful on Sophia L.'s review
    await tester.tap(find.text('Helpful (14)'));
    await settle(400);
    expect(find.text('Helpful (15)'), findsOneWidget);
    await Scrollable.ensureVisible(
      tester.element(find.text('Customer Reviews (84)')),
      alignment: .15,
    );
    await settle(300);
    await capture('07_reviews_or_honest_empty_state');

    // -------------------------------------------------------------------------
    // 8. Product with no size or color (prod-preview-empty-meta)
    // -------------------------------------------------------------------------
    router.go('/product/prod-preview-empty-meta');
    await settle(1200);
    expect(find.text('Sample Raw Fabric Swatch Card'), findsOneWidget);
    expect(find.text('₹350'), findsOneWidget);

    // Scroll slightly so empty states for description & reviews are visible
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -200));
    await settle(500);
    await reveal(find.textContaining('No written reviews available yet'));
    expect(find.text('4.9 out of 5'), findsNothing);
    expect(
      find.text(
        'Size and color options have not been supplied for this product.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Description and fabric care have not been supplied for this product.',
      ),
      findsOneWidget,
    );
    await capture('08_product_no_size_or_color');

    // -------------------------------------------------------------------------
    // 9. Scrolled view showing sticky shopping footer
    // -------------------------------------------------------------------------
    router.go('/product/prod-preview-variants');
    await settle(1200);

    // Scroll down deeply to demonstrate sticky footer does not obscure content
    final footerRect = tester.getRect(find.byType(ProductShoppingActions));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
    await settle(500);
    expect(tester.getRect(find.byType(ProductShoppingActions)), footerRect);
    expect(
      tester.getRect(find.byType(CustomScrollView)).bottom,
      lessThanOrEqualTo(footerRect.top),
    );
    expect(find.byKey(const ValueKey('product-add-cart')), findsOneWidget);
    expect(find.byKey(const ValueKey('product-buy-now')), findsOneWidget);
    expect(find.text('Add to Cart'), findsOneWidget);
    await capture('09_scrolled_sticky_shopping_footer');
    tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(CustomScrollView),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position
        .jumpTo(0);
    await settle(600);
  });
}
