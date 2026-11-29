import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

class CategoriesSectionHeader extends StatelessWidget {
  final String title;

  const CategoriesSectionHeader({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary,
        letterSpacing: -0.16, // -0.01em * 16px
        fontFamily: 'PlusJakartaSans',
      ),
    );
  }
}
