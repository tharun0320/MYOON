import '../domain/checkout_models.dart';

abstract class CheckoutCapabilityRepository {
  const CheckoutCapabilityRepository();
  CheckoutCapabilities forStore(String storeId);
}

/// UI demonstration only. Store-specific service availability is unverified.
class PreviewCheckoutCapabilityRepository
    implements CheckoutCapabilityRepository {
  const PreviewCheckoutCapabilityRepository();

  @override
  CheckoutCapabilities forStore(String storeId) => const CheckoutCapabilities(
    deliveryPreview: true,
    pickupPreview: false,
    onlinePaymentPreview: true,
    cashOnDeliveryPreview: true,
  );
}
