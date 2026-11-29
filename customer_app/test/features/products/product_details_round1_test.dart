import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/core/widgets/store_logo.dart';
import 'package:wearnow_customer/features/home/data/fixtures/home_preview_fixtures.dart';
import 'package:wearnow_customer/features/products/data/fixtures/product_variant_preview_fixtures.dart';
import 'package:wearnow_customer/features/products/domain/models/product_details.dart';
import 'package:wearnow_customer/features/products/domain/repositories/product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_selection_controller.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';
import 'package:wearnow_customer/features/products/presentation/widgets/product_size_guide.dart';

/// Product Details round 1: automatic selection, combination-level sold-out
/// options, the Size Guide and the compact store card.

class _Repo implements ProductRepository {
  _Repo(this.details);
  final ProductDetails details;
  @override
  Future<ProductDetails?> getById(String productId) async => details;
}

final _p = HomePreviewFixtures.products.first;

ProductVariant _v(String size, String color, ProductCardAvailability a) =>
    ProductVariant(
      id: '$size-$color',
      productId: _p.id,
      name: '$color / $size',
      size: size,
      colorName: color,
      availability: a,
    );

ProductDetails _details(
  List<ProductVariant> variants, {
  List<String> sizes = const [],
  ProductSizeGuide? guide,
}) => ProductDetails(
  listing: ProductCardData.fromCatalog(_p),
  store: HomePreviewFixtures.stores.firstWhere((s) => s.id == _p.store.id),
  images: const ['assets/images/categories/cat_womenswear.jpg'],
  sizes: sizes,
  variants: variants,
  sizeGuide: guide,
);

