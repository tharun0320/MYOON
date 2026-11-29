import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/addresses/presentation/address_screens.dart';
import 'package:wearnow_customer/features/addresses/presentation/address_provider.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_models.dart';
import 'package:wearnow_customer/features/checkout/presentation/providers/checkout_draft_provider.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Saved Addresses normal forms, defaults and checkout chooser', (
    tester,
  ) async {
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 500));
    }

    var converted = false;
    Future<void> shot(String name) async {
      expect(tester.takeException(), isNull);
      if (!converted) {
        await binding.convertFlutterSurfaceToImage();
        converted = true;
      }
      await binding.reassembleApplication();
      await tester.pump(const Duration(milliseconds: 350));
      final timer = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => binding.scheduleFrame(),
      );
      try {
        await binding.takeScreenshot(name);
      } finally {
        timer.cancel();
      }
    }

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await settle();
      await tester.tap(finder);
      await settle();
    }

    Future<void> fill(String key, String value) async {
      final field = find.byKey(Key('saved-address-$key'));
      await tap(field);
      await tester.enterText(field, value);
      await settle();
    }

    // Synthetic format-only fixture entered through the UI. Never a real recipient.
    Future<void> add(String name) async {
      await tap(find.text('Add New Address'));
      await fill('name', name);
      await fill('phone', '9000000000');
      await fill('line1', 'Sample building, Test street');
      await fill('city', 'Chennai');
      await fill('region', 'Tamil Nadu');
      await fill('postalCode', '600001');
      FocusManager.instance.primaryFocus?.unfocus();
      await settle();
      await tap(find.text('Save for this session'));
    }

    entry.main();
    await settle();
    await tester.tap(find.byKey(const Key('debug_explore_home_button')));
    await settle();
    await tester.tap(find.byKey(const ValueKey('nav-tab-account')));
    await settle();
    await tap(find.text('Delivery Locations'));
    await shot('01_empty_addresses');
    await tap(find.text('Add New Address'));
    await shot('02_add_address');
    await tester.tap(find.byTooltip('Back'));
    await settle();
    await add('Preview Recipient');
    await shot('03_default_address');
    await tap(find.text('Edit'));
    await shot('04_edit_address');
    await fill('name', 'Edited Preview');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle();
    await tap(find.text('Save for this session'));
    await add('Second Preview');
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CustomerApp)),
    );
    expect(
      container.read(addressBookProvider).requireValue.addresses,
      hasLength(2),
    );
    await tap(find.text('Set as Default'));
    await shot('05_multiple_addresses');
    await tap(find.text('Delete').last);
    expect(find.text('Delete address?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle();
    await container
        .read(cartControllerProvider.notifier)
        .add('prod-chennai-01', const CartOptions(size: 'M', color: 'Red'));
    await container
        .read(cartControllerProvider.notifier)
        .add('prod-chennai-02', const CartOptions(size: 'M'));
    final carts = container.read(cartControllerProvider);
    final store = carts.activeStoreId!;
    container.read(appRouterProvider).push('/checkout/$store');
    await settle();
    await tap(find.text('Home Delivery'));
    final controller = container.read(checkoutDraftProvider(store).notifier);
    final cap = container
        .read(checkoutCapabilityRepositoryProvider)
        .forStore(store);
    controller.selectPayment(CheckoutPaymentMethod.cashOnDelivery, cap);
    await settle();
    expect(
      container.read(checkoutDraftProvider(store)).fulfillment,
      FulfillmentMethod.homeDelivery,
    );
    await tester.scrollUntilVisible(
      find.text('Choose Saved Address'),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('checkout-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
      maxScrolls: 30,
    );
    await tap(find.text('Choose Saved Address'));
    expect(find.byType(SavedAddressesScreen), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Second Preview'),
      250,
      scrollable: find
          .descendant(
            of: find.byType(SavedAddressesScreen),
            matching: find.byType(Scrollable),
          )
          .first,
      maxScrolls: 30,
    );
    await tap(find.text('Use this address').last);
    expect(
      container.read(checkoutDraftProvider(store)).address.name,
      'Second Preview',
    );
    expect(
      container.read(checkoutDraftProvider(store)).payment,
      CheckoutPaymentMethod.cashOnDelivery,
    );
    expect(container.read(cartControllerProvider), same(carts));
    await tester.ensureVisible(find.byKey(const Key('checkout-address-name')));
    await settle();
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(const Key('checkout-address-name')),
              matching: find.byType(TextField),
            ),
          )
          .controller!
          .text,
      'Second Preview',
    );
    await shot('06_checkout_selected_address');
    container.read(appRouterProvider).pop();
    await settle();
    expect(
      container.read(addressBookProvider).requireValue.addresses,
      hasLength(2),
    );
  });
}
