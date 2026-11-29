import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/commerce/commerce_models.dart';
import '../../../../core/models/product_card_data.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/widgets/animated_number.dart';
import '../../domain/cart_models.dart';
import 'cart_quantity_stepper.dart';

/// WN_UI's compact cart item, independent of the locked discovery ProductCard.
/// Shows the chosen color and size, unit price with any real original price
/// and discount, a rolling item total, "Only N left" from trusted stock, and
/// a calm notice when the item needs review.
class CartItemCard extends StatelessWidget {
  const CartItemCard({
    super.key,
    required this.line,
    required this.busy,
    required this.onQuantity,
    required this.onRemove,
    required this.onRefresh,
    this.pending = false,
  });

  final CartLine line;
  final bool busy;
  final bool pending;
  final ValueChanged<int> onQuantity;
  final VoidCallback onRemove;
  final VoidCallback onRefresh;

  /// "Only N left" appears at or below this trusted quantity.
  static const lowStockThreshold = 3;

  @override
  Widget build(BuildContext context) {
    final product = line.details.product;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
    final needsReview = line.issue != null;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: AppColors.shadowXs,
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Use the full card width for actions when the detail column is narrow.
          final actionsBelow = constraints.maxWidth - 94 < 210 || largeText;
          final identity = ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 36),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.brand.toUpperCase(),
                            maxLines: largeText ? null : 1,
                            overflow: largeText ? null : TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10,
                              height: 1.4,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textBody,
                              letterSpacing: .2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            product.name,
                            maxLines: largeText ? null : 2,
                            overflow: largeText ? null : TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _options(),
                  ],
                ),
                Positioned(
                  top: -6,
                  right: -6,
                  child: IconButton(
                    key: ValueKey(('remove', line.selection)),
                    tooltip: 'Remove ${product.name}',
                    onPressed: busy ? null : onRemove,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(
                      LucideIcons.trash2,
                      size: 16,
                      color: AppColors.slate,
                    ),
                  ),
                ),
              ],
            ),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    button: true,
                    label: 'View ${product.name}',
                    child: InkWell(
                      onTap: () => context.push(
                        '/product/${Uri.encodeComponent(product.id)}',
                      ),
                      borderRadius: BorderRadius.circular(14),
                      child: AnimatedOpacity(
                        opacity: needsReview ? .55 : 1,
                        duration: AppMotion.of(context),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: SizedBox(
                            width: 80,
                            height: 96,
                            child: _thumbnail(line.image, product.name),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        identity,
                        if (!actionsBelow) ...[
                          const SizedBox(height: 8),
                          _priceAndQuantity(context),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (actionsBelow) ...[
                const SizedBox(height: 8),
                _priceAndQuantity(context),
              ],
              if (needsReview) ...[
                const SizedBox(height: 10),
                _ReviewNotice(
                  message: line.issue!,
                  busy: busy,
                  onRefresh: onRefresh,
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  /// A trusted remaining quantity at or below [lowStockThreshold].
  int? get _lowStock {
    final left = line.variant?.stockQuantity;
    return line.issue == null &&
            line.variant?.availability == ProductCardAvailability.available &&
            left != null &&
            left > 0 &&
            left <= lowStockThreshold
        ? left
        : null;
  }

  Widget _options() {
    final color = line.variant?.colorName?.trim();
    final size = line.variant?.size?.trim();
    final hasColor = color != null && color.isNotEmpty;
    final hasSize = size != null && size.isNotEmpty;
    final left = _lowStock;
    if (!hasColor && !hasSize && left == null) return const SizedBox.shrink();
    final swatch = line.variant?.colorArgb;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (hasColor)
            _OptionTag(
              label: 'Color',
              value: color,
              swatch: swatch == null ? null : Color(swatch),
            ),
          if (hasSize) _OptionTag(label: 'Size', value: size),
          if (left != null)
            _LowStockTag(
              key: ValueKey(('cart-low-stock', line.selection)),
              left: left,
            ),
        ],
      ),
    );
  }

  Widget _priceAndQuantity(BuildContext context) {
    final unit = line.unitPrice;
    final discount = ProductCardData.fromMoney(
      line.details.product,
      money: unit,
    ).discountPercent;
    final original = discount == null ? null : unit.originalUnitMinor;
    final total = Money(currency: unit.currency, unitMinor: line.totalMinor);
    // Read as one phrase; the visible price and total are excluded below.
    final price = Semantics(
      label:
          '${unit.formatted} each'
          '${original == null ? '' : ', was ${Money.formatMinor(unit.currency, original)}, $discount% off'}'
          '. Item total ${total.formatted}',
      excludeSemantics: true,
      liveRegion: true,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        runSpacing: 2,
        children: [
          Text(
            unit.formatted,
            key: ValueKey(('cart-unit-price', line.selection)),
            style: const TextStyle(
              fontSize: 15,
              height: 1.4,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          if (original != null) ...[
            Text(
              Money.formatMinor(unit.currency, original),
              key: ValueKey(('cart-original-price', line.selection)),
              style: const TextStyle(
                fontSize: 12,
                height: 1.4,
                color: AppColors.textMuted,
                decoration: TextDecoration.lineThrough,
                decorationColor: AppColors.textMuted,
              ),
            ),
            Text(
              '$discount% off',
              style: const TextStyle(
                fontSize: 11,
                height: 1.4,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ],
        ],
      ),
    );
    // Wraps under its label when the space beside the stepper is narrow.
    final itemTotal = ExcludeSemantics(
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text(
            'Item total ',
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: AppColors.textBody,
            ),
          ),
          AnimatedNumber.money(
            total,
            key: ValueKey(('cart-line-total', line.selection)),
            style: const TextStyle(
              fontSize: 13,
              height: 1.4,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
    final stepper = CartQuantityStepper(
      line: line,
      busy: busy,
      pending: pending,
      onQuantity: onQuantity,
    );
    // Price on its own line; item total beside the stepper (stacked when
    // narrow or with large text).
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            constraints.maxWidth < 220 ||
            MediaQuery.textScalerOf(context).scale(15) > 22;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            price,
            if (stacked) ...[
              itemTotal,
              const SizedBox(height: 4),
              Align(alignment: Alignment.centerRight, child: stepper),
            ] else
              Row(
                children: [
                  Expanded(child: itemTotal),
                  const SizedBox(width: 8),
                  stepper,
                ],
              ),
          ],
        );
      },
    );
  }

  Widget _thumbnail(String url, String label) {
    Widget loading(
      BuildContext context,
      Widget child,
      int? frame,
      bool synchronous,
    ) => frame != null || synchronous
        ? child
        : Semantics(
            label: 'Loading product image',
            child: const ColoredBox(
              color: AppColors.surfaceSubtle,
              child: Center(
                child: Icon(
                  Icons.image_outlined,
                  size: 24,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          );

    Widget unavailable(BuildContext context, Object error, StackTrace? stack) =>
        Semantics(
          label: 'Product image unavailable',
          child: const ColoredBox(
            color: AppColors.surfaceSubtle,
            child: Center(
              child: Icon(
                Icons.image_not_supported_outlined,
                size: 24,
                color: AppColors.textMuted,
              ),
            ),
          ),
        );

    return url.startsWith('assets/')
        ? Image.asset(
            url,
            fit: BoxFit.cover,
            semanticLabel: label,
            cacheWidth: 168,
            frameBuilder: loading,
            errorBuilder: unavailable,
          )
        : Image.network(
            url,
            fit: BoxFit.cover,
            semanticLabel: label,
            cacheWidth: 168,
            frameBuilder: loading,
            errorBuilder: unavailable,
          );
  }
}

/// "Color · Red" / "Size · M" with a swatch dot when the color is known.
class _OptionTag extends StatelessWidget {
  const _OptionTag({required this.label, required this.value, this.swatch});

  final String label, value;
  final Color? swatch;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: AppColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (swatch case final color?) ...[
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.borderStrong, width: .5),
            ),
          ),
          const SizedBox(width: 5),
        ],
        Flexible(
          child: Text.rich(
            TextSpan(
              text: '$label · ',
              style: const TextStyle(color: AppColors.textBody),
              children: [
                TextSpan(
                  text: value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            style: const TextStyle(fontSize: 12, height: 1.3),
          ),
        ),
      ],
    ),
  );
}

class _LowStockTag extends StatelessWidget {
  const _LowStockTag({super.key, required this.left});
  final int left;

  @override
  Widget build(BuildContext context) => Text(
    'Only $left left',
    style: const TextStyle(
      fontSize: 11,
      height: 1.3,
      fontWeight: FontWeight.w700,
      color: AppColors.primaryDark,
    ),
  );
}

/// Calm, non-alarming notice for an item that changed (price, stock or
/// availability), in the muted language Product Details uses for sold out.
class _ReviewNotice extends StatelessWidget {
  const _ReviewNotice({
    required this.message,
    required this.busy,
    required this.onRefresh,
  });

  final String message;
  final bool busy;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(10, 8, 4, 4),
    decoration: BoxDecoration(
      color: AppColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(LucideIcons.info, size: 14, color: AppColors.slate),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: AppColors.textBody,
                ),
              ),
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: busy ? null : onRefresh,
            icon: const Icon(LucideIcons.refreshCw, size: 16),
            label: const Text('Refresh item'),
          ),
        ),
      ],
    ),
  );
}
