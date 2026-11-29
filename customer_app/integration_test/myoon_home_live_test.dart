import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wearnow_customer/core/config/supabase_config.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/home/data/models/home_data.dart';
import 'package:wearnow_customer/features/home/data/repositories/home_repository.dart';
import 'package:wearnow_customer/features/home/data/repositories/supabase_home_repository.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';

/// Live Home against the development project's public `get_home` RPC with
/// the publishable key and no session (public catalog only). Run with the
/// private dev config plus --dart-define=MYOON_HOME_BACKEND=true.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('live dev backend feeds the real Home screen', (tester) async {
    const config = SupabaseDevelopmentConfig.environment();
    config.validate();
    expect(HomeBackendConfig.enabled, isTrue);
    await Supabase.initialize(
      url: config.url,
      publishableKey: config.publishableKey,
      debug: false,
    );
    final repository = SupabaseHomeRepository.client(Supabase.instance.client);

    late final HomeData near, all, women;
    await tester.runAsync(() async {
      near = await repository.getHomeData(lat: 13.0418, lng: 80.2341);
      all = await repository.getHomeData();
      women = await repository.getHomeData(fashionGroup: 'womenswear');
    });
    debugPrint(
      'MYOON_LIVE banners=${near.banners.length} '
      'categories=${near.categories.length} '
      'stores=${near.nearbyStores.length} '
      'products=${near.featuredProducts.length} '
      'nearest=${near.nearbyStores.first.id} '
      '${near.nearbyStores.first.distanceKm} km',
    );
    expect(near.banners, isNotEmpty);
    expect(near.categories.first.id, 'cat-all');
    expect(near.nearbyStores.first.id, 'store-tnagar-01');
    expect(near.nearbyStores.first.distanceKm, lessThan(.05));
    expect(all.nearbyStores.every((s) => s.distanceKm == null), isTrue);
    expect(
      women.nearbyStores.every((s) => s.fashionGroups.contains('womenswear')),
      isTrue,
    );
    // No reviews exist yet: no rating is shown or invented.
    expect(near.nearbyStores.every((s) => s.ratingSummary == null), isTrue);
    expect(
      near.featuredProducts.firstWhere((p) => p.id == 'prod-chennai-01').price,
      3499,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [homeRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(theme: AppTheme.light, home: const HomeScreen()),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      await tester.pump(const Duration(milliseconds: 200));
    }
    final card = find.byType(StoreCard).first;
    await tester.ensureVisible(card);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('No reviews yet'), findsWidgets);
    expect(tester.takeException(), isNull);
    await binding.convertFlutterSurfaceToImage();
    Future<void> shot(String name) async {
      await tester.pump(const Duration(milliseconds: 300));
      final frames = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => binding.scheduleFrame(),
      );
      try {
        await binding.takeScreenshot(name).timeout(const Duration(seconds: 30));
      } finally {
        frames.cancel();
      }
      expect(tester.takeException(), isNull, reason: name);
    }

    await shot('01_live_home_stores');
    final product = find.byType(ProductCard).first;
    await tester.ensureVisible(product);
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.descendant(of: product, matching: find.text('No reviews yet')),
      findsOneWidget,
    );
    expect(find.text('Rating unavailable'), findsNothing);
    await shot('02_live_home_products');
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.ensureVisible(product);
    await shot('03_live_products_text_1_5x');
    await tester.ensureVisible(card);
    await shot('04_live_stores_text_1_5x');
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, 3000),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await shot('05_live_header_text_1_5x');
  });
}
