import '../models/product_details.dart';

abstract interface class ProductRepository {
  /// Null means the stable catalog ID is absent, not a fallback to another item.
  Future<ProductDetails?> getById(String productId);
}
