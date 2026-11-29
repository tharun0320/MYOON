import 'package:flutter/foundation.dart';

import '../../../../core/commerce/commerce_models.dart';
import '../../../../core/models/product_card_data.dart';
import '../../../home/data/fixtures/home_preview_fixtures.dart';
import '../../../home/data/models/home_metadata.dart';
import '../../../home/data/models/store_model.dart';
import '../../domain/models/product_details.dart';

/// Enrichment only: identity, store, base price and rating remain in Home's
/// shared catalog. These authored examples are not inventory or customer data.
abstract final class CatalogProductDetailsFixtures {
  static const completePreviewId = 'prod-preview-complete';
  static const completePreviewEnabled =
      kDebugMode && bool.fromEnvironment('MYOON_PRODUCT_DETAILS_DEMO');

  /// Explicit development scenario, independent of hosted responses.
  static ProductDetails completePreview() {
    if (!completePreviewEnabled) {
      throw UnsupportedError('Complete Product Details preview is disabled');
    }
    final product = HomePreviewFixtures.products
        .firstWhere((product) => product.id == 'prod-chennai-01')
        .copyWith(
          name: 'Silk-Blend Festive Kurta',
          styleTags: const ['Silk', 'Kurta'],
          ratingSummary: const RatingSummary(
            averageRating: 4.5,
            ratingCount: 2,
            source: HomeDataSource.demo,
          ),
        );
    final store = HomePreviewFixtures.stores.firstWhere(
      (store) => store.id == product.store.id,
    );
    return enrich(ProductCardData.fromCatalog(product), store, complete: true);
  }

  static const redPhoto = 'assets/images/products/kurta_red.jpg';
  static const bluePhoto = 'assets/images/products/kurta_blue.jpg';

  static const _metadata = <String, _Metadata>{
    'prod-chennai-01': _Metadata(
      description:
          'Sample description: a festive kurta styled for celebrations '
          'and layered occasion dressing. This frontend example demonstrates '
          'color-dependent sizing and pricing. The accompanying photographs '
          'show two different kurta designs in the indicated colors; exact '
          'Kanjivaram SKU photography and material specifications are pending.',
      care:
          'Sample material: silk blend. Sample care: specialist dry cleaning; '
          'confirm the actual garment label before cleaning.',
      fit: 'Sample regular fit; S, M and L are demonstration labels, not measurements.',
      features: ['Sample festive styling', 'Sample silk blend'],
      sizes: ['S', 'M', 'L'],
      colors: [
        ProductColor(name: 'Red', hex: '#E52332', images: [redPhoto]),
        ProductColor(name: 'Aqua Blue', hex: '#61D6DD', images: [bluePhoto]),
      ],
    ),
    'prod-chennai-02': _Metadata(
      description:
          'Sample description: a sleeveless occasion jacket intended '
          'for layering over a kurta or shirt. The straight silhouette and '
          'front fastening demonstrate the jacket details layout. Actual '
          'construction, measurements and supplier specifications are pending.',
      care:
          'Sample fabric: linen blend. Sample care: gentle cold hand wash, '
          'reshape and dry in shade; follow the eventual supplier label.',
      fit: 'Sample regular layering fit.',
      features: ['Sample front fastening'],
      sizes: ['S', 'M', 'L', 'XL'],
    ),
    'prod-chennai-03': _Metadata(
      description:
          'Sample description: an occasion dupatta with a decorative '
          'border, worn as a draped accessory. No fitted garment size is '
          'required. The existing photograph is an illustrative pale dupatta '
          'look, not proof of tissue weave, Banarasi origin or zari composition. '
          'Exact dimensions and construction are awaiting supplier data.',
      care:
          'Sample material: tissue-style woven textile. Sample care: '
          'specialist cleaning and loose folding to protect decorative borders.',
      features: ['Sample draped accessory', 'Dimensions pending'],
      colors: [ProductColor(name: 'Ivory', hex: '#FAF8EE')],
      unknown: true,
    ),
    'prod-chennai-04': _Metadata(
      description:
          'Sample description: a saree for occasion draping, shown as '
          'one non-configurable catalog item. Blouse tailoring and garment '
          'measurements are not offered by this preview. Embroidery, length '
          'and fabric composition require supplier confirmation.',
      care:
          'Sample fabric: silk blend. Sample care: specialist dry cleaning '
          'and storage away from direct sunlight.',
      features: ['Sample occasion drape', 'Length pending'],
      noOptions: true,
      unknown: true,
    ),
    'prod-chennai-05': _Metadata(
      description:
          'Sample description: an open footwear listing demonstrating '
          'UK shoe sizes rather than clothing sizes. The existing catalog '
          'photo is illustrative footwear and is not an exact Kolhapuri '
          'slider photograph. Sole materials and size measurements are pending.',
      care:
          'Sample material: leather upper. Sample care: wipe with a dry soft '
          'cloth, avoid soaking, and allow footwear to air dry.',
      fit: 'UK footwear sizing; no conversion or fit guarantee is supplied.',
      features: ['UK sizing demo', 'Exact slider photo pending'],
      sizes: ['UK 6', 'UK 7', 'UK 8', 'UK 9'],
    ),
    'prod-chennai-06': _Metadata(
      description:
          'Sample description: an easy layering shacket for casual '
          'outfits. The preview demonstrates selecting a clothing size while '
          'stock remains unknown. Exact indigo color photography, fabric '
          'weight and garment measurements are awaiting supplier records.',
      care:
          'Sample fabric: cotton. Sample care: cold wash with similar colors '
          'and line dry in shade; follow the actual supplier label.',
      fit: 'Sample relaxed fit.',
      features: ['Sample layering piece'],
      sizes: ['S', 'M', 'L'],
      unknown: true,
    ),
  };

