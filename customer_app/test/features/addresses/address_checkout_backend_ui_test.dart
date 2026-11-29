import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/addresses/data/address_repository.dart';
import 'package:wearnow_customer/features/addresses/domain/saved_address.dart';
import 'package:wearnow_customer/features/addresses/presentation/address_provider.dart';
import 'package:wearnow_customer/features/checkout/presentation/providers/checkout_draft_provider.dart';
import 'package:wearnow_customer/features/checkout/presentation/widgets/checkout_address_section.dart';

const fixture = DeliveryAddress(
  name: 'Fixture A',
  phone: '9000000000',
  line1: 'Fixture road',
  line2: 'Fixture floor',
  city: 'Chennai',
  region: 'Tamil Nadu',
  postalCode: '600001',
);

class _LoadFailure extends MemoryAddressRepository {
  final pending = Completer<AddressBook>();
  int reads = 0;
  @override
  Future<AddressBook> read() => ++reads == 1 ? pending.future : super.read();
}

Future<ProviderContainer> mount(
  WidgetTester tester,
  MemoryAddressRepository repo,
) async {
  final container = ProviderContainer(
    overrides: [addressRepositoryProvider.overrideWithValue(repo)],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Consumer(
              builder: (context, ref, _) {
                final controller = ref.read(
                  checkoutDraftProvider('fixture-store').notifier,
                );
                return CheckoutAddressSection(
                  draft: ref.watch(checkoutDraftProvider('fixture-store')),
                  onUpdate: controller.updateAddress,
                  onChoose: controller.chooseSavedAddress,
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return container;
}

void main() {
  testWidgets('loading skeleton, failed read, retry and optional second line', (
    tester,
  ) async {
    final repo = _LoadFailure();
    await mount(tester, repo);
    expect(find.byKey(const Key('address-loading-skeleton')), findsOneWidget);
    repo.pending.completeError(StateError('Synthetic read failure'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('checkout-address-retry')), findsOneWidget);
    expect(find.byKey(const Key('checkout-address-form')), findsNothing);
    await tester.tap(find.byKey(const Key('checkout-address-retry')));
    await tester.pumpAndSettle();
    expect(repo.reads, 2);
    await tester.scrollUntilVisible(
      find.byKey(const Key('checkout-address-line2')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('checkout-address-line2')), findsOneWidget);
  });
  testWidgets(
    'default selection and confirmed delete retain correct address snapshot',
    (tester) async {
      final repo = MemoryAddressRepository();
      var book = await repo.save(fixture, AddressType.home);
      final first = book.addresses.single.id;
      book = await repo.save(
        fixture.copyWith(name: 'Fixture B'),
        AddressType.work,
      );
      final second = book.addresses.last.id;
      final container = await mount(tester, repo);
      await tester.pumpAndSettle();
      expect(
        container.read(checkoutDraftProvider('fixture-store')).address.errors,
        isNotEmpty,
      );
      await tester.tap(find.byKey(Key('checkout-saved-address-$second')));
      await tester.pumpAndSettle();
      expect(
        container.read(checkoutDraftProvider('fixture-store')).address.line2,
        fixture.line2,
      );
      await tester.tap(find.byKey(Key('checkout-address-options-$second')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Set as Default'));
      await tester.pumpAndSettle();
      expect(
        container.read(addressBookProvider).requireValue.defaultId,
        second,
      );
      Future<void> openDelete() async {
        await tester.tap(find.byKey(Key('checkout-address-options-$second')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete address'));
        await tester.pumpAndSettle();
      }

      await openDelete();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect((await repo.read()).addresses, hasLength(2));
      await openDelete();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect((await repo.read()).addresses.single.id, first);
      expect(
        container.read(checkoutDraftProvider('fixture-store')).address.name,
        fixture.name,
      );
    },
  );
  test('line2 is optional, copied, bounded and checked for controls', () {
    expect(fixture.errors, isEmpty);
    expect(fixture.copyWith(line2: '').errors, isEmpty);
    expect(fixture.copyWith(line2: 'x' * 201).errors, contains('line2'));
    expect(fixture.copyWith(line2: 'x\n').errors, contains('line2'));
  });
}