const _in = ProductCardAvailability.available;
const _out = ProductCardAvailability.outOfStock;
const _unknown = ProductCardAvailability.unknown;

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('ProductSelectionDefaults', () {
    ({String? size, String? color, String? variantId})? pick(
      ProductDetails d,
    ) => ProductSelectionDefaults.initial(d);

    test('prefers S, then the first color in stock for S', () {
      final d = _details([
        _v('M', 'Purple', _in),
        _v('S', 'Purple', _out),
        _v('S', 'Beige', _in),
        _v('S', 'Black', _in),
      ]);
      expect(pick(d), (size: 'S', color: 'Beige', variantId: null));
    });

    test('without S in stock, the first valid listed size and color', () {
      final d = _details([
        _v('S', 'Purple', _out),
        _v('M', 'Purple', _out),
        _v('M', 'Beige', _in),
        _v('L', 'Purple', _in),
      ]);
      expect(pick(d), (size: 'M', color: 'Beige', variantId: null));
    });

    test('never a sold-out pair; unknown stock only as a fallback', () {
      expect(pick(_details([_v('S', 'Black', _out)])), isNull);
      final d = _details([
        _v('S', 'Black', _out),
        _v('S', 'Grey', _unknown),
        _v('L', 'Black', _in),
      ]);
      // A confirmed in-stock pair beats an unknown one, even off S.
      expect(pick(d), (size: 'L', color: 'Black', variantId: null));
      expect(pick(_details([_v('S', 'Grey', _unknown)])), (
        size: 'S',
        color: 'Grey',
        variantId: null,
      ));
    });

    test('no options: nothing chosen; a lone plain variant is chosen', () {
      expect(pick(_details(const [])), isNull);
      final single = ProductVariant(
        id: 'one',
        productId: _p.id,
        name: 'One size',
        availability: _in,
      );
      expect(pick(_details([single])), (
        size: null,
        color: null,
        variantId: 'one',
      ));
    });

    test('preview blazer defaults to S + Charcoal Black', () {
      final blazer = ProductVariantPreviewFixtures.getById(
        'prod-preview-variants',
      )!;
      expect(pick(blazer), (
        size: 'S',
        color: 'Charcoal Black',
        variantId: null,
      ));
    });
  });

  Future<GoRouter> open(
    WidgetTester t,
    ProductDetails details, {
    Size size = const Size(412, 915),
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final router = GoRouter(
      initialLocation: '/product/${details.product.id}',
      routes: [
        GoRoute(
          path: '/product/:id',
          builder: (_, s) =>
              ProductDetailsScreen(productId: s.pathParameters['id']!),
        ),
        GoRoute(
          path: '/store/:id',
          builder: (_, s) =>
              Scaffold(body: Text('STORE ${s.pathParameters['id']}')),
        ),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          productRepositoryProvider.overrideWithValue(_Repo(details)),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await t.runAsync(
      () => precacheImage(
        const AssetImage('assets/images/categories/cat_womenswear.jpg'),
        t.element(find.byType(ProductDetailsScreen)),
      ),
    );
    await t.pumpAndSettle();
    return router;
  }

  Finder scrollable() => find
      .descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(Scrollable),
      )
      .first;

  testWidgets('Size Guide opens, shows an honest unavailable state, closes', (
    t,
  ) async {
    await open(t, _details([_v('S', 'Black', _in), _v('M', 'Black', _in)]));
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('product-size-guide-link')),
      200,
      scrollable: scrollable(),
    );
    expect(find.text('Select Size'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('product-size-guide-link')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('product-size-guide-sheet')), findsOne);
    expect(
      find.byKey(const ValueKey('product-size-guide-unavailable')),
      findsOneWidget,
    );
    // No invented measurements.
    expect(find.textContaining('cm'), findsNothing);
    expect(find.textContaining('inch'), findsNothing);
    await t.tap(find.byTooltip('Close size guide'));
    await t.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('product-size-guide-sheet')),
      findsNothing,
    );
  });

  testWidgets('a supplied size chart renders with its source', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ProductSizeGuideSheet(
            guide: ProductSizeGuide(
              title: 'Blazer sizes',
              columns: ['Size', 'Chest (in)'],
              rows: [
                ['S', '36'],
                ['M', '38'],
              ],
              source: 'Store size chart',
            ),
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('product-size-guide-chart')), findsOne);
    expect(find.text('Chest (in)'), findsOneWidget);
    expect(find.text('Source: Store size chart'), findsOneWidget);
  });

  testWidgets('products without sizes have no Size Guide link', (t) async {
    await open(t, _details(const []));
    expect(find.byKey(const ValueKey('product-size-guide-link')), findsNothing);
    expect(find.byKey(const ValueKey('product-no-options')), findsOneWidget);
  });

  testWidgets('store card: logo fallback, name, category, View Store opens', (
    t,
  ) async {
    final details = _details(const []);
    await open(t, details);
    final card = find.byKey(const ValueKey('product-store-card'));
    await t.scrollUntilVisible(card, 200, scrollable: scrollable());
    expect(
      find.descendant(of: card, matching: find.byType(StoreLogo)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text(details.store!.name)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text(details.store!.category)),
      findsOneWidget,
    );
    expect(find.text('View Store'), findsOneWidget);
    expect(find.text('View Boutique'), findsNothing);
    await t.tap(card);
    await t.pumpAndSettle();
    expect(find.text('STORE ${details.store!.id}'), findsOneWidget);
  });

  testWidgets('content starts about 12 dp below the gallery', (t) async {
    final details = _details(const []);
    await open(t, details);
    final galleryBottom = t
        .getBottomLeft(find.byKey(const ValueKey('product-gallery')))
        .dy;
    final contentTop = t
        .getTopLeft(find.byKey(const ValueKey('product-title')))
        .dy;
    // Brand/rating row sits between; the first content row starts 12 dp in.
    final firstRow = t
        .getTopLeft(find.byKey(const ValueKey('product-rating')))
        .dy;
    expect(firstRow - galleryBottom, inInclusiveRange(8, 16));
    expect(contentTop, greaterThan(firstRow));
  });
}
