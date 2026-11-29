import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/models/product_card_data.dart';
import '../../domain/models/product_details.dart';

enum ProductAction { addToCart, buyNow }

enum ProductActionFeedback {
  selectionRequired,
  variantUnavailable,
  stockUnknown,
  cartUnavailable,
  checkoutUnavailable,
}

class ProductSelectionState {
  const ProductSelectionState({
    this.size,
    this.color,
    this.variantId,
    this.feedback,
    this.activeImageIndex = 0,
  });

  final String? size, color, variantId;
  final ProductActionFeedback? feedback;
  final int activeImageIndex;

  ProductSelectionState copyWith({
    String? size,
    bool clearSize = false,
    String? color,
    bool clearColor = false,
    String? variantId,
    bool clearVariantId = false,
    ProductActionFeedback? feedback,
    bool clearFeedback = false,
    int? activeImageIndex,
  }) {
    return ProductSelectionState(
      size: clearSize ? null : (size ?? this.size),
      color: clearColor ? null : (color ?? this.color),
      variantId: clearVariantId ? null : (variantId ?? this.variantId),
      feedback: clearFeedback ? null : (feedback ?? this.feedback),
      activeImageIndex: activeImageIndex ?? this.activeImageIndex,
    );
  }
}

final productSelectionProvider = NotifierProvider.autoDispose
    .family<ProductSelectionController, ProductSelectionState, String>(
      ProductSelectionController.new,
    );

/// Owns selection and availability rules. Never mutates cart or auth.
class ProductSelectionController extends Notifier<ProductSelectionState> {
  ProductSelectionController(this.productId);
  final String productId;

  bool _defaultsApplied = false;

  @override
  ProductSelectionState build() => const ProductSelectionState();

  /// Applies [ProductSelectionDefaults.initial] once, before the customer
  /// has chosen anything. Products without supplied options get nothing.
  void applyDefaults(ProductDetails details) {
    if (_defaultsApplied) return;
    _defaultsApplied = true;
    if (state.size != null || state.color != null || state.variantId != null) {
      return;
    }
    final initial = ProductSelectionDefaults.initial(details);
    if (initial == null) return;
    state = ProductSelectionState(
      size: initial.size,
      color: initial.color,
      variantId: initial.variantId,
    );
  }

  /// Whether [size] can be chosen with the selected color (color-first):
  /// judged from that color's own variant stock. Without a selected color
  /// (or a product without colors) any color offering the size counts.
  static bool sizeSelectable(
    ProductDetails details,
    String size, {
    String? color,
  }) => color != null && details.effectiveColors.isNotEmpty
      ? details.isSizeAvailable(size, forColor: color)
      : details.isSizeAvailable(size);

  /// Selects a size. The selected color is the customer's primary choice and
  /// never changes here; a size sold out in that color is ignored.
  void selectSize(ProductDetails details, String size) {
    if (!details.effectiveSizes.contains(size)) return;
    if (!sizeSelectable(details, size, color: state.color)) return;
    state = ProductSelectionState(
      size: size,
      color: state.color,
      activeImageIndex: state.activeImageIndex,
    );
  }

  /// Selects a color; it stays selected even when it has no purchasable
  /// size (then no size is selected and purchase is disabled), so its photos
  /// can still be viewed. The size is kept when available in the new color,
  /// otherwise S when available, otherwise the first available size.
  /// The gallery returns to the first photo of the new color.
  void selectColor(ProductDetails details, String color) {
    final match =
        details.effectiveColors
            .where((c) => c.name.toLowerCase() == color.toLowerCase())
            .firstOrNull
            ?.name ??
        details.variants
            .where((v) => v.colorName?.toLowerCase() == color.toLowerCase())
            .firstOrNull
            ?.colorName;
    if (match == null) return;

    final available = details.effectiveSizes
        .where((s) => details.isSizeAvailable(s, forColor: match))
        .toList();
    final current = state.size;
    final size = current != null && available.contains(current)
        ? current
        : available.where((s) => s.trim().toUpperCase() == 'S').firstOrNull ??
              available.firstOrNull;

    state = ProductSelectionState(color: match, size: size);
  }

  void setActiveImageIndex(int index) {
    state = state.copyWith(activeImageIndex: index);
  }

