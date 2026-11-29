import 'package:flutter/foundation.dart';

import '../../../core/commerce/commerce_models.dart';
import '../../cart/domain/cart_models.dart';

enum FulfillmentMethod { homeDelivery, storePickup }

enum CheckoutPaymentMethod { online, cashOnDelivery }

/// Eligibility describes preview controls, not a confirmed store offer.
@immutable
class CheckoutCapabilities {
  const CheckoutCapabilities({
    required this.deliveryPreview,
    required this.pickupPreview,
    required this.onlinePaymentPreview,
    required this.cashOnDeliveryPreview,
    this.isVerified = false,
  });

  final bool deliveryPreview;
  final bool pickupPreview;
  final bool onlinePaymentPreview;
  final bool cashOnDeliveryPreview;
  final bool isVerified;

  bool allowsFulfillment(FulfillmentMethod method) => switch (method) {
    FulfillmentMethod.homeDelivery => deliveryPreview,
    FulfillmentMethod.storePickup => false,
  };

  bool allowsPayment(
    FulfillmentMethod fulfillment,
    CheckoutPaymentMethod payment,
  ) =>
      allowsFulfillment(fulfillment) &&
      switch (payment) {
        CheckoutPaymentMethod.online => onlinePaymentPreview,
        CheckoutPaymentMethod.cashOnDelivery =>
          fulfillment == FulfillmentMethod.homeDelivery &&
              cashOnDeliveryPreview,
      };
}

@immutable
class DeliveryAddress {
  const DeliveryAddress({
    this.name = '',
    this.phone = '',
    this.line1 = '',
    this.line2 = '',
    this.city = '',
    this.region = '',
    this.postalCode = '',
  });

  final String name, phone, line1, line2, city, region, postalCode;

  DeliveryAddress copyWith({
    String? name,
    String? phone,
    String? line1,
    String? line2,
    String? city,
    String? region,
    String? postalCode,
  }) => DeliveryAddress(
    name: name ?? this.name,
    phone: phone ?? this.phone,
    line1: line1 ?? this.line1,
    line2: line2 ?? this.line2,
    city: city ?? this.city,
    region: region ?? this.region,
    postalCode: postalCode ?? this.postalCode,
  );

  Map<String, String> get errors {
    final result = <String, String>{};
    if (name.trim().isEmpty) result['name'] = 'Enter a contact name';
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(phone.trim())) {
      result['phone'] = 'Enter a valid 10-digit mobile number';
    }
    if (line1.trim().isEmpty) result['line1'] = 'Enter a street address';
    if (city.trim().isEmpty) result['city'] = 'Enter a city';
    if (region.trim().isEmpty) result['region'] = 'Enter a state';
    if (!RegExp(r'^[1-9]\d{5}$').hasMatch(postalCode.trim())) {
      result['postalCode'] = 'Enter a valid 6-digit PIN code';
    }
    for (final entry in <String, (String, int)>{
      'name': (name, 100),
      'line1': (line1, 200),
      'line2': (line2, 200),
      'city': (city, 100),
      'region': (region, 100),
    }.entries) {
      final (value, maximum) = entry.value;
      if (value.trim().length > maximum ||
          RegExp(r'[\x00-\x1F\x7F]').hasMatch(value)) {
        result[entry.key] =
            'Use at most $maximum characters without control characters';
      }
    }
    return result;
  }
}

/// Authoritative pricing contract. Null charges mean that a payable total is unknown.
@immutable
class CheckoutQuote {
  const CheckoutQuote({
    required this.storeId,
    required this.fulfillment,
    required this.subtotal,
    this.fulfillmentFee,
    this.tax,
    this.otherCharges,
    this.discount,
    this.authoritativeTotal,
    this.includedTax,
    this.cgst,
    this.sgst,
    this.igst,
    this.isSample = false,
  });

  final String storeId;
  final FulfillmentMethod fulfillment;
  final Money subtotal;
  final Money? fulfillmentFee, tax, otherCharges, discount;
  final Money? authoritativeTotal;
  final Money? includedTax;
  final Money? cgst;
  final Money? sgst;
  final Money? igst;
  final bool isSample;
}

@immutable
class CheckoutPricing {
  const CheckoutPricing._({required this.subtotal, this.quote, this.total});

  final Money? subtotal;
  final CheckoutQuote? quote;
  final Money? total;

  factory CheckoutPricing.forCart(
    StoreCart cart,
    FulfillmentMethod? fulfillment, {
    CheckoutQuote? quote,
  }) {
    final subtotal = cart.summary.subtotal;
    if (subtotal == null ||
        fulfillment != FulfillmentMethod.homeDelivery ||
        quote == null ||
        quote.storeId != cart.storeId ||
        quote.fulfillment != fulfillment ||
        quote.subtotal.currency != subtotal.currency ||
        quote.subtotal.unitMinor != subtotal.unitMinor) {
      return CheckoutPricing._(subtotal: subtotal);
    }
    final charges = [
      quote.fulfillmentFee,
      quote.tax,
      quote.otherCharges,
      quote.discount,
    ];
    try {
      for (final charge in charges.nonNulls) {
        if (charge.currency != subtotal.currency) {
          return CheckoutPricing._(subtotal: subtotal);
        }
        jsonInteger(charge.unitMinor);
      }
      if (quote.includedTax != null) {
        if (quote.includedTax!.currency != subtotal.currency) {
          return CheckoutPricing._(subtotal: subtotal);
        }
        jsonInteger(quote.includedTax!.unitMinor);
      }
      if (charges.any((charge) => charge == null)) {
        return CheckoutPricing._(subtotal: subtotal, quote: quote);
      }
      final minor =
          subtotal.unitMinor +
          quote.fulfillmentFee!.unitMinor +
          quote.tax!.unitMinor +
          quote.otherCharges!.unitMinor -
          quote.discount!.unitMinor;
      jsonInteger(minor);
      final authoritative = quote.authoritativeTotal;
      if (authoritative != null) jsonInteger(authoritative.unitMinor);
      if (authoritative != null &&
          (authoritative.currency != subtotal.currency ||
              authoritative.unitMinor != minor)) {
        return CheckoutPricing._(subtotal: subtotal);
      }
      return CheckoutPricing._(
        subtotal: subtotal,
        quote: quote,
        total:
            authoritative ??
            Money(currency: subtotal.currency, unitMinor: jsonInteger(minor)),
      );
    } on FormatException {
      return CheckoutPricing._(subtotal: subtotal);
    }
  }
}
