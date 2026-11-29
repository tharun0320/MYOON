import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/navigation/navigation_access.dart';
import 'package:wearnow_customer/app/navigation/original_bottom_navigation_bar.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/categories/presentation/screens/categories_screen.dart';
import 'package:wearnow_customer/features/categories/presentation/widgets/category_card.dart';
import 'package:wearnow_customer/features/home/data/fixtures/home_preview_fixtures.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/products/data/fixtures/catalog_product_details_fixtures.dart';
import 'package:wearnow_customer/features/products/domain/models/product_details.dart';
import 'package:wearnow_customer/features/products/domain/repositories/product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';
import 'package:wearnow_customer/features/products/presentation/widgets/product_gallery.dart';
import 'package:wearnow_customer/features/products/presentation/widgets/product_photo.dart';
import 'package:wearnow_customer/features/products/presentation/widgets/product_shopping_actions.dart';
import 'package:wearnow_customer/features/search/presentation/screens/search_screen.dart';
import 'package:wearnow_customer/features/wishlist/presentation/providers/wishlist_provider.dart';

class TestDetailsRepository implements ProductRepository {
  TestDetailsRepository(this.result);
  ProductDetails? result;
  bool fails = false;
  Completer<ProductDetails?>? pending;
  @override
  Future<ProductDetails?> getById(String id) async {
    if (pending != null) return pending!.future;
    if (fails) throw StateError('Test repository unavailable');
    return result;
  }
}

ProductDetails fixture({bool variants = false, bool unavailable = false}) {
  final p = HomePreviewFixtures.products.first;
  return ProductDetails(
    listing: ProductCardData.fromCatalog(p),
    store: HomePreviewFixtures.stores.firstWhere((s) => s.id == p.store.id),
    // Test-only images exercise gallery mechanics, not a second production catalog.
    images: const [
      'assets/images/categories/cat_womenswear.jpg',
      'assets/images/categories/cat_menswear.jpg',
    ],
    description: variants ? 'A supplied description. ' * 20 : null,
    variants: variants
        ? [
            ProductVariant(
              id: 's-black',
              productId: p.id,
              name: 'S / Charcoal Black',
              size: 'S',
              colorName: 'Charcoal Black',
              colorArgb: 0xFF1E293B,
              availability: unavailable
                  ? ProductCardAvailability.outOfStock
                  : ProductCardAvailability.unknown,
            ),
          ]
        : [],
  );
}

