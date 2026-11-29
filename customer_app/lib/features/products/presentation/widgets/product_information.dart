import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/commerce/commerce_models.dart';
import '../../../../core/models/product_card_data.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/home_rating.dart';
import '../../../../core/widgets/store_logo.dart';
import '../../../home/data/models/home_metadata.dart';
import '../../domain/models/product_details.dart';
import 'product_details_style.dart';

/// The product's rating summary: the catalog's own summary, or in preview
/// only, the clearly demo aggregate from the preview fixtures. Live products
/// never get an invented count.
RatingSummary? productRatingOf(ProductDetails details) {
  final p = details.product;
  if (p.ratingSummary != null) return p.ratingSummary;
  final average = details.averageRating ?? p.rating;
  final count = details.reviewCount ?? p.reviewCount;
  if (!details.isDemoData || average == null || count == null) return null;
  return RatingSummary(
    averageRating: average,
    ratingCount: count,
    source: HomeDataSource.demo,
  );
}

/// The single preview indicator, shown only for authored preview data.
class ProductPreviewNote extends StatelessWidget {
  const ProductPreviewNote({super.key, this.completeDemo = false});
  final bool completeDemo;

  @override
  Widget build(BuildContext context) => Row(
    key: const ValueKey('product-preview-note'),
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.lavenderTint,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          child: Text(
            completeDemo ? 'DEMO' : 'PREVIEW',
            style: ProductDetailsStyle.text(
              10,
              weight: FontWeight.w800,
              color: AppColors.primary,
            ).copyWith(letterSpacing: .6),
          ),
        ),
      ),
      if (!completeDemo) ...[
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Sample photos, details, options and stock',
            style: ProductDetailsStyle.text(12, color: AppColors.slate),
          ),
        ),
      ],
    ],
  );
}

class ProductSummary extends StatelessWidget {
  const ProductSummary({super.key, required this.listing, this.rating});
  final ProductCardData listing;

  /// From [productRatingOf]; null shows the honest "No reviews yet".
  final RatingSummary? rating;

  @override
  Widget build(BuildContext context) {
    final p = listing.product, money = listing.money;
    final discountPercent = listing.discountPercent;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Brand & Rating Row
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            Text(
              p.brand.toUpperCase(),
              style: ProductDetailsStyle.text(
                11.5,
                weight: FontWeight.w700,
                color: AppColors.primaryDark,
              ).copyWith(letterSpacing: .7),
            ),
            // The shared MYOON rating: gold star, Chocolate value, Slate count.
            HomeRating(
              key: const ValueKey('product-rating'),
              summary: rating,
              noReviewsLabel: 'No reviews yet',
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Product Title
        Text(
          p.name,
          key: const ValueKey('product-title'),
          style: ProductDetailsStyle.text(
            21,
            weight: FontWeight.w700,
          ).copyWith(height: 1.25, letterSpacing: -.42),
        ),
        const SizedBox(height: 12),

        // Price Row with Right-Aligned Offer / Discount Badge
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Left: Current Price + Original Strikethrough Price
            Expanded(
              child: Wrap(
                spacing: 10,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    money?.formatted ?? 'Price unavailable',
                    key: const ValueKey('product-price'),
                    style: ProductDetailsStyle.text(
                      24,
                      weight: FontWeight.w700,
                    ).copyWith(letterSpacing: -.48),
                  ),
                  if (money?.originalUnitMinor case final original?)
                    Text(
                      Money.formatMinor(money!.currency, original),
                      style: ProductDetailsStyle.text(
                        14,
                        color: AppColors.textMuted,
                      ).copyWith(decoration: TextDecoration.lineThrough),
                    ),
                ],
              ),
            ),

