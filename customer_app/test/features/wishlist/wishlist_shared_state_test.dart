import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/home/presentation/providers/home_controller.dart';
import 'package:wearnow_customer/features/products/data/fixtures/catalog_product_details_fixtures.dart';
import 'package:wearnow_customer/features/wishlist/presentation/providers/wishlist_provider.dart';

void main() {
  testWidgets(
    'Home, Search, Nearby Products, Store Details, Product Details and Wishlist share one heart state',
    (t) async {
      t.view.physicalSize = const Size(412, 915);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final c = ProviderContainer();
      var disposed = false;
      addTearDown(() {
        if (!disposed) c.dispose();
      });
      await t.pumpWidget(
        UncontrolledProviderScope(container: c, child: const CustomerApp()),
      );
      Future<void> settle() async {
        await t.pump();
        await t.pump(const Duration(milliseconds: 600));
        await t.pump(const Duration(milliseconds: 500));
      }

      await settle();
      await t.runAsync(
        () => precacheImage(
          const AssetImage(CatalogProductDetailsFixtures.redPhoto),
          t.element(find.byType(Scaffold).first),
        ),
      );
      await t.tap(find.byKey(const Key('debug_explore_home_button')));
      await settle();
      final router = c.read(appRouterProvider);
      const id = 'prod-chennai-01';
      Finder card() => find.byWidgetPredicate(
        (w) => w is ProductCard && w.data.product.id == id,
      );
      Finder heart(bool saved) => find.descendant(
        of: card(),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.label ==
                  (saved ? 'Remove from wishlist' : 'Add to wishlist'),
        ),
      );
      await t.ensureVisible(card());
      await settle();
      await t.tap(heart(false));
      await settle();
      expect(c.read(wishlistProvider), {id});
      for (final path in [
        '/search?q=kurta',
        '/nearby-products',
        '/store/store-nungam-02',
      ]) {
        router.push(path);
        await settle();
        await t.ensureVisible(card());
        await settle();
        expect(heart(true), findsOneWidget, reason: path);
        await t.tap(heart(true));
        await settle();
        expect(c.read(wishlistProvider), isEmpty, reason: path);
        await t.tap(heart(false));
        await settle();
        expect(c.read(wishlistProvider), {id}, reason: path);
        router.pop();
        await settle();
        expect(
          heart(true),
          findsOneWidget,
          reason: 'Home receives $path changes',
        );
      }
      router.push('/wishlist');
      await settle();
      expect(find.text('1 saved product'), findsOneWidget);
      await t.tap(card());
      await settle();
      await t.tap(find.byTooltip('Remove from wishlist'));
      await settle();
      expect(c.read(wishlistProvider), isEmpty);
      router.pop();
      await settle();
      expect(find.text('Nothing saved yet'), findsOneWidget);
      router.pop();
      await settle();
      expect(heart(false), findsOneWidget);
      c.read(homeControllerProvider.notifier).refresh();
      await settle();
      expect(
        c.read(wishlistProvider),
        isEmpty,
        reason: 'Home refresh never restores removed saves',
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      c.dispose();
      disposed = true;
    },
  );
}
