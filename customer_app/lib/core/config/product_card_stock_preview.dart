import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opt-in visual QA only. This configuration never alters product/Cart data.
/// A single ID keeps the same preview product consistent across every listing.
final productCardStockPreviewProvider = Provider<ProductCardStockPreview>(
  (ref) => const ProductCardStockPreview(
    enabled: bool.fromEnvironment('WEARNOW_STOCK_VISUAL_PREVIEW'),
    productId: String.fromEnvironment('WEARNOW_STOCK_PREVIEW_PRODUCT_ID'),
  ),
);

@immutable
class ProductCardStockPreview {
  final bool enabled;
  final String productId;

  const ProductCardStockPreview({
    required this.enabled,
    required this.productId,
  });

  bool targets(String id, {bool debugBuild = kDebugMode}) =>
      debugBuild && enabled && productId.isNotEmpty && productId == id;
}
