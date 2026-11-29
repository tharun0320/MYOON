import 'package:flutter/foundation.dart';

import '../../../core/commerce/commerce_models.dart';
import 'cart_models.dart';

enum CartDeliveryMethod { delivery, sameDayLocalDelivery }

/// Supplied pricing for one store and subtotal, never a widget-generated fee.
/// Null charges are unknown; an explicit zero means no applicable charge.
/// Future checkout must also validate quote expiry and delivery selection.
@immutable
class CartDeliveryQuote {
  const CartDeliveryQuote({
    required this.storeId,
    required this.subtotal,
    required this.deliveryFee,
    required this.tax,
    required this.otherCharges,
    required this.discount,
    this.method = CartDeliveryMethod.delivery,
  });

  final String storeId;
  final Money subtotal;
  final Money? deliveryFee, tax, otherCharges, discount;
  final CartDeliveryMethod method;
}

/// Read-only pricing projection. It never changes the shared cart or checkout.
@immutable
class CartOrderTotals {
  const CartOrderTotals._({required this.items, this.quote, this.total});

  final CartSummary items;
  final CartDeliveryQuote? quote;
  final Money? total;

  factory CartOrderTotals.forStore(StoreCart cart, {CartDeliveryQuote? quote}) {
    final items = cart.summary;
    final subtotal = items.subtotal;
    if (subtotal == null ||
        quote == null ||
        quote.storeId != cart.storeId ||
        quote.subtotal.currency != subtotal.currency ||
        quote.subtotal.unitMinor != subtotal.unitMinor) {
      return CartOrderTotals._(items: items);
    }
    final charges = [
      quote.deliveryFee,
      quote.tax,
      quote.otherCharges,
      quote.discount,
    ];
    try {
      jsonInteger(subtotal.unitMinor);
      for (final charge in charges.nonNulls) {
        if (charge.currency != subtotal.currency) {
          return CartOrderTotals._(items: items);
        }
        jsonInteger(charge.unitMinor);
      }
      Money? total;
      if (charges.every((charge) => charge != null)) {
        final minor = jsonInteger(
          subtotal.unitMinor +
              quote.deliveryFee!.unitMinor +
              quote.tax!.unitMinor +
              quote.otherCharges!.unitMinor -
              quote.discount!.unitMinor,
        );
        total = Money(currency: subtotal.currency, unitMinor: minor);
      }
      return CartOrderTotals._(items: items, quote: quote, total: total);
    } on FormatException {
      return CartOrderTotals._(items: items);
    }
  }
}
