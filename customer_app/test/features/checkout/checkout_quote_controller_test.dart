import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/commerce/commerce_models.dart';
import 'package:wearnow_customer/features/addresses/data/address_repository.dart';
import 'package:wearnow_customer/features/addresses/domain/saved_address.dart';
import 'package:wearnow_customer/features/addresses/presentation/address_provider.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/checkout/data/supabase_checkout_quote_repository.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_quote_models.dart';
import 'package:wearnow_customer/features/checkout/presentation/providers/checkout_draft_provider.dart';
import 'package:wearnow_customer/features/checkout/presentation/providers/checkout_quote_provider.dart';
import 'package:wearnow_customer/features/checkout/presentation/screens/checkout_screen.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';

import 'quote_contract_fixture.dart';

const controllerStore = 'store-alwarpet-03';
const fixtureAddress = DeliveryAddress(
  name: 'Synthetic recipient',
  phone: '9000000000',
  line1: 'Synthetic building',
  line2: 'Unit A',
  city: 'Chennai',
  region: 'Tamil Nadu',
  postalCode: '600018',
);

class ControllerCart extends CartController {
  @override
  CartState build() => CartState();
  void replace(CartState value) => state = value;
}

class ControllerIdentity extends AddressIdentity {
  @override
  String? build() => 'fixture-user';
  void change(String? identity) => state = identity;
}

class ControllerAddresses implements AddressRepository {
  AddressBook book = AddressBook([
    const SavedAddress(
      id: quoteAddress,
      address: fixtureAddress,
      type: AddressType.home,
    ),
    SavedAddress(
      id: '30000000-0000-0000-0000-000000000098',
      address: fixtureAddress.copyWith(line2: 'Unit B'),
      type: AddressType.work,
    ),
  ], quoteAddress);
  @override
  Future<AddressBook> read() async => book;
  @override
  Future<AddressBook> save(
    DeliveryAddress address,
    AddressType type, {
    String? id,
  }) async {
    book = AddressBook(
      book.addresses.map(
        (e) => e.id == id
            ? SavedAddress(id: e.id, address: address, type: type)
            : e,
      ),
      book.defaultId,
    );
    return book;
  }

  @override
  Future<AddressBook> delete(String id) async =>
      book = AddressBook(book.addresses.where((e) => e.id != id), null);
  @override
  Future<AddressBook> setDefault(String id) async =>
      book = AddressBook(book.addresses, id);
}

