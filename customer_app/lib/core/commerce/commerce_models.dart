import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

Map<String, dynamic> jsonObject(Object? value) {
  if (value is! Map) throw const FormatException('Expected commerce object');
  return Map<String, dynamic>.from(value);
}

List<T> jsonList<T>(Object? value, T Function(Map<String, dynamic>) read) {
  if (value is! List) throw const FormatException('Expected commerce list');
  return List.unmodifiable(value.map((v) => read(jsonObject(v))));
}

int jsonInteger(Object? value) {
  if (value is! int || value < 0 || value > 9007199254740991) {
    throw const FormatException('Invalid commerce integer');
  }
  return value;
}

String jsonString(Object? value) {
  if (value is! String || value.isEmpty) {
    throw const FormatException('Missing commerce identity');
  }
  return value;
}

DateTime jsonDate(Object? value) => DateTime.parse(jsonString(value));

@immutable
class Money {
  final String currency;
  final int unitMinor;
  final int? originalUnitMinor;

  const Money({
    required this.currency,
    required this.unitMinor,
    this.originalUnitMinor,
  });

  factory Money.fromJson(Map<String, dynamic> json) => Money(
    currency: jsonString(json['currency']),
    unitMinor: jsonInteger(json['unitMinor']),
    originalUnitMinor: json['originalUnitMinor'] == null
        ? null
        : jsonInteger(json['originalUnitMinor']),
  );

  int multiply(int quantity) {
    final total = unitMinor * quantity;
    if (quantity < 0 || total > 9007199254740991) {
      throw const FormatException('Money range exceeded');
    }
    return total;
  }

  String get formatted => formatMinor(currency, unitMinor);

  static String formatMinor(String currency, int minor) {
    jsonInteger(minor);
    final whole = NumberFormat.decimalPattern(
      currency == 'INR' ? 'en_IN' : 'en_US',
    ).format(minor ~/ 100);
    final fraction = minor % 100;
    final amount =
        '$whole${fraction == 0 ? '' : '.${fraction.toString().padLeft(2, '0')}'}';
    return currency == 'INR' ? '₹$amount' : '$currency $amount';
  }
}

enum AvailabilityStatus {
  unconfigured,
  discontinued,
  unknown,
  outOfStock,
  available,
  invalidPrice,
  productInactive,
  storeInactive,
  categoryInactive;

  static AvailabilityStatus parse(Object? raw) =>
      const {
        'UNCONFIGURED': unconfigured,
        'DISCONTINUED': discontinued,
        'UNKNOWN': unknown,
        'OUT_OF_STOCK': outOfStock,
        'AVAILABLE': available,
        'INVALID_PRICE': invalidPrice,
        'PRODUCT_INACTIVE': productInactive,
        'STORE_INACTIVE': storeInactive,
        'CATEGORY_INACTIVE': categoryInactive,
      }[raw] ??
      unknown;
}

@immutable
class VariantAvailability {
  final AvailabilityStatus status;
  final bool canAdd;
  final int? maxQuantity;
  final String? reasonCode;

  const VariantAvailability({
    required this.status,
    required this.canAdd,
    this.maxQuantity,
    this.reasonCode,
  });

  factory VariantAvailability.fromJson(Map<String, dynamic> json) {
    final status = AvailabilityStatus.parse(json['status']);
    final max = json['maxQuantity'] == null
        ? null
        : jsonInteger(json['maxQuantity']);
    return VariantAvailability(
      status: status,
      maxQuantity: max,
      reasonCode: json['reasonCode'] as String?,
      canAdd:
          status == AvailabilityStatus.available &&
          json['canAdd'] == true &&
          max != null &&
          max > 0,
    );
  }
}

typedef VariantPrice = Money;
typedef CartAvailability = VariantAvailability;
