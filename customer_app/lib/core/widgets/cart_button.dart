import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../features/cart/presentation/providers/cart_controller.dart';
import '../../features/cart/presentation/cart_navigation.dart';
import 'press_effect.dart';

import '../theme/app_colors.dart';

/// Reusable circular Cart Button with badge, matching WN_UI specifications.
class CartButton extends ConsumerWidget {
  final double size;
  final double iconSize;
  final Color color;
  final VoidCallback? onTap;

  const CartButton({
    super.key,
    this.size = 42,
    this.iconSize = 20,
    this.color = AppColors.secondary,
    this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final totalItems = ref.watch(cartTotalQuantityProvider);
    final displayCount = totalItems > 9 ? '9+' : '$totalItems';

    return PressEffect(
      onTap: onTap ?? () => openCartPreview(context),
      scale: 0.95,
      child: Semantics(
        button: true,
        label: 'Shopping cart, $totalItems items',
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.surface,
            border: Border.all(color: AppColors.border),
            boxShadow: const [
              BoxShadow(
                color: AppColors.shadowSm,
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Icon(LucideIcons.shoppingCart, size: iconSize, color: color),
              if (totalItems > 0)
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
                      border: Border.all(color: AppColors.surface, width: 2),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      displayCount,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        height: 1,
                      ),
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
