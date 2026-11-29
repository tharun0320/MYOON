import 'package:flutter/material.dart';

import '../../../../core/widgets/cart_button.dart';

import '../../../../core/theme/app_colors.dart';

class CategoriesHeader extends StatelessWidget {
  final VoidCallback? onCartTap;

  const CategoriesHeader({super.key, this.onCartTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Text(
            'Categories',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              letterSpacing: -0.4, // -0.02em * 20px
              fontFamily: 'PlusJakartaSans',
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: CartButton(
              size: 42,
              iconSize: 20,
              color: AppColors.secondary,
              onTap: onCartTap,
            ),
          ),
        ],
      ),
    );
  }
}
