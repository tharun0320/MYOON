import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/products/data/fixtures/product_variant_preview_fixtures.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';
import 'package:wearnow_customer/features/products/domain/models/product_details.dart';
import 'package:wearnow_customer/features/products/domain/repositories/product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';

/// Product Details UI corrections: live catalog products never show sample
/// content, the collapsed header is a solid titled bar, layouts hold at
/// large text.

class _FixedRepository implements ProductRepository {
  _FixedRepository(this.details);
  final ProductDetails? details;
  @override
  Future<ProductDetails?> getById(String productId) async => details;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> pump(
    WidgetTester t,
    ProductDetails details, {
    Size size = const Size(412, 915),
    double textScale = 1,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          productRepositoryProvider.overrideWithValue(
            _FixedRepository(details),
          ),
        ],
        child: MaterialApp(
          home: ProductDetailsScreen(productId: details.product.id),
        ),
      ),
    );
    // Decode bundled photos first, as the existing Product Details tests do.
    await t.runAsync(() async {
      final assets = {
        ...details.images,
        for (final c in details.effectiveColors) ...c.images,
        for (final v in details.variants) ...v.images,
      }.where((path) => path.startsWith('assets/'));
      for (final path in assets) {
        await precacheImage(
          AssetImage(path),
          t.element(find.byType(MaterialApp)),
        );
      }
    });
    await t.pumpAndSettle();
  }

  Finder scrollable() => find
      .descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(Scrollable),
      )
      .first;

  test('live catalog mode attaches no authored sample content', () async {
    const home = PreviewHomeRepository();
    final live = await const PreviewProductRepository(
      home,
      enrich: false,
    ).getById('prod-chennai-01');
    final preview = await const PreviewProductRepository(home)
        .getById('prod-chennai-01');

    expect(live!.isDemoData, isFalse);
    expect(live.description, isNull);
    expect(live.fabricCare, isNull);
    expect(live.features, isEmpty);
    expect(live.sizes, isEmpty);
    expect(live.colors, isEmpty);
    expect(live.variants, isEmpty);
    expect(live.reviews, isEmpty);
    expect(live.sampleReviews, isEmpty);
    expect(live.reviewCount, isNull);
    expect(live.images, [live.product.imageUrl]);
    // The preview keeps its clearly labelled fixtures for the debug tour.
    expect(preview!.isDemoData, isTrue);
    expect(preview.sampleReviews, isNotEmpty);
  });

  testWidgets('a live product shows only real data, honestly', (t) async {
    const home = PreviewHomeRepository();
    final live = (await t.runAsync(
      () => const PreviewProductRepository(
        home,
        enrich: false,
      ).getById('prod-chennai-05'),
    ))!;
    await pump(t, live);

    expect(find.byKey(const ValueKey('product-preview-note')), findsNothing);
    expect(find.textContaining('Sample'), findsNothing);
    expect(find.textContaining('SAMPLE'), findsNothing);
    expect(find.textContaining('preview'), findsNothing);
    expect(find.byKey(const ValueKey('product-no-options')), findsOneWidget);
    expect(find.textContaining('Sold Out'), findsNothing);
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('product-reviews-empty')),
      200,
      scrollable: scrollable(),
    );
    expect(find.text('Description & Fabric Care'), findsNothing);
    expect(find.textContaining('Helpful'), findsNothing);
    expect(find.text('View Store'), findsOneWidget);
    expect(find.text(live.product.store.name), findsOneWidget);
    // No options supplied: no size guide link and nothing auto-selected.
    expect(find.byKey(const ValueKey('product-size-guide-link')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('collapsing shows a solid bar titled with the product', (
    t,
  ) async {
    final details = ProductVariantPreviewFixtures.getById(
      'prod-preview-variants',
    )!;
    await pump(t, details);
    expect(find.byKey(const ValueKey('product-app-bar-title')), findsNothing);

    await t.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await t.pumpAndSettle();
    final title = t.widget<Text>(
      find.byKey(const ValueKey('product-app-bar-title')),
    );
    expect(title.data, details.product.name);
    expect(title.maxLines, 1);
    expect(title.overflow, TextOverflow.ellipsis);
    final bar = t.widget<SliverAppBar>(find.byType(SliverAppBar));
    expect(bar.backgroundColor, isNotNull);
    expect(bar.backgroundColor!.a, 1, reason: 'opaque, nothing shows through');
    for (final label in [
      'Back',
      'Copy product path',
      'Add to wishlist',
      'Shopping cart',
    ]) {
      expect(find.byTooltip(label), findsOneWidget, reason: label);
    }
    // Pinned and opaque: content scrolls behind a solid bar, never visibly
    // underneath the controls.
    expect(bar.pinned, isTrue);
  });

  for (final scenario in [
    (size: const Size(320, 568), scale: 1.5),
    (size: const Size(360, 780), scale: 1.3),
    (size: const Size(412, 915), scale: 1.0),
    (size: const Size(412, 915), scale: 2.0),
  ]) {
    testWidgets('no overflow at $scenario', (t) async {
      for (final id in [
        'prod-preview-variants',
        'prod-preview-empty-meta',
        'prod-preview-unknown-stock',
      ]) {
        await pump(
          t,
          ProductVariantPreviewFixtures.getById(id)!,
          size: scenario.size,
          textScale: scenario.scale,
        );
        // Every horizontal row on screen fits its width at each scroll step
        // (this caught the review header and the store card's View Store).
        final overflowing = <String>[];
        void visit(RenderObject o) {
          if (o is RenderFlex && o.hasSize && o.direction == Axis.horizontal) {
            var total = 0.0;
            o.visitChildren((c) {
              if (c is RenderBox && c.hasSize) total += c.size.width;
            });
            if (total > o.size.width + 1) overflowing.add('${o.debugCreator}');
          }
          o.visitChildren(visit);
        }

        visit(t.binding.rootElement!.renderObject!);
        for (var i = 0; i < 8; i++) {
          await t.drag(find.byType(CustomScrollView), const Offset(0, -500));
          await t.pumpAndSettle();
          visit(t.binding.rootElement!.renderObject!);
        }
        expect(overflowing, isEmpty, reason: id);
        expect(t.takeException(), isNull, reason: id);
      }
    });
  }
}
