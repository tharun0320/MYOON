import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import 'press_effect.dart';
import 'data_provenance_badge.dart';
import 'home_network_media.dart';
import 'home_rating.dart';
import '../../features/home/data/models/home_metadata.dart';
import '../models/product_card_data.dart';
import '../config/product_card_stock_preview.dart';
import '../utils/distance_formatter.dart';

import '../commerce/commerce_models.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/wishlist/presentation/providers/wishlist_provider.dart';

import '../theme/app_colors.dart';

/// The canonical product listing card for every Myoon screen.
/// Layout belongs to the parent; styling and money presentation belong here.
class ProductCard extends ConsumerWidget {
  final ProductCardData data;
  final VoidCallback onTap;
  final VoidCallback? onFavoriteToggle;

  const ProductCard({
    super.key,
    required this.data,
    required this.onTap,
    this.onFavoriteToggle,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final product = data.product;
    final money = data.money;
    final wishlistedIds = ref.watch(wishlistProvider);
    final isWishlisted = wishlistedIds.contains(product.id);
    final distance = DistanceFormatter.formatInline(data.distanceKm);
    final discountPercent = data.discountPercent;
    final isRealOutOfStock =
        data.availability == ProductCardAvailability.outOfStock;
    // Never write simulated stock into ProductCardData or commerce state.
    // The constant outer gate also prevents provider overrides in release builds.
    final isStockPreview =
        kDebugMode &&
        !isRealOutOfStock &&
        ref.watch(productCardStockPreviewProvider).targets(product.id);
    final isOutOfStock = isRealOutOfStock || isStockPreview;
    final isDemoData =
        product.isDemoData ||
        product.isSeedData ||
        product.ratingSummary?.source == HomeDataSource.demo;

    return PressEffect(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.divider),
          boxShadow: [
            BoxShadow(
              color: AppColors.textPrimary.withAlpha(10), // 0.04 opacity
              blurRadius: 3,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Image Container
            SizedBox(
              width: double.infinity,
              height: 185,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    color: AppColors.surfaceMuted,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Opacity(
                        key: const ValueKey('product-card-image-opacity'),
                        opacity: isOutOfStock ? 0.65 : 1,
                        child: HomeNetworkMedia(
                          url: product.imageUrl,
                          semanticLabel: product.name,
                          fallbackLabel: 'Photo unavailable',
                          fallbackIcon: Icons.shopping_bag_outlined,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                  // Favorite Button
                  Positioned(
                    top: 4,
                    right: 4,
                    child: GestureDetector(
                      onTap: () {
                        if (onFavoriteToggle != null) {
                          onFavoriteToggle!();
                        }
                      },
                      behavior: HitTestBehavior.opaque,
                      child: Semantics(
                        button: true,
                        label: isWishlisted
                            ? 'Remove from wishlist'
                            : 'Add to wishlist',
                        child: Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          child: ClipOval(
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: AppColors.surface.withAlpha(230),
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.textPrimary.withAlpha(
                                        30,
                                      ),
                                      blurRadius: 4,
                                      offset: const Offset(0, 1),
                                    ),
                                  ],
                                ),
                                alignment: Alignment.center,
                                child: isWishlisted
                                    ? SvgPicture.string(
                                        '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="#EF4444" stroke="#EF4444" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z"/></svg>',
                                        colorFilter: const ColorFilter.mode(
                                          AppColors.secondary,
                                          BlendMode.srcIn,
                                        ),
                                        width: 16,
                                        height: 16,
                                      )
                                    : SvgPicture.string(
                                        '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#334155" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z"/></svg>',
                                        colorFilter: const ColorFilter.mode(
                                          AppColors.secondary,
                                          BlendMode.srcIn,
                                        ),
                                        width: 16,
                                        height: 16,
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (isStockPreview)
                    Positioned(
                      top: 10,
                      left: 10,
                      right: 56,
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: Semantics(
                          label: 'Development visual preview. Actual stock unchanged.',
                          excludeSemantics: true,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surface.withValues(alpha: 0.94),
                              borderRadius: BorderRadius.circular(9999),
                            ),
                            child: Text(
                              'DEV PREVIEW',
                              style: GoogleFonts.plusJakartaSans(
                                color: AppColors.primaryDark,
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Confirmed stock (or explicitly labeled debug preview) wins
                  // over a discount. Position and dimensions remain card-local.
                  if (isOutOfStock || discountPercent != null)
                    Positioned(
                      key: const ValueKey('product-card-status-badge'),
                      bottom: 10,
                      left: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: isOutOfStock
                              ? AppColors.textPrimary
                              : AppColors.primary,
                          borderRadius: BorderRadius.circular(9999),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withAlpha(38),
                              blurRadius: 3,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Text(
                          isOutOfStock
                              ? 'OUT OF STOCK'
                              : '-$discountPercent% OFF',
                          style: GoogleFonts.plusJakartaSans(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // Content Details
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          product.brand.trim().isEmpty
                              ? 'Brand unavailable'
                              : product.brand.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: AppColors.primary,
                            height: 1.0,
                          ),
                        ),
                      ),
                      if (isDemoData) ...[
                        const SizedBox(width: 4),
                        const DataProvenanceBadge(compact: true),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    product.name,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                      height: 1.25,
                      letterSpacing: -0.19,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (money == null)
                        Text(
                          'Price unavailable',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textBody,
                            height: 1.0,
                          ),
                        )
                      else ...[
                        Text(
                          money.formatted,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                            height: 1.0,
                          ),
                        ),
                        if (money.originalUnitMinor != null) ...[
                          Text(
                            Money.formatMinor(
                              money.currency,
                              money.originalUnitMinor!,
                            ),
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textMuted,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  HomeRating(
                    summary: product.ratingSummary,
                    compact: true,
                    noReviewsLabel: 'No reviews yet',
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if (distance != null) ...[
                        const Icon(
                          Icons.location_on_outlined,
                          size: 11,
                          color: AppColors.secondary,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            'Store $distance away',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textBody,
                              height: 1.0,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
