import 'package:flutter/foundation.dart';

import '../../../core/commerce/commerce_models.dart';
import 'checkout_models.dart';

enum CheckoutQuoteStatus {
  ready,
  addressRequired,
  cartEmpty,
  deliveryUnavailable,
  deliveryPolicyUnavailable,
  minimumOrderNotMet,
  stockChanged,
  priceChanged,
  taxConfigurationIncomplete,
  chargesConfigurationIncomplete,
  quoteExpired,
  quoteInvalidated,
  quoteUnavailable,
  requestConflict,
  retryableConflict,
  unauthorized,
  unknown;

  static CheckoutQuoteStatus fromWire(String? wire) => switch (wire) {
    'READY' => CheckoutQuoteStatus.ready,
    'ADDRESS_REQUIRED' => CheckoutQuoteStatus.addressRequired,
    'CART_EMPTY' => CheckoutQuoteStatus.cartEmpty,
    'DELIVERY_UNAVAILABLE' => CheckoutQuoteStatus.deliveryUnavailable,
    'DELIVERY_POLICY_UNAVAILABLE' =>
      CheckoutQuoteStatus.deliveryPolicyUnavailable,
    'MINIMUM_ORDER_NOT_MET' => CheckoutQuoteStatus.minimumOrderNotMet,
    'STOCK_CHANGED' => CheckoutQuoteStatus.stockChanged,
    'PRICE_CHANGED' => CheckoutQuoteStatus.priceChanged,
    'TAX_CONFIGURATION_INCOMPLETE' =>
      CheckoutQuoteStatus.taxConfigurationIncomplete,
    'CHARGES_CONFIGURATION_INCOMPLETE' =>
      CheckoutQuoteStatus.chargesConfigurationIncomplete,
    'QUOTE_EXPIRED' => CheckoutQuoteStatus.quoteExpired,
    'QUOTE_INVALIDATED' => CheckoutQuoteStatus.quoteInvalidated,
    'QUOTE_UNAVAILABLE' => CheckoutQuoteStatus.quoteUnavailable,
    'REQUEST_CONFLICT' => CheckoutQuoteStatus.requestConflict,
    'RETRYABLE_CONFLICT' => CheckoutQuoteStatus.retryableConflict,
    'UNAUTHORIZED' => CheckoutQuoteStatus.unauthorized,
    _ => CheckoutQuoteStatus.unknown,
  };

  String get wireName => switch (this) {
    CheckoutQuoteStatus.ready => 'READY',
    CheckoutQuoteStatus.addressRequired => 'ADDRESS_REQUIRED',
    CheckoutQuoteStatus.cartEmpty => 'CART_EMPTY',
    CheckoutQuoteStatus.deliveryUnavailable => 'DELIVERY_UNAVAILABLE',
    CheckoutQuoteStatus.deliveryPolicyUnavailable =>
      'DELIVERY_POLICY_UNAVAILABLE',
    CheckoutQuoteStatus.minimumOrderNotMet => 'MINIMUM_ORDER_NOT_MET',
    CheckoutQuoteStatus.stockChanged => 'STOCK_CHANGED',
    CheckoutQuoteStatus.priceChanged => 'PRICE_CHANGED',
    CheckoutQuoteStatus.taxConfigurationIncomplete =>
      'TAX_CONFIGURATION_INCOMPLETE',
    CheckoutQuoteStatus.chargesConfigurationIncomplete =>
      'CHARGES_CONFIGURATION_INCOMPLETE',
    CheckoutQuoteStatus.quoteExpired => 'QUOTE_EXPIRED',
    CheckoutQuoteStatus.quoteInvalidated => 'QUOTE_INVALIDATED',
    CheckoutQuoteStatus.quoteUnavailable => 'QUOTE_UNAVAILABLE',
    CheckoutQuoteStatus.requestConflict => 'REQUEST_CONFLICT',
    CheckoutQuoteStatus.retryableConflict => 'RETRYABLE_CONFLICT',
    CheckoutQuoteStatus.unauthorized => 'UNAUTHORIZED',
    CheckoutQuoteStatus.unknown => 'UNKNOWN',
  };
}

