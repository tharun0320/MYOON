import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/commerce/commerce_models.dart';
import 'package:wearnow_customer/features/cart/domain/cart_models.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_models.dart';
import 'package:wearnow_customer/features/checkout/data/checkout_quote_repository.dart';
import 'package:wearnow_customer/features/checkout/data/supabase_checkout_quote_repository.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_quote_models.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';

import 'quote_contract_fixture.dart';

void main() {
  test('typed authoritative total cannot bypass nonnegative safe-integer validation', () async {
    final details = (await const PreviewProductRepository(
      PreviewHomeRepository(),
    ).getById('prod-chennai-01'))!;
    final cart = StoreCart(
      storeId: details.product.store.id,
      lines: [
        CartLine(
          details: details,
          quantity: 1,
          price: const Money(currency: 'INR', unitMinor: 250000),
        ),
      ],
    );
    for (final total in [-1, 9007199254740992]) {
      final quote = CheckoutQuote(
        storeId: cart.storeId,
        fulfillment: FulfillmentMethod.homeDelivery,
        subtotal: const Money(currency: 'INR', unitMinor: 250000),
        fulfillmentFee: Money(
          currency: 'INR',
          unitMinor: total < 0 ? 0 : total - 250000,
        ),
        tax: const Money(currency: 'INR', unitMinor: 0),
        otherCharges: const Money(currency: 'INR', unitMinor: 0),
        discount: Money(currency: 'INR', unitMinor: total < 0 ? 250001 : 0),
        authoritativeTotal: Money(currency: 'INR', unitMinor: total),
      );
      expect(
        CheckoutPricing.forCart(
          cart,
          FulfillmentMethod.homeDelivery,
          quote: quote,
        ).total,
        isNull,
      );
    }
  });

  test('pricing preserves zero, exclusive delivery tax, discounts, mixed goods and odd paisa', () {
    final cases = [
      // Hand-calculated inclusive goods + inclusive delivery: 250000+10000.
      ({'delivery_fee_paise': 10000, 'total_payable_paise': 260000}, 0, 260000),
      // Exclusive goods and delivery: 250000+12500+10000+1800.
      (
        {
          'tax_model': 'exclusive',
          'tax_included_in_subtotal_paise': 0,
          'added_goods_tax_paise': 12500,
          'cgst_paise': 6250,
          'sgst_paise': 6250,
          'delivery_tax_paise': 1800,
          'delivery_cgst_paise': 900,
          'delivery_sgst_paise': 900,
          'total_tax_informational_paise': 14300,
          'total_payable_paise': 274300,
        },
        14300,
        274300,
      ),
      (
        {
          'delivery_fee_paise': 0,
          'delivery_tax_paise': 0,
          'delivery_cgst_paise': 0,
          'delivery_sgst_paise': 0,
          'total_tax_informational_paise': 11905,
          'is_free_delivery': true,
          'total_payable_paise': 250000,
        },
        0,
        250000,
      ),
      ({'discount_paise': 501, 'total_payable_paise': 259499}, 0, 259499),
      // Mixed taxable/exempt goods may retain less included goods tax.
      (
        {
          'tax_included_in_subtotal_paise': 4762,
          'cgst_paise': 2381,
          'sgst_paise': 2381,
          'total_tax_informational_paise': 6287,
        },
        0,
        260000,
      ),
      (
        {
          'subtotal_paise': 250001,
          'delivery_fee_paise': 10001,
          'discount_paise': 3,
          'total_payable_paise': 259999,
        },
        0,
        259999,
      ),
      // Existing SQL exempts goods while retaining informational delivery tax.
      (
        {
          'tax_model': 'exempt',
          'tax_included_in_subtotal_paise': 0,
          'cgst_paise': 0,
          'sgst_paise': 0,
          'total_tax_informational_paise': 1525,
        },
        0,
        260000,
      ),
    ];
    for (final (changes, addedTax, payable) in cases) {
      final json = readyQuoteJson();
      json['pricing'].addAll(changes);
      final quote = ServerCheckoutQuote.fromJson(json);
      expect(quote.isReady, isTrue, reason: '$changes');
      expect(quote.toCheckoutQuote()?.tax?.unitMinor, addedTax);
      expect(quote.toCheckoutQuote()?.authoritativeTotal?.unitMinor, payable);
    }
  });

  test(
    'server remaining TTL handles skew and transport delay conservatively',
    () {
      final serverNow = DateTime.utc(2030, 1, 1, 12);
      final clientBehind = serverNow.subtract(const Duration(hours: 1));
      final json = readyQuoteJson(now: serverNow);
      final quote = ServerCheckoutQuote.fromJson(
        json,
        receivedAt: clientBehind,
        requestStartedAt: clientBehind.subtract(const Duration(minutes: 2)),
      );
      expect(
        quote.isReadyAt(clientBehind.add(const Duration(minutes: 12))),
        isTrue,
      );
      expect(
        quote.isReadyAt(clientBehind.add(const Duration(minutes: 13))),
        isFalse,
      );
      expect(
        ServerCheckoutQuote.fromJson(
          json,
          receivedAt: serverNow.add(const Duration(hours: 1)),
        ).isReadyAt(serverNow.add(const Duration(hours: 1))),
        isFalse,
      );
    },
  );

  test('PIN-only SQL delivery estimate never invents arrival days', () {
    expect(
      ServerCheckoutQuote.fromJson(readyQuoteJson()).deliveryEstimate,
      isNull,
    );
  });
  test('fresh local PostgreSQL corrected response replays with authoritative 260000 paise', () {
    final json = jsonDecode(
      File('test/features/checkout/fixtures/postgres_ready_corrected.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>;
    final recordedServer = DateTime.parse(json['server_time'] as String);
    final now = DateTime.now().toUtc();
    final shift = now.difference(recordedServer);
    for (final field in ['created_at', 'server_time', 'expires_at']) {
      json[field] = DateTime.parse(json[field] as String)
          .add(shift)
          .toIso8601String();
    }
    final quote = ServerCheckoutQuote.fromJson(json);
    expect(quote.isReady, isTrue);
    expect(quote.toCheckoutQuote()?.authoritativeTotal?.unitMinor, 260000);
    expect(quote.toCheckoutQuote()?.tax?.unitMinor, 0);
  });
  test(
    'saved PostgreSQL inclusive delivery tax is informational, not added twice',
    () {
      final quote = ServerCheckoutQuote.fromJson(readyQuoteJson());
      expect(quote.isReady, isTrue);
      expect(quote.toCheckoutQuote()!.tax!.unitMinor, 0);
      expect(quote.pricing!.totalPayablePaise, 260000);
    },
  );

  test('old saved response without lifecycle metadata cannot be READY', () {
    final old = jsonDecode(
      File('test/features/checkout/fixtures/postgres_ready_saved.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(ServerCheckoutQuote.fromJson(old).isReady, isFalse);
  });

  for (final field in [
    'contract_version',
    'quote_id',
    'request_id',
    'store_id',
    'address_id',
    'created_at',
    'server_time',
    'expires_at',
    'lifecycle',
    'pricing',
  ]) {
    test('READY without $field fails closed', () {
      final json = readyQuoteJson()..remove(field);
      final quote = ServerCheckoutQuote.fromJson(json);
      expect(quote.status, isNot(CheckoutQuoteStatus.ready));
      expect(quote.toCheckoutQuote(), isNull);
    });
  }

  for (final field in [
    'subtotal_paise',
    'delivery_fee_paise',
    'added_goods_tax_paise',
    'tax_included_in_subtotal_paise',
    'cgst_paise',
    'sgst_paise',
    'igst_paise',
    'delivery_tax_paise',
    'delivery_cgst_paise',
    'delivery_sgst_paise',
    'delivery_igst_paise',
    'total_tax_informational_paise',
    'other_charges_paise',
    'discount_paise',
    'delivery_fee_discount_paise',
    'total_payable_paise',
    'currency',
    'tax_model',
  ]) {
    test('READY without mandatory pricing $field fails closed', () {
      final json = readyQuoteJson();
      (json['pricing'] as Map).remove(field);
      expect(ServerCheckoutQuote.fromJson(json).toCheckoutQuote(), isNull);
    });
  }
  test(
    'typed READY cannot override an expired deadline with a later usableUntil',
    () {
      final valid = ServerCheckoutQuote.fromJson(readyQuoteJson());
      final quote = ServerCheckoutQuote(
        status: CheckoutQuoteStatus.ready,
        storeId: valid.storeId,
        quoteId: valid.quoteId,
        requestId: valid.requestId,
        addressId: valid.addressId,
        pricing: valid.pricing,
        lifecycle: 'CURRENT',
        createdAt: DateTime.utc(2000),
        serverTime: DateTime.utc(2000, 1, 1, 0, 1),
        expiresAt: DateTime.utc(2000, 1, 1, 0, 2),
        usableUntil: DateTime.utc(2099),
      );
      expect(quote.toCheckoutQuote(), isNull);
    },
  );

  final invalid = <String, Object?>{
    'contract_version': 999,
    'quote_id': 'not-uuid',
    'request_id': '',
    'address_id': 42,
    'store_id': '',
    'created_at': 'invalid',
    'server_time': '2026-99-99T12:00:00Z',
    'expires_at': '2000-01-01T00:00:00Z',
    'lifecycle': 'SUPERSEDED',
    'status': 123,
  };
  for (final entry in invalid.entries) {
    test('invalid READY ${entry.key} fails closed without throwing', () {
      final json = readyQuoteJson()..[entry.key] = entry.value;
      final quote = ServerCheckoutQuote.fromJson(json);
      expect(quote.status, isNot(CheckoutQuoteStatus.ready));
      expect(quote.toCheckoutQuote(), isNull);
    });
  }
  for (final amount in [0.5, 10000.0, '10000', -1, 9007199254740992, null]) {
    test('unsafe or noninteger paise $amount fails closed', () {
      final json = readyQuoteJson();
      json['pricing']['delivery_fee_paise'] = amount;
      expect(ServerCheckoutQuote.fromJson(json).toCheckoutQuote(), isNull);
    });
  }
  test('inconsistent server total and tax components fail closed', () {
    for (final field in [
      'total_payable_paise',
      'delivery_cgst_paise',
      'cgst_paise',
      'total_tax_informational_paise',
    ]) {
      final json = readyQuoteJson();
      json['pricing'][field] += 1;
      expect(
        ServerCheckoutQuote.fromJson(json).toCheckoutQuote(),
        isNull,
        reason: field,
      );
    }
  });
  test('invalid timestamp order and missing timezone fail closed', () {
    for (final change in [
      {'created_at': '2099-01-01T00:00:00Z'},
      {'server_time': '2099-01-01T00:00:00Z'},
      {'expires_at': '2026-02-30T00:00:00Z'},
      {'server_time': '2026-11-08T00:00:00'},
    ]) {
      final json = readyQuoteJson()..addAll(change);
      expect(ServerCheckoutQuote.fromJson(json).toCheckoutQuote(), isNull);
    }
  });

  for (final status in [
    ...CheckoutQuoteStatus.values
        .where((s) => s != CheckoutQuoteStatus.ready)
        .map((s) => s.wireName),
    'STORE_CLOSED',
    'STORE_SUSPENDED',
    'SELLER_NOT_REGISTERED',
    'ADDRESS_INVALID',
    'SUPERSEDED',
    'FUTURE_STATUS',
    '',
    null,
  ]) {
    test('nonREADY $status discards even malformed leftover pricing', () {
      final json = readyQuoteJson()
        ..['status'] = status
        ..['pricing'] = 'malformed';
      final quote = ServerCheckoutQuote.fromJson(json);
      expect(quote.isReady, isFalse);
      expect(quote.toCheckoutQuote(), isNull);
      expect(quote.pricing, isNull);
    });
  }

  test(
    'repository rejects READY for a different request, store or address',
    () async {
      for (final field in ['request_id', 'store_id', 'address_id']) {
        final repo = SupabaseCheckoutQuoteRepository(
          userId: 'fixture-user',
          currentUserId: () => 'fixture-user',
          rpc: (_, _) async => readyQuoteJson()
            ..[field] = field == 'store_id'
                ? 'other-store'
                : '60000000-0000-0000-0000-000000000099',
        );
        final result = await repo.getQuote(
          storeId: quoteStore,
          addressId: quoteAddress,
          requestId: quoteRequest,
        );
        expect(result.toCheckoutQuote(), isNull, reason: field);
      }
    },
  );
  test('repository never exposes arbitrary transport exceptions', () async {
    final repo = SupabaseCheckoutQuoteRepository(
      userId: 'fixture-user',
      currentUserId: () => 'fixture-user',
      rpc: (_, _) async {
        throw StateError('SECRET fixture token and private address');
      },
    );
    await expectLater(
      repo.getQuote(
        storeId: quoteStore,
        addressId: quoteAddress,
        requestId: quoteRequest,
      ),
      throwsA(
        isA<CheckoutQuoteFailure>().having(
          (e) => e.message,
          'sanitized',
          isNot(contains('SECRET')),
        ),
      ),
    );
  });
}
