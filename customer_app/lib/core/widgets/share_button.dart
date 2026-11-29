import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'press_effect.dart';

import '../theme/app_colors.dart';

/// Reusable circular Share Button, matching [CartButton] visual specifications.
class ShareButton extends StatelessWidget {
  final double size;
  final double iconSize;
  final Color color;
  final VoidCallback? onTap;
  final String tooltip;

  const ShareButton({
    super.key,
    this.size = 42,
    this.iconSize = 20,
    this.color = AppColors.secondary,
    this.onTap,
    this.tooltip = 'Share store',
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: PressEffect(
        onTap: onTap ?? () {},
        scale: 0.95,
        child: Semantics(
          button: true,
          label: tooltip,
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
            child: Center(
              child: Icon(LucideIcons.share2, size: iconSize, color: color),
            ),
          ),
        ),
      ),
    );
  }
}
