import 'dart:convert';
import 'dart:math';

import '../domain/saved_address.dart';
import 'address_repository.dart';

abstract final class AddressBackendConfig {
  static const enabled =
      bool.fromEnvironment('MYOON_ADDRESS_BACKEND') &&
      bool.fromEnvironment('WEARNOW_NEW_DEV_AUTH_APPROVED');
}

typedef AddressRpc = Future<dynamic> Function(
  String function,
  Map<String, dynamic> params,
);

class AddressFailure implements Exception {
  const AddressFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Account-bound RPC adapter. Nothing is written to disk, including retries.
class SupabaseAddressRepository implements AddressRepository {
  SupabaseAddressRepository({
    required this.rpc,
    required this.currentUserId,
    required this.userId,
  });
  final AddressRpc rpc;
  final String? Function() currentUserId;
  final String userId;
  final Map<String, String> _pendingCreates = {};
  void _checkIdentity() {
    if (userId.isEmpty || currentUserId() != userId) {
      throw const AddressFailure('Account changed. Reload your addresses.');
    }
  }

  Future<AddressBook> _call(
    String function,
    Map<String, dynamic> params,
  ) async {
    _checkIdentity();
    try {
      final response = await rpc(function, params);
      _checkIdentity();
      return _decode(response);
    } on AddressFailure {
      rethrow;
    } catch (_) {
      throw const AddressFailure(
        'Addresses could not be updated. Please retry.',
      );
    }
  }

  @override
  Future<AddressBook> read() => _call('address_list', {});
  @override
  Future<AddressBook> save(
    DeliveryAddress address,
    AddressType type, {
    String? id,
  }) async {
    if (address.errors.isNotEmpty) {
      throw const AddressFailure('Complete the required address fields.');
    }
    _checkIdentity();
    final payload = <String, dynamic>{
      'recipient_name': address.name.trim(),
      'contact_mobile': address.phone.trim(),
      'line1': address.line1.trim(),
      'line2': address.line2.trim().isEmpty ? null : address.line2.trim(),
      'city': address.city.trim(),
      'state': address.region.trim(),
      'postal_code': address.postalCode.trim(),
      'label': type.name,
    };
    final key = jsonEncode(payload);
    final creating = id == null;
    final addressId = id ?? _pendingCreates.putIfAbsent(key, _uuid);
    final result = await _call('address_save', {
      'p_address': payload,
      'p_address_id': addressId,
      'p_create': creating,
      // The server checks this against auth.uid(), closing a JWT-switch race.
      'p_expected_user_id': userId,
    });
    if (creating) _pendingCreates.remove(key);
    return result;
  }

  @override
  Future<AddressBook> delete(String id) =>
      _call('address_delete', {'p_address_id': id});
  @override
  Future<AddressBook> setDefault(String id) =>
      _call('address_set_default', {'p_address_id': id});
  static String _uuid() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final s = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
  }

  AddressBook _decode(dynamic response) {
    if (response is! Map || response['addresses'] is! List) {
      throw const FormatException();
    }
    final entries = <SavedAddress>[];
    final ids = <String>{};
    String text(Map row, String key) {
      final value = row[key];
      if (value is! String) throw const FormatException();
      return value;
    }

    for (final dynamic item in response['addresses']) {
      if (item is! Map) throw const FormatException();
      final id = text(item, 'id');
      if (id.isEmpty || !ids.add(id)) throw const FormatException();
      final label = item['label'];
      final type = label == null
          ? AddressType.other
          : AddressType.values.where((t) => t.name == label).single;
      final address = DeliveryAddress(
        name: text(item, 'recipient_name'),
        phone: text(item, 'contact_mobile'),
        line1: text(item, 'line1'),
        line2: item['line2'] == null ? '' : text(item, 'line2'),
        city: text(item, 'city'),
        region: text(item, 'state'),
        postalCode: text(item, 'postal_code'),
      );
      if (address.errors.isNotEmpty || item['is_default'] is! bool) {
        throw const FormatException();
      }
      entries.add(SavedAddress(id: id, address: address, type: type));
    }
    final defaultId = response['default_id'];
    if ((entries.isEmpty && defaultId != null) ||
        (entries.isNotEmpty &&
            (defaultId is! String || !ids.contains(defaultId)))) {
      throw const FormatException();
    }
    for (final dynamic item in response['addresses']) {
      if (item['is_default'] != (item['id'] == defaultId)) {
        throw const FormatException();
      }
    }
    return AddressBook(entries, defaultId as String?);
  }
}
