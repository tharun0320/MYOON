import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/core/widgets/cart_button.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/cart/presentation/screens/cart_screen.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/products/data/fixtures/catalog_product_details_fixtures.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';

void main() {
  testWidgets(
    'all existing header entry points open the same Cart and preserve their source pages',
    (t) async {
      t.view.physicalSize = const Size(412, 915);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      Future<void> settle() async {
        await t.pump();
        await t.pump(const Duration(milliseconds: 650));
        await t.pump(const Duration(milliseconds: 500));
      }

      entry.main();
      await settle();
      await t.runAsync(
        () => precacheImage(
          const AssetImage(CatalogProductDetailsFixtures.redPhoto),
          t.element(find.byType(Scaffold).first),
        ),
      );
      await t.tap(find.byKey(const Key('debug_explore_home_button')));
      await settle();
      final c = ProviderScope.containerOf(t.element(find.byType(HomeScreen)));
      final router = c.read(appRouterProvider);
      for (final path in [
        '/home',
        '/categories',
        '/nearby-stores',
        '/store/store-nungam-02',
        '/product/prod-chennai-01',
      ]) {
        router.go(path);
        await settle();
        final previousStack = router.routeInformationProvider.value.uri.path;
        final before = c.read(cartControllerProvider);
        final sourceProduct = path.startsWith('/product/')
            ? t.state(find.byType(ProductDetailsScreen))
            : null;
        final Finder trigger;
        if (path == '/home') {
          trigger = find.byWidgetPredicate(
            (w) =>
                w is Semantics &&
                (w.properties.label?.startsWith('Shopping Cart,') ?? false),
          );
        } else if (path.startsWith('/product/')) {
          trigger = find.byTooltip('Shopping cart');
        } else {
          trigger = find.byType(CartButton);
        }
        await t.tap(trigger);
        await settle();
        expect(find.byType(CartScreen), findsOneWidget, reason: path);
        expect(
          GoRouterState.of(t.element(find.byType(CartScreen))).uri.path,
          '/cart',
        );
        expect(c.read(cartControllerProvider), same(before));
        await t.tap(find.byTooltip('Back'));
        await settle();
        expect(router.routeInformationProvider.value.uri.path, previousStack);
        if (sourceProduct != null) {
          expect(
            t.state(find.byType(ProductDetailsScreen)),
            same(sourceProduct),
          );
        }
        expect(t.takeException(), isNull, reason: path);
      }
    },
  );
}