void main() {
  Future<void> pumpDetails(
    WidgetTester t,
    TestDetailsRepository repository, {
    String id = 'prod-chennai-01',
  }) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [productRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(home: ProductDetailsScreen(productId: id)),
      ),
    );
    await t.runAsync(() async {
      for (final image in repository.result?.images ?? <String>[]) {
        if (image.startsWith('assets/')) {
          await precacheImage(
            AssetImage(image),
            t.element(find.byType(MaterialApp)),
          );
        }
      }
    });
    await t.pumpAndSettle();
  }

  Finder scroll() => find.byType(CustomScrollView).first;

  if (CatalogProductDetailsFixtures.completePreviewEnabled) {
    const demoId = CatalogProductDetailsFixtures.completePreviewId;
    final buy = find.byKey(const ValueKey('product-buy-now'));

    testWidgets('Buy Now demo validates and never mutates the cart', (t) async {
      await pumpDetails(
        t,
        TestDetailsRepository(CatalogProductDetailsFixtures.completePreview()),
        id: demoId,
      );
      final container = ProviderScope.containerOf(
        t.element(find.byType(ProductDetailsScreen)),
      );
      final count = container.read(cartTotalQuantityProvider);
      await t.tap(buy);
      await t.pumpAndSettle();
      expect(find.text('Checkout Preview'), findsOneWidget);
      expect(find.byType(ProductDetailsScreen), findsOneWidget);
      expect(container.read(cartTotalQuantityProvider), count);
    });

    testWidgets('Buy Now demo rejects missing and sold-out options', (t) async {
      await pumpDetails(
        t,
        TestDetailsRepository(fixture(variants: true, unavailable: true)),
        id: demoId,
      );
      await t.tap(buy);
      await t.pumpAndSettle();
      expect(
        find.text('Choose the available size and color options first.'),
        findsWidgets,
      );
      expect(find.text('Checkout Preview'), findsNothing);

      final original = fixture().listing;
      final soldOut = ProductDetails(
        listing: ProductCardData.fromMoney(
          original.product,
          money: original.money,
          availability: ProductCardAvailability.outOfStock,
        ),
      );
      await t.pumpWidget(const SizedBox.shrink());
      await pumpDetails(t, TestDetailsRepository(soldOut), id: demoId);
      await t.tap(buy);
      await t.pumpAndSettle();
      expect(
        find.text('This option is unavailable. Nothing was added to cart.'),
        findsOneWidget,
      );
      expect(find.text('Checkout Preview'), findsNothing);
    });
  }

  Future<void> info(WidgetTester t) async {
    await t.drag(scroll(), const Offset(0, -550));
    await t.pumpAndSettle();
  }

  testWidgets(
    'WN_UI summary, shared identity and unavailable preview actions render',
    (t) async {
      final details = fixture();
      await pumpDetails(t, TestDetailsRepository(details));
      expect(find.text(details.product.name), findsOneWidget);
      expect(find.text(details.listing.money!.formatted), findsOneWidget);
      // No supplied options: no selectors and no placeholder text; this
      // fixture is not preview data, so no preview note either.
      expect(find.byKey(const ValueKey('product-no-options')), findsOneWidget);
      expect(find.byKey(const ValueKey('size-S')), findsNothing);
      expect(find.byKey(const ValueKey('product-preview-note')), findsNothing);
      expect(find.textContaining('Frontend preview'), findsNothing);
      final container = ProviderScope.containerOf(
        t.element(find.byType(ProductDetailsScreen)),
      );
      await t.tap(find.byKey(const ValueKey('product-add-cart')));
      await t.pump();
      expect(
        find.textContaining('nothing was added or purchased'),
        findsOneWidget,
      );
      expect(container.read(cartTotalQuantityProvider), 0);
      expect(container.read(authRepositoryProvider).currentUser, isNull);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('gallery swipes supplied images and opens pinch-zoom viewer', (
    t,
  ) async {
    await pumpDetails(t, TestDetailsRepository(fixture()));
    final gallery = find.byKey(const ValueKey('product-gallery'));
    expect(t.getTopLeft(gallery).dx, 0);
    expect(
      t.getSize(gallery).width,
      t.view.physicalSize.width / t.view.devicePixelRatio,
    );
    expect(
      t.widget<ProductPhoto>(find.byType(ProductPhoto).first).fit,
      BoxFit.cover,
    );
    expect(find.text('1/2'), findsOneWidget);
    await t.drag(
      find.byKey(const ValueKey('product-gallery')),
      const Offset(-650, 0),
    );
    await t.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('product-gallery')));
    await t.pumpAndSettle();
    expect(find.byType(ProductImageViewer), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(
      t
          .widget<ProductPhoto>(
            find.descendant(
              of: find.byType(ProductImageViewer),
              matching: find.byType(ProductPhoto),
            ),
          )
          .fit,
      BoxFit.contain,
    );
    expect(
      t
          .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
            find
                .descendant(
                  of: find.byType(ProductImageViewer),
                  matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
                )
                .first,
          )
          .value
          .statusBarIconBrightness,
      Brightness.light,
    );
    await t.tap(find.byTooltip('Previous image'));
    await t.pumpAndSettle();
    expect(find.text('Image 1 of 2'), findsOneWidget);
    await t.tap(find.byTooltip('Close image viewer'));
    await t.pumpAndSettle();
    expect(find.byType(ProductDetailsScreen), findsOneWidget);
  });

  testWidgets('wishlist is shared, cart and checkout never falsely succeed', (
    t,
  ) async {
    await pumpDetails(t, TestDetailsRepository(fixture()));
    final c = ProviderScope.containerOf(
      t.element(find.byType(ProductDetailsScreen)),
    );
    Icon heart() => t.widget<Icon>(
      find.descendant(
        of: find.byKey(
          ValueKey(
            c.read(wishlistProvider).isEmpty
                ? 'product-wishlist'
                : 'product-wishlist-saved',
          ),
        ),
        matching: find.byType(Icon),
      ),
    );
    expect(heart().icon, isNot(Icons.favorite_rounded), reason: 'outlined');
    await t.tap(find.byTooltip('Add to wishlist'));
    await t.pumpAndSettle();
    expect(c.read(wishlistProvider), contains('prod-chennai-01'));
    // Saved: filled Turquoise heart, label reflects the state.
    expect(heart().icon, Icons.favorite_rounded);
    expect(find.byTooltip('Remove from wishlist'), findsOneWidget);
    await t.tap(find.byTooltip('Remove from wishlist'));
    await t.pumpAndSettle();
    expect(c.read(wishlistProvider), isEmpty);
    // Checkout does not exist: Buy Now is visibly unavailable, not a
    // button that pretends to work.
    final buy = t.widget<FilledButton>(
      find.byKey(const ValueKey('product-buy-now')),
    );
    expect(buy.onPressed, isNull);
    expect(find.text('Buy Now · Coming soon'), findsOneWidget);
    expect(c.read(cartTotalQuantityProvider), 0);
  });

  testWidgets(
    'the only valid variant is preselected; unavailable choices are disabled',
    (t) async {
      await pumpDetails(t, TestDetailsRepository(fixture(variants: true)));
      await info(t);
      // One valid S / Charcoal Black variant: chosen automatically.
      expect(find.text('Color · Charcoal Black'), findsOneWidget);
      await t.ensureVisible(find.text('Read More'));
      await t.tap(find.text('Read More'));
      await t.pumpAndSettle();
      expect(find.text('Read Less'), findsOneWidget);
      // Its stock is unknown, so the honest stock message appears instead
      // of a selection prompt; nothing is added.
      await t.tap(find.byKey(const ValueKey('product-add-cart')));
      await t.pumpAndSettle();
      expect(find.textContaining('Stock is unknown'), findsOneWidget);
      expect(
        find.textContaining('Choose the available size and color'),
        findsNothing,
      );
      expect(t.takeException(), isNull);
      await pumpDetails(
        t,
        TestDetailsRepository(fixture(variants: true, unavailable: true)),
      );
      expect(
        t
            .widget<FilledButton>(
              find.byKey(const ValueKey('product-add-cart')),
            )
            .onPressed,
        isNull,
      );
    },
  );

  testWidgets('missing, loading, retry and empty-media states are safe', (
    t,
  ) async {
    final repository = TestDetailsRepository(null);
    await pumpDetails(t, repository, id: 'missing');
    expect(find.text('Product not found'), findsOneWidget);
    expect(find.text('Go back'), findsOneWidget);
    repository.result = fixture();
    repository.fails = true;
    await t.pumpWidget(const SizedBox());
    await pumpDetails(t, repository);
    // The shared MYOON full-screen error, with no raw exception text.
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.textContaining('Test repository unavailable'), findsNothing);
    repository.fails = false;
    await t.tap(find.text('Try Again'));
    await t.pumpAndSettle();
    expect(find.byType(ProductShoppingActions), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    repository.pending = Completer<ProductDetails?>();
    await t.pumpWidget(
      ProviderScope(
        overrides: [productRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(
          home: ProductDetailsScreen(productId: 'pending'),
        ),
      ),
    );
    await t.pump();
    expect(find.bySemanticsLabel('Loading product'), findsOneWidget);
    repository.pending!.complete(ProductDetails(listing: fixture().listing));
    await t.pumpAndSettle();
    expect(find.text('No product images supplied'), findsOneWidget);
  });

  for (final origin in ['Home', 'Search', 'Categories']) {
    testWidgets(
      '$origin product journey returns to existing state and scroll',
      (t) async {
        await t.pumpWidget(const ProviderScope(child: CustomerApp()));
        await t.pumpAndSettle();
        await t.runAsync(() async {
          for (final asset in [
            'assets/images/products/kurta_red.jpg',
            'assets/images/products/kurta_blue.jpg',
          ]) {
            await precacheImage(
              AssetImage(asset),
              t.element(find.byType(Scaffold).first),
            );
          }
        });
        await t.tap(find.byKey(const Key('debug_explore_home_button')));
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        if (origin == 'Categories') {
          await t.tap(find.byKey(const ValueKey('nav-tab-categories')));
          await t.pump();
          await t.pump(const Duration(seconds: 1));
          expect(find.byType(CategoriesScreen), findsOneWidget);
          await t.tap(find.byType(CategoryCard).first);
          await t.pumpAndSettle();
        } else if (origin == 'Search') {
          t.widget<HomeScreen>(find.byType(HomeScreen)).onOpenSearch!();
          await t.pumpAndSettle();
          final field = find.byType(TextField).first;
          await t.enterText(field, 'silk');
          await t.testTextInput.receiveAction(TextInputAction.search);
          await t.pumpAndSettle();
        }
        final page = origin == 'Home'
            ? find.byType(HomeScreen)
            : find.byType(SearchScreen);
        final pageState = t.state(page);
        final card = find.byType(ProductCard).first;
        await t.ensureVisible(card);
        await t.pump(const Duration(milliseconds: 500));
        final product = t.widget<ProductCard>(card).data.product;
        final scrollables = find.descendant(
          of: page,
          matching: find.byType(Scrollable),
        );
        final position = t.state<ScrollableState>(scrollables.first).position;
        final offset = position.pixels;
        await t.tap(card);
        await t.pumpAndSettle();
        expect(find.byType(ProductDetailsScreen), findsOneWidget);
        expect(
          t
              .widget<ProductDetailsScreen>(find.byType(ProductDetailsScreen))
              .productId,
          product.id,
        );
        await t.tap(find.byTooltip('Back'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
        expect(t.state(page), same(pageState));
        expect(position.pixels, closeTo(offset, .1));
        if (origin == 'Home') {
          expect(find.byType(OriginalBottomNavigationBar), findsOneWidget);
        }
        expect(t.takeException(), isNull);
      },
    );
  }

  for (final scenario in [
    (size: const Size(320, 568), scale: 1.0),
    (size: const Size(320, 568), scale: 2.0),
    (size: const Size(915, 412), scale: 1.5),
  ]) {
    testWidgets('responsive details and pinned actions at $scenario', (
      t,
    ) async {
      t.view.physicalSize = scenario.size;
      t.view.devicePixelRatio = 1;
      t.view.padding = const FakeViewPadding(bottom: 24);
      t.platformDispatcher.textScaleFactorTestValue = scenario.scale;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPadding);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpDetails(t, TestDetailsRepository(fixture(variants: true)));
      final actions = t.getRect(find.byType(ProductShoppingActions));
      await info(t);
      expect(t.getRect(find.byType(ProductShoppingActions)), actions);
      expect(t.getRect(scroll()).bottom, lessThanOrEqualTo(actions.top));
      expect(t.takeException(), isNull);
    });
  }
  test('product routes fail closed outside debug', () {
    for (final path in [
      '/product',
      '/product/prod-chennai-01',
      '/product/missing',
    ]) {
      expect(navigationPreviewRedirect(path, isDebugBuild: false), '/login');
    }
  });
}
