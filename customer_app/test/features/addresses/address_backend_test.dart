import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/addresses/data/address_repository.dart';
import 'package:wearnow_customer/features/addresses/data/supabase_address_repository.dart';
import 'package:wearnow_customer/features/addresses/domain/saved_address.dart';
import 'package:wearnow_customer/features/addresses/presentation/address_provider.dart';
import 'package:wearnow_customer/features/auth/data/repositories/preview_auth_repository.dart';
import 'package:wearnow_customer/features/auth/domain/models/auth_user.dart';
import 'package:wearnow_customer/features/auth/domain/repositories/auth_repository.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/checkout/presentation/providers/checkout_draft_provider.dart';

// Synthetic format-only fixtures, never personal/customer data.
const sample = DeliveryAddress(
  name: 'Test recipient',
  phone: '9000000000',
  line1: 'Test street',
  city: 'Test city',
  region: 'Test state',
  postalCode: '600001',
);
const empty = <String, dynamic>{'addresses': <dynamic>[], 'default_id': null};

class TestAuth extends PreviewAuthRepository {
  final changes = StreamController<AuthUser?>.broadcast(sync: true);
  AuthUser? user;
  @override
  AuthUser? get currentUser => user;
  @override
  Stream<AuthUser?> get authStateChanges => changes.stream;
  void change(String? id) {
    user = id == null ? null : AuthUser(id: id);
    changes.add(user);
  }
}

class ConnectedTestAuth extends TestAuth implements ConnectedAuthRepository {
  @override
  bool get isRecoverySession => false;
}

