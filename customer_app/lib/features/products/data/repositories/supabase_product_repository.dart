import 'dart:async';

import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/commerce/commerce_models.dart';
import '../../../../core/errors/app_error.dart';
import '../../../../core/models/product_card_data.dart';
import '../../../home/data/models/store_model.dart';
import '../../../home/data/repositories/supabase_home_repository.dart';
import '../../../search/domain/models/search_product_model.dart';
import '../../domain/models/product_details.dart';
import '../../domain/repositories/product_repository.dart';

/// Live Product Details from the development backend. Off unless the build
/// passes the approved Supabase development configuration and
/// `--dart-define=MYOON_PRODUCT_BACKEND=true`, which must only be set once
/// the Product Details migration (proposal 006) is applied to that project.
abstract final class ProductBackendConfig {
  static const enabled =
      bool.fromEnvironment('MYOON_PRODUCT_BACKEND') &&
      bool.fromEnvironment('WEARNOW_NEW_DEV_AUTH_APPROVED');
}

/// Signature of the read-only call Product Details needs; production passes
/// `SupabaseClient.rpc`, tests pass a fake.
typedef ProductRpc = Future<Object?> Function(
  String function,
  Map<String, Object?> params,
);

/// Any published product by its stable ID through `public.get_product_details`
/// (proposal 006): catalog fields, the best visible store offer, that store,
/// gallery, variants with that offer's stock, size guide and published
/// reviews. Public catalog data only, read under row-level security with the
/// publishable key. Nothing is invented: an absent section stays empty and a
/// failed call is an error, never a preview fallback.
class SupabaseProductRepository implements ProductRepository {
  SupabaseProductRepository(
    this._rpc, {
    this.timeout = const Duration(seconds: 10),
  });

  SupabaseProductRepository.client(
    SupabaseClient client, {
    Duration timeout = const Duration(seconds: 10),
  }) : this(
         (function, params) => client.rpc(function, params: params),
         timeout: timeout,
       );

  factory SupabaseProductRepository.fromConfiguredClient() =>
      SupabaseProductRepository.client(Supabase.instance.client);

  final ProductRpc _rpc;
  final Duration timeout;

  static final _id = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

  /// Shown as a review's author: reviewer identity is private by design.
  static const reviewAuthor = 'MYOON customer';

  static bool isValidId(String id) => id.length <= 64 && _id.hasMatch(id);

  @override
  Future<ProductDetails?> getById(String productId) async {
    final id = productId.trim();
    // The RPC rejects malformed IDs; such a link simply has no product.
    if (!isValidId(id)) return null;
    final Object? payload;
    try {
      payload = await _rpc('get_product_details', {
        'p_product_id': id,
      }).timeout(timeout);
    } on PostgrestException catch (error) {
      throw SupabaseHomeRepository.mapPostgrestError(error);
    } on TimeoutException {
      throw const AppError(AppErrorKind.timeout, causeType: 'ProductTimeout');
    } catch (error) {
      throw AppError.from(error);
    }
    if (payload == null) return null; // Not found or not published.
    if (payload is! Map) throw _malformed('payload');
    return parse(Map<String, dynamic>.from(payload));
  }

  static AppError _malformed(String field) =>
      AppError(AppErrorKind.malformedResponse, causeType: 'Product:$field');

  static Map<String, dynamic> _map(Object? value, String field) {
    if (value is! Map) throw _malformed(field);
    return Map<String, dynamic>.from(value);
  }

