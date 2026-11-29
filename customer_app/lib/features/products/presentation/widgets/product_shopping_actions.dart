import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/commerce/commerce_models.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/animated_add_to_cart_button.dart';
import 'animated_buy_now_button.dart';
import 'product_details_style.dart';

/// Bottom purchase bar. Add to Cart is the working action (the local preview
/// cart); Buy Now keeps its place but is shown disabled as "Coming soon"
/// because checkout does not exist yet.
class ProductShoppingActions extends StatelessWidget {
  const ProductShoppingActions({
    super.key,
    required this.money,
    required this.onAdd,
    required this.onBuy,
    this.disabled = false,
    this.localCartPreview = false,
    this.checkoutAvailable = false,
    this.onBuyPreview,
    this.buyPreviewKey,
  });
  final Money? money;

  /// Validates and adds; true only when an item was really added (drives
  /// the success animation).
  final Future<bool> Function() onAdd;
  final VoidCallback onBuy;
  final bool disabled;
  final bool localCartPreview;

  /// No checkout yet: Buy Now stays visible but cannot be pressed.
  final bool checkoutAvailable;
  final bool Function()? onBuyPreview;
  final Key? buyPreviewKey;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: AppColors.surface,
      border: Border(top: BorderSide(color: AppColors.border)),
      boxShadow: [
        BoxShadow(
          color: AppColors.shadowSm,
          blurRadius: 20,
          offset: Offset(0, -4),
        ),
      ],
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (disabled || !localCartPreview) ...[
              Text(
                disabled
                    ? 'This product option is unavailable'
                    : 'Cart and checkout are not available yet',
                key: const ValueKey('product-action-note'),
                textAlign: TextAlign.center,
                style: ProductDetailsStyle.text(11.5, color: AppColors.slate),
              ),
              const SizedBox(height: 8),
            ],
            LayoutBuilder(
              builder: (context, constraints) {
                final add = AnimatedAddToCartButton(
                  buttonKey: const ValueKey('product-add-cart'),
                  onAdd: disabled ? null : onAdd,
                );
                final canBuy = checkoutAvailable && !disabled && money != null;
                final preview = onBuyPreview;
                final buy = preview != null
                    ? AnimatedBuyNowButton(
                        key: buyPreviewKey,
                        validate: preview,
                      )
                    : Semantics(
                        label: canBuy
                            ? null
                            : 'Buy Now, checkout coming soon, unavailable',
                        child: _button(
                          label: canBuy
                              ? 'Buy Now · ${money!.formatted}'
                              : 'Buy Now · Coming soon',
                          icon: canBuy ? LucideIcons.arrowRight : null,
                          background: AppColors.lavenderTint,
                          foreground: AppColors.primary,
                          onTap: canBuy ? onBuy : null,
                          key: const ValueKey('product-buy-now'),
                        ),
                      );
                return constraints.maxWidth < 340 &&
                        MediaQuery.textScalerOf(context).scale(1) > 1.3
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [add, const SizedBox(height: 8), buy],
                      )
                    : Row(
                        children: [
                          Expanded(flex: 10, child: add),
                          const SizedBox(width: 10),
                          Expanded(flex: 14, child: buy),
                        ],
                      );
              },
            ),
          ],
        ),
      ),
    ),
  );

  Widget _button({
    required String label,
    required IconData? icon,
    required Color background,
    required Color foreground,
    required VoidCallback? onTap,
    required Key key,
  }) => FilledButton(
    key: key,
    onPressed: onTap,
    style: FilledButton.styleFrom(
      backgroundColor: background,
      foregroundColor: foreground,
      disabledBackgroundColor: AppColors.surfaceMuted,
      disabledForegroundColor: AppColors.textMuted,
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    child: Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 4,
      children: [
        if (icon != null)
          Icon(
            icon,
            size: 18,
            color: onTap == null
                ? AppColors.textMuted
                : icon == LucideIcons.shoppingCart
                ? AppColors.secondary
                : foreground,
          ),
        Text(
          label,
          textAlign: TextAlign.center,
          style: ProductDetailsStyle.text(
            icon == null ? 12 : 14,
            weight: FontWeight.w600,
            color: onTap == null ? AppColors.textMuted : foreground,
          ),
        ),
      ],
    ),
  );
}
