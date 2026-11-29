import 'cart_item_card.dart';

export 'cart_item_card.dart';

/// Backward-compatible alias/subclass for [CartItemCard].
class CartLineRow extends CartItemCard {
  const CartLineRow({
    super.key,
    required super.line,
    required super.busy,
    required super.onQuantity,
    required super.onRemove,
    required super.onRefresh,
    super.pending,
  });
}