  static ProductDetails enrich(
    ProductCardData listing,
    StoreModel? store, {
    bool complete = false,
  }) {
    if (!kDebugMode) throw UnsupportedError('Catalog enrichment is debug-only');
    final p = listing.product;
    final m = _metadata[p.id];
    if (m == null) {
      return ProductDetails(
        listing: listing,
        store: store,
        images: [p.imageUrl],
      );
    }
    final colors = [
      for (final c in m.colors)
        ProductColor(
          name: c.name,
          hex: c.hex,
          images: c.images.isEmpty ? [p.imageUrl] : c.images,
        ),
    ];
    final variants = <ProductVariant>[];
    if (!m.noOptions) {
      for (final color in colors.isEmpty ? <ProductColor?>[null] : colors) {
        for (final size in m.sizes.isEmpty ? <String?>[null] : m.sizes) {
          final soldOut =
              color?.name == 'Red' && size == 'L' ||
              color?.name == 'Aqua Blue' && size == 'S' ||
              colors.isEmpty && (size == 'XL' || size == 'UK 9');
          final base = listing.money;
          variants.add(
            ProductVariant(
              id: '${p.id}-${color?.name.toLowerCase().replaceAll(' ', '-') ?? 'default'}-${size?.toLowerCase().replaceAll(' ', '-') ?? 'one-size'}',
              productId: p.id,
              name: [color?.name, size].whereType<String>().join(' · '),
              size: size,
              colorName: color?.name,
              colorArgb: color?.resolvedArgb,
              money: base == null
                  ? null
                  : Money(
                      currency: base.currency,
                      unitMinor:
                          base.unitMinor +
                          (color?.name == 'Aqua Blue' ? 10000 : 0),
                      originalUnitMinor: base.originalUnitMinor,
                    ),
              availability: m.unknown
                  ? ProductCardAvailability.unknown
                  : soldOut
                  ? ProductCardAvailability.outOfStock
                  : ProductCardAvailability.available,
              stockQuantity: m.unknown
                  ? null
                  : soldOut
                  ? 0
                  : 3,
              images: color?.images ?? [p.imageUrl],
            ),
          );
        }
      }
    }
    return ProductDetails(
      listing: listing,
      store: store,
      images: [p.imageUrl],
      description: complete
          ? 'A straight-cut festive kurta with a softly structured neckline and '
                'room through the body. Pair it with tapered trousers and '
                'minimal jewellery for a dinner or celebration.'
          : m.description,
      fabricCare: complete
          ? 'Fabric: Silk blend. Care: Specialist dry clean; store folded away from direct sunlight.'
          : m.care,
      fit: complete ? 'Regular fit with a straight silhouette' : m.fit,
      features: complete
          ? const [
              'Pattern: Woven motifs',
              'Occasion: Festive and evening wear',
            ]
          : m.features,
      sizeGuide: complete
          ? const ProductSizeGuide(
              title: 'Kurta size guide',
              columns: ['Size', 'Bust (cm)', 'Waist (cm)', 'Hip (cm)'],
              rows: [
                ['S', '86–90', '70–74', '94–98'],
                ['M', '91–96', '75–80', '99–104'],
                ['L', '97–102', '81–86', '105–110'],
              ],
              source: 'Demo body measurements · not an official brand chart',
            )
          : null,
      colors: colors,
      sizes: m.sizes,
      variants: variants,
      isDemoData: true,
      optionNotice: m.noOptions
          ? 'This preview product has no configurable options.'
          : null,
      mediaNotice: colors.length > 1
          ? 'Sample photographs: different kurta designs in Red and Aqua Blue. Exact SKU photographs pending.'
          : 'Illustrative catalog photograph; exact product photography pending.',
      reviewCount: p.ratingSummary?.ratingCount ?? p.reviewCount,
      averageRating: p.ratingSummary?.averageRating ?? p.rating,
      sampleReviews: p.id == 'prod-chennai-01'
          ? [
              ProductReview(
                id: '${p.id}-sample-1',
                productId: p.id,
                author: complete ? 'Meera R.' : 'Sample reviewer A',
                rating: 5,
                date: complete ? '23 Oct 2026' : 'Sample date',
                comment: complete
                    ? 'The red looked rich in evening light. Size S gave me enough room at the shoulders without looking loose.'
                    : 'SAMPLE: The festive styling and relaxed silhouette would pair well with simple accessories.',
              ),
              ProductReview(
                id: '${p.id}-sample-2',
                productId: p.id,
                author: complete ? 'Ananya K.' : 'Sample reviewer B',
                rating: 4,
                date: complete ? '29 Oct 2026' : 'Sample date',
                comment: complete
                    ? 'The fabric draped well and was comfortable for a long dinner. I would have liked a little more room at the cuffs.'
                    : 'SAMPLE: This fictional example demonstrates a second review card. No purchase or wear test occurred.',
              ),
            ]
          : const [],
    );
  }
}

class _Metadata {
  const _Metadata({
    required this.description,
    required this.care,
    this.fit,
    this.features = const [],
    this.sizes = const [],
    this.colors = const [],
    this.unknown = false,
    this.noOptions = false,
  });
  final String description, care;
  final String? fit;
  final List<String> features, sizes;
  final List<ProductColor> colors;
  final bool unknown, noOptions;
}
