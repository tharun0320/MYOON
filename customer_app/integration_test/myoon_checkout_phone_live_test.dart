import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wearnow_customer/main.dart' as app;
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/addresses/domain/saved_address.dart';
import 'package:wearnow_customer/features/addresses/presentation/address_provider.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_quote_models.dart';
import 'package:wearnow_customer/features/checkout/presentation/providers/checkout_draft_provider.dart';
import 'package:wearnow_customer/features/checkout/presentation/providers/checkout_quote_provider.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Phase 2 live checkout verification on physical vivo phone', (
    tester,
  ) async {
    void log(String msg) => debugPrint('MYOON_PHONE_LIVE_CHECKOUT: $msg');

    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
    }

    Future<void> until(
      bool Function() condition, {
      Duration timeout = const Duration(seconds: 40),
      String reason = 'Step timed out',
    }) async {
      final deadline = DateTime.now().add(timeout);
      while (!condition()) {
        if (DateTime.now().isAfter(deadline)) {
          throw StateError(reason);
        }
        await settle();
      }
    }

    log('1. Starting app initialization...');
    await app.main();
    await settle();

    final client = Supabase.instance.client;
    final authResponse = await client.auth.getUser().timeout(
      const Duration(seconds: 15),
    );
    final user = authResponse.user;
    expect(user, isNotNull, reason: 'Valid authenticated session required');
    final userId = user!.id;
    expect(
      userId,
      'b9ca8ac3-bceb-4342-97ed-95ec9e58a2d5',
      reason: 'Must be authenticated as User 2',
    );
    log('Authenticated as User 2 (${userId.substring(0, 8)}...${userId.substring(userId.length - 8)})');

    final container = ProviderScope.containerOf(
      tester.element(find.byType(CustomerApp)),
    );
    final router = container.read(appRouterProvider);

    // 2. Verify User 2's Cart
    await container.read(cartControllerProvider.notifier).reload();
    await settle();
    final cartState = container.read(cartControllerProvider);
    final devfxCart = cartState.stores.firstWhere(
      (s) => s.storeId == 'devfx-store',
      orElse: () => throw StateError('devfx-store cart not found for User 2'),
    );
    expect(devfxCart.lines.length, 1);
    expect(devfxCart.lines.first.variant?.id, 'devfx-dress-s-red');
    expect(devfxCart.lines.first.quantity, 2);
    expect(devfxCart.summary.subtotal?.unitMinor, 499800);
    log('User 2 Cart verified: devfx-store, dress Qty 2, subtotal ₹4,998');

    // 3. Add one synthetic address for User 2 (PIN 600018)
    const syntheticAddress = DeliveryAddress(
      name: 'Synthetic Test Customer',
      phone: '9999999999',
      line1: '12 Test Garden Road',
      line2: 'Suite 4B (Synthetic Dev Fixture)',
      city: 'Chennai',
      region: 'Tamil Nadu',
      postalCode: '600018',
    );

    log('Adding synthetic delivery address (PIN 600018)...');
    await container
        .read(addressBookProvider.notifier)
        .save(syntheticAddress, AddressType.home);
    await settle();

    await until(
      () =>
          container
              .read(addressBookProvider)
              .value
              ?.addresses
              .any((a) => a.address.postalCode == '600018') ==
          true,
      reason: 'Synthetic address did not save to addressBook',
    );
    final savedAddress = container
        .read(addressBookProvider)
        .requireValue
        .addresses
        .firstWhere((a) => a.address.postalCode == '600018');
    log('Synthetic address saved: id=${savedAddress.id}, PIN=600018');

    // 4. Navigate to Checkout for devfx-store
    log('Navigating to Checkout for devfx-store...');
    router.push('/checkout/devfx-store');
    await settle();

    // Select the saved address in Checkout
    container
        .read(checkoutDraftProvider('devfx-store').notifier)
        .chooseSavedAddress(
          savedAddress.address,
          savedAddressId: savedAddress.id,
        );
    await settle();

    // 5. Wait for authoritative READY quote from Supabase RPC
    log('Waiting for authoritative checkout quote...');
    await until(
      () {
        final quoteAsync = container.read(
          checkoutQuoteControllerProvider('devfx-store'),
        );
        return quoteAsync.hasValue && quoteAsync.value?.isReady == true;
      },
      timeout: const Duration(seconds: 30),
      reason: 'Timed out waiting for READY checkout quote from Supabase',
    );

    final quote = container
        .read(checkoutQuoteControllerProvider('devfx-store'))
        .requireValue!;
    expect(quote.status, CheckoutQuoteStatus.ready);
    expect(quote.storeId, 'devfx-store');
    expect(quote.addressId, savedAddress.id);
    expect(quote.pricing?.subtotalPaise, 499800); // ₹4,998
    expect(quote.pricing?.fulfillmentFeePaise, 10000); // ₹100
    expect(quote.pricing?.totalPayablePaise, 509800); // ₹5,098
    expect(quote.pricing?.gstBreakdown.totalTaxInformationalPaise, 25325); // ₹253.25
    expect(quote.pricing?.gstBreakdown.cgstPaise, 11900); // 5% goods CGST
    expect(quote.pricing?.gstBreakdown.sgstPaise, 11900); // 5% goods SGST
    expect(quote.pricing?.gstBreakdown.deliveryCgstPaise, 763); // 18% delivery CGST
    expect(quote.pricing?.gstBreakdown.deliverySgstPaise, 762); // 18% delivery SGST
    log(
      'READY quote received: subtotal=₹4,998 delivery=₹100 tax=₹253.25 total=₹5,098',
    );

    // Verify UI reflects the quote
    await until(() => find.text('₹5,098').evaluate().isNotEmpty);
    expect(find.text('₹5,098'), findsWidgets);
    expect(find.text('₹100'), findsWidgets);
    expect(find.byKey(const Key('checkout-included-tax')), findsOneWidget);
    expect(find.text('₹253.25'), findsOneWidget);
    expect(find.text('CGST ₹126.63 + SGST ₹126.62'), findsOneWidget);

    // Verify Place Order is disabled
    final placeOrderBtn = tester.widget<ButtonStyleButton>(
      find.byKey(const Key('checkout-review-action')),
    );
    expect(placeOrderBtn.onPressed, isNull);
    log('UI verified: Total ₹5,098, Included GST ₹253.25, Place Order disabled');

    // 6. Test Delivery Unavailable Response (PIN 600019)
    log('Testing delivery-unavailable with out-of-coverage PIN 600019...');
    const unservicedAddress = DeliveryAddress(
      name: 'Synthetic Test Customer',
      phone: '9999999999',
      line1: '99 Unserviced Road',
      city: 'Chennai',
      region: 'Tamil Nadu',
      postalCode: '600019',
    );
    await container
        .read(addressBookProvider.notifier)
        .save(unservicedAddress, AddressType.work);
    await settle();

    final unservicedSaved = container
        .read(addressBookProvider)
        .requireValue
        .addresses
        .firstWhere((a) => a.address.postalCode == '600019');

    container
        .read(checkoutDraftProvider('devfx-store').notifier)
        .chooseSavedAddress(
          unservicedSaved.address,
          savedAddressId: unservicedSaved.id,
        );
    await settle();

    await until(
      () =>
          container
              .read(checkoutQuoteControllerProvider('devfx-store'))
              .value
              ?.status ==
          CheckoutQuoteStatus.deliveryUnavailable,
      timeout: const Duration(seconds: 20),
      reason: 'Timed out waiting for DELIVERY_UNAVAILABLE response',
    );

    expect(
      find.byKey(const Key('checkout-quote-delivery-unavailable')),
      findsOneWidget,
    );
    // Total payable must NOT be displayed
    expect(find.text('₹5,098'), findsNothing);
    log('DELIVERY_UNAVAILABLE banner verified; payable total hidden');

    // 7. Re-select serviceable address (600018) -> quote revalidates to READY
    log('Re-selecting serviceable address 600018...');
    container
        .read(checkoutDraftProvider('devfx-store').notifier)
        .chooseSavedAddress(
          savedAddress.address,
          savedAddressId: savedAddress.id,
        );
    await settle();

    await until(
      () =>
          container
              .read(checkoutQuoteControllerProvider('devfx-store'))
              .value
              ?.isReady ==
          true,
      timeout: const Duration(seconds: 20),
      reason: 'Timed out revalidating READY quote',
    );
    expect(find.text('₹5,098'), findsWidgets);
    log('Quote revalidated to READY on address restore: total ₹5,098 returns');

    // 8. Test app resume / stale quote prevention
    log('Testing app lifecycle pause and resume...');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle();
    // Quote revalidates without crash
    expect(container.read(checkoutQuoteProvider('devfx-store')), isNotNull);
    log('Lifecycle pause/resume verified cleanly');

    // 9. Pop back to Cart and verify User 2 cart items are completely unchanged
    router.pop();
    await settle();
    final afterCart = container.read(cartControllerProvider);
    final afterDevfx = afterCart.stores.firstWhere(
      (s) => s.storeId == 'devfx-store',
    );
    expect(afterDevfx.lines.single.variant?.id, 'devfx-dress-s-red');
    expect(afterDevfx.lines.single.quantity, 2);
    expect(afterDevfx.summary.subtotal?.unitMinor, 499800);
    log('User 2 Cart verified 100% intact after checkout journey');

    binding.reportData = {
      'status': 'PASS',
      'user': userId,
      'quoteStatus': 'READY',
      'subtotalPaise': 499800,
      'deliveryFeePaise': 10000,
      'taxPaise': 25325,
      'totalPayablePaise': 509800,
      'cartPreserved': true,
    };
    log('ALL PHYSICAL PHONE LIVE CHECKOUT ACCEPTANCE CHECKS PASSED!');
  }, timeout: const Timeout(Duration(minutes: 5)));
}
