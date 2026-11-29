import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'press_effect.dart';
import 'data_provenance_badge.dart';
import 'home_network_media.dart';
import 'home_rating.dart';
import 'store_logo.dart';
import '../utils/distance_formatter.dart';
import '../../features/home/data/models/home_metadata.dart';
import '../../features/home/data/models/store_model.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';

enum StoreCardDisplay { compact, homeBoutique }

/// Inset of the cover photograph inside the card, so the photo reads
/// edge-to-edge while keeping its own rounded corners.
const double _coverInset = 6;

/// Landscape cover photograph height.
const double _coverHeight = 140;

/// Store logo inside its 2 dp gap and 2 dp turquoise ring: 60 dp overall.
const double _logoSize = 52;
const double _logoRingSize = _logoSize + 8;

/// How far the logo hangs below the photograph into the information section.
const double _logoOverhang = 16;

/// The canonical rectangular Store Card (approved reference, 5 Nov 2026):
/// 1. Inset landscape photograph with Open status (top-right), distance
///    (bottom-right) and the circular store logo overlapping its lower-left.
/// 2. Information section: category, DEMO and rating on one row, then the
///    full-width store name and the address below.
class StoreCard extends StatelessWidget {
  final StoreModel store;
  final VoidCallback onTap;
  final double? width;
  final StoreCardDisplay display;

