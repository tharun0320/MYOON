import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/feedback/skeleton.dart';

/// Initial-load placeholder shaped like Checkout: fulfilment cards, store,
/// address, items and summary, using the shared Lavender skeleton blocks so
/// the real layout replaces it without a jump.
class CheckoutSkeleton extends StatelessWidget {
  const CheckoutSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Skeleton(
    key: const Key('checkout-skeleton'),
    label: 'Loading checkout',
    child: SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Heading(),
          const _Shell(child: _Lines(widths: [110, 210])),
          const SizedBox(height: 20),
          const _Heading(),
          const _Shell(
            child: Row(
              children: [
                SkeletonBlock(width: 40, height: 40, circle: true),
                SizedBox(width: 12),
                Expanded(child: _Lines(widths: [150, 210])),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const _Heading(),
          const _Shell(child: _Lines(widths: [120, 230, 100])),
          const SizedBox(height: 20),
          const _Heading(),
          const _Shell(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBlock(width: 64, height: 76, radius: 12),
                SizedBox(width: 12),
                Expanded(child: _Lines(widths: [70, 180, 120, 90])),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const _Heading(),
          _Shell(
            child: Column(
              children: [
                for (final pair in const [
                  (130.0, 90.0),
                  (90.0, 120.0),
                  (60.0, 120.0),
                ]) ...[
                  Row(
                    children: [
                      Flexible(
                        child: SkeletonBlock(
                          width: pair.$1,
                          height: 12,
                          radius: 6,
                        ),
                      ),
                      const Spacer(),
                      Flexible(
                        child: SkeletonBlock(
                          width: pair.$2,
                          height: 14,
                          radius: 7,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.fromLTRB(4, 0, 0, 10),
    child: Align(
      alignment: Alignment.centerLeft,
      child: SkeletonBlock(width: 120, height: 14, radius: 7),
    ),
  );
}

class _Lines extends StatelessWidget {
  const _Lines({required this.widths});
  final List<double> widths;

  @override
  // Fixed widths are clamped to the available width, so narrow screens
  // shrink the shapes instead of overflowing.
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var i = 0; i < widths.length; i++) ...[
        if (i > 0) const SizedBox(height: 8),
        SkeletonBlock(width: widths[i], height: 12, radius: 6),
      ],
    ],
  );
}

class _Shell extends StatelessWidget {
  const _Shell({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.border),
    ),
    child: child,
  );
}
