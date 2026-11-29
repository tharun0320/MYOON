import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/app/navigation/navigation_providers.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/auth/domain/auth_state.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/products/data/fixtures/catalog_product_details_fixtures.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';
import 'package:wearnow_customer/features/wishlist/presentation/providers/wishlist_provider.dart';
import 'package:wearnow_customer/features/wishlist/presentation/screens/wishlist_screen.dart';

Future<void> wishlistJourney(
  WidgetTester t, {
  Future<void> Function(String)? capture,
}) async {
  Future<void> settle() async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 650));
    await t.pump(const Duration(milliseconds: 500));
  }

  Future<void> shot(String name) async {
    expect(t.takeException(), isNull);
    if (capture != null) await capture(name);
  }

  Finder cardHeart(Finder card, bool saved) => find.descendant(
    of: card,
    matching: find.byWidgetPredicate(
      (w) =>
          w is Semantics &&
          w.properties.label ==
              (saved ? 'Remove from wishlist' : 'Add to wishlist'),
    ),
  );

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
  final homeState = t.state(find.byType(HomeScreen));
  final homeCard = find.byType(ProductCard).first;
  await t.ensureVisible(homeCard);
  await settle();
  final original = t.widget<ProductCard>(homeCard).data;
  expect(original.product.id, 'prod-chennai-01');
  expect(original.money!.unitMinor, 349900);
  expect(c.read(wishlistProvider), isEmpty);
  await t.tap(cardHeart(homeCard, false));
  await settle();
  expect(c.read(wishlistProvider), {original.product.id});
  expect(cardHeart(homeCard, true), findsOneWidget);
  await shot('01_saved_from_home');
  // The header heart is at the top of Home.
  c.read(homeScrollControllerProvider).jumpTo(0);
  await settle();
  final entryPoint = find.bySemanticsLabel('Wishlist');
  final homeOffset = c.read(homeScrollControllerProvider).offset;
  await t.tap(entryPoint);
  await settle();
  expect(find.byType(WishlistScreen), findsOneWidget);
  final saved = find.byKey(ValueKey('wishlist-product-${original.product.id}'));
  expect(t.widget<ProductCard>(saved).data.product, same(original.product));
  expect(
    t.widget<ProductCard>(saved).data.money!.unitMinor,
    original.money!.unitMinor,
  );
  expect(find.text('1 saved product'), findsOneWidget);
  await shot('02_wishlist_saved_product');
  final wishlistState = t.state(find.byType(WishlistScreen));
  await t.tap(saved);
  await settle();
  expect(
    t.widget<ProductDetailsScreen>(find.byType(ProductDetailsScreen)).productId,
    original.product.id,
  );
  expect(find.byTooltip('Remove from wishlist'), findsOneWidget);
  await shot('03_saved_product_details');
  await t.tap(find.byTooltip('Back'));
  await settle();
  expect(t.state(find.byType(WishlistScreen)), same(wishlistState));
  await t.tap(cardHeart(saved, true));
  await settle();
  expect(c.read(wishlistProvider), isEmpty);
  expect(find.text('Nothing saved yet'), findsOneWidget);
  expect(find.text('0 saved products'), findsOneWidget);
  await shot('04_wishlist_empty_after_removal');
  await t.tap(find.byTooltip('Back'));
  await settle();
  expect(t.state(find.byType(HomeScreen)), same(homeState));
  expect(c.read(homeScrollControllerProvider).offset, closeTo(homeOffset, .1));
  await t.ensureVisible(homeCard);
  await settle();
  expect(cardHeart(homeCard, false), findsOneWidget);

  // Save several real catalog cards via their hearts, without seeding a second list.
  final allCards = find.byType(ProductCard);
  final count = allCards.evaluate().length;
  for (var index = 0; index < count; index++) {
    final card = allCards.at(index);
    await t.ensureVisible(card);
    await settle();
    await t.tap(cardHeart(card, false));
    await settle();
  }
  expect(c.read(wishlistProvider).length, count);
  await t.ensureVisible(entryPoint);
  await settle();
  await t.tap(entryPoint);
  await settle();
  await shot('05_wishlist_multiple_products');
  final scroll = find
      .descendant(
        of: find.byType(WishlistScreen),
        matching: find.byType(Scrollable),
      )
      .first;
  await t.drag(scroll, const Offset(0, -350));
  await settle();
  final position = t.state<ScrollableState>(scroll).position;
  final offset = position.pixels;
  expect(offset, greaterThan(0));
  final visible = find.byType(ProductCard).hitTestable().first;
  final selected = t.widget<ProductCard>(visible).data.product.id;
  await t.tap(visible);
  await settle();
  expect(
    t.widget<ProductDetailsScreen>(find.byType(ProductDetailsScreen)).productId,
    selected,
  );
  await t.tap(find.byTooltip('Back'));
  await settle();
  expect(position.pixels, closeTo(offset, .1));
  await shot('06_wishlist_scroll_restored');
  expect(c.read(authControllerProvider), isNot(isA<AuthAuthenticated>()));
  expect(c.read(cartTotalQuantityProvider), 0);
}
