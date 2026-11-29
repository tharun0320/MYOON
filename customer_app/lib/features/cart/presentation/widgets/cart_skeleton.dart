import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/feedback/skeleton.dart';

/// Initial-load placeholder shaped like the Cart: store header, two item
/// cards (photo, name lines, price, quantity pill) and the summary card,
/// with the same paddings and radii so the real content replaces it
/// without layout shift.
class CartSkeleton extends StatelessWidget {
  const CartSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Skeleton(
    key: const Key('cart-skeleton'),
    label: 'Loading your cart',
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 4, 0, 12),
            child: Row(
              children: [
                SkeletonBlock(width: 40, height: 40, circle: true),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBlock(width: 170, height: 14, radius: 7),
                      SizedBox(height: 8),
                      SkeletonBlock(width: 110, height: 22, radius: 11),
                    ],
                  ),
                ),
              ],
            ),
          ),
          for (var i = 0; i < 2; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            const _CardShell(child: _ItemPlaceholder()),
          ],
          const SizedBox(height: 24),
          const _CardShell(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SkeletonBlock(width: 120, height: 14, radius: 7),
                SizedBox(height: 16),
                Row(
                  children: [
                    Flexible(
                      child: SkeletonBlock(width: 110, height: 12, radius: 6),
                    ),
                    Spacer(),
                    Flexible(
                      child: SkeletonBlock(width: 90, height: 20, radius: 8),
                    ),
                  ],
                ),
                SizedBox(height: 12),
                Row(
                  children: [
                    Flexible(
                      child: SkeletonBlock(width: 70, height: 12, radius: 6),
                    ),
                    Spacer(),
                    Flexible(
                      child: SkeletonBlock(width: 130, height: 12, radius: 6),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _CardShell extends StatelessWidget {
  const _CardShell({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.border),
    ),
    child: child,
  );
}

class _ItemPlaceholder extends StatelessWidget {
  const _ItemPlaceholder();

  @override
  Widget build(BuildContext context) => const Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SkeletonBlock(width: 80, height: 96, radius: 14),
      SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkeletonBlock(width: 80, height: 10, radius: 5),
            SizedBox(height: 8),
            SkeletonBlock(height: 14, radius: 7),
            SizedBox(height: 8),
            SkeletonBlock(width: 120, height: 20, radius: 8),
            SizedBox(height: 14),
            // Flexible so the shapes shrink on narrow screens, never overflow.
            Row(
              children: [
                Flexible(
                  child: SkeletonBlock(width: 70, height: 16, radius: 8),
                ),
                Spacer(),
                Flexible(
                  flex: 2,
                  child: SkeletonBlock(width: 108, height: 36, radius: 18),
                ),
              ],
            ),
          ],
        ),
      ),
    ],
  );
}
