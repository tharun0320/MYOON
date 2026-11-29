import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/app/navigation/navigation_access.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/home/data/fixtures/home_preview_fixtures.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/products/data/fixtures/catalog_product_details_fixtures.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';
import 'package:wearnow_customer/features/products/domain/models/product_details.dart';
import 'package:wearnow_customer/features/products/domain/repositories/product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';
import 'package:wearnow_customer/features/wishlist/presentation/providers/wishlist_provider.dart';
import 'package:wearnow_customer/features/wishlist/presentation/screens/wishlist_screen.dart';

class ControlledProducts implements ProductRepository {
  final pending = <String, Completer<ProductDetails?>>{};
  final calls = <String, int>{};
  @override
  Future<ProductDetails?> getById(String id) {
    calls.update(id, (count) => count + 1, ifAbsent: () => 1);
    return (pending[id] ??= Completer<ProductDetails?>()).future;
  }
}

void main() {
  const ids = ['prod-chennai-01', 'prod-chennai-02', 'prod-chennai-03'];
  final repository = PreviewProductRepository(const PreviewHomeRepository());

  Future<void> mount(
    WidgetTester t,
    ProviderContainer container, {
    double scale = 1,
  }) async {
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.development,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const WishlistScreen(),
        ),
      ),
    );
    await t.runAsync(
      () => precacheImage(
        const AssetImage(CatalogProductDetailsFixtures.redPhoto),
        t.element(find.byType(Scaffold)),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
  }

  test('save/remove uses one immutable ID set, suppresses duplicates and stale seeds', () async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final notifier = c.read(wishlistProvider.notifier);
    expect(c.read(wishlistProvider), isEmpty);
    notifier.initialize([ids.first, ids.first, '']);
    expect(c.read(wishlistProvider), {ids.first});
    expect(() => c.read(wishlistProvider).add('bad'), throwsUnsupportedError);
    await notifier.toggleWishlist(
      ids.first,
      onError: (_) => fail('No backend called'),
    );
    notifier.initialize([ids.first]);
    expect(c.read(wishlistProvider), isEmpty);
    await notifier.toggleWishlist(
      ids.last,
      onError: (_) => fail('No backend called'),
    );
    notifier.initialize([ids[1], ids[1]]);
    expect(c.read(wishlistProvider), {ids.last, ids[1]});
    await notifier.toggleWishlist(' ', onError: (_) => fail('Invalid ID'));
    notifier.remove(ids.last);
    expect(c.read(wishlistProvider), {ids[1]});
    final otherSession = ProviderContainer();
    addTearDown(otherSession.dispose);
    expect(
      otherSession.read(wishlistProvider),
      isEmpty,
      reason: 'No account or disk synchronization is claimed',
    );
  });

  test('wishlist route remains debug-only', () {
    expect(
      navigationPreviewRedirect('/wishlist', isDebugBuild: false),
      '/login',
    );
    expect(navigationPreviewRedirect('/wishlist', isDebugBuild: true), isNull);
  });

  testWidgets(
    'empty state explains session-only saves without fabricated content',
    (t) async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      await mount(t, c);
      expect(find.byKey(const Key('wishlist-empty')), findsOneWidget);
      expect(find.text('0 saved products'), findsOneWidget);
      expect(
        find.text('Saved for this app session only. No account sync.'),
        findsOneWidget,
      );
      expect(find.byType(ProductCard), findsNothing);
    },
  );

  testWidgets(
    'multiple saved cards retain canonical IDs, Money, records and two-column geometry',
    (t) async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      c.read(wishlistProvider.notifier).initialize(ids);
      await mount(t, c);
      expect(find.text('3 saved products'), findsOneWidget);
      for (final id in ids) {
        final f = find.byKey(ValueKey('wishlist-product-$id'));
        await t.ensureVisible(f);
        await t.pump();
        final card = t.widget<ProductCard>(f);
        final original = HomePreviewFixtures.products.firstWhere(
          (p) => p.id == id,
        );
        expect(card.data.product, same(original));
        expect(
          card.data.money!.unitMinor,
          ProductCardData.fromCatalog(original).money!.unitMinor,
        );
        expect(card.data.money!.currency, 'INR');
      }
      final first = find.byKey(ValueKey('wishlist-product-${ids.first}'));
      final second = find.byKey(ValueKey('wishlist-product-${ids[1]}'));
      expect(t.getTopLeft(first).dy, t.getTopLeft(second).dy);
      expect(t.getTopLeft(second).dx, greaterThan(t.getTopLeft(first).dx));
      c.read(wishlistProvider.notifier).remove(ids[1]);
      await t.pump();
      expect(find.byKey(ValueKey('wishlist-product-${ids[1]}')), findsNothing);
      expect(find.text('2 saved products'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'loading, partial failure, retry and deleted products preserve saved IDs safely',
    (t) async {
      final source = ControlledProducts();
      final c = ProviderContainer(
        overrides: [productRepositoryProvider.overrideWithValue(source)],
      );
      addTearDown(c.dispose);
      c.read(wishlistProvider.notifier).initialize(ids);
      await mount(t, c);
      expect(find.text('Loading saved product…'), findsNWidgets(3));
      source.pending[ids.first]!.complete(
        await t.runAsync<ProductDetails?>(() => repository.getById(ids.first)),
      );
      source.pending[ids[1]]!.completeError(StateError('offline test'));
      source.pending[ids.last]!.complete(null);
      await t.pump();
      expect(find.byType(ProductCard), findsOneWidget);
      expect(find.text('Couldn’t load a saved product'), findsOneWidget);
      expect(find.text('Saved product no longer available'), findsOneWidget);
      final retry = Completer<ProductDetails?>();
      source.pending[ids[1]] = retry;
      await t.ensureVisible(find.text('Retry'));
      await t.tap(find.text('Retry'));
      await t.pump();
      retry.complete(
        await t.runAsync<ProductDetails?>(() => repository.getById(ids[1])),
      );
      await t.pump();
      expect(source.calls, {ids.first: 1, ids[1]: 2, ids.last: 1});
      expect(c.read(wishlistProvider), ids.toSet());
      final remove = find.text('Remove saved item');
      await t.ensureVisible(remove);
      await t.tap(remove);
      await t.pump();
      expect(c.read(wishlistProvider), {ids.first, ids[1]});
      expect(
        source.calls[ids.first],
        1,
        reason: 'Removing another ID does not refetch a loaded card',
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'mismatched product response never displays a different product or price',
    (t) async {
      final source = ControlledProducts();
      final c = ProviderContainer(
        overrides: [productRepositoryProvider.overrideWithValue(source)],
      );
      addTearDown(c.dispose);
      c.read(wishlistProvider.notifier).initialize([ids.first]);
      await mount(t, c);
      source.pending[ids.first]!.complete(
        await t.runAsync<ProductDetails?>(() => repository.getById(ids[1])),
      );
      await t.pump();
      expect(find.byType(ProductCard), findsNothing);
      expect(find.text('Saved product no longer available'), findsOneWidget);
    },
  );

  for (final size in [
    const Size(320, 480),
    const Size(412, 915),
    const Size(800, 600),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'responsive Wishlist at $size and $scale text without overflow',
        (t) async {
          t.view.physicalSize = size;
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.resetPhysicalSize);
          addTearDown(t.view.resetDevicePixelRatio);
          final c = ProviderContainer();
          addTearDown(c.dispose);
          await mount(t, c, scale: scale);
          await t.drag(find.byType(CustomScrollView), const Offset(0, -400));
          await t.pump();
          expect(t.takeException(), isNull);
          c.read(wishlistProvider.notifier).initialize(ids);
          await t.pump();
          await t.pump(const Duration(milliseconds: 300));
          await t.drag(find.byType(CustomScrollView), const Offset(0, -400));
          await t.pump();
          expect(find.byType(ProductCard), findsWidgets);
          expect(t.takeException(), isNull);
        },
      );
    }
  }
}