  static List<Map<String, dynamic>> _maps(Object? value, String field) {
    if (value == null) return const [];
    if (value is! List) throw _malformed(field);
    return [
      for (final item in value)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  static String? _text(Object? value) {
    if (value is! String) return null;
    final text = value.trim();
    return text.isEmpty ? null : text;
  }

  static ProductCardAvailability _availability(Object? value) =>
      switch (value) {
        'AVAILABLE' => ProductCardAvailability.available,
        'OUT_OF_STOCK' => ProductCardAvailability.outOfStock,
        'UNAVAILABLE' => ProductCardAvailability.unavailable,
        _ => ProductCardAvailability.unknown,
      };

  static int? _argb(String? hex) {
    if (hex == null || !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(hex)) {
      return null;
    }
    return int.parse('FF${hex.substring(1)}', radix: 16);
  }

  /// Maps the RPC payload; public for contract tests.
  static ProductDetails parse(Map<String, dynamic> json) {
    final productJson = _map(json['product'], 'product');
    final listing = SearchProductModel.fromJson(productJson).cardData;
    final productId = listing.product.id;
    if (!isValidId(productId)) throw _malformed('product.id');

    final storeJson = json['store'];
    final store = storeJson is Map
        ? StoreModel.fromJson(Map<String, dynamic>.from(storeJson))
        : null;

    // Gallery: supplied photos in order, else the catalog's main image.
    final imageRows = _maps(json['images'], 'images');
    final images = [for (final row in imageRows) ?_text(row['url'])];
    List<String> imagesFor(String color) => [
      for (final row in imageRows)
        if (_text(row['colorName'])?.toLowerCase() == color.toLowerCase())
          ?_text(row['url']),
    ];

    final variants = <ProductVariant>[];
    final colors = <String, ProductColor>{};
    for (final row in _maps(json['variants'], 'variants')) {
      final id = _text(row['id']);
      final size = _text(row['size']);
      final color = _text(row['colorName']);
      if (id == null || (size == null && color == null)) continue;
      final hex = _text(row['colorHex']);
      final price = (row['pricePaise'] as num?)?.toInt();
      final original = (row['originalPricePaise'] as num?)?.toInt();
      final colorImages = color == null ? const <String>[] : imagesFor(color);
      variants.add(
        ProductVariant(
          id: id,
          productId: productId,
          name: [size, color].whereType<String>().join(' / '),
          size: size,
          colorName: color,
          colorArgb: _argb(hex),
          money: price == null
              ? null
              : Money(
                  currency: _text(row['currency']) ?? 'INR',
                  unitMinor: price,
                  originalUnitMinor: original != null && original > price
                      ? original
                      : null,
                ),
          availability: _availability(row['availability']),
          stockQuantity: (row['stockQuantity'] as num?)?.toInt(),
          images: colorImages,
        ),
      );
      if (color != null) {
        colors.putIfAbsent(
          color.toLowerCase(),
          () => ProductColor(
            name: color,
            hex: hex,
            colorArgb: _argb(hex),
            images: colorImages,
          ),
        );
      }
    }

    // Structured attributes: Fit and Style have their own lines; the rest
    // (fabric, care, work...) form the fabric & care text.
    String? fit, style;
    final facts = <String>[];
    for (final row in _maps(json['attributes'], 'attributes')) {
      final name = _text(row['name']);
      final value = _text(row['value']);
      if (name == null || value == null) continue;
      switch (name.toLowerCase()) {
        case 'fit':
          fit ??= value;
        case 'style':
          style ??= value;
        default:
          facts.add('$name: $value');
      }
    }

    final guideJson = json['sizeGuide'];
    final sizeGuide = guideJson is Map ? _sizeGuide(guideJson) : null;

    // Written reviews only; rating-only reviews still count in the
    // product's verified rating summary.
    final reviewsJson = json['reviews'] is Map
        ? Map<String, dynamic>.from(json['reviews'] as Map)
        : const <String, dynamic>{};
    final reviews = [
      for (final row in _maps(reviewsJson['items'], 'reviews.items'))
        ?_review(row, productId),
    ];
    final summary = listing.product.ratingSummary;

    return ProductDetails(
      listing: listing,
      offerId: json['offer'] is Map
          ? _text((json['offer'] as Map)['id'])
          : null,
      store: store,
      description: _text(json['description']),
      fabricCare: facts.isEmpty ? null : facts.join('\n'),
      fit: fit,
      style: style,
      features: facts,
      images: images.isEmpty ? [listing.product.imageUrl] : images,
      variants: variants,
      colors: colors.values.toList(),
      reviews: reviews,
      reviewCount: summary?.ratingCount,
      averageRating: summary?.averageRating,
      sizeGuide: sizeGuide,
    );
  }

  static ProductSizeGuide? _sizeGuide(Map<dynamic, dynamic> json) {
    final title = _text(json['title']);
    final source = _text(json['source']);
    final columns = json['columns'];
    final rows = json['rows'];
    // A chart without a stated source is not shown.
    if (title == null || source == null || columns is! List || rows is! List) {
      return null;
    }
    final header = [for (final c in columns) c.toString()];
    final body = [
      for (final r in rows)
        if (r is List && r.length == header.length)
          [for (final cell in r) cell.toString()],
    ];
    if (header.isEmpty || body.isEmpty) return null;
    return ProductSizeGuide(
      title: title,
      columns: header,
      rows: body,
      note: _text(json['note']),
      source: source,
    );
  }

  static ProductReview? _review(Map<String, dynamic> row, String productId) {
    final id = _text(row['id']);
    final body = _text(row['body']);
    final rating = (row['rating'] as num?)?.toInt();
    if (id == null || body == null || rating == null) return null;
    if (rating < 1 || rating > 5) return null;
    final created = DateTime.tryParse(row['createdAt']?.toString() ?? '');
    return ProductReview(
      id: id,
      productId: productId,
      author: reviewAuthor,
      rating: rating,
      comment: body,
      date: created == null
          ? ''
          : DateFormat('d MMM y').format(created.toLocal()),
    );
  }
}
