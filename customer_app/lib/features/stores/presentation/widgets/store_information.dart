import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/distance_formatter.dart';
import '../../../../core/widgets/data_provenance_badge.dart';
import '../../../../core/widgets/home_network_media.dart';
import '../../../../core/widgets/home_rating.dart';
import '../../../../core/widgets/store_card.dart';
import '../../../home/data/models/home_metadata.dart';
import '../../../home/data/models/store_model.dart';
import '../../../../core/widgets/store_logo.dart';

/// WN_UI StoreCatalogScreen's 208px hero and supported identity metadata.
/// This is a store profile, not a second StoreCard implementation.
class StoreInformation extends StatelessWidget {
  const StoreInformation({
    super.key,
    required this.store,
    this.previewCatalog = true,
  });
  final StoreModel store;

  /// True only when the store came from the debug preview adapter. Live
  /// catalog data must not be described as a "frontend preview".
  final bool previewCatalog;

  @override
  Widget build(BuildContext context) {
    final status = store.openStatus;
    final supportedStatus =
        status != null &&
        (status.source == HomeDataSource.demo ||
            status.source == HomeDataSource.verified) &&
        status.status != StoreOpenState.unknown;
    final demo =
        store.isDemoData ||
        status?.source == HomeDataSource.demo ||
        store.ratingSummary?.source == HomeDataSource.demo;
    final distance = DistanceFormatter.format(store.distanceKm);
    final address = store.address.trim();
    final description = store.description?.trim();
    final sampleDescription =
        store.descriptionSource == HomeDataSource.demo ||
        store.isDemoData && store.descriptionSource != HomeDataSource.verified;
    final topPadding = MediaQuery.paddingOf(context).top;
    final heroHeight = 208.0 + topPadding;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: heroHeight,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              HomeNetworkMedia(
                key: ValueKey('store-hero-${store.id}'),
                url: store.imageUrl,
                semanticLabel: store.name,
                fallbackLabel: 'Store photo unavailable',
                fallbackIcon: Icons.store_outlined,
                fit: BoxFit.cover,
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 96.0 + topPadding,
                child: const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color.fromRGBO(0, 0, 0, 0.40),
                          Color.fromRGBO(0, 0, 0, 0.10),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (supportedStatus)
                Positioned(
                  bottom: 14,
                  right: 16,
                  child: StoreOpenStatusBadge(openState: status.status),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (store.category.isNotEmpty)
                    Text(
                      store.category.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 10,
                        letterSpacing: .8,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  if (demo) const DataProvenanceBadge(),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  // Same logo source as the Home card, at profile size.
                  StoreLogo(
                    key: const ValueKey('store-profile-logo'),
                    logoUrl: store.logoUrl,
                    size: 52,
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      store.name,
                      key: const ValueKey('store-profile-name'),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  if (store.isVerified == true) ...[
                    const SizedBox(width: 6),
                    const StoreVerifiedBadge(
                      key: ValueKey('store-profile-verified'),
                      size: 18,
                    ),
                  ],
                ],
              ),
              if (store.ratingSummary != null) ...[
                const SizedBox(height: 8),
                HomeRating(summary: store.ratingSummary),
              ],
              if (!supportedStatus) ...[
                const SizedBox(height: 8),
                const StoreOpenStatusBadge(
                  key: ValueKey('store-hours-unavailable'),
                  openState: StoreOpenState.unknown,
                ),
              ],
              if (distance != null || address.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 14,
                      color: AppColors.secondary,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            if (distance != null)
                              TextSpan(
                                text: '$distance away',
                                style: const TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            if (distance != null && address.isNotEmpty)
                              const TextSpan(
                                text: '  •  ',
                                style: TextStyle(color: AppColors.textDisabled),
                              ),
                            if (address.isNotEmpty) TextSpan(text: address),
                          ],
                        ),
                        key: const ValueKey('store-profile-location'),
                        style: const TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          height: 1.375,
                          color: AppColors.textBody,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (description != null && description.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  '${sampleDescription ? 'Sample description · ' : ''}$description',
                  key: const ValueKey('store-profile-description'),
                  textAlign: TextAlign.left,
                  style: const TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    height: 1.375,
                    color: AppColors.textBody,
                  ),
                ),
              ],
              if (previewCatalog || demo) ...[
                const SizedBox(height: 12),
                Text(
                  previewCatalog
                      ? demo
                            ? 'Frontend preview · sample store information, distances and status · no live inventory'
                            : 'Frontend preview · no live inventory'
                      : 'Demonstration store · sample store information and status',
                  key: const ValueKey('store-profile-provenance'),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textBody,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
