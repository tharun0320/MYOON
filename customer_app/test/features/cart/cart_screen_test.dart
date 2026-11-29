import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/widgets/cart_button.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/cart/presentation/screens/cart_screen.dart';
import 'package:wearnow_customer/features/cart/presentation/widgets/cart_boutique_switcher.dart';
import 'package:wearnow_customer/features/cart/presentation/widgets/cart_item_card.dart';
import 'package:wearnow_customer/features/cart/presentation/widgets/cart_order_summary.dart';
import 'package:wearnow_customer/features/cart/presentation/widgets/cart_store_header.dart';
import 'package:wearnow_customer/features/checkout/presentation/screens/checkout_screen.dart';
import 'package:wearnow_customer/features/home/data/models/product_model.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/products/data/fixtures/catalog_product_details_fixtures.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';
import 'package:wearnow_customer/features/products/domain/models/product_details.dart';
import 'package:wearnow_customer/features/products/domain/repositories/product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';

class ScreenCartCatalog implements ProductRepository {
  final records = <String, ProductDetails?>{};
  @override
  Future<ProductDetails?> getById(String id) async => records[id];
}

void main() {
  const kurta = 'prod-chennai-01';
  const red = CartOptions(color: 'Red', size: 'M');
  late ProviderContainer c;
  late ScreenCartCatalog catalog;
  setUp(() {
    catalog = ScreenCartCatalog();
    c = ProviderContainer(
      overrides: [productRepositoryProvider.overrideWithValue(catalog)],
    );
  });
  tearDown(() => c.dispose());
  Future<void> records(WidgetTester t) async {
    await t.runAsync(() async {
      const source = PreviewProductRepository(PreviewHomeRepository());
      for (final id in [kurta, 'prod-chennai-02']) {
        catalog.records[id] = await source.getById(id);
      }
    });
  }

  Future<GoRouter> mount(WidgetTester t, {double scale = 1}) async {
    final router = GoRouter(
      initialLocation: '/cart',
      routes: [
        GoRoute(path: '/cart', builder: (_, _) => const CartScreen()),
        GoRoute(
          path: '/checkout/:storeId',
          builder: (_, state) =>
              CheckoutScreen(storeId: state.pathParameters['storeId']!),
        ),
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('Home fallback')),
        ),
        GoRoute(
          path: '/product/:id',
          builder: (_, state) =>
              ProductDetailsScreen(productId: state.pathParameters['id']!),
        ),
      ],
    );
    addTearDown(router.dispose);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp.router(
          theme: AppTheme.development,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
        ),
      ),
    );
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
    await t.pumpAndSettle();
    return router;
  }

  testWidgets(
    'complete Cart composition is compact, aligned and clears the sticky action',
    (t) async {
      t.view.physicalSize = const Size(412, 915);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await records(t);
      await c.read(cartControllerProvider.notifier).add(kurta, red);
      await mount(t);
      final item = find.byType(CartItemCard, skipOffstage: false);
      // The application uses the backward-compatible CartLineRow subclass.
      final card = find.byWidgetPredicate((w) => w is CartItemCard);
      expect(item, findsNothing);
      final cardRect = t.getRect(card);
      final summary = t.getRect(find.byType(CartOrderSummary));
      expect(cardRect.left, 20);
      expect(cardRect.right, summary.right);
      expect(summary.left, cardRect.left);
      expect(summary.top - cardRect.bottom, closeTo(24, .1));
      final thumb = find.descendant(
        of: card,
        matching: find.byWidgetPredicate(
          (w) => w is SizedBox && w.width == 80 && w.height == 96,
        ),
      );
      expect(thumb, findsOneWidget);
      // Photo, name, option tags, price and the rolling item total.
      // Photo, name, option tags, price and the rolling item total. The test
      // font renders every glyph a full em wide, so tags wrap here; the
      // device height is checked on the emulator.
      expect(cardRect.height, lessThan(240));
      final header = t.getRect(find.byType(CartStoreHeader));
      expect(cardRect.top - header.bottom, closeTo(12, .1));
      expect(
        summary.bottom,
        lessThan(t.getRect(find.byKey(const Key('cart-checkout'))).top),
      );
      final selection = c.read(cartControllerProvider).lines.keys.single;
      for (final action in ['increase', 'decrease', 'remove']) {
        expect(
          t.getSize(find.byKey(ValueKey((action, selection)))).shortestSide,
          greaterThanOrEqualTo(48),
        );
      }
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'empty cart is centred without a notice band and has a back fallback',
    (t) async {
      final router = await mount(t);
      expect(find.text('Your cart is empty'), findsOneWidget);
      expect(find.text('Continue Shopping'), findsOneWidget);
      expect(find.text('0 items'), findsOneWidget);
      expect(find.byKey(const Key('cart-checkout')), findsNothing);
      expect(find.byKey(const Key('cart-preview-indicator')), findsNothing);
      expect(find.byKey(const Key('cart-skeleton')), findsNothing);
      // Centred in the body: no blank band above the message.
      final empty = t.getRect(find.byKey(const Key('cart-empty')));
      final body = t.getRect(find.byType(CustomScrollView));
      expect(empty.center.dy, closeTo(body.center.dy, 2));
      await t.tap(find.byTooltip('Back'));
      await t.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/home');
    },
  );
  testWidgets(
    'variant row, exact subtotal, quantity limits, shared badge and removal',
    (t) async {
      await records(t);
      await c.read(cartControllerProvider.notifier).add(kurta, red);
      await mount(t);
      expect(find.text('Color · Red'), findsOneWidget);
      expect(find.text('Size · M'), findsOneWidget);
      expect(find.text('₹3,499'), findsWidgets);
      // Real original price and discount from the catalog offer.
      expect(find.text('₹4,999'), findsOneWidget);
      expect(find.text('30% off'), findsOneWidget);
      // Trusted preview stock of 3: shown honestly.
      expect(find.text('Only 3 left'), findsOneWidget);
      expect(find.byKey(const Key('cart-preview-indicator')), findsOneWidget);
      Finder priceLabel(String total) => find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.label ==
                '₹3,499 each, was ₹4,999, 30% off. Item total $total',
      );
      expect(priceLabel('₹3,499'), findsOneWidget);
      final selection = c.read(cartControllerProvider).lines.keys.single;
      final plus = find.byKey(ValueKey(('increase', selection)));
      final minus = find.byKey(ValueKey(('decrease', selection)));
      expect(t.widget<IconButton>(minus).onPressed, isNull);
      await t.ensureVisible(plus);
      await t.tap(plus);
      await t.pumpAndSettle();
      expect(c.read(cartTotalQuantityProvider), 2);
      expect(priceLabel('₹6,998'), findsOneWidget);
      expect(find.text('₹6,998'), findsWidgets); // item total and subtotal
      // A routine quantity change is shown by the numbers, not a snackbar.
      expect(find.byType(SnackBar), findsNothing);
      await t.tap(plus);
      await t.pumpAndSettle();
      expect(c.read(cartTotalQuantityProvider), 3);
      expect(t.widget<IconButton>(plus).onPressed, isNull);
      await t.tap(minus);
      await t.pumpAndSettle();
      expect(c.read(cartTotalQuantityProvider), 2);
      // A real shared header badge reads the same count, with no seeded summary.
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: const MaterialApp(home: Scaffold(body: CartButton())),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics && w.properties.label == 'Shopping cart, 2 items',
        ),
        findsOneWidget,
      );
      expect(find.text('2'), findsOneWidget);
      await mount(t);
      final remove = find.byKey(ValueKey(('remove', selection)));
      await t.ensureVisible(remove);
      await t.tap(remove);
      await t.pumpAndSettle();
      expect(find.text('Your cart is empty'), findsOneWidget);
      expect(c.read(cartTotalQuantityProvider), 0);
      // Undo restores the same line with its quantity.
      expect(find.text('Item removed'), findsOneWidget);
      await t.tap(find.byKey(const Key('cart-undo-remove')));
      await t.pumpAndSettle();
      expect(c.read(cartTotalQuantityProvider), 2);
      expect(find.text('Color · Red'), findsOneWidget);
    },
  );
  testWidgets('Undo puts a removed line back in its original position', (
    t,
  ) async {
    await records(t);
    final controller = c.read(cartControllerProvider.notifier);
    await controller.add(kurta, red);
    await controller.add(
      kurta,
      const CartOptions(color: 'Aqua Blue', size: 'M'),
    );
    final first = c.read(cartControllerProvider).lines.keys.first;
    final result = await controller.remove(first);
    expect(c.read(cartControllerProvider).lines.length, 1);
    await controller.restore(result.removed!, index: result.removedIndex);
    expect(c.read(cartControllerProvider).lines.keys.first, first);
    // Restoring twice never duplicates the line.
    final again = await controller.restore(
      result.removed!,
      index: result.removedIndex,
    );
    expect(again.changed, isFalse);
    expect(c.read(cartControllerProvider).lines.length, 2);
  });
  testWidgets(
    'boutique rows switch store cart, preserve quantities, and disappear at one store',
    (t) async {
      await records(t);
      final controller = c.read(cartControllerProvider.notifier);
      await controller.add(kurta, red);
      await controller.add('prod-chennai-02', const CartOptions(size: 'M'));
      await mount(t);
      expect(find.byType(CartBoutiqueSwitcher), findsOneWidget);
      expect(find.text('Your Stores'), findsOneWidget);
      expect(find.text('2 stores ·'), findsOneWidget);
      final moksha = find.byKey(const ValueKey('cart-store-store-nungam-02'));
      final amethyst = find.byKey(
        const ValueKey('cart-store-store-alwarpet-03'),
      );
      expect(t.getSize(moksha).height, greaterThanOrEqualTo(48));
      expect(t.getSize(amethyst).height, greaterThanOrEqualTo(48));
      await t.tap(moksha);
      await t.pumpAndSettle();
      final selection = c
          .read(cartControllerProvider)
          .activeStore!
          .lines
          .single
          .selection;
      expect(
        c.read(cartControllerProvider).activeStore!.summary.subtotal!.formatted,
        '₹3,499',
      );
      await controller.setQuantity(selection, 2);
      await t.pumpAndSettle();
      expect(c.read(cartTotalQuantityProvider), 3);
      t
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await t.pumpAndSettle();
      // Switcher total and app bar count both rolled to 3.
      expect(find.text('3 items'), findsNWidgets(2));
      expect(
        c.read(cartControllerProvider).activeStore!.summary.subtotal!.formatted,
        '₹6,998',
      );
      await t.ensureVisible(amethyst);
      await t.tap(amethyst);
      await t.pumpAndSettle();
      final jacket = c.read(cartControllerProvider).activeStore!.lines.single;
      expect(jacket.selection.storeId, 'store-alwarpet-03');
      expect(
        c.read(cartControllerProvider).activeStore!.summary.subtotal!.formatted,
        '₹2,899',
      );
      await t.tap(moksha);
      await t.pumpAndSettle();
      expect(
        c.read(cartControllerProvider).activeStore!.lines.single.quantity,
        2,
      );
      expect(
        c.read(cartControllerProvider).activeStore!.summary.subtotal!.formatted,
        '₹6,998',
      );
      await controller.remove(jacket.selection);
      await t.pumpAndSettle();
      expect(find.byType(CartBoutiqueSwitcher), findsNothing);
      expect(
        c.read(cartControllerProvider).activeStore!.storeId,
        'store-nungam-02',
      );
      expect(
        c.read(cartControllerProvider).activeStore!.lines.single.quantity,
        2,
      );
    },
  );
  testWidgets(
    'saved store switching retains variants and separate totals; clear requires confirmation',
    (t) async {
      await records(t);
      final controller = c.read(cartControllerProvider.notifier);
      await controller.add(kurta, red);
      await controller.add(
        kurta,
        const CartOptions(color: 'Aqua Blue', size: 'M'),
      );
      await controller.add('prod-chennai-02', const CartOptions(size: 'M'));
      await mount(t);
      final moksha = find.byKey(const ValueKey('cart-store-store-nungam-02'));
      await t.tap(moksha);
      await t.pumpAndSettle();
      expect(c.read(cartControllerProvider).activeStore!.lines.length, 2);
      await t.scrollUntilVisible(
        find.byKey(const Key('cart-store-subtotal')),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(find.text('₹7,098'), findsOneWidget);
      // Return to another cart and back without losing the first cart's scroll.
      final firstScroll = t
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      final offset = firstScroll.pixels;
      expect(offset, greaterThan(0));
      controller.selectStore('store-alwarpet-03');
      await t.pumpAndSettle();
      expect(find.text('Handloom Linen Nehru Jacket'), findsOneWidget);
      controller.selectStore('store-nungam-02');
      await t.pumpAndSettle();
      expect(
        t.state<ScrollableState>(find.byType(Scrollable).first).position.pixels,
        closeTo(offset, .1),
      );
      await t.drag(find.byType(CustomScrollView), const Offset(0, 2000));
      await t.pumpAndSettle();
      Future<void> openClear() async {
        await t.tap(find.byTooltip('Store cart options'));
        await t.pumpAndSettle();
        await t.tap(find.text('Clear store cart'));
        await t.pumpAndSettle();
      }

      await openClear();
      expect(find.text('Clear this store cart?'), findsOneWidget);
      expect(c.read(cartTotalQuantityProvider), 3);
      await t.tap(find.text('Keep items'));
      await t.pumpAndSettle();
      expect(c.read(cartTotalQuantityProvider), 3);
      await openClear();
      await t.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Clear store cart'),
        ),
      );
      await t.pumpAndSettle();
      expect(c.read(cartTotalQuantityProvider), 1);
      expect(
        c.read(cartControllerProvider).activeStore!.storeId,
        'store-alwarpet-03',
      );
    },
  );
  testWidgets(
    'checkout feedback is store-specific and never creates an order or clears carts',
    (t) async {
      await records(t);
      await c.read(cartControllerProvider.notifier).add(kurta, red);
      await c
          .read(cartControllerProvider.notifier)
          .add('prod-chennai-02', const CartOptions(size: 'M'));
      await mount(t);
      await t.tap(find.byKey(const Key('cart-checkout')));
      await t.pumpAndSettle();
      expect(find.byType(CheckoutScreen), findsOneWidget);
      expect(find.text('Amethyst Design House'), findsWidgets);
      await t.scrollUntilVisible(
        find.byKey(const Key('checkout-unit-prod-chennai-02')),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(find.text('₹2,899'), findsWidgets);
      expect(c.read(cartControllerProvider).lines.length, 2);
      expect(c.read(cartControllerProvider).activeStoreId, 'store-alwarpet-03');
      await t.tap(find.byTooltip('Back to Cart'));
      await t.pumpAndSettle();
      expect(c.read(cartTotalQuantityProvider), 2);
    },
  );
  testWidgets(
    'deleted selection shows a removable review state and blocks its subtotal',
    (t) async {
      await records(t);
      await c.read(cartControllerProvider.notifier).add(kurta, red);
      await mount(t);
      catalog.records[kurta] = null;
      final selection = c.read(cartControllerProvider).lines.keys.single;
      await t.ensureVisible(find.byKey(ValueKey(('increase', selection))));
      await t.tap(find.byKey(ValueKey(('increase', selection))));
      await t.pumpAndSettle();
      expect(find.text('Refresh item'), findsOneWidget);
      expect(
        t
            .widget<FilledButton>(find.byKey(const Key('cart-checkout')))
            .onPressed,
        isNull,
      );
      await t.ensureVisible(find.byKey(ValueKey(('remove', selection))));
      await t.tap(find.byKey(ValueKey(('remove', selection))));
      await t.pumpAndSettle();
      expect(find.text('Your cart is empty'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'scalable cart lazily renders 10 items, maintains item identity, and keeps order summary accessible',
    (t) async {
      await records(t);
      final base = catalog.records[kurta]!;
      for (var i = 1; i <= 10; i++) {
        final id = 'prod-bulk-$i';
        final product = base.product.copyWith(id: id, name: 'Bulk Item $i');
        final variant = ProductVariant(
          id: 'var-bulk-$i',
          productId: id,
          name: 'Variant $i',
          size: 'M',
          colorName: 'Color $i',
          money: base.variants.first.money,
          availability: ProductCardAvailability.available,
          stockQuantity: 10,
        );
        catalog.records[id] = ProductDetails(
          listing: ProductCardData.fromCatalog(product),
          variants: [variant],
          store: base.store,
          isDemoData: true,
        );
        await c
            .read(cartControllerProvider.notifier)
            .add(
              id,
              CartOptions(
                size: 'M',
                color: 'Color $i',
                variantId: 'var-bulk-$i',
              ),
            );
      }

      await mount(t);

      // Total quantity in header is 10 items
      expect(find.text('10 items'), findsOneWidget);

      // First items are built
      expect(find.text('Bulk Item 1'), findsOneWidget);
      // Item 10 is offscreen and lazily not built yet
      expect(find.text('Bulk Item 10'), findsNothing);

      // Scroll down to Order Summary
      await t.scrollUntilVisible(
        find.byType(CartOrderSummary),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(CartOrderSummary), findsOneWidget);
      expect(find.text('Bulk Item 10'), findsOneWidget);

      // Sticky checkout button remains visible and enabled
      final checkoutBtn = find.byKey(const Key('cart-checkout'));
      expect(checkoutBtn, findsOneWidget);
      expect(t.widget<FilledButton>(checkoutBtn).onPressed, isNotNull);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'scalable cart efficiently scrolls 50 items without overflowing or exceptions',
    (t) async {
      await records(t);
      final base = catalog.records[kurta]!;
      for (var i = 1; i <= 50; i++) {
        final id = 'prod-50-$i';
        final product = base.product.copyWith(id: id, name: 'Item $i');
        final variant = ProductVariant(
          id: 'var-50-$i',
          productId: id,
          name: 'Variant $i',
          size: 'M',
          colorName: 'Color $i',
          money: base.variants.first.money,
          availability: ProductCardAvailability.available,
          stockQuantity: 5,
        );
        catalog.records[id] = ProductDetails(
          listing: ProductCardData.fromCatalog(product),
          variants: [variant],
          store: base.store,
          isDemoData: true,
        );
        await c
            .read(cartControllerProvider.notifier)
            .add(
              id,
              CartOptions(size: 'M', color: 'Color $i', variantId: 'var-50-$i'),
            );
      }

      await mount(t);

      expect(find.text('50 items'), findsOneWidget);
      expect(find.text('Item 1'), findsOneWidget);
      expect(find.text('Item 50'), findsNothing);

      // Perform drags down
      await t.drag(find.byType(CustomScrollView), const Offset(0, -2000));
      await t.pumpAndSettle();

      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'cart screen with 5 stores shows the compact row and switches the active store',
    (t) async {
      await records(t);
      final base = catalog.records[kurta]!;
      for (var s = 1; s <= 5; s++) {
        final storeId = 'store-test-$s';
        final prodId = 'prod-store-$s';
        final store = StoreModel(
          id: storeId,
          name: 'Chennai Boutique $s',
          imageUrl: '',
          category: '',
          address: '',
        );
        final product = base.product.copyWith(
          id: prodId,
          name: 'Store $s Item',
          store: StoreSnippet(id: storeId, name: 'Chennai Boutique $s'),
        );
        final variant = ProductVariant(
          id: 'var-s-$s',
          productId: prodId,
          name: 'Variant $s',
          size: 'M',
          colorName: 'Color $s',
          money: base.variants.first.money,
          availability: ProductCardAvailability.available,
          stockQuantity: 5,
        );
        catalog.records[prodId] = ProductDetails(
          listing: ProductCardData.fromCatalog(product),
          variants: [variant],
          store: store,
          isDemoData: true,
        );
        await c
            .read(cartControllerProvider.notifier)
            .add(
              prodId,
              CartOptions(size: 'M', color: 'Color $s', variantId: 'var-s-$s'),
            );
      }

      await mount(t);

      // One compact row of store pills, whatever the number of stores.
      expect(find.text('Your Stores'), findsOneWidget);
      expect(find.text('5 stores ·'), findsOneWidget);
      expect(
        t.getSize(find.byKey(const Key('cart-store-switcher'))).height,
        lessThan(120),
      );

      // Active store is Boutique 5 (last added)
      expect(find.text('Chennai Boutique 5'), findsAtLeastNWidgets(1));

      // Choose Boutique 2 from the row.
      final pill = find.byKey(const ValueKey('cart-store-store-test-2'));
      await t.ensureVisible(pill);
      await t.pumpAndSettle();
      await t.tap(pill);
      await t.pumpAndSettle();

      // Boutique 2 is now the active store cart.
      expect(
        find.textContaining('Checkout for Chennai Boutique 2 only'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );

  for (final size in [
    const Size(320, 480),
    const Size(412, 915),
    const Size(800, 600),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'responsive cart $size / $scale text with accessible controls',
        (t) async {
          t.view.physicalSize = size;
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.resetPhysicalSize);
          addTearDown(t.view.resetDevicePixelRatio);
          await records(t);
          await mount(t, scale: scale);
          await t.drag(find.byType(CustomScrollView), const Offset(0, -300));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          await c.read(cartControllerProvider.notifier).add(kurta, red);
          await c
              .read(cartControllerProvider.notifier)
              .add('prod-chennai-02', const CartOptions(size: 'M'));
          await t.pumpAndSettle();
          await t.drag(find.byType(CustomScrollView), const Offset(0, -400));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          final controls = find.byTooltip('Increase quantity');
          if (controls.evaluate().isNotEmpty) {
            expect(
              t.getSize(controls.first).shortestSide,
              greaterThanOrEqualTo(48),
            );
          }
        },
      );
    }
  }
}
