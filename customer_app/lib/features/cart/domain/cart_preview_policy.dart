import 'package:flutter/foundation.dart';

import '../../../core/commerce/commerce_models.dart';
import '../../../core/models/product_card_data.dart';
import '../../products/domain/models/product_details.dart';
import 'cart_models.dart';

class CartRuleViolation implements Exception {
  const CartRuleViolation(this.message);
  final String message;
}

abstract final class CartPreviewPolicy {
  static CartLine resolve(
    String productId,
    ProductDetails? details,
    CartOptions options,
  ) {
    if (details == null ||
        details.product.id != productId ||
        productId.trim().isEmpty ||
        details.product.store.id.trim().isEmpty ||
        (details.store != null &&
            details.store!.id != details.product.store.id)) {
      throw const CartRuleViolation(
        'This product or store is no longer available. Nothing was added.',
      );
    }
    if ((details.effectiveSizes.isNotEmpty && options.size == null) ||
        (details.effectiveColors.isNotEmpty && options.color == null)) {
      throw const CartRuleViolation(
        'Choose the available size and color options first.',
      );
    }
    final variant = details.findVariant(
      size: options.size,
      colorName: options.color,
      variantId: options.variantId,
    );
    if (variant == null ||
        variant.id.trim().isEmpty ||
        variant.productId != productId ||
        variant.size != options.size ||
        variant.colorName != options.color) {
      throw const CartRuleViolation(
        'This selection is no longer valid. Choose its size and color again.',
      );
    }
    if (variant.isUnavailable) {
      throw const CartRuleViolation(
        'This option is unavailable. Nothing was added to cart.',
      );
    }
    if (variant.availability == ProductCardAvailability.unknown ||
        variant.stockQuantity == null) {
      throw const CartRuleViolation(
        'Stock is unknown; nothing was added or purchased. Choose an available demo option.',
      );
    }
    if (!kDebugMode ||
        !details.isDemoData ||
        !(details.product.isDemoData || details.product.isSeedData)) {
      throw const CartRuleViolation(
        'Only explicitly labeled demo options can be saved locally; nothing was added or purchased.',
      );
    }
    if (variant.availability != ProductCardAvailability.available ||
        variant.stockQuantity! <= 0) {
      throw const CartRuleViolation(
        'This demo option has no available quantity. Nothing was added.',
      );
    }
    final money = variant.money ?? details.listing.money;
    if (money == null || money.currency != 'INR') {
      throw const CartRuleViolation(
        'A valid INR preview price is required. Nothing was added.',
      );
    }
    jsonInteger(money.unitMinor);
    jsonInteger(variant.stockQuantity);
    money.multiply(variant.stockQuantity!);
    return CartLine(details: details, variant: variant, quantity: 1);
  }

  /// Current catalog facts for durable guest carts; never creates variants.
  static CartLine resolveCurrent(
    String productId,
    ProductDetails? details,
    CartOptions options,
  ) {
    if (details == null ||
        details.product.id != productId ||
        details.offerId == null ||
        details.product.store.id.isEmpty ||
        (details.store != null &&
            details.store!.id != details.product.store.id)) {
      throw const CartRuleViolation(
        'This offer is unavailable. Your saved item was kept.',
      );
    }
    ProductVariant? variant;
    if (details.variants.isNotEmpty ||
        details.effectiveSizes.isNotEmpty ||
        details.effectiveColors.isNotEmpty) {
      variant = details.findVariant(
        size: options.size,
        colorName: options.color,
        variantId: options.variantId,
      );
      if (variant == null ||
          variant.productId != productId ||
          variant.size != options.size ||
          variant.colorName != options.color) {
        throw const CartRuleViolation(
          'This size or color is unavailable. Review this item.',
        );
      }
    } else if (options.variantId != null ||
        options.size != null ||
        options.color != null) {
      throw const CartRuleViolation(
        'This offer has no matching size or color.',
      );
    }
    final availability = variant?.availability ?? details.listing.availability;
    if (availability != ProductCardAvailability.available ||
        (variant != null && variant.stockQuantity == null)) {
      throw const CartRuleViolation(
        'Availability could not be verified. Refresh or remove this item.',
      );
    }
    final money = variant?.money ?? details.listing.money;
    if (money == null || money.currency != 'INR') {
      throw const CartRuleViolation('The current price could not be verified.');
    }
    final line = CartLine(details: details, variant: variant, quantity: 1);
    if (line.limit < 1) {
      throw const CartRuleViolation('This item is out of stock.');
    }
    money.multiply(line.limit);
    return line;
  }
}
