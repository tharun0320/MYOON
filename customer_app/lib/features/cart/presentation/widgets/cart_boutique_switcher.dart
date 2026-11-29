import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/widgets/animated_number.dart';
import '../../../../core/widgets/store_logo.dart';
import '../../domain/cart_models.dart';

/// "Your Stores": a compact, horizontally scrolling row of store pills for
/// choosing which store cart is shown. Owns no cart state; shown only when
/// there are two or more store carts. Any number of stores fits one row.
class CartBoutiqueSwitcher extends StatelessWidget {
  const CartBoutiqueSwitcher({
    super.key,
    required this.stores,
    required this.selectedStoreId,
    required this.busy,
    required this.onSelected,
  });

  final List<StoreCart> stores;
  final String? selectedStoreId;
  final bool busy;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    if (stores.length < 2) return const SizedBox.shrink();
    final totalItems = stores.fold<int>(
      0,
      (sum, cart) => sum + cart.summary.totalQuantity,
    );
    const muted = TextStyle(
      fontSize: 12,
      height: 1.4,
      fontWeight: FontWeight.w600,
      color: AppColors.textBody,
    );
    return Column(
      key: const Key('cart-store-switcher'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Separate pieces so long or large text wraps instead of overflowing.
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          runSpacing: 2,
          children: [
            const Padding(
              padding: EdgeInsets.only(right: 4),
              child: Text(
                'Your Stores',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Text('${stores.length} stores ·', style: muted),
            AnimatedNumber.count(
              totalItems,
              suffix: totalItems == 1 ? ' item' : ' items',
              style: muted,
            ),
          ],
        ),
        const SizedBox(height: 8),
        // A pill never exceeds 80% of the available width, so the next
        // store always peeks in and long names ellipsize.
        LayoutBuilder(
          builder: (context, box) {
            final pillMax = box.maxWidth.isFinite ? box.maxWidth * .8 : 320.0;
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var index = 0; index < stores.length; index++) ...[
                    if (index > 0) const SizedBox(width: 8),
                    _StorePill(
                      cart: stores[index],
                      selected: stores[index].storeId == selectedStoreId,
                      busy: busy,
                      maxWidth: pillMax,
                      onTap: () => onSelected(stores[index].storeId),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _StorePill extends StatelessWidget {
  const _StorePill({
    required this.cart,
    required this.selected,
    required this.busy,
    required this.maxWidth,
    required this.onTap,
  });

  final StoreCart cart;
  final bool selected;
  final bool busy;
  final double maxWidth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final count = cart.summary.totalQuantity;
    return Semantics(
      button: true,
      selected: selected,
      label: '${cart.name}, $count ${count == 1 ? 'item' : 'items'}',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: AppMotion.of(context),
        curve: AppMotion.curve,
        constraints: BoxConstraints(maxWidth: maxWidth),
        decoration: BoxDecoration(
          color: selected ? AppColors.lavenderTint : AppColors.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: ValueKey('cart-store-${cart.storeId}'),
            borderRadius: BorderRadius.circular(24),
            onTap: busy || selected ? null : onTap,
            // The tap target itself is at least 48 dp tall.
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StoreLogo(
                      logoUrl: cart.lines.first.details.store?.logoUrl,
                      size: 28,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        cart.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.3,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: selected
                              ? AppColors.primaryDark
                              : AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.primary
                            : AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: AnimatedNumber.count(
                        count,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.3,
                          fontWeight: FontWeight.w700,
                          color: selected
                              ? AppColors.onPrimary
                              : AppColors.textBody,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