@immutable
class GstBreakdown {
  const GstBreakdown({
    required this.taxIncludedInSubtotalPaise,
    required this.addedGoodsTaxPaise,
    required this.cgstPaise,
    required this.sgstPaise,
    required this.igstPaise,
    required this.deliveryTaxPaise,
    required this.deliveryCgstPaise,
    required this.deliverySgstPaise,
    required this.deliveryIgstPaise,
    required this.totalTaxInformationalPaise,
  });

  final int taxIncludedInSubtotalPaise;
  final int addedGoodsTaxPaise;
  final int cgstPaise;
  final int sgstPaise;
  final int igstPaise;
  final int deliveryTaxPaise;
  final int deliveryCgstPaise;
  final int deliverySgstPaise;
  final int deliveryIgstPaise;
  final int totalTaxInformationalPaise;

  factory GstBreakdown.fromJson(Map<String, dynamic> json) {
    return GstBreakdown(
      taxIncludedInSubtotalPaise: jsonInteger(
        json['tax_included_in_subtotal_paise'],
      ),
      addedGoodsTaxPaise: jsonInteger(json['added_goods_tax_paise']),
      cgstPaise: jsonInteger(json['cgst_paise']),
      sgstPaise: jsonInteger(json['sgst_paise']),
      igstPaise: jsonInteger(json['igst_paise']),
      deliveryTaxPaise: jsonInteger(json['delivery_tax_paise']),
      deliveryCgstPaise: jsonInteger(json['delivery_cgst_paise']),
      deliverySgstPaise: jsonInteger(json['delivery_sgst_paise']),
      deliveryIgstPaise: jsonInteger(json['delivery_igst_paise']),
      totalTaxInformationalPaise: jsonInteger(
        json['total_tax_informational_paise'],
      ),
    );
  }
}

@immutable
class HsnLineQuote {
  const HsnLineQuote({
    required this.productId,
    this.variantId,
    required this.offerId,
    required this.hsnCode,
    required this.quantity,
    required this.unitPricePaise,
    required this.lineTotalPaise,
    required this.taxRateBasisPoints,
    required this.isTaxInclusive,
    required this.taxableValuePaise,
    required this.taxPaise,
    required this.cgstPaise,
    required this.sgstPaise,
    required this.igstPaise,
  });

  final String productId;
  final String? variantId;
  final String offerId;
  final String hsnCode;
  final int quantity;
  final int unitPricePaise;
  final int lineTotalPaise;
  final int taxRateBasisPoints;
  final bool isTaxInclusive;
  final int taxableValuePaise;
  final int taxPaise;
  final int cgstPaise;
  final int sgstPaise;
  final int igstPaise;

  factory HsnLineQuote.fromJson(Map<String, dynamic> json) {
    return HsnLineQuote(
      productId: (json['product_id'] as String?) ?? '',
      variantId: json['variant_id'] as String?,
      offerId: (json['offer_id'] as String?) ?? '',
      hsnCode: (json['hsn_code'] as String?) ?? '',
      quantity: jsonInteger(json['quantity']),
      unitPricePaise: jsonInteger(json['unit_price_paise']),
      lineTotalPaise: jsonInteger(json['line_total_paise']),
      taxRateBasisPoints: jsonInteger(json['tax_rate_basis_points']),
      isTaxInclusive: (json['is_tax_inclusive'] as bool?) ?? true,
      taxableValuePaise: jsonInteger(json['taxable_value_paise']),
      taxPaise: jsonInteger(json['tax_paise']),
      cgstPaise: jsonInteger(json['cgst_paise']),
      sgstPaise: jsonInteger(json['sgst_paise']),
      igstPaise: jsonInteger(json['igst_paise']),
    );
  }
}

@immutable
class ServerQuotePricing {
  const ServerQuotePricing({
    required this.subtotalPaise,
    required this.fulfillmentFeePaise,
    required this.gstBreakdown,
    required this.otherChargesPaise,
    required this.discountPaise,
    this.totalPayablePaise,
    required this.taxModel,
    this.isFreeDelivery = false,
    this.currency = 'INR',
    this.freeDeliveryThresholdPaise,
    this.deliveryFeeDiscountPaise = 0,
    this.deliveryFeeWaiverReason,
  });