            // Right: Orange Discount Badge
            if (discountPercent != null && discountPercent > 0)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: DecoratedBox(
                  key: const ValueKey('product-discount-badge'),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: const [
                      BoxShadow(
                        color: AppColors.primaryShadowLg,
                        blurRadius: 6,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    child: Text(
                      '$discountPercent% OFF',
                      style: ProductDetailsStyle.text(
                        11,
                        weight: FontWeight.w600,
                        color: Colors.white,
                      ).copyWith(letterSpacing: .4),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Compact store card inside Product Details only:
/// [logo] Store name ............ View Store >
///        Store category
/// Pearl White surface, Silver border, Chocolate name, Slate category,
/// Turquoise action. The whole card opens Store Details. The store's own
/// logo is used; without one, the shared generic store icon.
class ProductBoutiqueCard extends StatelessWidget {
  const ProductBoutiqueCard({
    super.key,
    required this.details,
    required this.onTap,
  });

  final ProductDetails details;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final store = details.store;
    final name = details.product.store.name.trim().isNotEmpty
        ? details.product.store.name.trim()
        : store?.name.trim() ?? '';
    final category = store?.category.trim() ?? '';

    return Semantics(
      button: true,
      label: name.isEmpty
          ? 'View Store, store information unavailable'
          : 'View Store, $name${category.isEmpty ? '' : ', $category'}',
      excludeSemantics: true,
      child: Material(
        key: const ValueKey('product-store-card'),
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final action = Row(
                  key: const ValueKey('product-view-store'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        'View Store',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ProductDetailsStyle.text(
                          13,
                          weight: FontWeight.w700,
                          color: AppColors.secondaryDark,
                        ),
                      ),
                    ),
                    const Icon(
                      LucideIcons.chevronRight,
                      size: 18,
                      color: AppColors.secondary,
                    ),
                  ],
                );
                // Narrow or large text: the action moves under the name so
                // the name keeps room to wrap.
                final stacked =
                    constraints.maxWidth -
                        56 -
                        (MediaQuery.textScalerOf(context).scale(13) * 10 + 18) <
                    110;
                final info = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Long names wrap; nothing is cut off or overflows.
                    Text(
                      name.isEmpty ? 'Store information unavailable' : name,
                      style: ProductDetailsStyle.text(
                        15,
                        weight: FontWeight.w700,
                      ).copyWith(height: 1.25),
                    ),
                    if (category.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        category,
                        style: ProductDetailsStyle.text(
                          12.5,
                          color: AppColors.slate,
                        ),
                      ),
                    ],
                    if (stacked) ...[const SizedBox(height: 6), action],
                  ],
                );
                return Row(
                  children: [
                    StoreLogo(
                      key: const ValueKey('product-store-logo'),
                      logoUrl: store?.logoUrl,
                      size: 44,
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: info),
                    if (!stacked) ...[const SizedBox(width: 8), action],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class ProductDescription extends StatefulWidget {
  const ProductDescription({
    super.key,
    required this.details,
    required this.onTagTap,
    this.allowSampleReviews = false,
    this.includeStyleTags = false,
    this.completeDemo = false,
  });
  final ProductDetails details;
  final ValueChanged<String> onTagTap;
  final bool allowSampleReviews;
  final bool includeStyleTags;
  final bool completeDemo;

  @override
  State<ProductDescription> createState() => _ProductDescriptionState();
}

class _ProductDescriptionState extends State<ProductDescription> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    final details = widget.details;
    final textParts = [
      details.description,
      details.fabricCare,
      if (details.fit?.trim().isNotEmpty == true) 'Fit: ${details.fit!.trim()}',
      if (details.style?.trim().isNotEmpty == true)
        'Style: ${details.style!.trim()}',
      if (widget.completeDemo) ...details.features,
    ].whereType<String>().map((s) => s.trim()).where((s) => s.isNotEmpty);
    final fullText = textParts.join('\n\n');
    final tags = <String>[];
    final seen = <String>{};
    final whitespace = RegExp(r'\s+');
    for (final value in [
      details.product.subCategory,
      details.product.category,
      if (widget.includeStyleTags) ...details.product.styleTags,
    ]) {
      final tag = value.trim().replaceAll(whitespace, ' ');
      if (tag.length <= 100 &&
          tag.split(' ').length <= 8 &&
          RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(tag) &&
          seen.add(tag.toLowerCase())) {
        tags.add(tag);
        if (tags.length == 4) break;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Unsupplied descriptions are hidden, not replaced by filler text.
        if (fullText.isNotEmpty) ...[
          Text(
            widget.completeDemo
                ? 'Product Details'
                : 'Description & Fabric Care',
            style: ProductDetailsStyle.text(15, weight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          AnimatedSize(
            duration: ProductDetailsStyle.motion(context),
            alignment: Alignment.topCenter,
            child: Text(
              fullText,
              maxLines: expanded ? null : 3,
              overflow: expanded ? null : TextOverflow.ellipsis,
              style: ProductDetailsStyle.text(
                13,
                color: AppColors.textBody,
              ).copyWith(height: 1.55),
            ),
          ),
          if (fullText.length > 110)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => expanded = !expanded),
                iconAlignment: IconAlignment.end,
                icon: Icon(
                  expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                  size: 15,
                  color: AppColors.secondary,
                ),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primaryDark,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                ),
                label: Text(expanded ? 'Read Less' : 'Read More'),
              ),
            ),
          const SizedBox(height: 12),
        ],
        if (tags.isNotEmpty) ...[
          Text(
            'Explore Similar Styles',
            style: ProductDetailsStyle.text(15, weight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in tags)
                ActionChip(
                  onPressed: () => widget.onTagTap(tag),
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(tag, style: ProductDetailsStyle.text(12)),
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        LucideIcons.arrowRight,
                        size: 14,
                        color: AppColors.secondary,
                      ),
                    ],
                  ),
                  backgroundColor: AppColors.surface,
                  side: const BorderSide(color: AppColors.border),
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 22),
        ],
        _ProductReviewsSection(
          key: ValueKey(details.product.id),
          details: details,
          allowSampleReviews: widget.allowSampleReviews,
        ),
      ],
    );
  }
}

