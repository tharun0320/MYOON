import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'press_effect.dart';

import '../theme/app_colors.dart';

/// Reusable circular floating Back Button, matching [CartButton] and [ShareButton].
class FloatingBackButton extends StatelessWidget {
  final double size;
  final double iconSize;
  final Color color;
  final VoidCallback? onTap;

  const FloatingBackButton({
    super.key,
    this.size = 42,
    this.iconSize = 20,
    this.color = AppColors.secondary,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Back',
      child: PressEffect(
        onTap:
            onTap ??
            () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/home');
              }
            },
        scale: 0.95,
        child: Semantics(
          button: true,
          label: 'Back',
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.surface,
              border: Border.all(color: AppColors.border),
              boxShadow: const [
                BoxShadow(
                  color: AppColors.shadowMd,
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Center(
              child: Icon(LucideIcons.arrowLeft, size: iconSize, color: color),
            ),
          ),
        ),
      ),
    );
  }
}
