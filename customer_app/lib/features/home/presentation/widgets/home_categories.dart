import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/home_controller.dart';
import '../providers/home_category_tabs.dart';
import '../../../../core/widgets/category_pill_selector.dart';

import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_typography.dart';

class HomeCategories extends ConsumerWidget {
  const HomeCategories({super.key, this.onOpenCategory});
  final ValueChanged<String>? onOpenCategory;

  static final _items = [
    for (final tab in homeCategoryTabs)
      CategoryPillItem(id: tab.id, label: tab.label, iconSlug: tab.icon),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedId = ref.watch(
      homeControllerProvider.select((s) => s.selectedCategoryId),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: AppSpacing.screen),
          child: Text('Categories', style: AppTypography.sectionHeading),
        ),
        // 12 dp to the visible pills; the selector adds its tap slack above.
        const SizedBox(
          height: AppSpacing.heading - CategoryPillSelector.topSpace,
        ),
        CategoryPillSelector(
          items: _items,
          selectedId: selectedId,
          onSelected: (id) {
            ref.read(homeControllerProvider.notifier).selectCategory(id);
            onOpenCategory?.call(id);
          },
        ),
      ],
    );
  }
}
