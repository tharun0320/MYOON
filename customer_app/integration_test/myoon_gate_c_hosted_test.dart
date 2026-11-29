import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wearnow_customer/features/checkout/data/supabase_checkout_quote_repository.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_quote_models.dart';
import 'package:wearnow_customer/main.dart' as app;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('owner-authorized genuine Gate C PostgREST acceptance', (
    tester,
  ) async {
    const approved = bool.fromEnvironment('MYOON_GATE_C_APPROVED_WRITES');
    const phase = String.fromEnvironment('MYOON_GATE_C_PHASE');
    const store = 'gate-c-010-store';
    const offer = 'gate-c-010-offer';
    const address = 'c0100000-0000-4000-8000-000000000008';
    expect(
      approved,
      true,
      reason: 'Explicit test-write authorization required',
    );
    expect(
      const String.fromEnvironment('SUPABASE_PROJECT_REF'),
      'lwjkngivfhgkliqiucwv',
    );
    await tester.runAsync(
      () => app.main().timeout(const Duration(seconds: 40)),
    );
    await tester.pump();
    await tester.runAsync(() async {
      var passed = 0;
      void check(bool ok, String label) {
        expect(ok, true, reason: label);
        passed++;
        debugPrint('MYOON_GATE_C: PASS $label');
      }

      final client = Supabase.instance.client;
      check(
        client.auth.currentSession != null,
        'existing real session available',
      );
      final user = (await client.auth.getUser().timeout(
        const Duration(seconds: 15),
      )).user!;
      check(
        user.identities?.any((i) => i.provider == 'google') == true,
        'server confirms Google identity',
      );
      final repo = SupabaseCheckoutQuoteRepository(
        rpc: (name, params) => client
            .rpc(name, params: params)
            .timeout(const Duration(seconds: 20)),
        currentUserId: () => client.auth.currentUser?.id,
        userId: user.id,
      );
      if (phase == 'secondary') {
        check(
          !user.id.endsWith('9e58a2d5'),
          'distinct authorized second account',
        );
        const foreignQuote = String.fromEnvironment('MYOON_GATE_C_QUOTE_ID');
        check(
          foreignQuote.isNotEmpty,
          'captured primary quote resource supplied',
        );
        final quotes = await client
            .from('checkout_quotes')
            .select('id')
            .eq('id', foreignQuote);
        final lines = await client
            .from('checkout_quote_lines')
            .select('id')
            .eq('quote_id', foreignQuote);
        final addresses = await client
            .from('customer_addresses')
            .select('id')
            .eq('id', address);
        check(quotes.isEmpty, 'foreign quote hidden by RLS');
        check(lines.isEmpty, 'foreign quote lines hidden by RLS');
        check(addresses.isEmpty, 'foreign address hidden by RLS');
        final status = await repo.revalidateQuote(
          quoteId: foreignQuote,
          storeId: store,
        );
        check(
          status.status == CheckoutQuoteStatus.quoteUnavailable &&
              status.pricing == null,
          'foreign status has no payable pricing',
        );
        final foreign = await repo.getQuote(storeId: store, addressId: address);
        check(
          foreign.status == CheckoutQuoteStatus.addressRequired &&
              foreign.pricing == null,
          'foreign address cannot create quote',
        );
        binding.reportData = {'phase': phase, 'passed': passed, 'failed': 0};
        return;
      }
      check(
        phase == 'primary' && user.id.endsWith('9e58a2d5'),
        'designated primary identity',
      );
      final fixture = await client
          .from('stores')
          .select('name,is_demo')
          .eq('id', store);
      check(
        fixture.length == 1 &&
            fixture.single['is_demo'] == true &&
            (fixture.single['name'] as String).startsWith('SYNTHETIC'),
        'exact synthetic catalog prerequisite',
      );
      final cartsBefore = await client
          .from('customer_carts')
          .select('id,store_id,created_at')
          .neq('store_id', store)
          .order('id');
      final linesBefore = await client
          .from('cart_lines')
          .select()
          .neq('offer_id', offer)
          .order('id');
      final addresses = await client.from('customer_addresses').select('id');
      check(
        addresses.every((a) => a['id'] == address),
        'no pre-existing address/default may be changed',
      );
      await client
          .rpc(
            'address_save',
            params: {
              'p_address_id': address,
              'p_create': true,
              'p_expected_user_id': user.id,
              'p_address': {
                'recipient_name': 'MYOON GATE C SYNTHETIC TEST',
                'contact_mobile': '9999999999',
                'line1': 'TEST ONLY - 1 Example Lane',
                'line2': 'TEST ONLY - Gate C',
                'city': 'Chennai',
                'state': 'Tamil Nadu',
                'postal_code': '600018',
                'label': 'other',
                'is_default': true,
              },
            },
          )
          .timeout(const Duration(seconds: 20));
      final fixtureLine = await client
          .from('cart_lines')
          .select('quantity')
          .eq('offer_id', offer);
      await client
          .rpc(
            'cart_mutate',
            params: {
              'p_operation': fixtureLine.isEmpty ? 'add' : 'set_quantity',
              'p_request_id':
                  SupabaseCheckoutQuoteRepository.generateRequestId(),
              'p_offer_id': offer,
              'p_quantity': 1,
            },
          )
          .timeout(const Duration(seconds: 20));
      final request = SupabaseCheckoutQuoteRepository.generateRequestId();
      final quote = await repo.getQuote(
        storeId: store,
        addressId: address,
        requestId: request,
      );
      check(
        quote.status == CheckoutQuoteStatus.ready,
        'genuine PostgREST READY parsed by Flutter repository',
      );
      check(
        quote.pricing?.subtotalPaise == 150000 &&
            quote.pricing?.totalPayablePaise == 160000,
        'server authoritative subtotal and payable',
      );
      check(
        quote.pricing?.gstBreakdown.taxIncludedInSubtotalPaise == 7143 &&
            quote.pricing?.gstBreakdown.deliveryTaxPaise == 1525,
        'included GST without double addition',
      );
      final replay = await repo.getQuote(
        storeId: store,
        addressId: address,
        requestId: request,
      );
      check(replay.quoteId == quote.quoteId, 'retry retains quote identity');
      final own = await client
          .from('checkout_quote_lines')
          .select('id')
          .eq('quote_id', quote.quoteId!);
      check(own.length == 1, 'owner sees exactly one retained quote line');
      final anonymous = SupabaseClient(
        const String.fromEnvironment('SUPABASE_URL'),
        const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
      );
      try {
        var denied = false;
        try {
          await anonymous.rpc(
            'checkout_quote_status',
            params: {'p_quote_id': quote.quoteId},
          );
        } on PostgrestException catch (e) {
          denied = e.code == '42501' || e.code == 'PGRST301';
        }
        check(denied, 'anonymous PostgREST RPC denied');
      } finally {
        await anonymous.dispose();
      }
      await client.rpc(
        'cart_mutate',
        params: {
          'p_operation': 'set_quantity',
          'p_request_id': SupabaseCheckoutQuoteRepository.generateRequestId(),
          'p_offer_id': offer,
          'p_quantity': 1,
        },
      );
      final invalid = await repo.revalidateQuote(
        quoteId: quote.quoteId!,
        storeId: store,
      );
      check(
        invalid.status == CheckoutQuoteStatus.quoteInvalidated &&
            invalid.pricing == null,
        'fixture Cart revision invalidates prior payable quote',
      );
      final conflict = await repo.getQuote(
        storeId: store,
        addressId: address,
        requestId: request,
      );
      check(
        conflict.status == CheckoutQuoteStatus.requestConflict &&
            conflict.pricing == null,
        'stale request retry fails closed',
      );
      final finalQuote = await repo.getQuote(
        storeId: store,
        addressId: address,
      );
      check(
        finalQuote.status == CheckoutQuoteStatus.ready,
        'fresh request recovers READY',
      );
      final cartsAfter = await client
          .from('customer_carts')
          .select('id,store_id,created_at')
          .neq('store_id', store)
          .order('id');
      final linesAfter = await client
          .from('cart_lines')
          .select()
          .neq('offer_id', offer)
          .order('id');
      check(
        jsonEncode(cartsBefore) == jsonEncode(cartsAfter),
        'original Cart unchanged',
      );
      check(
        jsonEncode(linesBefore) == jsonEncode(linesAfter),
        'original Cart item unchanged',
      );
      binding.reportData = {
        'phase': phase,
        'passed': passed,
        'failed': 0,
        'quote_id': finalQuote.quoteId,
        'payable_paise': finalQuote.pricing?.totalPayablePaise,
      };
    });
  });
}
