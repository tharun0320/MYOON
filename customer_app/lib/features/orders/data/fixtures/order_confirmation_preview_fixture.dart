import 'package:flutter/foundation.dart';

import '../../../checkout/domain/checkout_models.dart';
import '../../../products/domain/repositories/product_repository.dart';
import '../../domain/models/order_confirmation.dart';

/// Isolated sample projection of shared demo catalog records. Never an order.
Future<OrderConfirmationViewModel> loadOrderConfirmationPreview(
  ProductRepository catalog,
  String scenario,
) async {
  if (!kDebugMode) throw UnsupportedError('Confirmation preview is debug-only');
  if (scenario != 'delivery' && scenario != 'pickup') {
    throw ArgumentError('Unknown confirmation preview');
  }
  final details = await catalog.getById('prod-chennai-01');
  if (details == null || !details.isDemoData) {
    throw StateError('The demonstration catalog is unavailable');
  }
  final variant = details.findVariant(size: 'M', colorName: 'Red');
  if (variant == null) throw StateError('The sample variant is unavailable');
  return OrderConfirmationViewModel.preview(
    storeId: details.product.store.id,
    storeName: details.store?.name ?? details.product.store.name,
    pickupAddress: details.store?.address,
    fulfillment: scenario == 'delivery'
        ? FulfillmentMethod.homeDelivery
        : FulfillmentMethod.storePickup,
    deliveryAddress: scenario == 'delivery'
        ? const DeliveryAddress(
            name: 'Sample recipient',
            line1: '12 Example Street · sample address',
            city: 'Chennai',
            region: 'Tamil Nadu',
            postalCode: '600017',
          )
        : null,
    paymentMethod: scenario == 'delivery'
        ? CheckoutPaymentMethod.cashOnDelivery
        : CheckoutPaymentMethod.online,
    items: [
      ConfirmationItem(
        storeId: details.product.store.id,
        productId: details.product.id,
        variantId: variant.id,
        name: details.product.name,
        image: variant.images.firstOrNull ?? details.product.imageUrl,
        color: variant.colorName,
        size: variant.size,
        quantity: 2,
        unitPrice: variant.money ?? details.listing.money,
      ),
    ],
  );
}