void main() {
  test(
    'checkout draft clears delivery address on account switch and auth error',
    () async {
      final auth = TestAuth()..change('a');
      final container = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(auth)],
      );
      addTearDown(container.dispose);
      addTearDown(auth.changes.close);
      final subscription = container.listen(
        checkoutDraftProvider('store'),
        (_, _) {},
      );
      addTearDown(subscription.close);
      container
          .read(checkoutDraftProvider('store').notifier)
          .updateAddress(sample);
      expect(
        container.read(checkoutDraftProvider('store')).address.errors,
        isEmpty,
      );
      auth.change('b');
      expect(
        container.read(checkoutDraftProvider('store')).address.errors,
        isNotEmpty,
      );
      container
          .read(checkoutDraftProvider('store').notifier)
          .updateAddress(sample);
      auth.changes.addError(StateError('synthetic session failure'));
      expect(
        container.read(checkoutDraftProvider('store')).address.errors,
        isNotEmpty,
      );
    },
  );
  test(
    'auth stream failure clears account addresses and disables persistence',
    () async {
      final auth = ConnectedTestAuth()..change('a');
      final server = FakeAddressServer();
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          addressBackendEnabledProvider.overrideWithValue(true),
          addressRpcProvider.overrideWithValue(server.call),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(auth.changes.close);
      await container.read(addressBookProvider.future);
      await container
          .read(addressBookProvider.notifier)
          .save(sample, AddressType.home);
      auth.changes.addError(StateError('synthetic session failure'));
      expect(
        container.read(addressBookProvider).value?.addresses ?? [],
        isEmpty,
      );
      expect(
        (await container.read(addressBookProvider.future)).addresses,
        isEmpty,
      );
      expect(container.read(addressPersistenceActiveProvider), isFalse);
    },
  );
  test(
    'actual isolated SQL JSON contract decodes through the adapter',
    () async {
      // Exported from the isolated PostgreSQL test, synthetic fields only.
      final contract = jsonDecode(
        await File(
          'test/features/addresses/fixtures/address_list_local_contract.json',
        ).readAsString(),
      );
      final repo = SupabaseAddressRepository(
        rpc: (_, _) async => contract,
        currentUserId: () => 'a',
        userId: 'a',
      );
      final book = await repo.read();
      expect(book.addresses.single.address.line2, isEmpty);
      expect(book.addresses.single.address.name, 'LOCAL SYNTHETIC RECIPIENT');
      expect(book.defaultId, book.addresses.single.id);
    },
  );
  test(
    'identity change rejects queued save and reload before issuing old RPC',
    () async {
      final auth = TestAuth()..change('a');
      final pending = Completer<AddressBook>();
      final a = DelayedRepository(pending);
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          addressRepositoryProvider.overrideWith(
            (ref) => ref.watch(addressIdentityProvider) == 'a'
                ? a
                : MemoryAddressRepository(),
          ),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(auth.changes.close);
      await container.read(addressBookProvider.future);
      final controller = container.read(addressBookProvider.notifier);
      final saving = controller.save(sample, AddressType.home);
      await Future<void>.delayed(Duration.zero);
      final queued = controller.save(sample, AddressType.work);
      final retry = controller.reload();
      final saveExpectation = expectLater(
        saving,
        throwsA(isA<AddressFailure>()),
      );
      final queuedExpectation = expectLater(
        queued,
        throwsA(isA<AddressFailure>()),
      );
      auth.change('b');
      await container.read(addressBookProvider.future);
      pending.complete(AddressBook([], null));
      await Future.wait([saveExpectation, queuedExpectation, retry]);
      expect(a.saveCalls, 1);
      expect(a.readCalls, 1);
    },
  );
  test(
    'identity change clears raw prior value while the new account loads',
    () async {
      final auth = TestAuth()..change('a');
      final a = MemoryAddressRepository();
      await a.save(sample, AddressType.home);
      final pending = Completer<AddressBook>();
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          addressRepositoryProvider.overrideWith(
            (ref) => ref.watch(addressIdentityProvider) == 'a'
                ? a
                : ReadDelayedRepository(pending),
          ),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(auth.changes.close);
      await container.read(addressBookProvider.future);
      auth.change('b');
      expect(
        container.read(addressBookProvider).value?.addresses ?? [],
        isEmpty,
      );
      pending.complete(AddressBook([], null));
      expect(
        (await container.read(addressBookProvider.future)).addresses,
        isEmpty,
      );
    },
  );
  test(
    'configured account gate enables RPC and account switch clears snapshots',
    () async {
      final auth = ConnectedTestAuth()..change('a');
      final servers = <String, FakeAddressServer>{
        'a': FakeAddressServer(),
        'b': FakeAddressServer(),
      };
      var calls = 0;
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          addressBackendEnabledProvider.overrideWithValue(true),
          addressRpcProvider.overrideWithValue((fn, params) {
            calls++;
            return servers[auth.user!.id]!.call(fn, params);
          }),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(auth.changes.close);
      await container.read(addressBookProvider.future);
      expect(container.read(addressPersistenceActiveProvider), isTrue);
      await container
          .read(addressBookProvider.notifier)
          .save(sample, AddressType.home);
      auth.change('b');
      expect(
        (await container.read(addressBookProvider.future)).addresses,
        isEmpty,
      );
      auth.change(null);
      expect(
        (await container.read(addressBookProvider.future)).addresses,
        isEmpty,
      );
      final callsBeforeGuest = calls;
      await container
          .read(addressBookProvider.notifier)
          .save(sample, AddressType.other);
      expect(calls, callsBeforeGuest);
      auth.change('a');
      expect(
        (await container.read(addressBookProvider.future)).addresses,
        hasLength(1),
      );
      expect(servers['a']!.rows, hasLength(1));
      expect(servers['b']!.rows, isEmpty);
    },
  );
  test(
    'disabled gate keeps configured sessions temporary without RPC',
    () async {
      final auth = ConnectedTestAuth()..change('a');
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          addressBackendEnabledProvider.overrideWithValue(false),
          addressRpcProvider.overrideWithValue(
            (_, _) async => throw StateError('must not call'),
          ),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(auth.changes.close);
      await container.read(addressBookProvider.future);
      expect(container.read(addressPersistenceActiveProvider), isFalse);
      await container
          .read(addressBookProvider.notifier)
          .save(sample, AddressType.home);
      expect(
        container.read(addressBookProvider).requireValue.addresses,
        hasLength(1),
      );
    },
  );
  test(
    'new create retries the same UUID and survives repository recreation',
    () async {
      final server = FakeAddressServer();
      SupabaseAddressRepository repo() => SupabaseAddressRepository(
        rpc: server.call,
        currentUserId: () => 'a',
        userId: 'a',
      );
      final first = repo();
      server.loseNextResponse = true;
      await expectLater(
        first.save(sample, AddressType.work),
        throwsA(isA<AddressFailure>()),
      );
      final after = await first.save(sample, AddressType.work);
      expect(after.addresses, hasLength(1));
      expect(server.createIds.toSet(), hasLength(1));
      final restored = await repo().read();
      expect(restored.addresses.single.id, after.defaultId);
      expect(restored.addresses.single.type, AddressType.work);
      expect(restored.addresses.single.address.line1, sample.line1);
      final second = await first.save(
        sample.copyWith(name: 'Second test'),
        AddressType.home,
      );
      final id = second.addresses.last.id;
      expect((await first.setDefault(id)).defaultId, id);
      final edited = await first.save(
        sample.copyWith(line1: 'Edited test'),
        AddressType.other,
        id: id,
      );
      expect(edited.addresses.last.address.line1, 'Edited test');
      final deleted = await first.delete(id);
      expect(deleted.addresses, hasLength(1));
      expect(deleted.defaultId, after.defaultId);
    },
  );
  test('malformed backend response fails closed with safe feedback', () async {
    final repo = SupabaseAddressRepository(
      rpc: (_, _) async => {'addresses': [], 'default_id': 'foreign'},
      currentUserId: () => 'a',
      userId: 'a',
    );
    await expectLater(repo.read(), throwsA(isA<AddressFailure>()));
  });
  test(
    'guest stays temporary and never uploads addresses on sign in',
    () async {
      final auth = TestAuth();
      var calls = 0;
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          addressBackendEnabledProvider.overrideWithValue(true),
          addressRpcProvider.overrideWithValue((_, _) async {
            calls++;
            return empty;
          }),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(auth.changes.close);
      await container.read(addressBookProvider.future);
      await container
          .read(addressBookProvider.notifier)
          .save(sample, AddressType.home);
      auth.change('a');
      expect(
        (await container.read(addressBookProvider.future)).addresses,
        isEmpty,
      );
      expect(
        calls,
        0,
      ); // Unconfigured preview auth cannot activate server persistence.
      expect(container.read(addressPersistenceActiveProvider), isFalse);
      auth.change(null);
      expect(
        (await container.read(addressBookProvider.future)).addresses,
        isEmpty,
      );
    },
  );
  test(
    'read failure retries and mutation failure retains the last good book',
    () async {
      final repo = FailingRepository();
      final container = ProviderContainer(
        overrides: [addressRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      await expectLater(
        container.read(addressBookProvider.future),
        throwsStateError,
      );
      repo.failRead = false;
      final controller = container.read(addressBookProvider.notifier);
      await controller.reload();
      await controller.save(sample, AddressType.home);
      repo.failSave = true;
      await expectLater(
        controller.save(sample, AddressType.work),
        throwsStateError,
      );
      expect(
        container.read(addressBookProvider).requireValue.addresses,
        hasLength(1),
      );
      repo.failSave = false;
      await controller.save(sample, AddressType.work);
      expect(
        container.read(addressBookProvider).requireValue.addresses,
        hasLength(2),
      );
    },
  );
  test('account change discards an in-flight old-account save', () async {
    final auth = TestAuth()..change('a');
    final old = Completer<AddressBook>();
    final a = DelayedRepository(old);
    final b = MemoryAddressRepository();
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        addressRepositoryProvider.overrideWith(
          (ref) => ref.watch(addressIdentityProvider) == 'a' ? a : b,
        ),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(auth.changes.close);
    await container.read(addressBookProvider.future);
    final saving = container
        .read(addressBookProvider.notifier)
        .save(sample, AddressType.home);
    await Future<void>.delayed(Duration.zero);
    auth.change('b');
    await container.read(addressBookProvider.future);
    old.complete(
      AddressBook([
        const SavedAddress(id: 'old', address: sample, type: AddressType.home),
      ], 'old'),
    );
    await expectLater(saving, throwsA(isA<AddressFailure>()));
    expect(container.read(addressBookProvider).requireValue.addresses, isEmpty);
  });
}

class FailingRepository extends MemoryAddressRepository {
  bool failRead = true, failSave = false;
  @override
  Future<AddressBook> read() {
    if (failRead) throw StateError('fixture');
    return super.read();
  }

  @override
  Future<AddressBook> save(
    DeliveryAddress address,
    AddressType type, {
    String? id,
  }) {
    if (failSave) throw StateError('fixture');
    return super.save(address, type, id: id);
  }
}

class FakeAddressServer {
  final rows = <String, Map<String, dynamic>>{};
  final createIds = <String>[];
  String? defaultId;
  bool loseNextResponse = false;
  Future<dynamic> call(String function, Map<String, dynamic> params) async {
    final id = params['p_address_id'] as String?;
    switch (function) {
      case 'address_save':
        expect(params['p_expected_user_id'], 'a');
        if (params['p_create'] == true) createIds.add(id!);
        rows[id!] = {'id': id, ...params['p_address'] as Map<String, dynamic>};
        defaultId ??= id;
      case 'address_set_default':
        defaultId = id;
      case 'address_delete':
        rows.remove(id);
        if (id == defaultId) defaultId = rows.keys.firstOrNull;
    }
    if (loseNextResponse) {
      loseNextResponse = false;
      throw StateError('synthetic lost response');
    }
    return {
      'addresses': rows.values
          .map((r) => {...r, 'is_default': r['id'] == defaultId})
          .toList(),
      'default_id': defaultId,
    };
  }
}

class DelayedRepository extends MemoryAddressRepository {
  DelayedRepository(this.completion);
  final Completer<AddressBook> completion;
  int saveCalls = 0, readCalls = 0;
  @override
  Future<AddressBook> read() {
    readCalls++;
    return super.read();
  }

  @override
  Future<AddressBook> save(
    DeliveryAddress address,
    AddressType type, {
    String? id,
  }) {
    saveCalls++;
    return completion.future;
  }
}

class ReadDelayedRepository extends MemoryAddressRepository {
  ReadDelayedRepository(this.completion);
  final Completer<AddressBook> completion;
  @override
  Future<AddressBook> read() => completion.future;
}
