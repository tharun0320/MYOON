import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/products/data/fixtures/catalog_product_details_fixtures.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_selection_controller.dart';
import 'package:wearnow_customer/features/search/data/repositories/preview_search_repository.dart';

void main() {
  const home = PreviewHomeRepository();
  const repo = PreviewProductRepository(home);
  test(
    'complete demo requires its explicit flag and never enriches live IDs',
    () async {
      const live = PreviewProductRepository(home, enrich: false);
      final details = await live.getById(
        CatalogProductDetailsFixtures.completePreviewId,
      );
      if (CatalogProductDetailsFixtures.completePreviewEnabled) {
        expect(details!.sizeGuide!.hasChart, isTrue);
        expect(details.sampleReviews, hasLength(2));
        expect(details.product.styleTags, contains('Silk'));
        expect(details.reviews, isEmpty);
      } else {
        expect(details, isNull);
      }
      final regular = (await live.getById('prod-chennai-01'))!;
      expect(regular.sampleReviews, isEmpty);
      expect(regular.sizeGuide, isNull);
      expect(regular.variants, isEmpty);
    },
  );
  test('all six Home and Search identities, stores and base prices survive enrichment', () async {
    final catalog = await home.getHomeData();
    final search = await const PreviewSearchRepository(home).searchProducts();
    expect(catalog.featuredProducts.length, 6);
    for (final p in catalog.featuredProducts) {
      final d = (await repo.getById(p.id))!;
      expect(d.product, same(p));
      expect(d.store!.id, p.store.id);
      expect(d.listing.money!.unitMinor, (p.price * 100).round());
      expect(d.description, startsWith('Sample description:'));
      expect(d.fabricCare, startsWith('Sample'));
      expect(d.isDemoData, isTrue);
      expect(d.reviews, isEmpty);
      expect(
        d.sampleReviews.every(
          (r) => !r.verifiedPurchase && r.productId == p.id,
        ),
        isTrue,
      );
      expect(search.products.any((r) => r.id == p.id), isTrue);
      expect(d.variants.every((v) => v.productId == p.id), isTrue);
      expect(d.variants.map((v) => v.id).toSet().length, d.variants.length);
    }
  });

  test(
    'normal kurta maps Red and Aqua Blue to distinct matching photos',
    () async {
      final d = (await repo.getById('prod-chennai-01'))!;
      expect(d.product.imageUrl, CatalogProductDetailsFixtures.redPhoto);
      expect(d.imagesForColor('Red'), [CatalogProductDetailsFixtures.redPhoto]);
      expect(d.imagesForColor('Aqua Blue'), [
        CatalogProductDetailsFixtures.bluePhoto,
      ]);
      expect(d.effectiveColors.first.resolvedArgb, 0xFFE52332);
      expect(d.mediaNotice, contains('different kurta designs'));
    },
  );

  test(
    'color first: sizes never change the color; gallery resets on color',
    () async {
      final d = (await repo.getById('prod-chennai-01'))!;
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final provider = productSelectionProvider(d.product.id);
      final subscription = c.listen(provider, (_, _) {});
      addTearDown(subscription.close);
      final controller = c.read(provider.notifier);
      // Defaults: S first, then the first color in stock for S.
      controller.applyDefaults(d);
      expect(c.read(provider).size, 'S');
      expect(c.read(provider).color, 'Red');
      // L is sold out in Red: the tap is ignored and Red stays selected.
      controller.selectSize(d, 'L');
      expect(c.read(provider).size, 'S');
      expect(c.read(provider).color, 'Red');
      // Aqua Blue has no S: S is replaced by the first available size (M).
      controller.setActiveImageIndex(1);
      controller.selectColor(d, 'Aqua Blue');
      expect(c.read(provider).color, 'Aqua Blue');
      expect(c.read(provider).size, 'M');
      expect(c.read(provider).activeImageIndex, 0);
      expect(d.isSizeAvailable('S', forColor: 'Aqua Blue'), isFalse);
      expect(d.isSizeAvailable('L', forColor: 'Aqua Blue'), isTrue);
      controller.selectSize(d, 'S');
      expect(c.read(provider).size, 'M');
      expect(c.read(provider).color, 'Aqua Blue');
      expect(controller.selectedVariant(d)!.money!.unitMinor, 359900);
      expect(
        controller.attempt(d, ProductAction.buyNow),
        ProductActionFeedback.checkoutUnavailable,
      );
      // Back to Red: M is available in Red, so it is kept.
      controller.selectColor(d, 'Red');
      expect(c.read(provider).size, 'M');
      expect(controller.selectedVariant(d)!.money!.unitMinor, 349900);
    },
  );

  test('dupatta supplies Ivory only, no sizes and unknown stock', () async {
    final d = (await repo.getById('prod-chennai-03'))!;
    expect(d.effectiveSizes, isEmpty);
    expect(d.effectiveColors.single.name, 'Ivory');
    expect(d.effectiveColors.single.isLightColor, isTrue);
    expect(d.variants.single.availability, ProductCardAvailability.unknown);
    expect(d.variants.single.stockQuantity, isNull);
    expect(d.sampleReviews, isEmpty);
  });

  test(
    'saree has no selectors; footwear has UK sizes and explicit sold out',
    () async {
      final saree = (await repo.getById('prod-chennai-04'))!;
      expect(saree.effectiveSizes, isEmpty);
      expect(saree.effectiveColors, isEmpty);
      expect(saree.variants, isEmpty);
      expect(saree.optionNotice, contains('no configurable'));
      final shoe = (await repo.getById('prod-chennai-05'))!;
      expect(shoe.effectiveColors, isEmpty);
      expect(shoe.effectiveSizes, ['UK 6', 'UK 7', 'UK 8', 'UK 9']);
      expect(shoe.isSizeAvailable('UK 9'), isFalse);
    },
  );

  test(
    'shacket accepts size but never converts unknown stock to success',
    () async {
      final d = (await repo.getById('prod-chennai-06'))!;
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final sub = c.listen(productSelectionProvider(d.product.id), (_, _) {});
      addTearDown(sub.close);
      final controller = c.read(
        productSelectionProvider(d.product.id).notifier,
      );
      controller.selectSize(d, 'M');
      expect(
        controller.attempt(d, ProductAction.addToCart),
        ProductActionFeedback.stockUnknown,
      );
    },
  );
}
