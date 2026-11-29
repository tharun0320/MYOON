import 'package:flutter/material.dart';

import '../../../../core/widgets/feedback/shimmer_box.dart';

export '../../../../core/widgets/feedback/shimmer_box.dart' show ShimmerBox;

class CategorySkeletonGrid extends StatelessWidget {
  const CategorySkeletonGrid({super.key});

  @override
  Widget build(BuildContext context) {
    // Same shape as the featured + grid layout: two tall, then 2 x 2.
    Widget pair(double aspectRatio) => Row(
      children: [
        for (var i = 0; i < 2; i++) ...[
          if (i == 1) const SizedBox(width: 12),
          Expanded(
            child: AspectRatio(
              aspectRatio: aspectRatio,
              child: const ShimmerBox(borderRadius: 20),
            ),
          ),
        ],
      ],
    );
    return Column(
      children: [
        pair(0.84),
        const SizedBox(height: 12),
        pair(1.15),
        const SizedBox(height: 12),
        pair(1.15),
      ],
    );
  }
}
