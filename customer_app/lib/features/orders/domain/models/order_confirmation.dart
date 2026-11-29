import 'package:flutter/foundation.dart';

import '../../../../core/commerce/commerce_models.dart';
import '../../../checkout/domain/checkout_models.dart';

@immutable
class ConfirmationItem {
  const ConfirmationItem({
    required this.storeId,
    required this.productId,
    required this.variantId,
    required this.name,
    required this.quantity,
    this.image,
    this.size,
    this.color,
    this.unitPrice,
  });

  final String storeId, productId, variantId, name;
  final int quantity;
  final String? image, size, color;
  final Money? unitPrice;

  Money? get lineTotal => unitPrice == null
      ? null
      : Money(
          currency: unitPrice!.currency,
          unitMinor: jsonInteger(unitPrice!.multiply(quantity)),
        );
}

/// Future read-only mapping contract for a backend-confirmed order record.
/// Implementations must obtain reference, status and dates from that record.
abstract interface class ConfirmedOrderRecord {
  String get reference;
  String get storeId;
  String get storeName;
  String? get pickupAddress;
  List<ConfirmationItem> get items;
  FulfillmentMethod get fulfillment;
  DeliveryAddress? get deliveryAddress;
  CheckoutPaymentMethod? get paymentMethod;
  String? get paymentStatus;
  String? get fulfillmentStatus;
  String? get orderStatus;
  DateTime? get placedAt;
  CheckoutQuote? get quote;
}

/// Display data only; it has no Cart, checkout submission or payment actions.
@immutable
class OrderConfirmationViewModel {
  OrderConfirmationViewModel.preview({
    required this.storeId,
    required this.storeName,
    required List<ConfirmationItem> items,
    required this.fulfillment,
    this.pickupAddress,
    this.deliveryAddress,
    this.paymentMethod,
    this.quote,
  }) : items = List.unmodifiable(items),
       isPreview = true,
       reference = null,
       placedAt = null,
       orderStatus = null,
       paymentStatus = null,
       fulfillmentStatus = null {
    _validateItems();
  }

  OrderConfirmationViewModel.fromRecord(ConfirmedOrderRecord record)
    : storeId = record.storeId,
      storeName = record.storeName,
      items = List.unmodifiable(record.items),
      fulfillment = record.fulfillment,
      pickupAddress = record.pickupAddress,
      deliveryAddress = record.deliveryAddress,
      paymentMethod = record.paymentMethod,
      quote = record.quote,
      isPreview = false,
      reference = record.reference,
      placedAt = record.placedAt,
      orderStatus = record.orderStatus,
      paymentStatus = record.paymentStatus,
      fulfillmentStatus = record.fulfillmentStatus {
    if (record.reference.trim().isEmpty) {
      throw ArgumentError('A confirmed record requires its real reference');
    }
    _validateItems();
  }

  final String storeId, storeName;
  final List<ConfirmationItem> items;
  final FulfillmentMethod fulfillment;
  final String? pickupAddress;
  final DeliveryAddress? deliveryAddress;
  final CheckoutPaymentMethod? paymentMethod;
  final CheckoutQuote? quote;
  final bool isPreview;
  final String? reference, orderStatus, paymentStatus, fulfillmentStatus;
  final DateTime? placedAt;

  void _validateItems() {
    final identities = <(String, String)>{};
    if (storeId.trim().isEmpty || items.isEmpty) {
      throw ArgumentError('Confirmation requires a boutique and items');
    }
    for (final item in items) {
      if (item.storeId != storeId ||
          item.productId.trim().isEmpty ||
          item.variantId.trim().isEmpty ||
          item.quantity < 1 ||
          !identities.add((item.productId, item.variantId))) {
        throw ArgumentError('Confirmation items must belong to one boutique');
      }
    }
  }

  ConfirmationAmounts get amounts => ConfirmationAmounts.forConfirmation(this);
}

@immutable
class ConfirmationAmounts {
  const ConfirmationAmounts._({this.subtotal, this.quote, this.total});
  final Money? subtotal, total;
  final CheckoutQuote? quote;

  factory ConfirmationAmounts.forConfirmation(OrderConfirmationViewModel data) {
    try {
      final currencies = data.items
          .map((item) => item.unitPrice?.currency)
          .toSet();
      if (currencies.length != 1 || currencies.contains(null)) {
        return const ConfirmationAmounts._();
      }
      final minor = data.items.fold<int>(
        0,
        (sum, item) => jsonInteger(sum + item.lineTotal!.unitMinor),
      );
      final subtotal = Money(currency: currencies.single!, unitMinor: minor);
      final quote = data.quote;
      if (quote == null ||
          quote.storeId != data.storeId ||
          quote.fulfillment != data.fulfillment ||
          quote.subtotal.currency != subtotal.currency ||
          quote.subtotal.unitMinor != minor) {
        return ConfirmationAmounts._(subtotal: subtotal);
      }
      final charges = [
        quote.fulfillmentFee,
        quote.tax,
        quote.otherCharges,
        quote.discount,
      ];
      for (final charge in charges.nonNulls) {
        if (charge.currency != subtotal.currency) {
          return ConfirmationAmounts._(subtotal: subtotal);
        }
        jsonInteger(charge.unitMinor);
      }
      Money? total;
      if (!data.isPreview &&
          !quote.isSample &&
          charges.every((charge) => charge != null)) {
        total = Money(
          currency: subtotal.currency,
          unitMinor: jsonInteger(
            minor +
                quote.fulfillmentFee!.unitMinor +
                quote.tax!.unitMinor +
                quote.otherCharges!.unitMinor -
                quote.discount!.unitMinor,
          ),
        );
      }
      return ConfirmationAmounts._(
        subtotal: subtotal,
        quote: quote,
        total: total,
      );
    } on FormatException {
      return const ConfirmationAmounts._();
    }
  }
}
