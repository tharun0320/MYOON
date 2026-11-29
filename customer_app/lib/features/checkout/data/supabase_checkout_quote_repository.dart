import 'dart:math';

import '../domain/checkout_quote_models.dart';
import 'checkout_quote_repository.dart';

typedef CheckoutQuoteRpc = Future<dynamic> Function(
  String function,
  Map<String, dynamic> params,
);

class SupabaseCheckoutQuoteRepository implements CheckoutQuoteRepository {
  SupabaseCheckoutQuoteRepository({
    required this.rpc,
    required this.currentUserId,
    required this.userId,
  });

  final CheckoutQuoteRpc rpc;
  final String? Function() currentUserId;
  final String userId;

  static String generateRequestId() {
    final r = Random.secure();
    final bytes = List.generate(16, (_) => r.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  void _checkIdentity() {
    if (userId.isEmpty || currentUserId() != userId) {
      throw const CheckoutQuoteFailure(
        'Account changed. Please reload your checkout session.',
      );
    }
  }

  @override
  Future<ServerCheckoutQuote> getQuote({
    required String storeId,
    required String addressId,
    String? requestId,
  }) async {
    _checkIdentity();
    try {
      final effectiveRequestId = requestId ?? generateRequestId();
      final elapsed = Stopwatch()..start();
      final response = await rpc('checkout_quote', {
        'p_store_id': storeId,
        'p_address_id': addressId,
        'p_request_id': effectiveRequestId,
      });
      _checkIdentity();
      if (response is! Map<String, dynamic>) {
        throw const CheckoutQuoteFailure(
          'Unexpected response from checkout_quote RPC',
        );
      }
      final receivedAt = DateTime.now().toUtc();
      return ServerCheckoutQuote.fromJson(
        response,
        expectedStoreId: storeId,
        expectedAddressId: addressId,
        expectedRequestId: effectiveRequestId,
        receivedAt: receivedAt,
        requestStartedAt: receivedAt.subtract(elapsed.elapsed),
      );
    } on CheckoutQuoteFailure {
      rethrow;
    } catch (_) {
      throw const CheckoutQuoteFailure(
        'Unable to confirm delivery quote. Please retry.',
      );
    }
  }

  @override
  Future<ServerCheckoutQuote> revalidateQuote({
    required String quoteId,
    required String storeId,
  }) async {
    _checkIdentity();
    try {
      final elapsed = Stopwatch()..start();
      final response = await rpc('checkout_quote_status', {
        'p_quote_id': quoteId,
      });
      _checkIdentity();
      if (response is! Map<String, dynamic>) {
        throw const CheckoutQuoteFailure(
          'Unexpected response from checkout_quote_status RPC',
        );
      }
      final receivedAt = DateTime.now().toUtc();
      return ServerCheckoutQuote.fromJson(
        response,
        expectedStoreId: storeId,
        expectedQuoteId: quoteId,
        receivedAt: receivedAt,
        requestStartedAt: receivedAt.subtract(elapsed.elapsed),
      );
    } on CheckoutQuoteFailure {
      rethrow;
    } catch (_) {
      throw const CheckoutQuoteFailure(
        'Unable to confirm delivery quote. Please retry.',
      );
    }
  }
}