  final int subtotalPaise;
  final int fulfillmentFeePaise;
  final GstBreakdown gstBreakdown;
  final int otherChargesPaise;
  final int discountPaise;
  final int? totalPayablePaise;
  final String taxModel;
  final bool isFreeDelivery;
  final String currency;
  final int? freeDeliveryThresholdPaise;
  final int deliveryFeeDiscountPaise;
  final String? deliveryFeeWaiverReason;

  /// Only exclusive delivery tax increases the payable delivery charge.
  int get taxPaise =>
      gstBreakdown.addedGoodsTaxPaise +
      (taxModel == 'exclusive' ? gstBreakdown.deliveryTaxPaise : 0);
  int get taxIncludedInSubtotalPaise => gstBreakdown.taxIncludedInSubtotalPaise;

  factory ServerQuotePricing.fromJson(Map<String, dynamic> json) {
    return ServerQuotePricing(
      subtotalPaise: jsonInteger(json['subtotal_paise']),
      fulfillmentFeePaise: jsonInteger(json['delivery_fee_paise']),
      gstBreakdown: GstBreakdown.fromJson(json),
      otherChargesPaise: jsonInteger(json['other_charges_paise']),
      discountPaise: jsonInteger(json['discount_paise']),
      totalPayablePaise: jsonInteger(json['total_payable_paise']),
      taxModel: jsonString(json['tax_model']),
      isFreeDelivery: (json['is_free_delivery'] as bool?) ?? false,
      currency: jsonString(json['currency']),
      freeDeliveryThresholdPaise: json['free_delivery_threshold_paise'] == null
          ? null
          : jsonInteger(json['free_delivery_threshold_paise']),
      deliveryFeeDiscountPaise: jsonInteger(
        json['delivery_fee_discount_paise'],
      ),
      deliveryFeeWaiverReason: json['delivery_fee_waiver_reason'] as String?,
    );
  }

  bool get isReconciled {
    final gst = gstBreakdown;
    try {
      for (final amount in [
        subtotalPaise,
        fulfillmentFeePaise,
        otherChargesPaise,
        discountPaise,
        totalPayablePaise,
        gst.taxIncludedInSubtotalPaise,
        gst.addedGoodsTaxPaise,
        gst.cgstPaise,
        gst.sgstPaise,
        gst.igstPaise,
        gst.deliveryTaxPaise,
        gst.deliveryCgstPaise,
        gst.deliverySgstPaise,
        gst.deliveryIgstPaise,
        gst.totalTaxInformationalPaise,
      ]) {
        jsonInteger(amount);
      }
      if (currency != 'INR' ||
          !const ['inclusive', 'exclusive', 'exempt'].contains(taxModel)) {
        return false;
      }
      if (gst.cgstPaise + gst.sgstPaise + gst.igstPaise !=
              gst.taxIncludedInSubtotalPaise + gst.addedGoodsTaxPaise ||
          gst.deliveryCgstPaise +
                  gst.deliverySgstPaise +
                  gst.deliveryIgstPaise !=
              gst.deliveryTaxPaise ||
          gst.totalTaxInformationalPaise !=
              gst.taxIncludedInSubtotalPaise +
                  gst.addedGoodsTaxPaise +
                  gst.deliveryTaxPaise ||
          gst.taxIncludedInSubtotalPaise > subtotalPaise) {
        return false;
      }
      if (taxModel == 'inclusive' &&
          (gst.addedGoodsTaxPaise != 0 ||
              gst.deliveryTaxPaise > fulfillmentFeePaise)) {
        return false;
      }
      if (taxModel == 'exclusive' && gst.taxIncludedInSubtotalPaise != 0) {
        return false;
      }
      if (taxModel == 'exempt' &&
          (gst.taxIncludedInSubtotalPaise != 0 ||
              gst.addedGoodsTaxPaise != 0)) {
        return false;
      }
      return jsonInteger(
            subtotalPaise +
                fulfillmentFeePaise +
                taxPaise +
                otherChargesPaise -
                discountPaise,
          ) ==
          totalPayablePaise;
    } on FormatException {
      return false;
    }
  }
}

