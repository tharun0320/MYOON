import 'package:flutter/foundation.dart';

import '../../../../core/models/product_card_data.dart';
import '../../../home/data/repositories/home_repository.dart';
import '../../domain/models/product_details.dart';
import '../../domain/repositories/product_repository.dart';
import '../fixtures/product_variant_preview_fixtures.dart';
import '../fixtures/catalog_product_details_fixtures.dart';

class PreviewProductRepository implements ProductRepository {
  const PreviewProductRepository(this.catalog, {this.enrich = true});
  final HomeRepository catalog;

  /// Attach authored preview metadata (sample description, options, stock,
  /// reviews). Off when the catalog is live: real products then show only
  /// real catalog fields, never sample content presented as genuine.
  final bool enrich;

  @override
  Future<ProductDetails?> getById(String productId) async {
    if (!kDebugMode) throw UnsupportedError('Product preview is debug-only');
    if (productId.trim().isEmpty) return null;
    if (productId == CatalogProductDetailsFixtures.completePreviewId) {
      return CatalogProductDetailsFixtures.completePreviewEnabled
          ? CatalogProductDetailsFixtures.completePreview()
          : null;
    }

    // 1. Isolated debug-only variant scenario fixtures
    if (productId.startsWith('prod-preview-') || productId == 'prod-1') {
      return ProductVariantPreviewFixtures.getById(productId);
    }

    // 2. Shared catalog resolution (Home & Search products)
    final data = await catalog.getHomeData();
    final product = data.featuredProducts
        .where((p) => p.id == productId)
        .firstOrNull;
    if (product == null) return null;

    final listing = ProductCardData.fromCatalog(product);
    final store = data.nearbyStores
        .where((s) => s.id == product.store.id)
        .firstOrNull;
    return enrich
        ? CatalogProductDetailsFixtures.enrich(listing, store)
        : ProductDetails.catalog(listing, store: store);
  }
}
