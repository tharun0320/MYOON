import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/features/cart/domain/cart_preview_policy.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/products/data/repositories/supabase_product_repository.dart';
import 'package:wearnow_customer/features/products/domain/models/product_details.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_selection_controller.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';
import 'package:wearnow_customer/features/products/presentation/widgets/product_gallery.dart';
import 'package:wearnow_customer/features/products/presentation/widgets/product_shopping_actions.dart';

/// Payloads captured from `get_product_details` on the disposable local
/// database loaded with supabase/seed/product_details_dev_fixtures_local_only
/// .sql. DEVELOPMENT FIXTURES: not real products, stock or reviews.
const _dress = 'devfx-dress-red-blue';
const _tote = 'devfx-tote-plain';
const _kurta = 'devfx-kurta-sized';

const _redAsset = 'assets/images/products/kurta_red.jpg';
const _blueAsset = 'assets/images/products/kurta_blue.jpg';
const _plainAsset = 'assets/images/categories/cat_accessories.jpg';

String _raw(String id) =>
    File('test/features/products/fixtures/get_product_details_$id.json')
        .readAsStringSync();

/// The payload as the database returned it (unresolvable `.invalid` URLs).
Map<String, dynamic> _payload(String id) =>
    Map<String, dynamic>.from(jsonDecode(_raw(id)) as Map);

/// For widget tests: the `.invalid` photo URLs swapped for bundled assets of
/// the matching color, so the screen renders without any network access.
Map<String, dynamic> _renderable(String id) => Map<String, dynamic>.from(
  jsonDecode(
    _raw(id)
        .replaceAll(
          RegExp(r'https://fixtures\.myoon\.invalid/devfx-dress/red-\d\.jpg'),
          _redAsset,
        )
        .replaceAll(
          RegExp(r'https://fixtures\.myoon\.invalid/devfx-dress/blue-\d\.jpg'),
          _blueAsset,
        )
        .replaceAll(
          RegExp(r'https://fixtures\.myoon\.invalid/[a-z0-9/-]+\.jpg'),
          _plainAsset,
        ),
  ) as Map,
);

const _red = [
  'https://fixtures.myoon.invalid/devfx-dress/red-1.jpg',
  'https://fixtures.myoon.invalid/devfx-dress/red-2.jpg',
];
const _blue = [
  'https://fixtures.myoon.invalid/devfx-dress/blue-1.jpg',
  'https://fixtures.myoon.invalid/devfx-dress/blue-2.jpg',
];

