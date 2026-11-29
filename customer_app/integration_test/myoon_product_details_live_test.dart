import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wearnow_customer/core/config/supabase_config.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/products/data/repositories/supabase_product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';

/// Live Product Details against the development project's public
/// `get_product_details` RPC (migration 20261106175528) with the publishable
/// key and no session. Run on the emulator with the private dev config plus
/// --dart-define=MYOON_PRODUCT_BACKEND=true.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('live dev backend feeds the real Product Details screen', (
    tester,
  ) async {
    const config = SupabaseDevelopmentConfig.environment();
    config.validate();
    expect(ProductBackendConfig.enabled, isTrue);
    await Supabase.initialize(
      url: config.url,
      publishableKey: config.publishableKey,
      debug: false,
    );
    final repository = SupabaseProductRepository.client(
      Supabase.instance.client,
    );

    const ids = [
      'prod-chennai-01',
      'prod-chennai-02',
      'prod-chennai-03',
      'prod-chennai-04',
      'prod-chennai-05',
      'prod-chennai-06',
    ];
    await tester.runAsync(() async {
      for (final id in ids) {
        final d = await repository.getById(id);
        expect(d, isNotNull, reason: id);
        debugPrint(
          'MYOON_PRODUCT_LIVE $id store=${d!.store?.id} '
          'paise=${d.listing.money?.unitMinor} '
          'availability=${d.listing.availability.name} '
          'variants=${d.variants.length} images=${d.images.length} '
          'reviews=${d.reviews.length} sizeGuide=${d.sizeGuide != null}',
        );
        expect(d.product.id, id);
        expect(d.store?.id, d.product.store.id);
        expect(d.listing.money?.currency, 'INR');
        // Nothing has been authored on the hosted catalog yet: no invented
        // options, reviews or charts.
        expect(d.sampleReviews, isEmpty);
        expect(d.reviews.every((r) => r.comment.isNotEmpty), isTrue);
      }
      expect(await repository.getById('prod-does-not-exist'), isNull);
      expect(await repository.getById('Bad Id'), isNull);
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [productRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const ProductDetailsScreen(productId: 'prod-chennai-03'),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byKey(const ValueKey('product-preview-note')), findsNothing);
    expect(find.text('Nalli Silks & Contemporary'), findsWidgets);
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

    await shot('01_live_product_top');
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -700),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await shot('02_live_product_details_reviews');
  });
}
