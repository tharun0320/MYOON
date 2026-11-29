import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/widgets/animated_number.dart';
import '../../domain/cart_models.dart';

/// Compact visible pill with non-overlapping 48 dp native touch targets.
/// The quantity rolls to its new value; while this line's update is
/// [pending] the number dims slightly instead of the cart being replaced.
class CartQuantityStepper extends StatelessWidget {
  const CartQuantityStepper({
    super.key,
    required this.line,
    required this.busy,
    required this.onQuantity,
    this.pending = false,
  });
  final CartLine line;
  final bool busy;
  final bool pending;
  final ValueChanged<int> onQuantity;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      Positioned.fill(
        top: 6,
        bottom: 6,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(24),
          ),
        ),
      ),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: ValueKey(('decrease', line.selection)),
            tooltip: 'Decrease quantity',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: !busy && line.quantity > 1
                ? () => onQuantity(line.quantity - 1)
                : null,
            color: AppColors.secondary,
            disabledColor: AppColors.textDisabled,
            icon: const Icon(LucideIcons.minus, size: 16),
          ),
          Semantics(
            label: 'Quantity ${line.quantity}',
            liveRegion: true,
            excludeSemantics: true,
            child: AnimatedOpacity(
              opacity: pending ? .5 : 1,
              duration: AppMotion.of(context),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 18),
                child: AnimatedNumber.count(
                  line.quantity,
                  key: ValueKey(('cart-quantity', line.selection)),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            key: ValueKey(('increase', line.selection)),
            tooltip: 'Increase quantity',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: !busy && line.issue == null && line.quantity < line.limit
                ? () => onQuantity(line.quantity + 1)
                : null,
            color: AppColors.secondary,
            disabledColor: AppColors.textDisabled,
            icon: const Icon(LucideIcons.plus, size: 16),
          ),
        ],
      ),
    ],
  );
}