void main() {
  group('Database fixtures through the live mapper', () {
    final dress = SupabaseProductRepository.parse(_payload(_dress));
    final tote = SupabaseProductRepository.parse(_payload(_tote));
    final kurta = SupabaseProductRepository.parse(_payload(_kurta));

    test('each color owns only its own photos', () {
      expect(dress.effectiveColors.map((c) => c.name), ['Red', 'Blue']);
      expect(dress.imagesForColor('Red'), _red);
      expect(dress.imagesForColor('Blue'), _blue);
      expect(dress.images, [..._red, ..._blue]);
    });

    test('sizes, combination stock and variant prices', () {
      expect(dress.effectiveSizes, ['S', 'M', 'L']);
      expect(dress.isColorAvailable('Red', forSize: 'L'), isFalse);
      expect(dress.isColorAvailable('Blue', forSize: 'M'), isFalse);
      expect(dress.isSizeAvailable('L', forColor: 'Blue'), isTrue);
      expect(dress.isSizeAvailable('M', forColor: 'Blue'), isFalse);
      final sBlue = dress.findVariant(size: 'S', colorName: 'Blue')!;
      expect(sBlue.money?.unitMinor, 259900);
      expect(sBlue.money?.originalUnitMinor, 309900);
      expect(sBlue.stockQuantity, 4);
      final sRed = dress.findVariant(size: 'S', colorName: 'Red')!;
      expect(sRed.money?.unitMinor, 249900);
      expect(sRed.stockQuantity, 3);
      expect(
        dress.findVariant(size: 'L', colorName: 'Red')!.isOutOfStock,
        isTrue,
      );
    });

    test('defaults prefer an available S', () {
      final d = ProductSelectionDefaults.initial(dress)!;
      expect((d.size, d.color), ('S', 'Red'));
      final k = ProductSelectionDefaults.initial(kurta)!;
      expect((k.size, k.color), ('S', null));
      expect(kurta.isSizeAvailable('XL'), isFalse);
    });

    test('a product without options has none', () {
      expect(tote.variants, isEmpty);
      expect(tote.effectiveSizes, isEmpty);
      expect(tote.effectiveColors, isEmpty);
      expect(tote.listing.availability, ProductCardAvailability.available);
      expect(tote.sizeGuide, isNull);
    });

    test('invalid or sold-out combinations never resolve to a cart line', () {
      String rejection(ProductDetails d, CartOptions o) {
        try {
          CartPreviewPolicy.resolve(d.product.id, d, o);
          return 'accepted';
        } on CartRuleViolation catch (e) {
          return e.message;
        }
      }

      expect(
        rejection(dress, const CartOptions(size: 'L', color: 'Red')),
        contains('unavailable'),
      );
      expect(
        rejection(dress, const CartOptions(size: 'M', color: 'Blue')),
        contains('unavailable'),
      );
      expect(
        rejection(dress, const CartOptions(size: 'S')),
        contains('Choose'),
      );
      expect(
        rejection(dress, const CartOptions(size: 'XL', color: 'Red')),
        contains('no longer valid'),
      );
      // A valid live combination is still not saved: the cart is the local
      // demo preview with no backend.
      expect(
        rejection(dress, const CartOptions(size: 'S', color: 'Red')),
        contains('nothing was added'),
      );
    });

    test('description, attributes, size guide and reviews come from SQL', () {
      expect(kurta.description, startsWith('Development fixture'));
      expect(kurta.fabricCare, 'Fabric: Fixture fabric (test value)');
      expect(dress.fit, 'Fixture fit (test value)');
      expect(
        dress.fabricCare,
        'Fabric: Fixture fabric (test value)\n'
        'Care: Fixture care text (test value)',
      );
      expect(
        kurta.sizeGuide?.source,
        'MYOON development fixture (not a brand chart)',
      );
      expect(kurta.sizeGuide?.columns, ['Size', 'Chest (in)', 'Length (in)']);
      // Three published ratings (one rating-only); only two written cards.
      expect(kurta.product.ratingSummary?.ratingCount, 3);
      expect(kurta.product.ratingSummary?.averageRating, 4.0);
      expect(kurta.reviews.map((r) => r.comment), [
        '[DEV FIXTURE] Written test review, newest.',
        '[DEV FIXTURE] Written test review, older.',
      ]);
      expect(dress.reviews, isEmpty);
      expect(dress.product.ratingSummary, isNull);
    });
  });

  group('Product Details screen with database fixtures', () {
    Future<ProviderContainer> pump(
      WidgetTester t,
      String id, {
      Size size = const Size(420, 1400),
    }) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final repository = SupabaseProductRepository(
        (function, params) async =>
            _renderable(params['p_product_id']! as String),
      );
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            productRepositoryProvider.overrideWithValue(repository),
            productDetailsUsesLiveCatalogProvider.overrideWithValue(true),
            productDetailsUsesLiveBackendProvider.overrideWithValue(true),
          ],
          child: MaterialApp(home: ProductDetailsScreen(productId: id)),
        ),
      );
      await t.runAsync(() async {
        for (final asset in [_redAsset, _blueAsset, _plainAsset]) {
          await precacheImage(
            AssetImage(asset),
            t.element(find.byType(MaterialApp)),
          );
        }
      });
      await t.pumpAndSettle();
      return ProviderScope.containerOf(
        t.element(find.byType(ProductDetailsScreen)),
      );
    }

    List<String> gallery(WidgetTester t) =>
        t.widget<ProductGallery>(find.byType(ProductGallery)).images;
    int? price(WidgetTester t) => t
        .widget<ProductShoppingActions>(find.byType(ProductShoppingActions))
        .money
        ?.unitMinor;
    ProductSelectionState selection(ProviderContainer c, String id) =>
        c.read(productSelectionProvider(id));
    Future<void> tap(WidgetTester t, String key) async {
      final target = find.byKey(ValueKey(key));
      await t.ensureVisible(target);
      await t.pumpAndSettle();
      await t.tap(target, warnIfMissed: false);
      await t.pumpAndSettle();
    }

    testWidgets('default S/Red shows only Red photos at the Red price', (
      t,
    ) async {
      final c = await pump(t, _dress);
      expect(selection(c, _dress).size, 'S');
      expect(selection(c, _dress).color, 'Red');
      expect(gallery(t), [_redAsset, _redAsset]);
      expect(find.text('1/2'), findsOneWidget);
      expect(price(t), 249900);
      expect(find.byKey(const ValueKey('product-preview-note')), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('Blue switches the gallery and the variant price', (t) async {
      final c = await pump(t, _dress);
      await tap(t, 'color-Blue');
      expect(selection(c, _dress).color, 'Blue');
      expect(selection(c, _dress).size, 'S');
      expect(gallery(t), [_blueAsset, _blueAsset]);
      // A new color starts its gallery at the first photo.
      expect(selection(c, _dress).activeImageIndex, 0);
      expect(price(t), 259900);

      await tap(t, 'color-Red');
      expect(gallery(t), [_redAsset, _redAsset]);
      expect(price(t), 249900);
    });

    testWidgets('critical: a sold-out size never switches the color', (
      t,
    ) async {
      final c = await pump(t, _dress);
      InkWell tile(String key) => t.widget<InkWell>(find.byKey(ValueKey(key)));
      ProductShoppingActions bar() =>
          t.widget<ProductShoppingActions>(find.byType(ProductShoppingActions));

      // Red: S and M can be chosen, L is sold out (faded, slashed, disabled).
      expect(selection(c, _dress).color, 'Red');
      expect(tile('size-S').onTap, isNotNull);
      expect(tile('size-M').onTap, isNotNull);
      expect(tile('size-L').onTap, isNull);
      expect(
        find.bySemanticsLabel(RegExp(r'^Size L, sold out in Red')),
        findsOneWidget,
      );
      await tap(t, 'size-L');
      expect(
        (selection(c, _dress).size, selection(c, _dress).color),
        ('S', 'Red'),
      );
      expect(gallery(t), [_redAsset, _redAsset]);
      expect(price(t), 249900);
      expect(bar().disabled, isFalse);
      expect(c.read(cartTotalQuantityProvider), 0);

      // Blue keeps S (available in Blue); M is sold out, L can be chosen.
      await tap(t, 'color-Blue');
      expect(selection(c, _dress).color, 'Blue');
      expect(tile('size-S').onTap, isNotNull);
      expect(tile('size-M').onTap, isNull);
      expect(tile('size-L').onTap, isNotNull);
      expect(
        find.bySemanticsLabel(RegExp(r'^Size M, sold out in Blue')),
        findsOneWidget,
      );
      await tap(t, 'size-M');
      expect(
        (selection(c, _dress).size, selection(c, _dress).color),
        ('S', 'Blue'),
      );
      expect(gallery(t), [_blueAsset, _blueAsset]);
      expect(price(t), 259900);

      // L/Blue is valid; going back to Red cannot keep L, so S is chosen.
      await tap(t, 'size-L');
      expect(
        (selection(c, _dress).size, selection(c, _dress).color),
        ('L', 'Blue'),
      );
      expect(price(t), 249900);
      await tap(t, 'color-Red');
      expect(
        (selection(c, _dress).size, selection(c, _dress).color),
        ('S', 'Red'),
      );
      expect(gallery(t), [_redAsset, _redAsset]);

      // M is kept across colors only where it exists: Red M -> Blue S.
      await tap(t, 'size-M');
      await tap(t, 'color-Blue');
      expect(
        (selection(c, _dress).size, selection(c, _dress).color),
        ('S', 'Blue'),
      );
      // Both colors have stock, so neither swatch is marked sold out.
      expect(find.bySemanticsLabel('Color Red'), findsOneWidget);
      expect(find.bySemanticsLabel('Color Blue'), findsOneWidget);
    });

    testWidgets('every reachable selection is a real in-stock variant', (
      t,
    ) async {
      final c = await pump(t, _dress);
      final details = SupabaseProductRepository.parse(_renderable(_dress));
      for (final step in [
        'size-M',
        'color-Blue',
        'size-L',
        'color-Red',
        'size-S',
        'color-Blue',
        'size-M',
      ]) {
        await tap(t, step);
        final s = selection(c, _dress);
        final v = details.findVariant(size: s.size, colorName: s.color);
        expect(v, isNotNull, reason: '$step -> ${s.size}/${s.color}');
        expect(v!.isUnavailable, isFalse, reason: '$step -> ${v.id}');
        expect(price(t), v.money?.unitMinor, reason: step);
      }
    });

    testWidgets('Add to Cart never stores a live product', (t) async {
      final c = await pump(t, _dress);
      await tap(t, 'product-add-cart');
      for (var i = 0; i < 25; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      await t.pumpAndSettle();
      expect(c.read(cartTotalQuantityProvider), 0);
      expect(find.byKey(const ValueKey('add-to-cart-added')), findsNothing);
    });

    testWidgets('sold-out sizes fit at 320 dp and 2x text without overflow', (
      t,
    ) async {
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await pump(t, _dress, size: const Size(320, 1400));
      await tap(t, 'color-Blue');
      expect(selection(c, _dress).color, 'Blue');
      final m = find.byKey(const ValueKey('size-M'));
      await t.ensureVisible(m);
      await t.pumpAndSettle();
      expect(t.widget<InkWell>(m).onTap, isNull);
      expect(t.getSize(m).height, greaterThanOrEqualTo(48));
      expect(t.takeException(), isNull);
    });

    testWidgets('Size Guide sheet stays readable at 320 dp and 2x text', (
      t,
    ) async {
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(t, _kurta, size: const Size(320, 900));
      final link = find.byKey(const ValueKey('product-size-guide-link'));
      await t.scrollUntilVisible(
        link,
        200,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await t.pumpAndSettle();
      expect(t.getSize(link).height, greaterThanOrEqualTo(40));
      await t.tap(link);
      await t.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('product-size-guide-chart')),
        findsOneWidget,
      );
      for (final cell in ['Size', 'Chest (in)', 'Length (in)', 'XL', '44']) {
        expect(find.text(cell), findsWidgets, reason: cell);
      }
      final source = find.textContaining(
        'MYOON development fixture (not a brand chart)',
      );
      await t.ensureVisible(source);
      await t.pumpAndSettle();
      expect(source, findsOneWidget);
      // The 40 dp Material 3 icon sits inside a padded 48 dp touch target.
      final close = find.ancestor(
        of: find.byTooltip('Close size guide'),
        matching: find.byType(IconButton),
      );
      expect(t.getSize(close).height, greaterThanOrEqualTo(48));
      expect(t.getSize(close).width, greaterThanOrEqualTo(48));
      expect(t.takeException(), isNull);
    });

    testWidgets('a product without options shows no selectors', (t) async {
      await pump(t, _tote);
      expect(find.byKey(const ValueKey('product-no-options')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('product-size-guide-link')),
        findsNothing,
      );
      expect(find.text('1/1'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('product-reviews-empty')),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    });

    testWidgets('sized product: XL disabled, sourced chart, real reviews', (
      t,
    ) async {
      final c = await pump(t, _kurta);
      expect(selection(c, _kurta).size, 'S');
      expect(
        find.bySemanticsLabel(RegExp(r'^Size XL, sold out')),
        findsOneWidget,
      );
      await tap(t, 'size-XL');
      expect(selection(c, _kurta).size, 'S');

      expect(
        find.textContaining('Development fixture with sizes'),
        findsOneWidget,
      );
      expect(
        find.text('[DEV FIXTURE] Written test review, newest.'),
        findsOneWidget,
      );
      expect(
        find.text('[DEV FIXTURE] Written test review, older.'),
        findsOneWidget,
      );
      expect(find.textContaining('Pending review'), findsNothing);
      expect(
        find.text(SupabaseProductRepository.reviewAuthor),
        findsNWidgets(2),
      );
      expect(find.byKey(const ValueKey('product-reviews-empty')), findsNothing);

      await tap(t, 'product-size-guide-link');
      expect(
        find.byKey(const ValueKey('product-size-guide-chart')),
        findsOneWidget,
      );
      expect(
        find.textContaining('MYOON development fixture (not a brand chart)'),
        findsOneWidget,
      );
    });
  });
}