  const StoreCard({
    super.key,
    required this.store,
    required this.onTap,
    this.width,
    this.display = StoreCardDisplay.compact,
  });

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.98,
      child: Container(
        key: ValueKey('store-card-${store.id}'),
        width: width ?? 280,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(
            color: AppColors.textPrimary.withAlpha(10), // 0.04 opacity
          ),
          boxShadow: const [
            BoxShadow(
              color: AppColors.shadowMd,
              blurRadius: 18,
              offset: Offset(0, 6),
            ),
            BoxShadow(
              color: AppColors.shadowXs,
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Stack(
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    _coverInset,
                    _coverInset,
                    _coverInset,
                    0,
                  ),
                  child: StoreCardCover(store: store),
                ),
                StoreCardContent(store: store),
              ],
            ),
            // Store's own logo (never recoloured) in a turquoise ring,
            // overlapping the photograph's lower-left corner.
            Positioned(
              left: 14,
              top: _coverInset + _coverHeight + _logoOverhang - _logoRingSize,
              child: Container(
                key: ValueKey('store-logo-ring-${store.id}'),
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.surface,
                  border: Border.all(color: AppColors.secondary, width: 2),
                  boxShadow: const [
                    BoxShadow(
                      color: AppColors.shadowLg,
                      blurRadius: 10,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: StoreLogo.forStore(store, size: _logoSize),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rounded store photograph with embedded Open/Closed and Distance badges.
class StoreCardCover extends StatelessWidget {
  final StoreModel store;
  final double height;

  const StoreCardCover({
    super.key,
    required this.store,
    this.height = _coverHeight,
  });

  @override
  Widget build(BuildContext context) {
    final distance = DistanceFormatter.format(store.distanceKm);
    final hasTrustedStatus =
        store.openStatus?.source == HomeDataSource.demo ||
        store.openStatus?.source == HomeDataSource.verified;
    final openState = hasTrustedStatus
        ? store.openStatus!.status
        : StoreOpenState.unknown;

    return SizedBox(
      height: height,
      width: double.infinity,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.xl - _coverInset),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: AppColors.surfaceSubtle,
              child: HomeNetworkMedia(
                url: store.imageUrl,
                semanticLabel: store.name,
                fallbackLabel: 'Photo unavailable',
                fallbackIcon: Icons.store_outlined,
                fit: BoxFit.cover,
              ),
            ),
            // Upper-right Open Now / Closed status; unknown hours show nothing.
            if (hasTrustedStatus && openState != StoreOpenState.unknown)
              Positioned(
                top: 10,
                right: 10,
                child: StoreOpenStatusBadge(
                  key: ValueKey('store-status-${store.id}'),
                  openState: openState,
                ),
              ),
            // Bottom-right distance (clear of the logo on the left), only
            // from verified coordinates.
            if (distance != null && distance.isNotEmpty)
              Positioned(
                bottom: 10,
                right: 10,
                child: StoreDistanceBadge(
                  key: ValueKey('store-distance-${store.id}'),
                  distance: distance,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The one store-status pill used app-wide (Open now / Closed / Hours
/// unavailable): semantic text and dot colour on a matching light tint.
/// Callers decide from trusted backend status whether to show it.
class StoreOpenStatusBadge extends StatelessWidget {
  final StoreOpenState openState;

  const StoreOpenStatusBadge({super.key, required this.openState});

  @override
  Widget build(BuildContext context) {
    final (statusText, color, background) = switch (openState) {
      StoreOpenState.open => (
        'Open now',
        AppColors.statusOpen,
        AppColors.statusOpenBg,
      ),
      StoreOpenState.closed => (
        'Closed',
        AppColors.statusClosed,
        AppColors.statusClosedBg,
      ),
      StoreOpenState.unknown => (
        'Hours unavailable',
        AppColors.statusUnknown,
        AppColors.statusUnknownBg,
      ),
    };

    return Semantics(
      label: 'Store status: $statusText',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 180),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            boxShadow: const [
              BoxShadow(
                color: AppColors.shadowMd,
                blurRadius: 6,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(shape: BoxShape.circle, color: color),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  statusText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: color,
                    height: 1.0,
                    letterSpacing: -0.12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom-left distance pill: Blueberry Purple capsule with a turquoise pin
/// (3.2:1 non-text) and Pearl White text (8.9:1).
class StoreDistanceBadge extends StatelessWidget {
  final String distance;

  const StoreDistanceBadge({super.key, required this.distance});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Distance: $distance away',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 180),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            boxShadow: const [
              BoxShadow(
                color: AppColors.primaryShadowMd,
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                LucideIcons.mapPin,
                size: 13,
                color: AppColors.secondary,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  '$distance away',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.surface,
                    height: 1.0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Information section, below the overhanging logo:
/// - Uppercase category (up to two lines) with the DEMO badge on the left;
///   the gold-star rating (or an honest "No reviews yet") on the right, so
///   it never takes width from the store name
/// - The store name across the full width, wrapping between words
/// - Turquoise location icon and address below the name
class StoreCardContent extends StatelessWidget {
  final StoreModel store;

  const StoreCardContent({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    final summary = store.ratingSummary;
    final hasTrustedRating =
        (summary?.source == HomeDataSource.demo ||
            summary?.source == HomeDataSource.verified) &&
        summary?.averageRating != null &&
        (summary?.ratingCount ?? 0) > 0;
    final isDemoData =
        store.isDemoData ||
        store.ratingSummary?.source == HomeDataSource.demo ||
        store.openStatus?.source == HomeDataSource.demo;

    // No pill: gold star, value and count; never a placeholder score.
    final Widget rating = hasTrustedRating
        ? HomeRating(
            key: ValueKey('store-rating-${store.id}'),
            summary: store.ratingSummary,
          )
        : Text(
            'No reviews yet',
            key: ValueKey('store-no-reviews-${store.id}'),
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppColors.textBody,
              height: 1.2,
            ),
          );

    final category = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            store.category.isEmpty
                ? 'Category unavailable'
                : store.category.toUpperCase(),
            key: ValueKey('store-category-${store.id}'),
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: AppColors.primary,
              height: 1.25,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            // A wrapped category hugs its longest line, so DEMO follows it.
            textWidthBasis: TextWidthBasis.longestLine,
          ),
        ),
        if (isDemoData) ...[
          const SizedBox(width: 8),
          const DataProvenanceBadge(compact: true),
        ],
      ],
    );

    final name = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: Text(
            store.name,
            key: ValueKey('store-name-${store.id}'),
            style: GoogleFonts.plusJakartaSans(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              height: 1.22,
              letterSpacing: -0.3,
            ),
          ),
        ),
        if (store.isVerified == true) ...[
          const SizedBox(width: 6),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: StoreVerifiedBadge(
              key: ValueKey('store-verified-${store.id}'),
            ),
          ),
        ],
      ],
    );

    final address = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Decorative turquoise pin; the address text carries the meaning.
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(LucideIcons.mapPin, size: 15, color: AppColors.secondary),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            store.address,
            key: ValueKey('store-address-${store.id}'),
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: AppColors.textMuted,
              height: 1.3,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    return Container(
      width: double.infinity,
      color: AppColors.surface,
      padding: const EdgeInsets.fromLTRB(14, _logoOverhang + 10, 14, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(alignment: Alignment.centerLeft, child: category),
              ),
              const SizedBox(width: 12),
              rating,
            ],
          ),
          const SizedBox(height: 8),
          name,
          const SizedBox(height: 6),
          address,
        ],
      ),
    );
  }
}
