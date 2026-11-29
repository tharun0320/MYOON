import '../domain/saved_address.dart';

abstract interface class AddressRepository {
  Future<AddressBook> read();
  Future<AddressBook> save(
    DeliveryAddress address,
    AddressType type, {
    String? id,
  });
  Future<AddressBook> delete(String id);
  Future<AddressBook> setDefault(String id);
}

/// Session storage only; contains no seeded personal data or account identity.
class MemoryAddressRepository implements AddressRepository {
  var _book = AddressBook(const [], null);
  int _nextId = 0;
  @override
  Future<AddressBook> read() async => _book;
  @override
  Future<AddressBook> save(
    DeliveryAddress address,
    AddressType type, {
    String? id,
  }) async {
    if (address.errors.isNotEmpty) {
      throw ArgumentError('Complete the required address fields.');
    }
    final entries = [..._book.addresses];
    if (id == null) {
      id = 'session-address-${++_nextId}';
      entries.add(SavedAddress(id: id, address: address, type: type));
    } else {
      final index = entries.indexWhere((entry) => entry.id == id);
      if (index < 0) throw StateError('This address no longer exists.');
      entries[index] = SavedAddress(id: id, address: address, type: type);
    }
    return _book = AddressBook(entries, _book.defaultId ?? id);
  }

  @override
  Future<AddressBook> delete(String id) async {
    final entries = _book.addresses.where((entry) => entry.id != id).toList();
    return _book = AddressBook(
      entries,
      _book.defaultId == id ? entries.firstOrNull?.id : _book.defaultId,
    );
  }

  @override
  Future<AddressBook> setDefault(String id) async {
    if (!_book.addresses.any((entry) => entry.id == id)) {
      throw StateError('This address no longer exists.');
    }
    return _book = AddressBook(_book.addresses, id);
  }
}
