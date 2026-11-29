import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/core/commerce/commerce_models.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/cart/presentation/screens/cart_screen.dart';
import 'package:wearnow_customer/features/cart/presentation/widgets/cart_order_summary.dart';
import 'package:wearnow_customer/features/home/data/models/product_model.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/products/data/fixtures/catalog_product_details_fixtures.dart';
import 'package:wearnow_customer/features/products/domain/models/product_details.dart';
import 'package:wearnow_customer/main.dart' as entry;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Pixel 8 Cart orange accents, multi-boutiques and scalable lists',
    (t) async {
      var converted = false;

      Future<void> settle() async {
        await t.pump();
        await t.pump(const Duration(milliseconds: 650));
        await t.pump(const Duration(milliseconds: 500));
      }

      Future<void> shot(String name) async {
        expect(t.takeException(), isNull);
        if (!converted) {
          await binding.convertFlutterSurfaceToImage();
          converted = true;
          await t.pump(const Duration(milliseconds: 300));
        }
        await binding.reassembleApplication();
        await t.pump(const Duration(milliseconds: 300));
        final frames = Timer.periodic(
          const Duration(milliseconds: 100),
          (_) => binding.scheduleFrame(),
        );
        try {
          await binding
              .takeScreenshot(name)
              .timeout(const Duration(seconds: 30));
        } finally {
          frames.cancel();
        }
      }

      Finder scroll() => find
          .descendant(
            of: find.byType(CustomScrollView).first,
            matching: find.byType(Scrollable),
          )
          .first;

      Future<void> reveal(Finder target) async {
        await t.scrollUntilVisible(target, 120, scrollable: scroll());
        await settle();
      }

      Future<void> choose(String key) async {
        final target = find.byKey(ValueKey(key));
        await reveal(target);
        await t.tap(target);
        await settle();
      }

      Future<void> back() async {
        await t.tap(find.byTooltip('Back'));
        await settle();
      }

      CartLine makeLine({
        required String storeId,
        required String storeName,
        required String productId,
        required String productName,
        required String variantId,
        required int priceRupees,
        int quantity = 1,
      }) {
        final product = ProductModel(
          id: productId,
          name: productName,
          imageUrl: 'assets/images/products/kurta_red.jpg',
          brand: storeName,
          price: priceRupees.toDouble(),
          currency: 'INR',
          isWishlisted: false,
          category: 'Apparel',
          subCategory: 'Traditional',
          store: StoreSnippet(id: storeId, name: storeName),
        );
        final variant = ProductVariant(
          id: variantId,
          productId: productId,
          name: 'Standard',
          size: 'M',
          colorName: 'Red',
          money: Money(currency: 'INR', unitMinor: priceRupees * 100),
          availability: ProductCardAvailability.available,
          stockQuantity: 10,
        );
        final details = ProductDetails(
          listing: ProductCardData.fromCatalog(product),
          variants: [variant],
          store: StoreModel(
            id: storeId,
            name: storeName,
            imageUrl: '',
            category: '',
            address: 'Chennai',
          ),
        );
        return CartLine(details: details, variant: variant, quantity: quantity);
      }

      // Launch app
      entry.main();
      await settle();
      await t.runAsync(() async {
        for (final asset in [
          CatalogProductDetailsFixtures.redPhoto,
          CatalogProductDetailsFixtures.bluePhoto,
        ]) {
          await precacheImage(
            AssetImage(asset),
            t.element(find.byType(Scaffold).first),
          );
        }
      });

      // Enter explore preview
      await t.tap(find.byKey(const Key('debug_explore_home_button')));
      await settle();

      final home = find.byType(HomeScreen);
      final c = ProviderScope.containerOf(t.element(home));

      Finder homeProduct(String id) => find.byWidgetPredicate(
        (w) => w is ProductCard && w.data.product.id == id,
      );

      // 1. Add product 1 (Moksha Atelier)
      await t.ensureVisible(homeProduct('prod-chennai-01'));
      await settle();
      await t.tap(homeProduct('prod-chennai-01'));
      await settle();
      await choose('color-Red');
      await choose('size-M');
      await t.tap(find.byKey(const ValueKey('product-add-cart')));
      await settle();
      await back();

      // 2. Add product 2 (Amethyst Collection)
      await t.ensureVisible(homeProduct('prod-chennai-02'));
      await settle();
      await t.tap(homeProduct('prod-chennai-02'));
      await settle();
      await choose('size-M');
      await t.tap(find.byKey(const ValueKey('product-add-cart')));
      await settle();

      // Open Cart directly from Product Details screen
      await t.tap(find.byTooltip('Shopping cart'));
      await settle();
      expect(find.byType(CartScreen), findsOneWidget);
      expect(c.read(cartControllerProvider).stores.length, 2);

      // Screenshot 1: Two boutique selector with orange accents
      await shot('01_cart_two_boutiques_orange_accents');

      // Add 3 more boutiques to exceed the 3-boutique threshold (total 5 boutiques)
      c
          .read(cartControllerProvider.notifier)
          .putForTesting(
            makeLine(
              storeId: 'store-nalli-03',
              storeName: 'Nalli Silks',
              productId: 'prod-extra-03',
              productName: 'Banarasi Zari Border Dupatta',
              variantId: 'var-nalli-01',
              priceRupees: 1850,
            ),
          );
      c
          .read(cartControllerProvider.notifier)
          .putForTesting(
            makeLine(
              storeId: 'store-kala-04',
              storeName: 'Kalanikethan Studio',
              productId: 'prod-extra-04',
              productName: 'Classic Embroidered Silk Saree',
              variantId: 'var-kala-01',
              priceRupees: 6200,
            ),
          );
      c
          .read(cartControllerProvider.notifier)
          .putForTesting(
            makeLine(
              storeId: 'store-besant-05',
              storeName: 'Besant Atelier',
              productId: 'prod-extra-05',
              productName: 'Kolhapuri Leather Sliders',
              variantId: 'var-besant-01',
              priceRupees: 1450,
            ),
          );
      await settle();
      expect(c.read(cartControllerProvider).stores.length, 5);

      // Screenshot 2: Compact boutique selector with "View all 5 boutiques" control
      await shot('02_cart_multi_boutiques_compact');

      // Open the bottom sheet
      final viewAllBtn = find.byKey(const Key('cart-view-all-boutiques'));
      expect(viewAllBtn, findsOneWidget);
      await t.tap(viewAllBtn);
      await settle();
      expect(find.byKey(const Key('cart-boutiques-sheet')), findsOneWidget);

      // Screenshot 3: Boutique selection bottom sheet showing all 5 boutiques
      await shot('03_cart_multi_boutiques_sheet');

      // Tap Nalli Silks in the sheet
      final sheet = find.byKey(const Key('cart-boutiques-sheet'));
      await t.tap(
        find.descendant(of: sheet, matching: find.text('Nalli Silks')),
      );
      await settle();
      expect(find.byKey(const Key('cart-boutiques-sheet')), findsNothing);
      expect(
        c.read(cartControllerProvider).activeStore!.storeId,
        'store-nalli-03',
      );

      // Add 8 more items to Nalli Silks to demonstrate a long, scalable product list (9 items total)
      for (var i = 2; i <= 9; i++) {
        c
            .read(cartControllerProvider.notifier)
            .putForTesting(
              makeLine(
                storeId: 'store-nalli-03',
                storeName: 'Nalli Silks',
                productId: 'prod-nalli-$i',
                productName: 'Traditional Silk Piece $i',
                variantId: 'var-nalli-$i',
                priceRupees: 1500 + i * 100,
              ),
            );
      }
      await settle();
      expect(c.read(cartControllerProvider).activeStore!.lines.length, 9);

      // Screenshot 4: Multi-product list (top)
      await shot('04_cart_many_products_top');

      // Scroll down to Order Summary
      await reveal(find.byType(CartOrderSummary));
      await settle();

      // Screenshot 5: Order Summary and sticky checkout CTA button
      await shot('05_cart_order_summary_and_sticky_checkout');

      expect(t.takeException(), isNull);
    },
  );
}
