import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wearnow_customer/core/config/supabase_config.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/features/home/data/repositories/supabase_home_repository.dart';
import 'package:wearnow_customer/features/nearby_products/presentation/nearby_products_screen.dart';
import 'package:wearnow_customer/features/nearby_stores/presentation/nearby_stores_screen.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';
import 'package:wearnow_customer/features/search/data/repositories/supabase_search_repository.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_providers.dart';
import 'package:wearnow_customer/features/stores/presentation/screens/store_details_screen.dart';
import 'package:wearnow_customer/features/stores/presentation/widgets/store_information.dart';

/// Stage 1 release hardening on the Pixel 8 emulator. Run in **profile** mode
/// (`kDebugMode == false`, the same non-debug branches as release; release
/// itself has no VM service for a driver) with the private dev config and
/// --dart-define=MYOON_SEARCH_BACKEND=true (+ MYOON_PRODUCT_BACKEND=true).
///
/// Part A reads the development catalog's public `search_stores` /
/// `search_catalog` RPCs with the publishable key and no session (read-only).
/// Part B forces "no live catalog" to prove the release fallback renders a
/// controlled unavailable state instead of throwing.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle(WidgetTester t, [int seconds = 12]) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    // Network-backed: pump real time until idle (no infinite animations here).
    while (DateTime.now().isBefore(end)) {
      await t.pump(const Duration(milliseconds: 200));
      if (!t.binding.hasScheduledFrame &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty) {
        break;
      }
    }
    await t.pump(const Duration(milliseconds: 400));
  }

  var converted = false;
  Future<void> capture(WidgetTester t, String name) async {
    if (!converted) {
      await binding.convertFlutterSurfaceToImage();
      converted = true;
      await t.pump(const Duration(milliseconds: 300));
    }
    final frames = Timer.periodic(const Duration(milliseconds: 100), (_) {
      binding.scheduleFrame();
    });
    try {
      await binding.takeScreenshot(name).timeout(const Duration(seconds: 30));
    } finally {
      frames.cancel();
    }
  }

  testWidgets('Store Details, Nearby Stores and Nearby Products, non-debug', (
    t,
  ) async {
    expect(kDebugMode, isFalse, reason: 'run with --profile');
    expect(SearchBackendConfig.enabled, isTrue);
    const config = SupabaseDevelopmentConfig.environment();
    config.validate();
    await Supabase.initialize(
      url: config.url,
      publishableKey: config.publishableKey,
      debug: false,
    );

    // Pick a store that is NOT in Home's carousel when one exists.
    final search = SupabaseSearchRepository.client(Supabase.instance.client);
    late final List<String> allIds;
    late final Set<String> carousel;
    await t.runAsync(() async {
      final page = await search.searchStores(limit: 50);
      allIds = [for (final s in page.stores) s.id];
      final home = await SupabaseHomeRepository.client(Supabase.instance.client)
          .getHomeData();
      carousel = {for (final s in home.nearbyStores) s.id};
    });
    expect(allIds, isNotEmpty);
    final offCarousel = allIds.where((id) => !carousel.contains(id));
    final storeId = offCarousel.isNotEmpty ? offCarousel.last : allIds.last;
    debugPrint(
      'MYOON_STAGE1 stores=${allIds.length} carousel=${carousel.length} '
      'offCarousel=${offCarousel.length} chosen=$storeId',
    );

    List<RouteBase> routes() => [
      GoRoute(
        path: '/nearby-stores',
        builder: (c, s) => NearbyStoresScreen(
          onOpenStore: (id) => c.push('/store/${Uri.encodeComponent(id)}'),
        ),
      ),
      GoRoute(
        path: '/nearby-products',
        builder: (c, s) => NearbyProductsScreen(
          onOpenProduct: (id) => c.push('/product/${Uri.encodeComponent(id)}'),
        ),
      ),
      GoRoute(
        path: '/store/:id',
        builder: (c, s) => StoreDetailsScreen(storeId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/product/:id',
        builder: (c, s) =>
            ProductDetailsScreen(productId: s.pathParameters['id']!),
      ),
      GoRoute(path: '/home', builder: (c, s) => const SizedBox()),
      GoRoute(path: '/cart', builder: (c, s) => const SizedBox()),
    ];
    final router = GoRouter(
      initialLocation: '/nearby-stores',
      routes: routes(),
    );

    // ---- Part A: live development catalog, real (non-debug) providers.
    await t.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          theme: AppTheme.development,
          routerConfig: router,
        ),
      ),
    );
    await settle(t);
    expect(find.byType(StoreCard), findsWidgets);
    expect(find.text('Preview catalog'), findsNothing);
    expect(t.takeException(), isNull);
    await capture(t, '01_nearby_stores_live');

    await t.tap(find.byType(StoreCard).first);
    await settle(t);
    expect(find.byType(StoreInformation), findsOneWidget);
    expect(t.takeException(), isNull);
    await capture(t, '02_store_details_from_nearby');

    router.go('/store/${Uri.encodeComponent(storeId)}');
    await settle(t, 20);
    expect(find.byType(StoreInformation), findsOneWidget);
    expect(t.takeException(), isNull);
    await capture(t, '03_store_details_by_id');
    final cards = find.byType(ProductCard);
    debugPrint('MYOON_STAGE1 storeProducts=${cards.evaluate().length}');
    if (cards.evaluate().isNotEmpty) {
      await t.ensureVisible(cards.first);
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(cards.first);
      await settle(t);
      expect(find.byType(ProductDetailsScreen), findsOneWidget);
      expect(t.takeException(), isNull);
      await capture(t, '04_product_details_from_store');
    }

    router.go('/store/stage1-deleted-store-id');
    await settle(t, 20);
    expect(find.text('Store not found'), findsOneWidget);
    expect(
      find.text('This store is unavailable or no longer listed.'),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
    await capture(t, '05_store_details_invalid_id');

    router.go('/nearby-products');
    await settle(t);
    expect(find.textContaining('sample distances'), findsNothing);
    expect(t.takeException(), isNull);
    debugPrint(
      'MYOON_STAGE1 nearbyProducts=${find.byType(ProductCard).evaluate().length}',
    );
    await capture(t, '06_nearby_products_live');

    // ---- Part B: no live catalog in a non-debug build -> controlled state.
    final fallback = GoRouter(
      initialLocation: '/nearby-stores',
      routes: routes(),
    );
    await t.pumpWidget(
      ProviderScope(
        key: const ValueKey('no-live-catalog'),
        overrides: [searchUsesLiveBackendProvider.overrideWithValue(false)],
        child: MaterialApp.router(
          theme: AppTheme.development,
          routerConfig: fallback,
        ),
      ),
    );
    await settle(t);
    expect(find.byType(StoreCard), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Preview catalog'), findsNothing);
    expect(t.takeException(), isNull);
    await capture(t, '07_nearby_stores_unavailable');

    fallback.go('/store/${Uri.encodeComponent(storeId)}');
    await settle(t);
    expect(find.text('Unable to load this store.'), findsOneWidget);
    expect(t.takeException(), isNull);
    await capture(t, '08_store_details_unavailable');

    fallback.go('/nearby-products');
    await settle(t);
    expect(find.byType(ProductCard), findsNothing);
    expect(t.takeException(), isNull);
    await capture(t, '09_nearby_products_unavailable');
    router.dispose();
    fallback.dispose();
  });
}