  void selectVariant(ProductDetails details, String id) {
    if (!details.variants.any((v) => v.id == id && !v.isUnavailable)) return;
    state = ProductSelectionState(variantId: id);
  }

  ProductVariant? selectedVariant(ProductDetails details) {
    final sizesRequired = details.effectiveSizes.isNotEmpty;
    final colorsRequired = details.effectiveColors.isNotEmpty;

    if (sizesRequired && state.size == null) return null;
    if (colorsRequired && state.color == null) return null;

    if (!sizesRequired && !colorsRequired && state.variantId != null) {
      return details.variants.where((v) => v.id == state.variantId).firstOrNull;
    }

    return details.findVariant(
      size: state.size,
      colorName: state.color,
      variantId: state.variantId,
    );
  }

  ProductActionFeedback attempt(ProductDetails details, ProductAction action) {
    final sizesRequired = details.effectiveSizes.isNotEmpty;
    final colorsRequired = details.effectiveColors.isNotEmpty;

    final missingSize = sizesRequired && state.size == null;
    final missingColor = colorsRequired && state.color == null;

    if (missingSize || missingColor) {
      state = state.copyWith(feedback: ProductActionFeedback.selectionRequired);
      return ProductActionFeedback.selectionRequired;
    }

    final variant = selectedVariant(details);
    if (details.variants.isNotEmpty && variant == null) {
      state = state.copyWith(feedback: ProductActionFeedback.selectionRequired);
      return ProductActionFeedback.selectionRequired;
    }

    final availability = variant?.availability ?? details.listing.availability;
    final feedback =
        availability == ProductCardAvailability.outOfStock ||
            availability == ProductCardAvailability.unavailable
        ? ProductActionFeedback.variantUnavailable
        : availability == ProductCardAvailability.unknown
        ? ProductActionFeedback.stockUnknown
        : action == ProductAction.addToCart
        ? ProductActionFeedback.cartUnavailable
        : ProductActionFeedback.checkoutUnavailable;

    state = state.copyWith(feedback: feedback);
    return feedback;
  }
}

/// The initial size/color/variant offered to the customer, from supplied
/// option data only. Reusable for backend variants: it reads the same
/// [ProductDetails] availability rules the selectors use.
///
/// Order: Small (S) first, then the listed sizes; for each size, the first
/// color in listed order. Confirmed in-stock combinations win; combinations
/// with unknown stock are a fallback; sold-out ones are never chosen. A
/// product with no supplied options gets no selection at all.
abstract final class ProductSelectionDefaults {
  static ({String? size, String? color, String? variantId})? initial(
    ProductDetails details,
  ) {
    final sizes = details.effectiveSizes;
    final colors = details.effectiveColors.map((c) => c.name).toList();
    final variants = details.variants;

    if (sizes.isEmpty && colors.isEmpty) {
      // Only an explicit single valid variant is picked automatically.
      final valid = variants.where((v) => !v.isUnavailable).toList();
      return valid.length == 1
          ? (size: null, color: null, variantId: valid.single.id)
          : null;
    }

    bool fits(ProductVariant v, String? size, String? color) =>
        (size == null || v.size == size) &&
        (color == null ||
            v.colorName == null ||
            v.colorName!.toLowerCase() == color.toLowerCase());

    bool combination(String? size, String? color, {required bool confirmed}) {
      // Without variant data there is no stock to confirm: only the
      // fallback pass may pick, and only supplied options are used.
      if (variants.isEmpty) return !confirmed;
      return variants.any(
        (v) =>
            fits(v, size, color) &&
            !v.isUnavailable &&
            (!confirmed || v.availability == ProductCardAvailability.available),
      );
    }

    final small = sizes.where((s) => s.trim().toUpperCase() == 'S');
    final orderedSizes = <String?>[
      ...small,
      ...sizes.where((s) => !small.contains(s)),
    ];
    final sizeChoices = orderedSizes.isEmpty ? <String?>[null] : orderedSizes;
    final colorChoices = colors.isEmpty ? <String?>[null] : colors;

    for (final confirmed in [true, false]) {
      for (final size in sizeChoices) {
        for (final color in colorChoices) {
          if (combination(size, color, confirmed: confirmed)) {
            return (size: size, color: color, variantId: null);
          }
        }
      }
    }
    return null;
  }
}
