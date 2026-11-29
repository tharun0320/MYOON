import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../cart/domain/cart_models.dart';
import '../../../addresses/presentation/address_provider.dart';
import '../../data/checkout_capability_repository.dart';
import '../../domain/checkout_models.dart';
import 'checkout_quote_provider.dart';

final checkoutCapabilityRepositoryProvider =
    Provider<CheckoutCapabilityRepository>(
      (ref) => const PreviewCheckoutCapabilityRepository(),
    );

/// Server-authoritative checkout quote provider when enabled; null in preview mode.
final checkoutQuoteProvider = Provider.family<CheckoutQuote?, String>((
  ref,
  storeId,
) {
  if (!ref.watch(checkoutQuoteBackendEnabledProvider)) {
    return null;
  }
  final response = ref.watch(checkoutQuoteControllerProvider(storeId));
  final serverQuote = response.isLoading || response.hasError
      ? null
      : response.value;
  return serverQuote?.toCheckoutQuote();
});

final checkoutDraftProvider = NotifierProvider.autoDispose
    .family<CheckoutDraftController, CheckoutDraft, String>(
      CheckoutDraftController.new,
    );

class CheckoutDraft {
  const CheckoutDraft({
    this.fulfillment = FulfillmentMethod.homeDelivery,
    this.payment,
    this.address = const DeliveryAddress(),
    this.attempted = false,
    this.feedback,
    this.addressSelectionRevision = 0,
    this.savedAddressId,
  });

  final FulfillmentMethod? fulfillment;
  final CheckoutPaymentMethod? payment;
  final DeliveryAddress address;
  final bool attempted;
  final String? feedback;
  final int addressSelectionRevision;
  final String? savedAddressId;

  CheckoutDraft copyWith({
    FulfillmentMethod? fulfillment,
    CheckoutPaymentMethod? payment,
    bool clearPayment = false,
    DeliveryAddress? address,
    bool? attempted,
    String? feedback,
    bool clearFeedback = false,
    int? addressSelectionRevision,
    String? savedAddressId,
    bool clearSavedAddressId = false,
  }) => CheckoutDraft(
    fulfillment: fulfillment ?? this.fulfillment,
    payment: clearPayment ? null : payment ?? this.payment,
    address: address ?? this.address,
    attempted: attempted ?? this.attempted,
    feedback: clearFeedback ? null : feedback ?? this.feedback,
    addressSelectionRevision:
        addressSelectionRevision ?? this.addressSelectionRevision,
    savedAddressId: clearSavedAddressId
        ? null
        : savedAddressId ?? this.savedAddressId,
  );
}

class CheckoutDraftController extends Notifier<CheckoutDraft> {
  CheckoutDraftController(this.storeId);
  final String storeId;

  @override
  CheckoutDraft build() {
    // Address snapshots belong to the current identity, including on auth errors.
    ref.watch(addressIdentityProvider);
    return const CheckoutDraft();
  }

  void selectFulfillment(
    FulfillmentMethod method,
    CheckoutCapabilities capabilities,
  ) {
    if (method != FulfillmentMethod.homeDelivery ||
        !capabilities.allowsFulfillment(method)) {
      return;
    }
    state = state.copyWith(
      fulfillment: method,
      clearPayment:
          state.payment != null &&
          !capabilities.allowsPayment(method, state.payment!),
      clearFeedback: true,
    );
  }

  void selectPayment(
    CheckoutPaymentMethod method,
    CheckoutCapabilities capabilities,
  ) {
    final fulfillment = state.fulfillment;
    if (fulfillment == null ||
        !capabilities.allowsPayment(fulfillment, method)) {
      return;
    }
    state = state.copyWith(payment: method, clearFeedback: true);
  }

  void updateAddress(DeliveryAddress address) => state = state.copyWith(
    address: address,
    clearFeedback: true,
    clearSavedAddressId: true,
  );

  /// Explicit snapshot selection, never an automatic default or pickup address.
  void chooseSavedAddress(DeliveryAddress address, {String? savedAddressId}) {
    if (state.fulfillment != FulfillmentMethod.homeDelivery ||
        address.errors.isNotEmpty) {
      return;
    }
    state = state.copyWith(
      address: address,
      savedAddressId: savedAddressId,
      clearSavedAddressId: savedAddressId == null,
      addressSelectionRevision: state.addressSelectionRevision + 1,
      clearFeedback: true,
    );
  }

  /// A valid draft only displays preview feedback; it never submits an order.
  bool review(StoreCart? cart, CheckoutCapabilities capabilities) {
    if (cart == null ||
        cart.storeId != storeId ||
        cart.summary.subtotal == null) {
      state = state.copyWith(
        attempted: true,
        feedback: 'This boutique cart changed. Return to Cart and review it.',
      );
      return false;
    }
    final fulfillment = state.fulfillment;
    if (fulfillment != FulfillmentMethod.homeDelivery ||
        !capabilities.allowsFulfillment(fulfillment!)) {
      state = state.copyWith(
        attempted: true,
        feedback: 'Home Delivery is not available for this store.',
      );
      return false;
    }
    if (fulfillment == FulfillmentMethod.homeDelivery &&
        state.address.errors.isNotEmpty) {
      state = state.copyWith(
        attempted: true,
        feedback: 'Complete the delivery address to continue.',
      );
      return false;
    }
    if (state.payment == null ||
        !capabilities.allowsPayment(fulfillment, state.payment!)) {
      state = state.copyWith(
        attempted: true,
        feedback: 'Choose a payment preview method to continue.',
      );
      return false;
    }
    state = state.copyWith(
      attempted: true,
      feedback:
          'Checkout preview only — orders and payments are not connected yet.',
    );
    return true;
  }
}
