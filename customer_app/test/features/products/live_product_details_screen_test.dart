import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/products/data/repositories/supabase_product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';

/// The live repository's contract payload (captured from the disposable local
/// database) rendered by the real screen. Network photo URLs are swapped for
/// bundled assets so the test never touches the network.
Map<String, dynamic> _payload() {
  final raw = File(
    'test/features/products/fixtures/get_product_details_local_contract.json',
  ).readAsStringSync();
  return Map<String, dynamic>.from(
    jsonDecode(
      raw.replaceAll(
        RegExp(r'https://cdn\.invalid/[a-z0-9-]+\.(jpg|png)'),
        'assets/images/categories/cat_womenswear.jpg',
      ),
    ) as Map,
  );
}

void main() {
  Future<List<String>> pump(WidgetTester t) async {
    final calls = <String>[];
    final repository = SupabaseProductRepository((function, params) async {
      calls.add('$function ${params['p_product_id']}');
      return _payload();
    });
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          productRepositoryProvider.overrideWithValue(repository),
          productDetailsUsesLiveCatalogProvider.overrideWithValue(true),
          productDetailsUsesLiveBackendProvider.overrideWithValue(true),
        ],
        child: const MaterialApp(
          home: ProductDetailsScreen(productId: 'prod-pd-full'),
        ),
      ),
    );
    await t.runAsync(
      () => precacheImage(
        const AssetImage('assets/images/categories/cat_womenswear.jpg'),
        t.element(find.byType(MaterialApp)),
      ),
    );
    await t.pumpAndSettle();
    return calls;
  }

  Finder scroll() => find.byType(CustomScrollView).first;

  testWidgets('a product outside Home loads by id with real details', (
    t,
  ) async {
    final calls = await pump(t);
    expect(calls, ['get_product_details prod-pd-full']);
    expect(find.text('PD Linen Kurta'), findsWidgets);
    expect(find.byKey(const ValueKey('product-preview-note')), findsNothing);
    expect(
      find.byKey(const ValueKey('product-size-guide-link')),
      findsOneWidget,
    );

    // In-stock S / Red is selected by default. The cart is still the local
    // demo preview with no backend, so a live product is refused honestly
    // rather than saved as if reserved; Buy Now stays "Coming soon".
    final container = ProviderScope.containerOf(
      t.element(find.byType(ProductDetailsScreen)),
    );
    await t.tap(find.byKey(const ValueKey('product-add-cart')));
    for (var i = 0; i < 25; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.pumpAndSettle();
    expect(container.read(cartTotalQuantityProvider), 0);
    expect(find.textContaining('nothing was added'), findsOneWidget);
    expect(find.byKey(const ValueKey('add-to-cart-added')), findsNothing);
    expect(find.textContaining('Coming soon'), findsOneWidget);

    await t.scrollUntilVisible(
      find.text('Lovely fabric.'),
      300,
      scrollable: find
          .descendant(of: scroll(), matching: find.byType(Scrollable))
          .first,
    );
    expect(find.text('Lovely fabric.'), findsOneWidget);
    expect(find.text(SupabaseProductRepository.reviewAuthor), findsOneWidget);
    expect(find.textContaining('A breathable linen kurta.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('the size guide shows the supplied chart and its source', (
    t,
  ) async {
    await pump(t);
    await t.tap(find.byKey(const ValueKey('product-size-guide-link')));
    await t.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('product-size-guide-chart')),
      findsOneWidget,
    );
    expect(find.textContaining('PD Brand size chart'), findsOneWidget);
  });
}
