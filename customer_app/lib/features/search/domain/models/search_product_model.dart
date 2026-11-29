import 'package:flutter/foundation.dart';

import '../../../../core/commerce/commerce_models.dart';
import '../../../../core/models/product_card_data.dart';
import '../../../home/data/models/product_model.dart';

@immutable
class SearchProductModel {
  final ProductModel product;
  final Money? money;
  final String priceBasis;
  final String pricingStatus;
  final ProductCardAvailability availability;

  const SearchProductModel({
    required this.product,
    this.money,
    this.priceBasis = 'CATALOG',
    this.pricingStatus = 'AVAILABLE',
    this.availability = ProductCardAvailability.unknown,
  });

  String get id => product.id;
  String get name => product.name;
  String get brand => product.brand;
  String get imageUrl => product.imageUrl;

  ProductCardData get cardData => ProductCardData.fromMoney(
    product,
    money: money,
    priceBasis: priceBasis,
    pricingStatus: pricingStatus,
    availability: availability,
  );

  factory SearchProductModel.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> normalized = Map<String, dynamic>.from(json);
    if (normalized['store'] == null) {
      normalized['store'] = {'id': '', 'name': ''};
    }

    final product = ProductModel.fromJson(normalized);
    Money? money;
    if (json['money'] != null && json['money'] is Map<String, dynamic>) {
      try {
        money = Money.fromJson(json['money'] as Map<String, dynamic>);
      } catch (_) {
        money = null;
      }
    }

    return SearchProductModel(
      product: product,
      money: money,
      priceBasis: json['priceBasis'] as String? ?? 'CATALOG',
      pricingStatus:
          json['pricingStatus'] as String? ??
          (money != null ? 'AVAILABLE' : 'UNAVAILABLE'),
      availability: ProductCardAvailability.fromJson(
        json['availabilitySummary'],
      ),
    );
  }
}
