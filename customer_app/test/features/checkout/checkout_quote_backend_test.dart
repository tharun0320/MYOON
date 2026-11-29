import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/checkout/data/checkout_quote_config.dart';
import 'package:wearnow_customer/features/checkout/data/checkout_quote_repository.dart';
import 'package:wearnow_customer/features/checkout/data/supabase_checkout_quote_repository.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_models.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_quote_models.dart';

import 'quote_contract_fixture.dart';

void main() {
  group('CheckoutQuoteBackendConfig', () {
    test('is disabled by default in test/preview environment', () {
      expect(CheckoutQuoteBackendConfig.enabled, isFalse);
    });
  });

  group('ServerCheckoutQuote Domain Model', () {
    test('deserializes READY wire payload and maps to CheckoutQuote', () {
      final json = <String, dynamic>{
        'status': 'READY',
        'contract_version': 1,
        'lifecycle': 'CURRENT',
        'created_at': DateTime.now()
            .toUtc()
            .subtract(const Duration(seconds: 1))
            .toIso8601String(),
        'quote_id': 'd8f60c3a-c1af-4c0f-acab-a179d473df7a',
        'request_id': '50000000-0000-0000-0000-000000000001',
        'store_id': 'store-test',
        'address_id': '30000000-0000-0000-0000-000000000001',
        'destination_postal_code': '600018',
        'destination_state_code': '33',
        'seller_state_code': '33',
        'is_interstate': false,
        'expires_at': DateTime.now()
            .toUtc()
            .add(const Duration(minutes: 15))
            .toIso8601String(),
        'server_time': DateTime.now().toUtc().toIso8601String(),
        'pricing': {
          'subtotal_paise': 289900,
          'delivery_fee_paise': 10000,
          'delivery_fee_discount_paise': 0,
          'tax_included_in_subtotal_paise': 13805,
          'added_goods_tax_paise': 0,
          'cgst_paise': 6903,
          'sgst_paise': 6902,
          'igst_paise': 0,
          'delivery_tax_paise': 0,
          'delivery_cgst_paise': 0,
          'delivery_sgst_paise': 0,
          'delivery_igst_paise': 0,
          'total_tax_informational_paise': 13805,
          'other_charges_paise': 0,
          'discount_paise': 0,
          'total_payable_paise': 299900,
          'tax_model': 'inclusive',
          'is_free_delivery': false,
          'currency': 'INR',
        },
        'lines': [
          {
            'product_id': 'prod-1',
            'offer_id': 'off-1',
            'hsn_code': '6204',
            'quantity': 1,
            'unit_price_paise': 289900,
            'line_total_paise': 289900,
            'tax_rate_basis_points': 500,
            'is_tax_inclusive': true,
            'taxable_value_paise': 276095,
            'tax_paise': 13805,
            'cgst_paise': 6903,
            'sgst_paise': 6902,
            'igst_paise': 0,
          },
        ],
        'delivery_estimate': {
          'min_days': 1,
          'max_days': 2,
          'postal_code': '600018',
        },
      };

      final serverQuote = ServerCheckoutQuote.fromJson(json);

      expect(serverQuote.status, CheckoutQuoteStatus.ready);
      expect(serverQuote.isReady, isTrue);
      expect(serverQuote.quoteId, 'd8f60c3a-c1af-4c0f-acab-a179d473df7a');
      expect(serverQuote.requestId, '50000000-0000-0000-0000-000000000001');
      expect(serverQuote.storeId, 'store-test');
      expect(serverQuote.isInterstate, isFalse);
      expect(serverQuote.pricing?.subtotalPaise, 289900);
      expect(serverQuote.pricing?.fulfillmentFeePaise, 10000);
      expect(serverQuote.pricing?.totalPayablePaise, 299900);
      expect(serverQuote.pricing?.gstBreakdown.cgstPaise, 6903);
      expect(serverQuote.pricing?.gstBreakdown.sgstPaise, 6902);
      expect(serverQuote.pricing?.gstBreakdown.igstPaise, 0);
      expect(serverQuote.lines.length, 1);
      expect(serverQuote.lines.first.hsnCode, '6204');
      expect(serverQuote.lines.first.taxRateBasisPoints, 500);
      expect(serverQuote.deliveryEstimate?.minDays, 1);
      expect(serverQuote.deliveryEstimate?.maxDays, 2);

      final quote = serverQuote.toCheckoutQuote();
      expect(quote, isNotNull);
      expect(quote!.storeId, 'store-test');
      expect(quote.fulfillment, FulfillmentMethod.homeDelivery);
      expect(quote.subtotal.unitMinor, 289900);
      expect(quote.fulfillmentFee?.unitMinor, 10000);
      expect(quote.tax?.unitMinor, 0);
      expect(quote.includedTax?.unitMinor, 13805);
      expect(quote.cgst?.unitMinor, 6903);
      expect(quote.sgst?.unitMinor, 6902);
      expect(quote.igst, isNull);
      expect(quote.otherCharges?.unitMinor, 0);
      expect(quote.discount?.unitMinor, 0);
    });

    test('deserializes DELIVERY_UNAVAILABLE payload', () {
      final json = <String, dynamic>{
        'status': 'DELIVERY_UNAVAILABLE',
        'store_id': 'store-test',
        'postal_code': '600019',
        'reason': 'Store does not deliver to PIN code 600019',
      };

      final serverQuote = ServerCheckoutQuote.fromJson(json);
      expect(serverQuote.status, CheckoutQuoteStatus.deliveryUnavailable);
      expect(serverQuote.isReady, isFalse);
      expect(serverQuote.reason, isNot(contains('600019')));
      expect(serverQuote.toCheckoutQuote(), isNull);
    });

    test('deserializes STOCK_CHANGED payload with affected items', () {
      final json = <String, dynamic>{
        'status': 'STOCK_CHANGED',
        'store_id': 'store-test',
        'reason': 'Items in your cart have stock or availability changes',
        'affected_items': [
          {
            'product_id': 'prod-1',
            'variant_id': 'var-1',
            'product_name': 'Silk Saree',
            'requested_quantity': 2,
            'reason': 'Requested quantity exceeds current variant stock',
          },
        ],
      };

      final serverQuote = ServerCheckoutQuote.fromJson(json);
      expect(serverQuote.status, CheckoutQuoteStatus.stockChanged);
      expect(serverQuote.affectedItems.length, 1);
      expect(serverQuote.affectedItems.first.productId, 'prod-1');
      expect(
        serverQuote.affectedItems.first.reason,
        contains('exceeds current variant stock'),
      );
    });

    test('deserializes PRICE_CHANGED payload with price deltas', () {
      final json = <String, dynamic>{
        'status': 'PRICE_CHANGED',
        'store_id': 'store-test',
        'reason':
            'Catalog prices have changed since items were added to your cart',
        'affected_items': [
          {
            'product_id': 'prod-1',
            'variant_id': 'var-1',
            'observed_price_paise': 289900,
            'current_price_paise': 319900,
          },
        ],
      };

      final serverQuote = ServerCheckoutQuote.fromJson(json);
      expect(serverQuote.status, CheckoutQuoteStatus.priceChanged);
      expect(serverQuote.affectedItems.first.observedPricePaise, 289900);
      expect(serverQuote.affectedItems.first.currentPricePaise, 319900);
    });

    test('deserializes QUOTE_EXPIRED payload', () {
      final json = <String, dynamic>{
        'status': 'QUOTE_EXPIRED',
        'quote_id': 'd8f60c3a-c1af-4c0f-acab-a179d473df7a',
        'store_id': 'store-test',
      };

      final serverQuote = ServerCheckoutQuote.fromJson(json);
      expect(serverQuote.status, CheckoutQuoteStatus.quoteExpired);
      expect(serverQuote.isReady, isFalse);
    });
  });

  group('SupabaseCheckoutQuoteRepository', () {
    test('calls checkout_quote RPC and parses response', () async {
      final rpcCalls = <Map<String, dynamic>>[];
      Future<dynamic> mockRpc(
        String function,
        Map<String, dynamic> params,
      ) async {
        rpcCalls.add({'function': function, 'params': params});
        final json = readyQuoteJson();
        json['store_id'] = params['p_store_id'];
        json['address_id'] = params['p_address_id'];
        json['request_id'] = params['p_request_id'];
        json['pricing'].addAll({
          'subtotal_paise': 150000,
          'delivery_fee_paise': 5000,
          'tax_included_in_subtotal_paise': 7143,
          'cgst_paise': 3572,
          'sgst_paise': 3571,
          'total_tax_informational_paise': 8668,
          'other_charges_paise': 0,
          'discount_paise': 0,
          'total_payable_paise': 155000,
          'tax_model': 'inclusive',
          'is_free_delivery': false,
          'currency': 'INR',
        });
        return json;
      }

      final repository = SupabaseCheckoutQuoteRepository(
        rpc: mockRpc,
        currentUserId: () => 'user-123',
        userId: 'user-123',
      );

      final quote = await repository.getQuote(
        storeId: 'store-boutique',
        addressId: quoteAddress,
      );

      expect(rpcCalls.length, 1);
      expect(rpcCalls.first['function'], 'checkout_quote');
      expect(rpcCalls.first['params']['p_store_id'], 'store-boutique');
      expect(rpcCalls.first['params']['p_address_id'], quoteAddress);
      expect(rpcCalls.first['params']['p_request_id'], isNotNull);
      expect(quote.status, CheckoutQuoteStatus.ready);
      expect(quote.pricing?.totalPayablePaise, 155000);
    });

    test('throws CheckoutQuoteFailure on account change', () async {
      var currentId = 'user-initial';
      final repository = SupabaseCheckoutQuoteRepository(
        rpc: (fn, params) async => <String, dynamic>{},
        currentUserId: () => currentId,
        userId: 'user-initial',
      );

      currentId = 'user-switched';
      expect(
        () => repository.getQuote(storeId: 'store-1', addressId: 'addr-1'),
        throwsA(isA<CheckoutQuoteFailure>()),
      );
    });

    test('calls checkout_quote_status RPC for revalidation', () async {
      final rpcCalls = <Map<String, dynamic>>[];
      Future<dynamic> mockRpc(
        String function,
        Map<String, dynamic> params,
      ) async {
        rpcCalls.add({'function': function, 'params': params});
        return {
          'status': 'QUOTE_EXPIRED',
          'quote_id': params['p_quote_id'],
          'store_id': 'store-boutique',
        };
      }

      final repository = SupabaseCheckoutQuoteRepository(
        rpc: mockRpc,
        currentUserId: () => 'user-123',
        userId: 'user-123',
      );

      final quote = await repository.revalidateQuote(
        quoteId: 'quote-uuid-99',
        storeId: 'store-boutique',
      );

      expect(rpcCalls.length, 1);
      expect(rpcCalls.first['function'], 'checkout_quote_status');
      expect(rpcCalls.first['params']['p_quote_id'], 'quote-uuid-99');
      expect(quote.status, CheckoutQuoteStatus.quoteExpired);
    });
  });
}