@immutable
class DeliveryEstimate {
  const DeliveryEstimate({
    required this.postalCode,
    required this.minDays,
    required this.maxDays,
  });

  final String postalCode;
  final int minDays;
  final int maxDays;

  factory DeliveryEstimate.fromJson(Map<String, dynamic> json) {
    return DeliveryEstimate(
      postalCode: (json['postal_code'] as String?) ?? '',
      minDays: jsonInteger(json['min_days']),
      maxDays: jsonInteger(json['max_days']),
    );
  }
}

@immutable
class AffectedItem {
  const AffectedItem({
    required this.productId,
    this.variantId,
    this.productName,
    this.requestedQuantity,
    this.reason,
    this.observedPricePaise,
    this.currentPricePaise,
  });

  final String productId;
  final String? variantId;
  final String? productName;
  final int? requestedQuantity;
  final String? reason;
  final int? observedPricePaise;
  final int? currentPricePaise;

  factory AffectedItem.fromJson(Map<String, dynamic> json) {
    return AffectedItem(
      productId: (json['product_id'] as String?) ?? '',
      variantId: json['variant_id'] as String?,
      productName: json['product_name'] as String?,
      requestedQuantity: json['requested_quantity'] == null
          ? null
          : jsonInteger(json['requested_quantity']),
      reason: json['reason'] as String?,
      observedPricePaise: json['observed_price_paise'] == null
          ? null
          : jsonInteger(json['observed_price_paise']),
      currentPricePaise: json['current_price_paise'] == null
          ? null
          : jsonInteger(json['current_price_paise']),
    );
  }
}

@immutable
class ServerCheckoutQuote {
  const ServerCheckoutQuote({
    required this.status,
    required this.storeId,
    this.contractVersion = 1,
    this.reasonCode,
    this.quoteId,
    this.requestId,
    this.addressId,
    this.postalCode,
    this.destinationStateCode,
    this.sellerStateCode,
    this.isInterstate = false,
    this.pricing,
    this.deliveryEstimate,
    this.lines = const [],
    this.reason,
    this.affectedItems = const [],
    this.expiresAt,
    this.serverTime,
    this.createdAt,
    this.lifecycle,
    this.usableUntil,
    this.wireStatus,
    this.correlationId,
    this.isSample = false,
    this.retryable = false,
  });

  final CheckoutQuoteStatus status;
  final String storeId;
  final int contractVersion;
  final String? reasonCode;
  final String? quoteId;
  final String? requestId;
  final String? addressId;
  final String? postalCode;
  final String? destinationStateCode;
  final String? sellerStateCode;
  final bool isInterstate;
  final ServerQuotePricing? pricing;
  final DeliveryEstimate? deliveryEstimate;
  final List<HsnLineQuote> lines;
  final String? reason;
  final List<AffectedItem> affectedItems;
  final DateTime? expiresAt;
  final DateTime? serverTime;
  final DateTime? createdAt;
  final String? lifecycle;

  /// Conservative local deadline, anchored before transport starts.
  final DateTime? usableUntil;
  final String? wireStatus;
  final String? correlationId;
  final bool isSample;
  final bool retryable;

  bool get isReady => isReadyAt(DateTime.now().toUtc());

  bool isReadyAt(DateTime now) =>
      status == CheckoutQuoteStatus.ready &&
      contractVersion == 1 &&
      isCheckoutUuid(quoteId) &&
      isCheckoutUuid(requestId) &&
      isCheckoutUuid(addressId) &&
      storeId.isNotEmpty &&
      lifecycle == 'CURRENT' &&
      pricing?.isReconciled == true &&
      createdAt != null &&
      serverTime != null &&
      expiresAt != null &&
      !createdAt!.isAfter(serverTime!) &&
      expiresAt!.isAfter(serverTime!) &&
      expiresAt!.isAfter(now) &&
      (usableUntil ?? expiresAt!).isAfter(now);

