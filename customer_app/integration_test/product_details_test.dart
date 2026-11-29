import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';
import 'package:wearnow_customer/features/products/presentation/widgets/product_gallery.dart';
import 'package:wearnow_customer/features/search/presentation/screens/search_screen.dart';
import 'package:wearnow_customer/features/wishlist/presentation/providers/wishlist_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Pixel 8 shared product, gallery, wishlist, safe actions and back',
    (t) async {
      entry.main();
      await t.pumpAndSettle();
      Future<void> frames() async {
        await t.pump();
        await t.pump(const Duration(milliseconds: 700));
      }

      await t.tap(find.byKey(const Key('debug_explore_home_button')));
      await frames();
      final home = find.byType(HomeScreen);
      final homeState = t.state(home);
      final card = find.byType(ProductCard).first;
      await t.ensureVisible(card);
      await frames();
      final listing = t.widget<ProductCard>(card).data;
      final position = t
          .state<ScrollableState>(
            find.descendant(of: home, matching: find.byType(Scrollable)).first,
          )
          .position;
      final offset = position.pixels;
      await t.tap(card);
      await t.pumpAndSettle();
      expect(find.byType(ProductDetailsScreen), findsOneWidget);
      expect(find.text(listing.product.name), findsOneWidget);
      expect(find.text(listing.money!.formatted), findsOneWidget);
      expect(find.text('1/1'), findsOneWidget);
      await t.drag(
        find.byKey(const ValueKey('product-gallery')),
        const Offset(-250, 0),
      );
      await t.pumpAndSettle();
      expect(
        find.text('1/1'),
        findsOneWidget,
      ); // Catalog supplies one real image only.
      await t.tap(find.byKey(const ValueKey('product-gallery')));
      await t.pumpAndSettle();
      expect(find.byType(ProductImageViewer), findsOneWidget);
      await t.tap(find.byTooltip('Close image viewer'));
      await t.pumpAndSettle();
      final c = ProviderScope.containerOf(
        t.element(find.byType(ProductDetailsScreen)),
      );
      await t.tap(find.byTooltip('Add to wishlist'));
      await t.pumpAndSettle();
      expect(c.read(wishlistProvider), contains(listing.product.id));
      await t.tap(find.byKey(const ValueKey('product-add-cart')));
      await t.pumpAndSettle();
      expect(
        find.textContaining('nothing was added or purchased'),
        findsOneWidget,
      );
      expect(c.read(cartTotalQuantityProvider), 0);
      expect(c.read(authRepositoryProvider).currentUser, isNull);
      await t.tap(find.byTooltip('Back'));
      await frames();
      expect(t.state(home), same(homeState));
      expect(position.pixels, closeTo(offset, .1));
      expect(t.widget<ProductCard>(card).data.product.id, listing.product.id);
      t.widget<HomeScreen>(home).onOpenSearch!();
      await t.pumpAndSettle();
      final field = find.byType(TextField).first;
      await t.tap(field);
      await t.enterText(field, listing.product.name);
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pumpAndSettle();
      final searchState = t.state(find.byType(SearchScreen));
      final result = find.byType(ProductCard).first;
      expect(t.widget<ProductCard>(result).data.product.id, listing.product.id);
      await t.ensureVisible(result);
      await t.tap(result);
      await t.pumpAndSettle();
      expect(find.text(listing.product.name), findsOneWidget);
      expect(find.text(listing.money!.formatted), findsOneWidget);
      expect(find.byTooltip('Remove from wishlist'), findsOneWidget);
      await t.tap(find.byTooltip('Back'));
      await t.pumpAndSettle();
      expect(t.state(find.byType(SearchScreen)), same(searchState));
      expect(t.takeException(), isNull);
    },
  );
}