/// Reviews: the catalog's own rating and written reviews only. Preview
/// fixtures are labelled as samples. Helpful is local to the preview screen.
class _ProductReviewsSection extends StatefulWidget {
  const _ProductReviewsSection({
    super.key,
    required this.details,
    required this.allowSampleReviews,
  });
  final ProductDetails details;
  final bool allowSampleReviews;

  @override
  State<_ProductReviewsSection> createState() => _ProductReviewsSectionState();
}

class _ProductReviewsSectionState extends State<_ProductReviewsSection> {
  bool showAll = false;
  final helpfulSamples = <String>{};

  @override
  Widget build(BuildContext context) {
    final details = widget.details;
    final summary = productRatingOf(details);
    final hasRating = (summary?.ratingCount ?? 0) > 0;
    // Written reviews: real ones, or in preview the labelled samples.
    final samples = widget.allowSampleReviews && details.isDemoData
        ? details.sampleReviews
        : const <ProductReview>[];
    final written = [...samples, ...details.reviews];
    final shown = showAll ? written : written.take(2).toList();

    return Column(
      key: const ValueKey('product-reviews'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Customer Reviews',
                style: ProductDetailsStyle.text(15, weight: FontWeight.w700),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (hasRating) ...[
              const SizedBox(width: 8),
              HomeRating(summary: summary),
            ],
          ],
        ),
        const SizedBox(height: 10),
        if (written.isEmpty)
          DecoratedBox(
            key: const ValueKey('product-reviews-empty'),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.messageSquare,
                    size: 18,
                    color: AppColors.secondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No reviews yet',
                      style: ProductDetailsStyle.text(
                        13,
                        color: AppColors.slate,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        else ...[
          if (samples.isNotEmpty) ...[
            Text(
              'Sample reviews · Helpful is preview only and isn’t saved',
              key: const ValueKey('product-sample-reviews-note'),
              style: ProductDetailsStyle.text(12, color: AppColors.slate),
            ),
            const SizedBox(height: 10),
          ],
          for (final review in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ReviewCard(
                review: review,
                helpful: helpfulSamples.contains(review.id),
                onHelpful: samples.contains(review)
                    ? () => setState(() {
                        if (!helpfulSamples.remove(review.id)) {
                          helpfulSamples.add(review.id);
                        }
                      })
                    : null,
              ),
            ),
          if (written.length > 2)
            Align(
              alignment: Alignment.center,
              child: TextButton.icon(
                onPressed: () => setState(() => showAll = !showAll),
                iconAlignment: IconAlignment.end,
                icon: Icon(
                  showAll ? LucideIcons.chevronUp : LucideIcons.chevronRight,
                  size: 15,
                  color: AppColors.secondary,
                ),
                label: Text(
                  showAll
                      ? 'Show fewer reviews'
                      : 'View all ${written.length} reviews',
                  style: ProductDetailsStyle.text(
                    13.5,
                    weight: FontWeight.w700,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({
    required this.review,
    required this.helpful,
    this.onHelpful,
  });

  final ProductReview review;
  final bool helpful;
  final VoidCallback? onHelpful;

  @override
  Widget build(BuildContext context) {
    final stars = review.rating.clamp(0, 5);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Name and badge wrap at large text instead of overflowing.
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      review.author,
                      style: ProductDetailsStyle.text(
                        13.5,
                        weight: FontWeight.w700,
                      ),
                    ),
                    if (review.verifiedPurchase) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.successLight,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'Verified Purchase',
                          style: ProductDetailsStyle.text(
                            10,
                            weight: FontWeight.w700,
                            color: AppColors.success,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                review.date,
                style: ProductDetailsStyle.text(11.5, color: AppColors.slate),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Semantics(
            label: 'Rated $stars out of 5',
            excludeSemantics: true,
            child: Row(
              children: [
                for (var i = 1; i <= 5; i++)
                  Icon(
                    Icons.star_rounded,
                    size: 16,
                    color: i <= stars ? AppColors.ratingStar : AppColors.border,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            review.comment,
            style: ProductDetailsStyle.text(
              13,
              color: AppColors.textSecondary,
            ).copyWith(height: 1.48),
          ),
          if (onHelpful != null)
            Semantics(
              toggled: helpful,
              child: TextButton.icon(
                key: ValueKey('review-helpful-${review.id}'),
                onPressed: onHelpful,
                style: TextButton.styleFrom(
                  foregroundColor: helpful
                      ? AppColors.secondary
                      : AppColors.textPrimary,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: Icon(
                  helpful ? Icons.thumb_up : Icons.thumb_up_outlined,
                  size: 16,
                ),
                label: const Text('Helpful'),
              ),
            ),
        ],
      ),
    );
  }
}