  bool matches({
    required String expectedStoreId,
    required String expectedAddressId,
    required String expectedRequestId,
    String? expectedQuoteId,
  }) =>
      storeId == expectedStoreId &&
      addressId == expectedAddressId &&
      requestId == expectedRequestId &&
      (expectedQuoteId == null || quoteId == expectedQuoteId);

  CheckoutQuote? toCheckoutQuote() {
    if (!isReady || pricing == null) return null;
    final totalCgst =
        pricing!.gstBreakdown.cgstPaise + pricing!.gstBreakdown.deliveryCgstPaise;
    final totalSgst =
        pricing!.gstBreakdown.sgstPaise + pricing!.gstBreakdown.deliverySgstPaise;
    final totalIgst =
        pricing!.gstBreakdown.igstPaise + pricing!.gstBreakdown.deliveryIgstPaise;
    final infoTax = pricing!.gstBreakdown.totalTaxInformationalPaise;
    return CheckoutQuote(
      storeId: storeId,
      fulfillment: FulfillmentMethod.homeDelivery,
      subtotal: Money(
        currency: pricing!.currency,
        unitMinor: pricing!.subtotalPaise,
      ),
      fulfillmentFee: Money(
        currency: pricing!.currency,
        unitMinor: pricing!.fulfillmentFeePaise,
      ),
      tax: Money(currency: pricing!.currency, unitMinor: pricing!.taxPaise),
      otherCharges: Money(
        currency: pricing!.currency,
        unitMinor: pricing!.otherChargesPaise,
      ),
      discount: Money(
        currency: pricing!.currency,
        unitMinor: pricing!.discountPaise,
      ),
      authoritativeTotal: Money(
        currency: pricing!.currency,
        unitMinor: pricing!.totalPayablePaise!,
      ),
      includedTax: infoTax > 0
          ? Money(currency: pricing!.currency, unitMinor: infoTax)
          : null,
      cgst: totalCgst > 0
          ? Money(currency: pricing!.currency, unitMinor: totalCgst)
          : null,
      sgst: totalSgst > 0
          ? Money(currency: pricing!.currency, unitMinor: totalSgst)
          : null,
      igst: totalIgst > 0
          ? Money(currency: pricing!.currency, unitMinor: totalIgst)
          : null,
      isSample: isSample,
    );
  }

