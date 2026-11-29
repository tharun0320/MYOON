import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/presentation/providers/auth_provider.dart';
import '../../auth/domain/repositories/auth_repository.dart';
import '../data/address_repository.dart';
import '../data/supabase_address_repository.dart';
import '../domain/saved_address.dart';

final addressBackendEnabledProvider = Provider<bool>(
  (ref) => AddressBackendConfig.enabled,
);

/// Subscribe before taking a snapshot to avoid missing broadcast identity changes.
final addressIdentityProvider = NotifierProvider<AddressIdentity, String?>(
  AddressIdentity.new,
);

class AddressIdentity extends Notifier<String?> {
  @override
  String? build() {
    final auth = ref.watch(authRepositoryProvider);
    final subscription = auth.authStateChanges.listen(
      (user) {
        if (ref.mounted) state = user?.id;
      },
      onError: (Object _, StackTrace _) {
        if (ref.mounted) state = null;
      },
    );
    ref.onDispose(subscription.cancel);
    return auth.currentUser?.id;
  }
}

final addressRpcProvider = Provider<AddressRpc>(
  (ref) =>
      (function, params) =>
          Supabase.instance.client.rpc(function, params: params),
);
final addressRepositoryProvider = Provider<AddressRepository>((ref) {
  final userId = ref.watch(addressIdentityProvider);
  final auth = ref.watch(authRepositoryProvider);
  if (!ref.watch(addressBackendEnabledProvider) ||
      !auth.isConfigured ||
      userId == null) {
    return MemoryAddressRepository();
  }
  return SupabaseAddressRepository(
    rpc: ref.watch(addressRpcProvider),
    currentUserId: () => auth.currentUser?.id,
    userId: userId,
  );
});
final addressPersistenceActiveProvider = Provider<bool>(
  (ref) => ref.watch(addressRepositoryProvider) is SupabaseAddressRepository,
);
final addressBookProvider =
    AsyncNotifierProvider<AddressBookController, AddressBook>(
      AddressBookController.new,
    );

class AddressBookController extends AsyncNotifier<AddressBook> {
  Future<void> _tail = Future.value();
  int _generation = 0;
  bool _built = false;
  @override
  Future<AddressBook> build() {
    final repo = ref.watch(addressRepositoryProvider);
    _generation++;
    _tail = Future.value();
    // A dependency reload must not expose the previous account through .value.
    if (_built) {
      // Riverpod retains previous data during loading; replace it first.
      state = AsyncData(AddressBook(const [], null));
      state = const AsyncLoading();
    }
    _built = true;
    return repo.read();
  }

  Future<void> _run(Future<AddressBook> Function(AddressRepository) action) {
    final repo = ref.read(addressRepositoryProvider);
    final generation = _generation;
    final result = _tail.then((_) async {
      if (!ref.mounted ||
          generation != _generation ||
          !identical(repo, ref.read(addressRepositoryProvider))) {
        throw const AddressFailure('Account changed. Reload your addresses.');
      }
      final book = await action(repo);
      if (!ref.mounted ||
          generation != _generation ||
          !identical(repo, ref.read(addressRepositoryProvider))) {
        throw const AddressFailure('Account changed. Reload your addresses.');
      }
      state = AsyncData(book);
    });
    _tail = result.then((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> reload() async {
    final repo = ref.read(addressRepositoryProvider);
    final generation = ++_generation;
    state = const AsyncLoading();
    final result = _tail.then((_) {
      if (!ref.mounted ||
          generation != _generation ||
          !identical(repo, ref.read(addressRepositoryProvider))) {
        throw const AddressFailure('Account changed. Reload your addresses.');
      }
      return repo.read();
    });
    _tail = result.then((_) {}, onError: (Object _, StackTrace _) {});
    final next = await AsyncValue.guard(() => result);
    if (ref.mounted &&
        generation == _generation &&
        identical(repo, ref.read(addressRepositoryProvider))) {
      state = next;
    }
  }

  Future<void> save(DeliveryAddress address, AddressType type, {String? id}) =>
      _run((repo) => repo.save(address, type, id: id));
  Future<void> delete(String id) => _run((repo) => repo.delete(id));
  Future<void> setDefault(String id) => _run((repo) => repo.setDefault(id));
}
