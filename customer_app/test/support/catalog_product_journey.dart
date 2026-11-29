import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/products/data/fixtures/catalog_product_details_fixtures.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_selection_controller.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';
import 'package:wearnow_customer/features/products/presentation/widgets/product_gallery.dart';
import 'package:wearnow_customer/features/search/presentation/screens/search_screen.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_controller.dart';

/// Same normal Login → Home → card → Search journey on host and Android.
/// No direct routes, fixture overrides or synthetic product IDs.
Future<void> catalogProductJourney(
  WidgetTester t, {
  Future<void> Function(String)? capture,
}) async {
  Future<void> settle() async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    // Home has a repeating carousel and remote illustrative media can keep
    // scheduling loading frames on Android. Wait for route motion, not every
    // unrelated network animation. Explicit assertions below gate each step.
    await t.pump(const Duration(milliseconds: 500));
  }

  Future<void> shot(String name) async {
    expect(t.takeException(), isNull);
    if (capture != null) await capture(name);
  }

  Finder scroll() => find.byType(CustomScrollView).first;
  Future<void> reveal(Finder target) async {
    if (target.hitTestable().evaluate().isEmpty) {
      await t.scrollUntilVisible(
        target,
        120,
        scrollable: find
            .descendant(of: scroll(), matching: find.byType(Scrollable))
            .first,
      );
      await settle();
    }
  }

  Future<void> top([double offset = 0]) async {
    t
        .state<ScrollableState>(
          find
              .descendant(of: scroll(), matching: find.byType(Scrollable))
              .first,
        )
        .position
        .jumpTo(offset);
    await settle();
  }

  Future<void> choose(String key) async {
    final f = find.byKey(ValueKey(key));
    await reveal(f);
    await t.tap(f);
    await settle();
  }

  Future<void> searchProduct(String query, String id) async {
    final field = find.byType(TextField).first;
    await t.tap(field);
    await settle();
    await t.enterText(field, query);
    await settle();
    expect(t.widget<TextField>(field).controller!.text, query);
    await t.testTextInput.receiveAction(TextInputAction.search);
    await settle();
    for (var attempt = 0; attempt < 10; attempt++) {
      final results = find.byType(ProductCard);
      if (results.evaluate().isNotEmpty &&
          t.widget<ProductCard>(results.first).data.product.id == id) {
        break;
      }
      await settle();
    }
    final card = find.byType(ProductCard).first;
    expect(t.widget<ProductCard>(card).data.product.id, id);
    await t.ensureVisible(card);
    await settle();
    await t.tap(card);
    await settle();
    expect(
      t
          .widget<ProductDetailsScreen>(find.byType(ProductDetailsScreen))
          .productId,
      id,
    );
  }

  entry.main();
  await settle();
  // Decode real local media before the host test disables network fetches.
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
  await t.tap(find.byKey(const Key('debug_explore_home_button')));
  await settle();
  final home = find.byType(HomeScreen);
  final card = find.byType(ProductCard).first;
  await t.ensureVisible(card);
  await settle();
  expect(t.widget<ProductCard>(card).data.product.id, 'prod-chennai-01');
  expect(
    t.widget<ProductCard>(card).data.product.imageUrl,
    CatalogProductDetailsFixtures.redPhoto,
  );
  await t.tap(card);
  await settle();
  final container = ProviderScope.containerOf(
    t.element(find.byType(ProductDetailsScreen)),
  );
  final provider = productSelectionProvider('prod-chennai-01');
  // Opened with a valid choice already made: S, then Red (in stock in S),
  // keeping the listing photo, which is the red kurta.
  expect(container.read(provider).size, 'S');
  expect(container.read(provider).color, 'Red');
  expect(t.widget<ProductGallery>(find.byType(ProductGallery)).images, [
    CatalogProductDetailsFixtures.redPhoto,
  ]);
  await choose('size-M');
  expect(container.read(provider).color, 'Red');
  expect(container.read(provider).size, 'M');
  await top(240);
  await shot('01_normal_catalog_options');
  await top();
  await shot('02_red_matching_photo');

  // Color-first: L is sold out in Red, so it is disabled; tapping it keeps
  // Red, M and the red photo.
  expect(t.widget<InkWell>(find.byKey(const ValueKey('size-L'))).onTap, isNull);
  await choose('size-L');
  expect(container.read(provider).size, 'M');
  expect(container.read(provider).color, 'Red');
  expect(t.widget<ProductGallery>(find.byType(ProductGallery)).images, [
    CatalogProductDetailsFixtures.redPhoto,
  ]);
  await top(240);
  await shot('04_red_sold_out_L');
  // Aqua Blue keeps M (it has M) and shows its own photo and price.
  await choose('color-Aqua Blue');
  expect(container.read(provider).color, 'Aqua Blue');
  expect(container.read(provider).size, 'M');
  expect(t.widget<ProductGallery>(find.byType(ProductGallery)).images, [
    CatalogProductDetailsFixtures.bluePhoto,
  ]);
  expect(find.text('1/1'), findsOneWidget);
  await top();
  await shot('03_aqua_blue_matching_photo');
  // In Aqua Blue, S is the sold-out size and L can be chosen.
  expect(t.widget<InkWell>(find.byKey(const ValueKey('size-S'))).onTap, isNull);
  await choose('size-L');
  expect(container.read(provider).color, 'Aqua Blue');
  expect(container.read(provider).size, 'L');
  await choose('size-M');
  expect(find.text('₹3,599'), findsOneWidget);
  await top(240);
  await shot('05_blue_size_availability');
  final badge = t.getRect(find.byKey(const ValueKey('product-discount-badge')));
  final price = t.getRect(find.byKey(const ValueKey('product-price')));
  expect(badge.left, greaterThan(price.right));
  final width = t.view.physicalSize.width / t.view.devicePixelRatio;
  expect(badge.right, closeTo(width - 16, 1));
  // A distinct summary framing also supplies fresh rendered pixels to the
  // Android ImageView capture bridge (two identical captures can stall it).
  await top(210);
  await shot('09_offer_badge_right');
  // No checkout yet: Buy Now is shown as unavailable rather than tappable.
  expect(
    t
        .widget<FilledButton>(find.byKey(const ValueKey('product-buy-now')))
        .onPressed,
    isNull,
  );
  expect(container.read(cartTotalQuantityProvider), 0);
  expect(container.read(authRepositoryProvider).currentUser, isNull);

  final more = find.text('Read More');
  await reveal(more);
  await t.tap(more);
  await settle();
  await Scrollable.ensureVisible(
    t.element(find.text('Description & Fabric Care')),
    alignment: .08,
  );
  await settle();
  expect(find.text('Read Less'), findsOneWidget);
  await shot('07_expanded_description');
  final samples = find.byKey(const ValueKey('product-sample-reviews-note'));
  await reveal(samples);
  await Scrollable.ensureVisible(t.element(samples), alignment: .10);
  await settle();
  expect(find.text('Sample reviewer A'), findsOneWidget);
  expect(find.text('Verified Purchase'), findsNothing);
  final helpful = find.widgetWithText(TextButton, 'Helpful').first;
  await reveal(helpful);
  expect(find.byIcon(Icons.thumb_up_outlined), findsWidgets);
  await t.tap(helpful);
  await settle();
  expect(find.byIcon(Icons.thumb_up), findsOneWidget);
  await shot('08_preview_helpful_selected');
  await t.tap(helpful);
  await settle();
  expect(find.byIcon(Icons.thumb_up), findsNothing);
  final tag = find.widgetWithText(ActionChip, 'Festive Wear');
  await reveal(tag);
  await shot('10_product_tags');
  await t.tap(tag);
  await settle();
  expect(find.byType(SearchScreen), findsOneWidget);
  expect(find.text('Festive Wear'), findsOneWidget);
  expect(find.byType(ProductCard), findsWidgets);
  await shot('11_tag_search');
  await t.tap(find.bySemanticsLabel('Go back'));
  await settle();
  expect(
    t.widget<ProductDetailsScreen>(find.byType(ProductDetailsScreen)).productId,
    'prod-chennai-01',
  );
  expect(container.read(provider).size, 'M');
  await t.tap(find.byTooltip('Back'));
  await settle();
  t.widget<HomeScreen>(home).onOpenSearch!();
  await settle();
  await searchProduct('Zari Border Tissue Banarasi Dupatta', 'prod-chennai-03');
  await choose('color-Ivory');
  expect(find.text('Size'), findsNothing);
  expect(find.byKey(const ValueKey('size-S')), findsNothing);
  await top(200);
  expect(find.byKey(const ValueKey('product-preview-note')), findsOneWidget);
  await shot('06_dupatta_no_size');
  await t.tap(find.byKey(const ValueKey('product-add-cart')));
  await settle();
  expect(find.textContaining('Stock is unknown'), findsOneWidget);
  await t.tap(find.byTooltip('Back'));
  await settle();
  expect(find.byType(SearchScreen), findsOneWidget);
  await searchProduct('Pure Raw Silk Kanjivaram Kurta', 'prod-chennai-01');
  await choose('color-Red');
  await choose('size-M');
  expect(container.read(provider).size, 'M');
  expect(container.read(provider).color, 'Red');
  await reveal(tag);
  await t.tap(tag);
  await settle();
  final tagSearch = ProviderScope.containerOf(
    t.element(find.byType(SearchScreen)),
  );
  expect(tagSearch.read(searchControllerProvider).queryText, 'Festive Wear');
  expect(
    container.read(searchControllerProvider).queryText,
    'Pure Raw Silk Kanjivaram Kurta',
  );
  await t.tap(find.bySemanticsLabel('Go back'));
  await settle();
  await top(240);
  expect(find.text('₹3,499'), findsOneWidget);
  expect(container.read(authRepositoryProvider).currentUser, isNull);
  expect(container.read(cartTotalQuantityProvider), 0);
  expect(t.takeException(), isNull);
}
