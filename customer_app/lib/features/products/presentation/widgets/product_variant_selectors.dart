import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/models/product_details.dart';
import '../providers/product_selection_controller.dart';
import 'product_details_style.dart';
import 'product_size_guide.dart';

/// Size and color selectors, color-first: the selected color is the
/// customer's primary choice, and each size's availability comes from that
/// color's own variant stock. Sold-out sizes stay visible, faded Slate Gray
/// and slashed, with a "sold out" description, and cannot be tapped. A color
/// is marked sold out only when it has no purchasable size; it can still be
/// selected to view its photos.
class ProductVariantSelectors extends StatelessWidget {
  const ProductVariantSelectors({
    super.key,
    required this.details,
    required this.state,
    required this.controller,
  });

  final ProductDetails details;
  final ProductSelectionState state;
  final ProductSelectionController controller;

  @override
  Widget build(BuildContext context) {
    final sizes = details.effectiveSizes;
    final colors = details.effectiveColors;

    // No supplied options: show no selectors rather than a placeholder or
    // invented choices. Stock then comes from the catalog offer only.
    if (details.variants.isEmpty && sizes.isEmpty && colors.isEmpty) {
      return const SizedBox.shrink(key: ValueKey('product-no-options'));
    }

    Widget heading(String title, {String? highlight}) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text.rich(
        TextSpan(
          text: title,
          style: ProductDetailsStyle.text(13, weight: FontWeight.w700),
          children: [
            if (highlight != null)
              TextSpan(
                text: ' · $highlight',
                style: ProductDetailsStyle.text(
                  13,
                  weight: FontWeight.w700,
                  color: AppColors.primaryDark,
                ),
              ),
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Size Selection Section (Only if sizes exist)
        if (sizes.isNotEmpty) ...[
          LayoutBuilder(
            builder: (context, box) => Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    'Select Size',
                    style: ProductDetailsStyle.text(
                      13,
                      weight: FontWeight.w700,
                    ),
                  ),
                ),
                // Unchanged at normal sizes; only on very narrow screens with
                // large text is the link scaled down so the row cannot overflow.
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * .6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: ProductSizeGuideLink(guide: details.sizeGuide),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final size in sizes)
                IntrinsicWidth(child: _sizeButton(context, size)),
            ],
          ),
          const SizedBox(height: 14),
        ],

        // 2. Color Selection Section (Only if colors exist)
        if (colors.isNotEmpty) ...[
          heading('Color', highlight: state.color ?? 'choose an option'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final color in colors) _colorSwatch(context, color),
            ],
          ),
        ],

        // 3. Fallback for custom non-size/non-color variants
        if (sizes.isEmpty && colors.isEmpty && details.variants.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final v in details.variants)
                ChoiceChip(
                  label: Text(v.name),
                  selected: state.variantId == v.id,
                  onSelected: v.isUnavailable
                      ? null
                      : (_) => controller.selectVariant(details, v.id),
                ),
            ],
          ),

        // 4. Validation Feedback
        if (state.feedback == ProductActionFeedback.selectionRequired)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Semantics(
              liveRegion: true,
              child: Text(
                ProductDetailsStyle.feedback(state.feedback!),
                style: ProductDetailsStyle.text(12, color: AppColors.error),
              ),
            ),
          ),
      ],
    );
  }

  Widget _sizeButton(BuildContext context, String size) {
    final color = details.effectiveColors.isEmpty ? null : state.color;
    final isAvailable = ProductSelectionController.sizeSelectable(
      details,
      size,
      color: color,
    );
    final isSelected = isAvailable && state.size == size;

    return Semantics(
      button: true,
      selected: isSelected,
      enabled: isAvailable,
      label:
          'Size $size'
          '${isAvailable ? '' : ', sold out${color == null ? '' : ' in $color'}'}',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('size-$size'),
            borderRadius: BorderRadius.circular(10),
            onTap: isAvailable
                ? () => controller.selectSize(details, size)
                : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              // Sold out: the same faded treatment as sold-out swatches.
              child: Opacity(
                opacity: isAvailable ? 1 : .55,
                child: Container(
                  height: 36,
                  constraints: const BoxConstraints(minWidth: 36),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.primary
                        : isAvailable
                        ? AppColors.surface
                        : AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? AppColors.primary
                          : isAvailable
                          ? AppColors.borderStrong
                          : AppColors.slate,
                      width: isSelected ? 2 : 1,
                    ),
                    boxShadow: isSelected
                        ? const [
                            BoxShadow(
                              color: AppColors.primaryShadowLg,
                              blurRadius: 8,
                              offset: Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  alignment: Alignment.center,
                  // Sold out: Slate Gray label with a diagonal slash.
                  child: CustomPaint(
                    foregroundPainter: isAvailable
                        ? null
                        : const _DiagonalSlashPainter(color: AppColors.slate),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Text(
                        size,
                        style: ProductDetailsStyle.text(
                          12.5,
                          weight: FontWeight.w700,
                          color: isSelected
                              ? Colors.white
                              : isAvailable
                              ? AppColors.textPrimary
                              : AppColors.slate,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _colorSwatch(BuildContext context, ProductColor color) {
    // Color-first: a color is sold out only when none of its sizes can be
    // bought. It stays selectable so its photos can be viewed.
    final isAvailable = details.isColorAvailable(color.name);
    final isSelected = state.color?.toLowerCase() == color.name.toLowerCase();
    final displayColor = color.displayColor;
    final isLight = color.isLightColor;

    return Semantics(
      button: true,
      selected: isSelected,
      label: 'Color ${color.name}${isAvailable ? '' : ', sold out'}',
      child: Tooltip(
        message: color.name,
        child: InkWell(
          key: ValueKey('color-${color.name}'),
          borderRadius: BorderRadius.circular(99),
          onTap: () => controller.selectColor(details, color.name),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: displayColor == null
                  ? Text(
                      color.name,
                      style: ProductDetailsStyle.text(
                        12,
                        weight: FontWeight.w600,
                      ),
                    )
                  : Opacity(
                      opacity: isAvailable ? 1.0 : 0.35,
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: isSelected
                              ? Border.all(color: AppColors.primary, width: 2.5)
                              : null,
                        ),
                        padding: EdgeInsets.all(isSelected ? 2.0 : 0.0),
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: displayColor,
                            border: Border.all(
                              color: isLight
                                  ? AppColors.borderStrong
                                  : isSelected
                                  ? Colors.white
                                  : AppColors.borderStrong,
                              width: 1.0,
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: AppColors.shadowXl,
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                          child: !isAvailable
                              ? CustomPaint(
                                  painter: _DiagonalSlashPainter(
                                    color: isLight
                                        ? AppColors.textBody
                                        : Colors.white,
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DiagonalSlashPainter extends CustomPainter {
  const _DiagonalSlashPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(size.width * 0.2, size.height * 0.8),
      Offset(size.width * 0.8, size.height * 0.2),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _DiagonalSlashPainter oldDelegate) =>
      oldDelegate.color != color;
}
