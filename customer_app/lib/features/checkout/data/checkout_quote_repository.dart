import '../domain/checkout_quote_models.dart';

class CheckoutQuoteFailure implements Exception {
  const CheckoutQuoteFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract interface class CheckoutQuoteRepository {
  Future<ServerCheckoutQuote> getQuote({
    required String storeId,
    required String addressId,
    String? requestId,
  });

  Future<ServerCheckoutQuote> revalidateQuote({
    required String quoteId,
    required String storeId,
  });
}
