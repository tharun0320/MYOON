import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/distance_formatter.dart';
import '../../../../core/widgets/store_card.dart';
import '../../../../core/widgets/store_logo.dart';
import '../../../home/data/models/home_metadata.dart';
import '../../domain/cart_models.dart';

/// The selected store cart's identity: real logo (storefront fallback),
/// name, distance and the app-wide open-status pill when trusted. Clearing
/// the whole store cart lives in the "Store cart options" menu, visually
/// distinct from each item's remove action.
class CartStoreHeader extends StatelessWidget {
  const CartStoreHeader({
    super.key,
    required this.cart,
    required this.busy,
    required this.onClear,
  });

  final StoreCart cart;
  final bool busy;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final store = cart.lines.first.details.store;
    final distance = DistanceFormatter.format(cart.distanceKm);
    final status = store?.openStatus;
    final state =
        status?.source == HomeDataSource.demo ||
            status?.source == HomeDataSource.verified
        ? status!.status
        : StoreOpenState.unknown;
    final hasStatus = state != StoreOpenState.unknown;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        StoreLogo(
          key: ValueKey('cart-store-logo-${cart.storeId}'),
          logoUrl: store?.logoUrl,
          size: 40,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                cart.name,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.25,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              if (distance != null || hasStatus) ...[
                const SizedBox(height: 4),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (distance != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            LucideIcons.mapPin,
                            size: 12,
                            color: AppColors.secondary,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            distance,
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.4,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textBody,
                            ),
                          ),
                        ],
                      ),
                    if (hasStatus) StoreOpenStatusBadge(openState: state),
                  ],
                ),
              ],
            ],
          ),
        ),
        PopupMenuButton<String>(
          key: const Key('cart-store-menu'),
          tooltip: 'Store cart options',
          enabled: !busy,
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          onSelected: (_) => onClear(),
          itemBuilder: (context) => const [
            PopupMenuItem(
              key: Key('cart-clear-store'),
              value: 'clear',
              child: Text('Clear store cart'),
            ),
          ],
          icon: const Icon(
            LucideIcons.ellipsisVertical,
            size: 20,
            color: AppColors.secondary,
          ),
        ),
      ],
    );
  }
}
