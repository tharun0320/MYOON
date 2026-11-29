import 'package:flutter/foundation.dart';

import '../../features/home/data/models/product_model.dart';
import '../commerce/commerce_models.dart';

/// Shared listing data. Screens adapt responses here, never restyle ProductCard.
/// A quote supplied by an API/variant always wins over legacy catalog prices.
@immutable
class ProductCardData {
  final ProductModel product;
  final Money? money;
  final String priceBasis;
  final ProductCardAvailability availability;

  const ProductCardData._({
    required this.product,
    required this.money,
    required this.priceBasis,
    required this.availability,
  });

  /// Compatibility for Home's existing Decimal(10,2) major-unit JSON contract.
  /// Parse the decimal representation exactly; never multiply/round a double.
  factory ProductCardData.fromCatalog(ProductModel product) {
    final unit = _minorFromLegacy(product.price);
    final original = _minorFromLegacy(product.originalPrice);
    return ProductCardData.fromMoney(
      product,
      money: unit == null
          ? null
          : Money(
              currency: product.currency,
              unitMinor: unit,
              originalUnitMinor: original,
            ),
    );
  }

  /// A missing/invalid explicit quote stays unavailable: no catalog fallback.
  /// This also preserves actual variant overrides supplied by future callers.
  factory ProductCardData.fromMoney(
    ProductModel product, {
    required Money? money,
    String priceBasis = 'CATALOG',
    String? pricingStatus,
    ProductCardAvailability availability = ProductCardAvailability.unknown,
  }) {
    Money? valid;
    if (pricingStatus != 'UNAVAILABLE' && money != null) {
      try {
        jsonInteger(money.unitMinor);
        jsonString(money.currency);
        final original = money.originalUnitMinor;
        valid = Money(
          currency: money.currency,
          unitMinor: money.unitMinor,
          originalUnitMinor:
              original != null &&
                  original > money.unitMinor &&
                  original <= 9007199254740991
              ? original
              : null,
        );
      } on FormatException {
        valid = null;
      }
    }
    return ProductCardData._(
      product: product,
      money: valid,
      priceBasis: priceBasis,
      availability: availability,
    );
  }

  int? get discountPercent {
    final quote = money;
    final original = quote?.originalUnitMinor;
    if (quote == null || original == null) return null;
    // Integer round-to-nearest, with no binary floating-point price arithmetic.
    final percent =
        ((original - quote.unitMinor) * 100 + original ~/ 2) ~/ original;
    return percent > 0 ? percent : null;
  }

  double? get distanceKm {
    final distance = product.distanceKm;
    return distance != null && distance.isFinite && distance >= 0
        ? distance
        : null;
  }

  static int? _minorFromLegacy(double? value) {
    if (value == null || !value.isFinite || value < 0) return null;
    final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$')
        .firstMatch(value.toString());
    if (match == null) return null;
    final minor =
        BigInt.parse(match[1]!) * BigInt.from(100) +
        BigInt.parse((match[2] ?? '').padRight(2, '0'));
    if (minor > BigInt.from(9007199254740991)) return null;
    return minor.toInt();
  }
}

/// Stock is never inferred from catalog activity, distance or a positive price.
enum ProductCardAvailability {
  unknown,
  available,
  outOfStock,
  unavailable;

  static ProductCardAvailability fromJson(Object? value) {
    if (value is! Map) return unknown;
    return switch (value['status']) {
      'AVAILABLE' when value['canAdd'] == true => available,
      'OUT_OF_STOCK' => outOfStock,
      'UNAVAILABLE' || 'DISCONTINUED' => unavailable,
      _ => unknown,
    };
  }

  String? get label => switch (this) {
    available => 'In stock',
    outOfStock => 'Out of stock',
    unavailable => 'Unavailable',
    unknown => null,
  };
}
