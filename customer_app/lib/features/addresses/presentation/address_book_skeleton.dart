import 'package:flutter/material.dart';

import '../../../core/widgets/feedback/skeleton.dart';

class AddressBookSkeleton extends StatelessWidget {
  const AddressBookSkeleton({super.key});
  @override
  Widget build(BuildContext context) => const Skeleton(
    key: Key('address-loading-skeleton'),
    label: 'Loading saved addresses',
    child: Padding(
      padding: EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SkeletonBlock(height: 20, width: 120),
          SizedBox(height: 12),
          SkeletonBlock(height: 70),
          SizedBox(height: 12),
          SkeletonBlock(height: 70),
        ],
      ),
    ),
  );
}
