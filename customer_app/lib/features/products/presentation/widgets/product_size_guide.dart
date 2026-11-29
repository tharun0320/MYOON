import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/models/product_details.dart';
import 'product_details_style.dart';

/// Turquoise "Size Guide" link with a ruler icon, shown beside the size
/// heading. Opens [ProductSizeGuideSheet].
class ProductSizeGuideLink extends StatelessWidget {
  const ProductSizeGuideLink({super.key, required this.guide});
  final ProductSizeGuide? guide;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Size Guide',
    excludeSemantics: true,
    child: InkWell(
      key: const ValueKey('product-size-guide-link'),
      borderRadius: BorderRadius.circular(8),
      onTap: () => ProductSizeGuideSheet.show(context, guide: guide),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                LucideIcons.ruler,
                size: 16,
                color: AppColors.secondary,
              ),
              const SizedBox(width: 5),
              Text(
                'Size Guide',
                style: ProductDetailsStyle.text(
                  13,
                  weight: FontWeight.w700,
                  color: AppColors.secondaryDark,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Rounded MYOON bottom sheet. Shows a chart only when trustworthy size data
/// is supplied; otherwise a short honest message, never generic numbers.
class ProductSizeGuideSheet extends StatelessWidget {
  const ProductSizeGuideSheet({super.key, this.guide});
  final ProductSizeGuide? guide;

  static Future<void> show(BuildContext context, {ProductSizeGuide? guide}) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        barrierColor: AppColors.scrim,
        builder: (_) => ProductSizeGuideSheet(guide: guide),
      );

  @override
  Widget build(BuildContext context) {
    final guide = this.guide;
    final maxHeight = MediaQuery.sizeOf(context).height * .8;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: DecoratedBox(
        key: const ValueKey('product-size-guide-sheet'),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.ruler,
                    size: 20,
                    color: AppColors.secondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      guide?.title ?? 'Size Guide',
                      style: ProductDetailsStyle.text(
                        18,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close size guide',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, color: AppColors.secondary),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                child: guide != null && guide.hasChart
                    ? _chart(guide)
                    : _unavailable(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _unavailable() => Container(
    key: const ValueKey('product-size-guide-unavailable'),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Size guide not available yet',
          style: ProductDetailsStyle.text(15, weight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          'The store has not shared measurements for this product. Size '
          'labels follow the store’s own sizing.',
          style: ProductDetailsStyle.text(
            13,
            color: AppColors.slate,
          ).copyWith(height: 1.45),
        ),
      ],
    ),
  );

  Widget _chart(ProductSizeGuide guide) => Column(
    key: const ValueKey('product-size-guide-chart'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(14),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              border: const TableBorder(
                horizontalInside: BorderSide(color: AppColors.border),
              ),
              children: [
                TableRow(
                  decoration: const BoxDecoration(
                    color: AppColors.lavenderTint,
                  ),
                  children: [
                    for (final column in guide.columns)
                      _cell(column, header: true),
                  ],
                ),
                for (final row in guide.rows)
                  TableRow(children: [for (final value in row) _cell(value)]),
              ],
            ),
          ),
        ),
      ),
      if (guide.note case final note?) ...[
        const SizedBox(height: 12),
        Text(
          note,
          style: ProductDetailsStyle.text(12.5, color: AppColors.slate),
        ),
      ],
      if (guide.source case final source?) ...[
        const SizedBox(height: 6),
        Text(
          'Source: $source',
          style: ProductDetailsStyle.text(12, color: AppColors.slate),
        ),
      ],
    ],
  );

  Widget _cell(String text, {bool header = false}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    child: Text(
      text,
      style: ProductDetailsStyle.text(
        13,
        weight: header ? FontWeight.w700 : FontWeight.w500,
        color: header ? AppColors.primary : AppColors.textPrimary,
      ),
    ),
  );
}