Future<ProviderContainer> controllerContainer(
  CheckoutQuoteRpc rpc, {
  ControllerAddresses? addresses,
}) async {
  final container = ProviderContainer(
    overrides: [
      cartControllerProvider.overrideWith(ControllerCart.new),
      productRepositoryProvider.overrideWithValue(
        const PreviewProductRepository(PreviewHomeRepository()),
      ),
      addressRepositoryProvider.overrideWithValue(
        addresses ?? ControllerAddresses(),
      ),
      addressIdentityProvider.overrideWith(ControllerIdentity.new),
      checkoutQuoteBackendEnabledProvider.overrideWithValue(true),
      checkoutQuoteRepositoryProvider.overrideWithValue(
        SupabaseCheckoutQuoteRepository(
          rpc: rpc,
          userId: 'fixture-user',
          currentUserId: () => 'fixture-user',
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  await container.read(addressBookProvider.future);
  final cart = container.read(cartControllerProvider.notifier);
  await cart.add('prod-chennai-01', const CartOptions(color: 'Red', size: 'M'));
  await cart.add('prod-chennai-02', const CartOptions(size: 'M'));
  cart.selectStore(controllerStore);
  final draftSub = container.listen(
    checkoutDraftProvider(controllerStore),
    (_, _) {},
  );
  addTearDown(draftSub.close);
  return container;
}

Map<String, dynamic> controllerReady(
  Map<String, dynamic> params, {
  Duration ttl = const Duration(minutes: 15),
}) {
  final json = readyQuoteJson();
  json['store_id'] = controllerStore;
  json['address_id'] = params['p_address_id'] ?? quoteAddress;
  json['request_id'] = params['p_request_id'] ?? quoteRequest;
  json['expires_at'] = DateTime.now().toUtc().add(ttl).toIso8601String();
  json['pricing']['subtotal_paise'] = 289900;
  json['pricing']['total_payable_paise'] = 299900;
  return json;
}

void main() {
  test('account switch clears UUID and blocks late old-account completion, including A B A', () async {
    final pending = Completer<dynamic>();
    Map<String, dynamic>? request;
    final container = await controllerContainer((_, params) async {
      request = params;
      return pending.future;
    });
    container
        .read(checkoutDraftProvider(controllerStore).notifier)
        .chooseSavedAddress(fixtureAddress, savedAddressId: quoteAddress);
    final sub = container.listen(
      checkoutQuoteControllerProvider(controllerStore),
      (_, _) {},
    );
    addTearDown(sub.close);
    await Future<void>.delayed(Duration.zero);
    final identity =
        container.read(addressIdentityProvider.notifier) as ControllerIdentity;
    identity.change('second-user');
    await container.read(
      checkoutQuoteControllerProvider(controllerStore).future,
    );
    expect(
      container.read(checkoutDraftProvider(controllerStore)).savedAddressId,
      isNull,
    );
    expect(container.read(checkoutQuoteProvider(controllerStore)), isNull);
    identity.change('fixture-user');
    await container.read(
      checkoutQuoteControllerProvider(controllerStore).future,
    );
    pending.complete(controllerReady(request!));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(checkoutQuoteProvider(controllerStore)), isNull);
    expect(
      container.read(checkoutDraftProvider(controllerStore)).savedAddressId,
      isNull,
    );
  });

  test('cart quantity membership and active-store transitions invalidate request identity', () async {
    final requests = <Map<String, dynamic>>[];
    final container = await controllerContainer((_, params) async {
      requests.add(params);
      return controllerReady(params);
    });
    final sub = container.listen(
      checkoutQuoteControllerProvider(controllerStore),
      (_, _) {},
    );
    addTearDown(sub.close);
    container
        .read(checkoutDraftProvider(controllerStore).notifier)
        .chooseSavedAddress(fixtureAddress, savedAddressId: quoteAddress);
    await container.read(
      checkoutQuoteControllerProvider(controllerStore).future,
    );
    final controller =
        container.read(cartControllerProvider.notifier) as ControllerCart;
    final original = container.read(cartControllerProvider);
    controller.replace(
      original.copyWith(
        lines: {
          for (final e in original.lines.entries)
            e.key: e.value.copyWith(quantity: 2),
        },
      ),
    );
    expect(container.read(checkoutQuoteProvider(controllerStore)), isNull);
    await container.read(
      checkoutQuoteControllerProvider(controllerStore).future,
    );
    controller.replace(
      original.copyWith(
        lines: {
          for (final e in original.lines.entries)
            if (e.key.storeId != controllerStore) e.key: e.value,
        },
      ),
    );
    expect(container.read(checkoutQuoteProvider(controllerStore)), isNull);
    await container.read(
      checkoutQuoteControllerProvider(controllerStore).future,
    );
    expect(requests.map((e) => e['p_request_id']).toSet(), hasLength(2));
    controller.replace(
      CartState(lines: original.lines, activeStoreId: 'different-store'),
    );
    await container.read(
      checkoutQuoteControllerProvider(controllerStore).future,
    );
    await container
        .read(checkoutQuoteControllerProvider(controllerStore).notifier)
        .revalidateQuote();
    expect(container.read(checkoutQuoteProvider(controllerStore)), isNull);
    expect(requests, hasLength(2));
  });

  testWidgets(
    'real parser controller and summary display 260000 paise with included delivery tax',
    (tester) async {
      final container = (await tester.runAsync(
        () => controllerContainer((_, params) async {
          final json = readyQuoteJson();
          json['store_id'] = controllerStore;
          json['request_id'] = params['p_request_id'];
          return json;
        }),
      ))!;
      final line = container
          .read(cartControllerProvider)
          .stores
          .where((e) => e.storeId == controllerStore)
          .single
          .lines
          .first;
      final priced = CartLine(
        details: line.details,
        variant: line.variant,
        quantity: 1,
        price: const Money(currency: 'INR', unitMinor: 250000),
      );
      (container.read(cartControllerProvider.notifier) as ControllerCart)
          .replace(
            CartState(
              lines: {priced.selection: priced},
              activeStoreId: controllerStore,
            ),
          );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: CheckoutScreen(storeId: controllerStore),
          ),
        ),
      );
      await tester.pumpAndSettle();
      container
          .read(checkoutDraftProvider(controllerStore).notifier)
          .chooseSavedAddress(fixtureAddress, savedAddressId: quoteAddress);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('checkout-total')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('₹2,600'), findsOneWidget);
      expect(find.text('₹2,615.25'), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('checkout-review-action')),
            )
            .onPressed,
        isNull,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      container.invalidate(checkoutQuoteControllerProvider(controllerStore));
      await tester.pump();
    },
  );

  testWidgets(
    'transport failure uses visible refresh action and retries same UUID',
    (tester) async {
      final requests = <Map<String, dynamic>>[];
      final container = (await tester.runAsync(
        () => controllerContainer((_, params) async {
          requests.add(params);
          if (requests.length == 1) {
            throw StateError('SECRET synthetic private exception');
          }
          return controllerReady(params);
        }),
      ))!;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: CheckoutScreen(storeId: controllerStore),
          ),
        ),
      );
      await tester.pumpAndSettle();
      container
          .read(checkoutDraftProvider(controllerStore).notifier)
          .chooseSavedAddress(fixtureAddress, savedAddressId: quoteAddress);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('checkout-quote-refresh-btn')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('SECRET'), findsNothing);
      await tester.tap(find.byKey(const Key('checkout-quote-refresh-btn')));
      await tester.pumpAndSettle();
      expect(requests, hasLength(2));
      expect(requests[0]['p_request_id'], requests[1]['p_request_id']);
      expect(container.read(checkoutQuoteProvider(controllerStore)), isNotNull);
      await tester.pumpWidget(const SizedBox.shrink());
      container.invalidate(checkoutQuoteControllerProvider(controllerStore));
      await tester.pump();
    },
  );
  test(
    'late initial build completion cannot clear a newer manual refresh quote',
    () async {
      final initial = Completer<dynamic>();
      final requests = <Map<String, dynamic>>[];
      final container = await controllerContainer((_, params) async {
        requests.add(params);
        return requests.length == 1 ? initial.future : controllerReady(params);
      });
      container
          .read(checkoutDraftProvider(controllerStore).notifier)
          .chooseSavedAddress(fixtureAddress, savedAddressId: quoteAddress);
      final sub = container.listen(
        checkoutQuoteControllerProvider(controllerStore),
        (_, _) {},
      );
      addTearDown(sub.close);
      await Future<void>.delayed(Duration.zero);
      final controller = container.read(
        checkoutQuoteControllerProvider(controllerStore).notifier,
      );
      await controller.refreshQuote();
      final newest = container
          .read(checkoutQuoteControllerProvider(controllerStore))
          .value!
          .requestId;
      initial.complete(controllerReady(requests.first));
      await Future<void>.delayed(Duration.zero);
      expect(
        container
            .read(checkoutQuoteControllerProvider(controllerStore))
            .value
            ?.requestId,
        newest,
      );
      expect(container.read(checkoutQuoteProvider(controllerStore)), isNotNull);
    },
  );

  test(
    'manual resume cannot restore quote while cart is loading or inactive',
    () async {
      var calls = 0;
      final container = await controllerContainer((_, params) async {
        calls++;
        return controllerReady(params);
      });
      final sub = container.listen(
        checkoutQuoteControllerProvider(controllerStore),
        (_, _) {},
      );
      addTearDown(sub.close);
      container
          .read(checkoutDraftProvider(controllerStore).notifier)
          .chooseSavedAddress(fixtureAddress, savedAddressId: quoteAddress);
      await container.read(
        checkoutQuoteControllerProvider(controllerStore).future,
      );
      final cart = container.read(cartControllerProvider);
      (container.read(cartControllerProvider.notifier) as ControllerCart)
          .replace(cart.copyWith(isLoading: true));
      await container.read(
        checkoutQuoteControllerProvider(controllerStore).future,
      );
      await container
          .read(checkoutQuoteControllerProvider(controllerStore).notifier)
          .revalidateQuote();
      expect(container.read(checkoutQuoteProvider(controllerStore)), isNull);
      expect(calls, 1);
    },
  );
  testWidgets(
    'checkout resumes and returns by revalidating with no stale payable during request',
    (tester) async {
      var statuses = 0;
      final pending = <Completer<dynamic>>[];
      final container = (await tester.runAsync(
        () => controllerContainer((fn, params) async {
          if (fn == 'checkout_quote') return controllerReady(params);
          statuses++;
          final response = Completer<dynamic>();
          pending.add(response);
          return response.future;
        }),
      ))!;
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            navigatorKey: nav,
            home: const CheckoutScreen(storeId: controllerStore),
          ),
        ),
      );
      await tester.pumpAndSettle();
      container
          .read(checkoutDraftProvider(controllerStore).notifier)
          .chooseSavedAddress(fixtureAddress, savedAddressId: quoteAddress);
      await tester.pumpAndSettle();
      expect(container.read(checkoutQuoteProvider(controllerStore)), isNotNull);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(statuses, 1);
      expect(container.read(checkoutQuoteProvider(controllerStore)), isNull);
      pending[0].complete(
        controllerReady({
          'p_request_id': container
              .read(checkoutDraftProvider(controllerStore))
              .savedAddressId,
        }),
      );
      await tester.pumpAndSettle();
      // A mismatched status response also fails closed; refresh for a new attempt.
      await container
          .read(checkoutQuoteControllerProvider(controllerStore).notifier)
          .refreshQuote();
      await tester.pumpAndSettle();
      nav.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Temporary overlay')),
        ),
      );
      await tester.pumpAndSettle();
      nav.currentState!.pop();
      await tester.pumpAndSettle();
      expect(statuses, 2);
      expect(container.read(checkoutQuoteProvider(controllerStore)), isNull);
      pending[1].complete({'status': 'QUOTE_INVALIDATED'});
      await tester.pumpAndSettle();
    },
  );
  test('unselected address never silently substitutes saved default or matching text', () async {
    var calls = 0;
    final container = await controllerContainer((_, params) async {
      calls++;
      return controllerReady(params);
    });
    container
        .read(checkoutDraftProvider(controllerStore).notifier)
        .updateAddress(fixtureAddress);
    final result = await container.read(
      checkoutQuoteControllerProvider(controllerStore).future,
    );
    expect(calls, 0);
    expect(result?.status, CheckoutQuoteStatus.addressRequired);
    expect(container.read(checkoutQuoteProvider(controllerStore)), isNull);
  });

  test('legacy text-only selection cannot authorize a live quote', () async {
    final pending = Completer<dynamic>();
    var calls = 0;
    final container = await controllerContainer((_, params) async {
      calls++;
      return calls == 1 ? controllerReady(params) : pending.future;
    });
    final sub = container.listen(
      checkoutQuoteControllerProvider(controllerStore),
      (_, _) {},
    );
    addTearDown(sub.close);
    // Deliberately use the old text-only API: it must not authorize a live quote.
    container
        .read(checkoutDraftProvider(controllerStore).notifier)
        .chooseSavedAddress(fixtureAddress);
    await container.read(
      checkoutQuoteControllerProvider(controllerStore).future,
    );
    expect(container.read(checkoutQuoteProvider(controllerStore)), isNull);
    pending.complete({'status': 'QUOTE_INVALIDATED'});
  });

  test(
    'explicit address UUID distinguishes line2 and never substitutes default',
    () async {
      final requests = <Map<String, dynamic>>[];
      final container = await controllerContainer((_, params) async {
        requests.add(params);
        return controllerReady(params);
      });
      final sub = container.listen(
        checkoutQuoteControllerProvider(controllerStore),
        (_, _) {},
      );
      addTearDown(sub.close);
      container
          .read(checkoutDraftProvider(controllerStore).notifier)
          .chooseSavedAddress(
            fixtureAddress.copyWith(line2: 'Unit B'),
            savedAddressId: '30000000-0000-0000-0000-000000000098',
          );
      final result = await container.read(
        checkoutQuoteControllerProvider(controllerStore).future,
      );
      expect(result?.isReady, isTrue);
      expect(
        requests.single['p_address_id'],
        '30000000-0000-0000-0000-000000000098',
      );
      expect(container.read(checkoutQuoteProvider(controllerStore)), isNotNull);
    },
  );

  test('real controller clears payable immediately while status revalidation waits', () async {
    final pending = Completer<dynamic>();
    final calls = <String>[];
    final container = await controllerContainer((fn, params) async {
      calls.add(fn);
      return fn == 'checkout_quote' ? controllerReady(params) : pending.future;
    });
    final sub = container.listen(
      checkoutQuoteControllerProvider(controllerStore),
      (_, _) {},
    );
    addTearDown(sub.close);
    container
        .read(checkoutDraftProvider(controllerStore).notifier)
        .chooseSavedAddress(fixtureAddress, savedAddressId: quoteAddress);
    await container.read(
      checkoutQuoteControllerProvider(controllerStore).future,
    );
    expect(container.read(checkoutQuoteProvider(controllerStore)), isNotNull);
    final refresh = container
        .read(checkoutQuoteControllerProvider(controllerStore).notifier)
        .revalidateQuote();
    expect(container.read(checkoutQuoteProvider(controllerStore)), isNull);
    pending.complete({'status': 'QUOTE_INVALIDATED'});
    await refresh;
    expect(container.read(checkoutQuoteProvider(controllerStore)), isNull);
    expect(calls, ['checkout_quote', 'checkout_quote_status']);
  });

  test('real expiry timer removes payable without idle polling', () async {
    var calls = 0;
    final container = await controllerContainer((_, params) async {
      calls++;
      return controllerReady(params, ttl: const Duration(milliseconds: 80));
    });
    final sub = container.listen(
      checkoutQuoteControllerProvider(controllerStore),
      (_, _) {},
    );
    addTearDown(sub.close);
    container
        .read(checkoutDraftProvider(controllerStore).notifier)
        .chooseSavedAddress(fixtureAddress, savedAddressId: quoteAddress);
    await container.read(
      checkoutQuoteControllerProvider(controllerStore).future,
    );
    expect(container.read(checkoutQuoteProvider(controllerStore)), isNotNull);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(container.read(checkoutQuoteProvider(controllerStore)), isNull);
    expect(
      container
          .read(checkoutQuoteControllerProvider(controllerStore))
          .value
          ?.status,
      CheckoutQuoteStatus.quoteExpired,
    );
    expect(calls, 1);
  });

  test(
    'transport retry keeps UUID; explicit refresh uses a new attempt UUID',
    () async {
      final requests = <Map<String, dynamic>>[];
      final container = await controllerContainer((_, params) async {
        requests.add(params);
        if (requests.length == 1) {
          throw StateError('synthetic transport failure');
        }
        return controllerReady(params);
      });
      final sub = container.listen(
        checkoutQuoteControllerProvider(controllerStore),
        (_, _) {},
      );
      addTearDown(sub.close);
      container
          .read(checkoutDraftProvider(controllerStore).notifier)
          .chooseSavedAddress(fixtureAddress, savedAddressId: quoteAddress);
      final first = await container.read(
        checkoutQuoteControllerProvider(controllerStore).future,
      );
      expect(first?.status, CheckoutQuoteStatus.unknown);
      final controller = container.read(
        checkoutQuoteControllerProvider(controllerStore).notifier,
      );
      await controller.refreshQuote();
      expect(container.read(checkoutQuoteProvider(controllerStore)), isNotNull);
      expect(requests[0]['p_request_id'], requests[1]['p_request_id']);
      await controller.refreshQuote();
      expect(requests[2]['p_request_id'], isNot(requests[1]['p_request_id']));
    },
  );

  test('late refresh response cannot overwrite a newer quote', () async {
    final requests = <Map<String, dynamic>>[];
    final pending = <Completer<dynamic>>[];
    final container = await controllerContainer((_, params) async {
      requests.add(params);
      if (requests.length == 1) return controllerReady(params);
      final completer = Completer<dynamic>();
      pending.add(completer);
      return completer.future;
    });
    final sub = container.listen(
      checkoutQuoteControllerProvider(controllerStore),
      (_, _) {},
    );
    addTearDown(sub.close);
    container
        .read(checkoutDraftProvider(controllerStore).notifier)
        .chooseSavedAddress(fixtureAddress, savedAddressId: quoteAddress);
    await container.read(
      checkoutQuoteControllerProvider(controllerStore).future,
    );
    final controller = container.read(
      checkoutQuoteControllerProvider(controllerStore).notifier,
    );
    final first = controller.refreshQuote();
    final second = controller.refreshQuote();
    pending[1].complete(controllerReady(requests[2]));
    await second;
    final newest = container
        .read(checkoutQuoteControllerProvider(controllerStore))
        .value!
        .requestId;
    pending[0].complete(controllerReady(requests[1]));
    await first;
    expect(
      container
          .read(checkoutQuoteControllerProvider(controllerStore))
          .value!
          .requestId,
      newest,
    );
    expect(newest, requests[2]['p_request_id']);
  });

  for (final operation in ['edit', 'delete']) {
    test(
      'selected address $operation clears quote and requires fresh explicit selection',
      () async {
        final addresses = ControllerAddresses();
        var calls = 0;
        final container = await controllerContainer((_, params) async {
          calls++;
          return controllerReady(params);
        }, addresses: addresses);
        final sub = container.listen(
          checkoutQuoteControllerProvider(controllerStore),
          (_, _) {},
        );
        addTearDown(sub.close);
        container
            .read(checkoutDraftProvider(controllerStore).notifier)
            .chooseSavedAddress(fixtureAddress, savedAddressId: quoteAddress);
        await container.read(
          checkoutQuoteControllerProvider(controllerStore).future,
        );
        final books = container.read(addressBookProvider.notifier);
        if (operation == 'edit') {
          await books.save(
            fixtureAddress.copyWith(line2: 'Changed'),
            AddressType.home,
            id: quoteAddress,
          );
        } else {
          await books.delete(quoteAddress);
        }
        final result = await container.read(
          checkoutQuoteControllerProvider(controllerStore).future,
        );
        expect(result?.status, CheckoutQuoteStatus.addressRequired);
        expect(container.read(checkoutQuoteProvider(controllerStore)), isNull);
        expect(calls, 1);
      },
    );
  }
}
