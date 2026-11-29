import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_models.dart';
import 'package:wearnow_customer/features/checkout/presentation/providers/checkout_draft_provider.dart';

void main() {
  const cap = CheckoutCapabilities(
    deliveryPreview: true,
    pickupPreview: true,
    onlinePaymentPreview: true,
    cashOnDeliveryPreview: true,
  );
  test('delivery fixed by default; stale pickup cannot change draft or enable payment', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final sub = container.listen(checkoutDraftProvider('store'), (_, _) {});
    addTearDown(sub.close);
    final controller = container.read(checkoutDraftProvider('store').notifier);
    expect(
      container.read(checkoutDraftProvider('store')).fulfillment,
      FulfillmentMethod.homeDelivery,
    );
    controller.selectFulfillment(FulfillmentMethod.storePickup, cap);
    expect(
      container.read(checkoutDraftProvider('store')).fulfillment,
      FulfillmentMethod.homeDelivery,
    );
    expect(cap.allowsFulfillment(FulfillmentMethod.storePickup), isFalse);
    expect(
      cap.allowsPayment(
        FulfillmentMethod.storePickup,
        CheckoutPaymentMethod.online,
      ),
      isFalse,
    );
  });
}