  factory ServerCheckoutQuote.fromJson(
    Map<String, dynamic> json, {
    String? fallbackStoreId,
    String? expectedStoreId,
    String? expectedAddressId,
    String? expectedRequestId,
    String? expectedQuoteId,
    DateTime? receivedAt,
    DateTime? requestStartedAt,
  }) {
    final rawStatus = json['status'];
    final status = CheckoutQuoteStatus.fromWire(
      rawStatus is String ? rawStatus : null,
    );
    final boundedStatus =
        rawStatus is String &&
            RegExp(r'^[A-Z][A-Z0-9_]{0,63}$').hasMatch(rawStatus)
        ? rawStatus
        : null;
    final correlation = isCheckoutUuid(json['correlation_id'])
        ? json['correlation_id'] as String
        : null;
    final store = json['store_id'] is String
        ? json['store_id'] as String
        : fallbackStoreId ?? '';
    ServerCheckoutQuote unavailable(CheckoutQuoteStatus value) =>
        ServerCheckoutQuote(
          status: value,
          storeId: store,
          wireStatus: boundedStatus,
          correlationId: correlation,
          reason: value == CheckoutQuoteStatus.quoteExpired
              ? 'Quote expired. Refresh the quote.'
              : 'Unable to confirm delivery quote. Please refresh.',
          retryable: json['retryable'] == true,
          affectedItems: _readAffectedItems(json['affected_items']),
        );
    // Unknown/non-READY responses never parse or retain leftover pricing.
    if (status != CheckoutQuoteStatus.ready) return unavailable(status);
    try {
      final version = jsonInteger(json['contract_version']);
      final created = _quoteDate(json['created_at']);
      final server = _quoteDate(json['server_time']);
      final expires = _quoteDate(json['expires_at']);
      receivedAt ??= DateTime.now().toUtc();
      requestStartedAt ??= receivedAt;
      // A client behind the server still expires after at most the server's
      // remaining lifetime; a client ahead can reject early, never late.
      final anchoredExpiry = requestStartedAt.add(expires.difference(server));
      final deadline = expires.isBefore(anchoredExpiry)
          ? expires
          : anchoredExpiry;
      final quote = ServerCheckoutQuote(
        status: status,
        contractVersion: version,
        storeId: jsonString(json['store_id']),
        quoteId: _uuid(json['quote_id']),
        requestId: _uuid(json['request_id']),
        addressId: _uuid(json['address_id']),
        createdAt: created,
        serverTime: server,
        expiresAt: expires,
        lifecycle: jsonString(json['lifecycle']),
        usableUntil: deadline,
        wireStatus: boundedStatus,
        correlationId: correlation,
        pricing: ServerQuotePricing.fromJson(jsonObject(json['pricing'])),
        postalCode: _optionalString(
          json['destination_postal_code'] ?? json['postal_code'],
        ),
        destinationStateCode: _optionalString(json['destination_state_code']),
        sellerStateCode: _optionalString(json['seller_state_code']),
        isInterstate: json['is_interstate'] == true,
        deliveryEstimate: _readDeliveryEstimate(json['delivery_estimate']),
        lines: json['lines'] == null
            ? const []
            : jsonList(json['lines'], HsnLineQuote.fromJson),
      );
      if (!quote.isReadyAt(receivedAt) ||
          (expectedStoreId != null && quote.storeId != expectedStoreId) ||
          (expectedAddressId != null && quote.addressId != expectedAddressId) ||
          (expectedRequestId != null && quote.requestId != expectedRequestId) ||
          (expectedQuoteId != null && quote.quoteId != expectedQuoteId)) {
        return unavailable(CheckoutQuoteStatus.quoteInvalidated);
      }
      return quote;
    } on Object {
      return unavailable(CheckoutQuoteStatus.quoteInvalidated);
    }
  }
}

bool isCheckoutUuid(Object? value) =>
    value is String &&
    RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(value);

String _uuid(Object? value) {
  if (!isCheckoutUuid(value)) {
    throw const FormatException('Invalid quote identity');
  }
  return value as String;
}

String? _optionalString(Object? value) => value is String ? value : null;

DateTime _quoteDate(Object? value) {
  if (value is! String ||
      !RegExp(
        r'^\d{4}-(0[1-9]|1[0-2])-([0-2]\d|3[01])T([01]\d|2[0-3]):[0-5]\d:[0-5]\d(?:\.\d+)?(?:Z|[+-](?:[01]\d|2[0-3]):[0-5]\d)$',
      ).hasMatch(value)) {
    throw const FormatException('Invalid quote timestamp');
  }
  final date = DateTime.parse(value);
  final day = int.parse(value.substring(8, 10));
  final calendar = DateTime.utc(
    int.parse(value.substring(0, 4)),
    int.parse(value.substring(5, 7)),
    day,
  );
  if (day == 0 || calendar.day != day) {
    throw const FormatException('Invalid quote date');
  }
  return date.toUtc();
}

List<AffectedItem> _readAffectedItems(Object? raw) {
  if (raw is! List) return const [];
  final result = <AffectedItem>[];
  for (final item in raw.whereType<Map>()) {
    try {
      result.add(AffectedItem.fromJson(jsonObject(item)));
    } on Object {
      /* Ignore malformed display-only metadata. */
    }
  }
  return List.unmodifiable(result);
}

DeliveryEstimate? _readDeliveryEstimate(Object? raw) {
  if (raw is! Map) return null;
  try {
    final min = jsonInteger(raw['min_days']);
    final max = jsonInteger(raw['max_days']);
    if (max < min) return null;
    return DeliveryEstimate(
      postalCode: jsonString(raw['postal_code']),
      minDays: min,
      maxDays: max,
    );
  } on FormatException {
    return null;
  }
}
