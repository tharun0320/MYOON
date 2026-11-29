import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import 'cart_button.dart';

/// Categories header styling, with balanced action slots and large-text wrapping.
/// SafeArea belongs to the screen, just as it does for CategoriesHeader.
class CenteredPageHeader extends StatelessWidget {
  const CenteredPageHeader({
    super.key,
    required this.title,
    this.onBack,
    this.showCart = false,
    this.onCartTap,
  });
  final String title;
  final VoidCallback? onBack, onCartTap;
  final bool showCart;
  @override
  Widget build(BuildContext context) => Padding(
    // 17 + 48 + 13 = Categories' 20 + 42 + 16. Centers align at 41dp.
    padding: const EdgeInsets.fromLTRB(16, 17, 16, 13),
    child: Stack(
      alignment: Alignment.center,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 48),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              heightFactor: 1,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                  letterSpacing: -0.4,
                  fontFamily: 'PlusJakartaSans',
                ),
              ),
            ),
          ),
        ),
        if (onBack != null)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            child: Center(
              child: IconButton(
                tooltip: 'Back to Orders',
                onPressed: onBack,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(
                  LucideIcons.arrowLeft,
                  color: AppColors.secondary,
                  size: 24,
                ),
              ),
            ),
          ),
        if (showCart)
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            child: Center(
              // Keep the fixed 16dp badge legible; the heading scales separately.
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1,
                child: CartButton(
                  size: 42,
                  iconSize: 20,
                  color: AppColors.secondary,
                  onTap: onCartTap,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
