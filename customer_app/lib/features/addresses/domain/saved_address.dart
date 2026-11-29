import '../../checkout/domain/checkout_models.dart';
export '../../checkout/domain/checkout_models.dart' show DeliveryAddress;

enum AddressType { home, work, other }

class SavedAddress {
  const SavedAddress({
    required this.id,
    required this.address,
    required this.type,
  });
  final String id;
  final DeliveryAddress address;
  final AddressType type;
}

class AddressBook {
  AddressBook(Iterable<SavedAddress> addresses, this.defaultId)
    : addresses = List.unmodifiable(addresses);
  final List<SavedAddress> addresses;
  final String? defaultId;
}
