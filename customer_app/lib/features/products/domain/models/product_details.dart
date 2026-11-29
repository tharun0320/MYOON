import 'package:flutter/material.dart';

import '../../../../core/commerce/commerce_models.dart';
import '../../../../core/models/product_card_data.dart';
import '../../../home/data/models/product_model.dart';
import '../../../home/data/models/store_model.dart';

/// Represents a typed color option for a product.
class ProductColor {
  const ProductColor({
    required this.name,
    this.id,
    this.hex,
    this.colorArgb,
    this.images = const [],
  });

  final String? id;
  final String name;
  final String? hex;
  final int? colorArgb;
  final List<String> images;

  /// Resolves the ARGB integer from colorArgb or hex string.
  int? get resolvedArgb {
    if (colorArgb != null) return colorArgb;
    if (hex != null) {
      final clean = hex!.replaceAll('#', '').trim();
      if (clean.length == 6) {
        return int.tryParse('FF$clean', radix: 16);
      } else if (clean.length == 8) {
        return int.tryParse(clean, radix: 16);
      }
    }
    return null;
  }

  /// The renderable [Color], or null if unparseable.
  Color? get displayColor {
    final argb = resolvedArgb;
    return argb != null ? Color(argb) : null;
  }

  /// Whether the color is light (e.g. white or near-white) requiring a visible outline.
  bool get isLightColor {
    final clean = hex?.toLowerCase().replaceAll('#', '').trim();
    if (clean == 'ffffff' || clean == 'f5f5f0' || clean == 'fafafa') {
      return true;
    }
    final c = displayColor;
    if (c == null) return false;
    return c.computeLuminance() > 0.8;
  }
}

/// Represents a customer review for a product.
class ProductReview {
  const ProductReview({
    required this.id,
    required this.productId,
    required this.author,
    required this.rating,
    required this.comment,
    required this.date,
    this.helpfulCount = 0,
    this.verifiedPurchase = false,
    this.photos = const [],
  });

  final String id;
  final String productId;
  final String author;
  final int rating;
  final String comment;
  final String date;
  final int helpfulCount;
  final bool verifiedPurchase;
  final List<String> photos;
}

/// Additional detail fields wrap the existing catalog product, never replace it.
class ProductDetails {
  ProductDetails({
    required this.listing,
    this.offerId,
    this.store,
    this.description,
    this.fabricCare,
    this.fit,
    this.style,
    this.features = const [],
    List<String> images = const [],
    List<ProductVariant> variants = const [],
    List<ProductColor> colors = const [],
    List<String> sizes = const [],
    List<ProductReview> reviews = const [],
    this.reviewCount,
    this.averageRating,
    this.isDemoData = false,
    this.mediaNotice,
    this.optionNotice,
    this.sizeGuide,
    List<ProductReview> sampleReviews = const [],
  }) : images = List.unmodifiable(images.where((s) => s.trim().isNotEmpty)),
       variants = List.unmodifiable(
         variants.where((v) => v.productId == listing.product.id),
       ),
       colors = List.unmodifiable(colors),
       sizes = List.unmodifiable(sizes),
       reviews = List.unmodifiable(reviews),
       sampleReviews = List.unmodifiable(sampleReviews);

  /// Live catalog view: only what the shared catalog really supplies (name,
  /// brand, price, offer stock, image, store, verified rating). No authored
  /// description, options, variant stock or reviews are attached.
  factory ProductDetails.catalog(
    ProductCardData listing, {
    StoreModel? store,
  }) => ProductDetails(
    listing: listing,
    store: store,
    images: [listing.product.imageUrl],
  );

  final ProductCardData listing;

  /// The actual store offer identity; absent in disconnected catalog previews.
  final String? offerId;
  ProductModel get product => listing.product;
  final StoreModel? store;
  final List<String> images;
  final String? description, fabricCare;
  final String? fit, style;
  final List<String> features;
  final List<ProductVariant> variants;
  final List<ProductColor> colors;
  final List<String> sizes;
  final List<ProductReview> reviews;
  final int? reviewCount;
  final double? averageRating;
  final bool isDemoData;
  final String? mediaNotice, optionNotice;

  /// Size chart supplied for this product or its category; null when no
  /// trustworthy measurements exist (never generic invented numbers).
  final ProductSizeGuide? sizeGuide;

  /// Fictional UI examples, never counted as verified customer records.
  final List<ProductReview> sampleReviews;

