import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/distance_formatter.dart';
import '../../../../core/widgets/home_rating.dart';
import '../../../../core/widgets/store_card.dart';
import '../../../../core/widgets/store_logo.dart';
import '../../../home/data/models/home_metadata.dart';
import '../../../home/data/models/store_model.dart';

/// Compact store identity row used by suggestions and submitted results:
/// logo, full name (+ verified), category, address/distance, and rating and
/// open status when trusted data exists. Status colours match the StoreCard.
class SearchStoreRow extends StatelessWidget {
  const SearchStoreRow({super.key, required this.store, required this.onTap});

  final StoreModel store;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Distance only from the backend's verified coordinates and a customer
    // location; never estimated here.
    final distance = DistanceFormatter.format(store.distanceKm);
    final location = [
      if (store.address.trim().isNotEmpty) store.address.trim(),
      if (distance != null) '$distance away',
    ].join(' · ');
    final status = store.openStatus;
    final trustedStatus =
        (status?.source == HomeDataSource.demo ||
            status?.source == HomeDataSource.verified) &&
        status?.status != StoreOpenState.unknown;
    final summary = store.ratingSummary;
    final trustedRating =
        (summary?.source == HomeDataSource.demo ||
            summary?.source == HomeDataSource.verified) &&
        summary?.averageRating != null &&
        (summary?.ratingCount ?? 0) > 0;
    final caption = GoogleFonts.plusJakartaSans(
      fontSize: 12,
      color: AppColors.textBody,
      height: 1.3,
    );
    return Semantics(
      button: true,
      label: 'Open store ${store.name}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('search-store-${store.id}'),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.divider)),
            ),
            child: Row(
              children: [
                StoreLogo.forStore(store, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // The whole name, wrapping between words.
                          Flexible(
                            child: Text(
                              store.name,
                              key: ValueKey('search-store-name-${store.id}'),
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                                height: 1.25,
                              ),
                            ),
                          ),
                          if (store.isVerified == true) ...[
                            const SizedBox(width: 4),
                            const Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: StoreVerifiedBadge(size: 14),
                            ),
                          ],
                        ],
                      ),
                      if (store.category.trim().isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          store.category.trim().toUpperCase(),
                          key: ValueKey('search-store-category-${store.id}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                      if (location.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          location,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: caption,
                        ),
                      ],
                      if (trustedRating || trustedStatus) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (trustedRating)
                              Flexible(child: HomeRating(summary: summary)),
                            if (trustedRating && trustedStatus)
                              const SizedBox(width: 8),
                            if (trustedStatus)
                              StoreOpenStatusBadge(
                                key: ValueKey(
                                  'search-store-status-${store.id}',
                                ),
                                openState: status!.status,
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppColors.secondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
