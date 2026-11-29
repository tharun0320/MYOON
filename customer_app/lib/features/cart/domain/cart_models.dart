import 'package:flutter/foundation.dart';

import '../../../core/commerce/commerce_models.dart';
import '../../products/domain/models/product_details.dart';

@immutable
class CartOptions {
  const CartOptions({this.size, this.color, this.variantId});
  final String? size, color, variantId;
}

@immutable
class CartSelection {
  const CartSelection({
    required this.storeId,
    required this.productId,
    required this.variantId,
    this.offerId,
  });
  final String storeId, productId;
  final String? variantId, offerId;
  @override
  bool operator ==(Object other) =>
      other is CartSelection &&
      storeId == other.storeId &&
      productId == other.productId &&
      offerId == other.offerId &&
      variantId == other.variantId;
  @override
  int get hashCode => Object.hash(storeId, productId, variantId, offerId);
}

/// References the shared repository records; no copied business catalog.
@immutable
class CartLine {
  const CartLine({
    required this.details,
    this.variant,
    required this.quantity,
    this.issue,
    this.price,
    this.verifiedLimit,
    this.variantIdentity,
    this.observedPrice,
  });
  final ProductDetails details;
  final ProductVariant? variant;
  final Money? price;
  final int? verifiedLimit;
  final String? variantIdentity;
  final Money? observedPrice;
  final int quantity;
  final String? issue;
  CartSelection get selection => CartSelection(
    storeId: details.product.store.id,
    productId: details.product.id,
    variantId: variant?.id ?? variantIdentity,
    offerId: details.offerId,
  );
  Money get unitPrice => price ?? variant?.money ?? details.listing.money!;
  int get totalMinor => unitPrice.multiply(quantity);
  int get limit => (verifiedLimit ?? variant?.stockQuantity ?? 1).clamp(0, 10);
  String get image =>
      variant?.images.firstOrNull ??
      details.imagesForColor(variant?.colorName).firstOrNull ??
      details.product.imageUrl;
  CartOptions get options => CartOptions(
    size: variant?.size,
    color: variant?.colorName,
    variantId: variant?.id,
  );
  CartLine copyWith({
    int? quantity,
    ProductDetails? details,
    ProductVariant? variant,
    String? issue,
    bool clearIssue = false,
    Money? observedPrice,
  }) => CartLine(
    details: details ?? this.details,
    variant: variant ?? this.variant,
    quantity: quantity ?? this.quantity,
    issue: clearIssue ? null : issue ?? this.issue,
    price: price,
    verifiedLimit: verifiedLimit,
    variantIdentity: variantIdentity,
    observedPrice: observedPrice ?? this.observedPrice,
  );
}

@immutable
class CartSummary {
  const CartSummary({
    this.totalQuantity = 0,
    this.lineCount = 0,
    this.subtotal,
  });
  final int totalQuantity, lineCount;

  /// A store-only preview subtotal. Null means an item requires review.
  final Money? subtotal;
  factory CartSummary.forLines(List<CartLine> lines) {
    final currencies = lines.map((line) => line.unitPrice.currency).toSet();
    final valid =
        lines.isNotEmpty &&
        currencies.length == 1 &&
        lines.every((line) => line.issue == null);
    var minor = 0;
    if (valid) {
      for (final line in lines) {
        minor = jsonInteger(minor + line.totalMinor);
      }
    }
    return CartSummary(
      totalQuantity: lines.fold(0, (sum, line) => sum + line.quantity),
      lineCount: lines.length,
      subtotal: valid
          ? Money(currency: currencies.single, unitMinor: minor)
          : null,
    );
  }
}

@immutable
class StoreCart {
  StoreCart({required this.storeId, required Iterable<CartLine> lines})
    : lines = List.unmodifiable(lines) {
    if (this.lines.isEmpty ||
        this.lines.any((line) => line.selection.storeId != storeId)) {
      throw ArgumentError('A saved cart must belong to exactly one store');
    }
  }
  final String storeId;
  final List<CartLine> lines;
  String get name =>
      lines.first.details.store?.name ?? lines.first.details.product.store.name;
  String? get address => lines.first.details.store?.address;
  double? get distanceKm => lines.first.details.store?.distanceKm;
  CartSummary get summary => CartSummary.forLines(lines);
}

/// Future checkout input. Never a server quote, reservation, order or payment.
@immutable
class CartCheckoutIntent {
  CartCheckoutIntent(StoreCart cart)
    : storeId = cart.storeId,
      lines = List.unmodifiable(cart.lines),
      previewSubtotal = cart.summary.subtotal!;
  final String storeId;
  final List<CartLine> lines;
  final Money previewSubtotal;
}

@immutable
class CartState {
  CartState({
    Map<CartSelection, CartLine> lines = const {},
    this.activeStoreId,
    this.isLoading = false,
    this.isInitializing = false,
    this.loadError,
    Set<CartSelection> pending = const {},
  }) : lines = Map.unmodifiable(lines),
       pending = Set.unmodifiable(pending);
  final Map<CartSelection, CartLine> lines;
  final String? activeStoreId;

  /// An operation is running (operations are serialised).
  final bool isLoading;

  /// The cart has not been loaded yet (a future persistent cart); the screen
  /// shows a skeleton. The session preview cart is ready immediately.
  final bool isInitializing;

  /// Loading the cart failed; the screen offers a retry.
  final String? loadError;

  /// Lines with an operation in flight, for subtle inline feedback.
  final Set<CartSelection> pending;
  bool get isStale => lines.values.any((line) => line.issue != null);
  // Compatibility for existing badge consumers; never an independently set count.
  CartSummary? get cart => CartSummary(
    totalQuantity: lines.values.fold(0, (sum, line) => sum + line.quantity),
    lineCount: lines.length,
  );
  List<StoreCart> get stores {
    final grouped = <String, List<CartLine>>{};
    for (final line in lines.values) {
      (grouped[line.selection.storeId] ??= []).add(line);
    }
    return List.unmodifiable(
      grouped.entries.map(
        (entry) => StoreCart(storeId: entry.key, lines: entry.value),
      ),
    );
  }

  StoreCart? get activeStore =>
      stores.where((cart) => cart.storeId == activeStoreId).firstOrNull ??
      stores.firstOrNull;
  CartState copyWith({
    Map<CartSelection, CartLine>? lines,
    String? activeStoreId,
    bool? isLoading,
    bool? isInitializing,
    String? loadError,
    bool clearLoadError = false,
    Set<CartSelection>? pending,
  }) {
    final nextLines = lines ?? this.lines;
    final storeIds = nextLines.keys.map((key) => key.storeId).toSet();
    final active = activeStoreId ?? this.activeStoreId;
    return CartState(
      lines: nextLines,
      activeStoreId: storeIds.contains(active) ? active : storeIds.firstOrNull,
      isLoading: isLoading ?? this.isLoading,
      isInitializing: isInitializing ?? this.isInitializing,
      loadError: clearLoadError ? null : loadError ?? this.loadError,
      pending: pending ?? this.pending,
    );
  }
}

class CartResult {
  const CartResult(
    this.message, {
    this.changed = false,
    this.checkout,
    this.removed,
    this.removedIndex,
  });
  final String message;
  final bool changed;
  final CartCheckoutIntent? checkout;

  /// The line a removal took out, so the screen can offer Undo.
  final CartLine? removed;
  final int? removedIndex;
}
