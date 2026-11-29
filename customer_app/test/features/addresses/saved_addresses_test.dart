import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/addresses/data/address_repository.dart';
import 'package:wearnow_customer/features/addresses/domain/saved_address.dart';
import 'package:wearnow_customer/features/addresses/presentation/address_provider.dart';
import 'package:wearnow_customer/features/addresses/presentation/address_screens.dart';
import 'package:wearnow_customer/features/checkout/presentation/providers/checkout_draft_provider.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_models.dart';

// Isolated format-only test fixture, never production or customer data.
const sample = DeliveryAddress(
  name: 'Preview Recipient',
  phone: '9000000000',
  line1: 'Sample building, Test street',
  city: 'Chennai',
  region: 'Tamil Nadu',
  postalCode: '600001',
);

void main() {
  test(
    'empty repository, stable IDs, isolated edit and deterministic defaults',
    () async {
      final repo = MemoryAddressRepository();
      expect((await repo.read()).addresses, isEmpty);
      var book = await repo.save(sample, AddressType.home);
      final first = book.addresses.single.id;
      expect(book.defaultId, first);
      book = await repo.save(
        sample.copyWith(name: 'Other preview'),
        AddressType.work,
      );
      final second = book.addresses.last.id;
      expect(first, isNot(second));
      book = await repo.save(
        sample.copyWith(line1: 'Edited sample'),
        AddressType.other,
        id: first,
      );
      expect(book.addresses.first.id, first);
      expect(book.addresses.last.address.name, 'Other preview');
      book = await repo.setDefault(second);
      expect(book.defaultId, second);
      book = await repo.delete(second);
      expect(book.defaultId, first);
      book = await repo.delete(first);
      expect(book.defaultId, isNull);
      expect(book.addresses, isEmpty);
      expect(
        (await repo.save(sample, AddressType.home)).addresses.single.id,
        isNot(first),
      );
      expect((await MemoryAddressRepository().read()).addresses, isEmpty);
    },
  );
  test(
    'shared validation rejects missing fields and invalid Indian formats',
    () async {
      expect(
        const DeliveryAddress().errors.keys,
        containsAll(['name', 'phone', 'line1', 'city', 'region', 'postalCode']),
      );
      for (final pin in ['12345', '1234567', 'ABCDEF']) {
        expect(sample.copyWith(postalCode: pin).errors, contains('postalCode'));
      }
      expect(sample.errors, isEmpty);
      await expectLater(
        MemoryAddressRepository().save(
          sample.copyWith(phone: '123'),
          AddressType.home,
        ),
        throwsArgumentError,
      );
      await expectLater(
        MemoryAddressRepository().save(sample, AddressType.home, id: 'missing'),
        throwsStateError,
      );
    },
  );
  test(
    'single provider serializes changes and retains session across listeners',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container.read(addressBookProvider.future);
      final controller = container.read(addressBookProvider.notifier);
      await Future.wait([
        controller.save(sample, AddressType.home),
        controller.save(sample, AddressType.work),
      ]);
      expect(
        container.read(addressBookProvider).requireValue.addresses,
        hasLength(2),
      );
      final other = ProviderContainer();
      addTearDown(other.dispose);
      expect((await other.read(addressBookProvider.future)).addresses, isEmpty);
    },
  );
  test('checkout explicit selection preserves payment, fulfillment and other store draft; pickup rejects it', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final subscription = container.listen(
      checkoutDraftProvider('store-test'),
      (_, _) {},
    );
    addTearDown(subscription.close);
    final otherSubscription = container.listen(
      checkoutDraftProvider('store-other'),
      (_, _) {},
    );
    addTearDown(otherSubscription.close);
    final controller = container.read(
      checkoutDraftProvider('store-test').notifier,
    );
    final cap = container
        .read(checkoutCapabilityRepositoryProvider)
        .forStore('store-test');
    controller.selectFulfillment(FulfillmentMethod.homeDelivery, cap);
    controller.selectPayment(CheckoutPaymentMethod.cashOnDelivery, cap);
    controller.chooseSavedAddress(sample);
    final state = container.read(checkoutDraftProvider('store-test'));
    expect(state.address, same(sample));
    expect(state.payment, CheckoutPaymentMethod.cashOnDelivery);
    expect(state.fulfillment, FulfillmentMethod.homeDelivery);
    expect(state.addressSelectionRevision, 1);
    expect(
      container.read(checkoutDraftProvider('store-other')).address.name,
      isEmpty,
    );
    controller.selectFulfillment(FulfillmentMethod.storePickup, cap);
    // Stale pickup is rejected; the valid delivery snapshot remains unchanged.
    expect(
      container.read(checkoutDraftProvider('store-test')).address,
      same(sample),
    );
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<ProviderContainer> open(WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: CustomerApp()));
    await settle(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CustomerApp)),
    );
    container.read(appRouterProvider).go('/account');
    await settle(tester);
    final addressTarget = find.byWidgetPredicate(
      (w) =>
          w is Text &&
          (w.data == 'Saved Addresses' || w.data == 'Delivery Locations'),
    );
    await tester.ensureVisible(addressTarget);
    await settle(tester);
    await tester.tap(addressTarget);
    await settle(tester);
    return container;
  }

  testWidgets(
    'normal Account navigation, empty state, form validation and dirty cancel',
    (tester) async {
      await open(tester);
      expect(find.text('No saved addresses'), findsOneWidget);
      await tester.tap(find.text('Add New Address'));
      await settle(tester);
      final save = find.text('Save for this session');
      await tester.ensureVisible(save);
      await settle(tester);
      await tester.tap(save);
      await settle(tester);
      expect(find.text('Enter a valid 6-digit PIN code'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('saved-address-name')));
      await settle(tester);
      await tester.enterText(
        find.byKey(const Key('saved-address-name')),
        'Preview draft',
      );
      await settle(tester);
      await tester.tap(find.byTooltip('Back'));
      await settle(tester);
      expect(find.text('Discard address changes?'), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await settle(tester);
      expect(find.byType(SavedAddressesScreen), findsOneWidget);
    },
  );
  testWidgets('list default, delete confirmation and selection snapshot', (
    tester,
  ) async {
    final container = await open(tester);
    await container
        .read(addressBookProvider.notifier)
        .save(sample, AddressType.home);
    await settle(tester);
    await tester.tap(find.text('Delete'));
    await settle(tester);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(
      container.read(addressBookProvider).requireValue.addresses,
      hasLength(1),
    );
    await tester.tap(find.text('Delete'));
    await settle(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
    await settle(tester);
    expect(find.text('No saved addresses'), findsOneWidget);
  });
  for (final scale in [1.0, 2.0, 3.0]) {
    testWidgets('long list and form keyboard at 320 dp and $scale text', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final container = await open(tester);
      await container
          .read(addressBookProvider.notifier)
          .save(
            sample.copyWith(
              line1: List.filled(10, 'Long sample address').join(' '),
            ),
            AddressType.home,
          );
      await settle(tester);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await settle(tester);
      await tester.scrollUntilVisible(
        find.text('Edit'),
        300,
        scrollable: find
            .descendant(
              of: find.byType(SavedAddressesScreen),
              matching: find.byType(Scrollable),
            )
            .first,
        maxScrolls: 50,
      );
      await settle(tester);
      await tester.tap(find.text('Edit'));
      await settle(tester);
      await tester.showKeyboard(find.byKey(const Key('saved-address-name')));
      tester.view.viewInsets = const FakeViewPadding(bottom: 220);
      addTearDown(tester.view.resetViewInsets);
      await settle(tester);
      await tester.ensureVisible(find.text('Save for this session'));
      await settle(tester);
      expect(tester.takeException(), isNull);
    });
  }
}