  /// Effective color options. Uses explicit [colors] if supplied,
  /// otherwise extracts distinct colors from [variants].
  List<ProductColor> get effectiveColors {
    if (colors.isNotEmpty) return colors;
    final map = <String, ProductColor>{};
    for (final v in variants) {
      if (v.colorName != null && !map.containsKey(v.colorName)) {
        map[v.colorName!] = ProductColor(
          name: v.colorName!,
          colorArgb: v.colorArgb,
          images: v.images,
        );
      }
    }
    return map.values.toList();
  }

  /// Effective size options. Uses explicit [sizes] if supplied,
  /// otherwise extracts distinct sizes from [variants].
  List<String> get effectiveSizes {
    if (sizes.isNotEmpty) return sizes;
    return variants.map((v) => v.size).whereType<String>().toSet().toList();
  }

  /// Returns the images to display for a selected color, or falls back to [images].
  List<String> imagesForColor(String? colorName) {
    if (colorName != null) {
      // Check in explicit colors
      final matchedColor = effectiveColors
          .where((c) => c.name.toLowerCase() == colorName.toLowerCase())
          .firstOrNull;
      if (matchedColor != null && matchedColor.images.isNotEmpty) {
        return matchedColor.images;
      }
      // Check in variants with matching color
      final variantImages = variants
          .where((v) => v.colorName?.toLowerCase() == colorName.toLowerCase())
          .expand((v) => v.images)
          .where((img) => img.trim().isNotEmpty)
          .toSet()
          .toList();
      if (variantImages.isNotEmpty) {
        return variantImages;
      }
    }
    return images;
  }

  /// Checks whether a given size is available (in stock or unknown),
  /// optionally conditioned on a selected color.
  bool isSizeAvailable(String size, {String? forColor}) {
    if (variants.isEmpty) return true;
    final matching = variants.where((v) {
      if (v.size != size) return false;
      if (forColor != null && v.colorName != null) {
        return v.colorName!.toLowerCase() == forColor.toLowerCase();
      }
      return true;
    });
    if (matching.isEmpty) return false;
    return matching.any((v) => !v.isUnavailable);
  }

  /// Checks whether a given color is available (in stock or unknown),
  /// optionally conditioned on a selected size.
  bool isColorAvailable(String colorName, {String? forSize}) {
    if (variants.isEmpty) return true;
    final matching = variants.where((v) {
      if (v.colorName?.toLowerCase() != colorName.toLowerCase()) return false;
      if (forSize != null && v.size != null) {
        return v.size == forSize;
      }
      return true;
    });
    if (matching.isEmpty) return false;
    return matching.any((v) => !v.isUnavailable);
  }

  /// Finds the matching variant for the current selection.
  ProductVariant? findVariant({
    String? size,
    String? colorName,
    String? variantId,
  }) {
    if (variantId != null) {
      return variants.where((v) => v.id == variantId).firstOrNull;
    }
    final sizeReq = effectiveSizes.isNotEmpty;
    final colorReq = effectiveColors.isNotEmpty;
    return variants.where((v) {
      if (sizeReq && v.size != size) return false;
      if (colorReq && v.colorName?.toLowerCase() != colorName?.toLowerCase()) {
        return false;
      }
      return true;
    }).firstOrNull;
  }
}

class ProductVariant {
  const ProductVariant({
    required this.id,
    required this.productId,
    required this.name,
    this.size,
    this.colorName,
    this.colorArgb,
    this.money,
    this.availability = ProductCardAvailability.unknown,
    this.stockQuantity,
    this.images = const [],
  });

  final String id, productId, name;
  final String? size, colorName;
  final int? colorArgb;
  final Money? money;
  final ProductCardAvailability availability;
  final int? stockQuantity;
  final List<String> images;

  bool get isUnavailable =>
      availability == ProductCardAvailability.outOfStock ||
      availability == ProductCardAvailability.unavailable;

  bool get isOutOfStock => availability == ProductCardAvailability.outOfStock;

  bool get isStockUnknown => availability == ProductCardAvailability.unknown;
}

/// A size chart from a trustworthy source (store or category data). Rows are
/// the size labels the product actually offers; columns are measurement
/// names with their unit, e.g. 'Chest (in)'.
class ProductSizeGuide {
  const ProductSizeGuide({
    required this.title,
    required this.columns,
    required this.rows,
    this.note,
    this.source,
  });

  final String title;
  final List<String> columns;
  final List<List<String>> rows;
  final String? note;

  /// Who supplied the measurements, shown under the chart.
  final String? source;

  bool get hasChart => columns.isNotEmpty && rows.isNotEmpty;
}
