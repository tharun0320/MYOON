import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../location/presentation/controllers/location_controller.dart';
import '../../../location/presentation/controllers/location_state.dart';
import '../../../../core/widgets/press_effect.dart';
import '../../../cart/presentation/providers/cart_controller.dart';
import '../../../cart/presentation/cart_navigation.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';

import 'package:lucide_icons_flutter/lucide_icons.dart';

class HomeHeader extends ConsumerWidget {
  const HomeHeader({super.key, this.onOpenWishlist});

  /// Opens the Wishlist (saved items). Notifications live under Account.
  final VoidCallback? onOpenWishlist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locationState = ref.watch(locationControllerProvider);
    final cartQuantity = ref.watch(cartTotalQuantityProvider);

    String locationName = 'Set shopping location';
    if (locationState is LocationSelected) {
      locationName = locationState.location.displayAddress;
    } else if (locationState is LocationResolved) {
      locationName = locationState.location.displayAddress;
    }

    return Padding(
      // The last 48 dp hit area overhangs its 42 dp circle by 3 dp; trim the
      // right inset so the circle still sits on the 16 dp page margin.
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.xs,
        AppSpacing.screen - 3,
        0,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Tappable Shopping Location Area
          Expanded(
            child: Semantics(
              button: true,
              label:
                  locationState is LocationSelected ||
                      locationState is LocationResolved
                  ? 'Change shopping location, current location is $locationName'
                  : 'Set shopping location',
              child: PressEffect(
                onTap: () => context.push('/shopping-location'),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: AppColors.lavenderSubtle,
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Icon(
                          LucideIcons.mapPin,
                          size: 18,
                          color: AppColors.secondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SHOPPING LOCATION',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textBody,
                              letterSpacing: 0.88,
                              height: 1.2,
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  locationName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                    height: 1.25,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xxs),
                              const Icon(
                                LucideIcons.chevronDown,
                                size: 18,
                                color: AppColors.secondary,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xxs),

          // Right: Actions
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _CircularIconButton(
                icon: LucideIcons.shoppingCart,
                badgeCount: cartQuantity,
                semanticLabel: 'Shopping Cart, $cartQuantity items',
                onTap: () => openCartPreview(context),
              ),
              const SizedBox(width: AppSpacing.xxs / 2),
              _CircularIconButton(
                icon: LucideIcons.heart,
                semanticLabel: 'Wishlist',
                onTap: () => onOpenWishlist != null
                    ? onOpenWishlist!()
                    : context.push('/wishlist'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CircularIconButton extends StatelessWidget {
  final IconData icon;
  final int badgeCount;
  final VoidCallback onTap;
  final String semanticLabel;

  const _CircularIconButton({
    required this.icon,
    this.badgeCount = 0,
    required this.onTap,
    required this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: PressEffect(
        onTap: onTap,
        // 48 dp hit area around the approved 42 dp circle.
        child: SizedBox.square(
          dimension: AppSpacing.minTapTarget,
          child: Center(child: _circle()),
        ),
      ),
    );
  }

  Widget _circle() => Container(
    width: 42,
    height: 42,
    decoration: BoxDecoration(
      color: AppColors.surface,
      shape: BoxShape.circle,
      border: Border.all(color: AppColors.border),
      boxShadow: [
        BoxShadow(
          color: AppColors.textPrimary.withAlpha(10), // 0.04
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    ),
    child: Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Icon(icon, size: AppIconSize.md, color: AppColors.secondary),
        if (badgeCount > 0)
          Positioned(
            top: 2,
            right: 2,
            child: Container(
              height: 16,
              constraints: const BoxConstraints(minWidth: 16),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.surface, width: 2.0),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withAlpha(102), // 0.4
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  badgeCount > 9 ? '9+' : badgeCount.toString(),
                  style: GoogleFonts.plusJakartaSans(
                    color: AppColors.onPrimary,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    height: 1.0,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
