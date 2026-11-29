import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../features/home/data/models/store_model.dart';

/// Formats store details into shareable text according to specifications:
/// - Shares the selected store's name and available address.
/// - Does not invent URLs or claim an app-local route is publicly accessible.
String formatStoreShareText(StoreModel store) {
  final name = store.name.trim();
  final address = store.address.trim();

  if (name.isNotEmpty && address.isNotEmpty) {
    return '$name\n$address';
  } else if (name.isNotEmpty) {
    return name;
  } else {
    return address;
  }
}

/// Abstract interface for sharing content, decoupled from UI and platform implementations.
abstract class ShareService {
  /// Shares details of a store, including name and available address.
  Future<void> shareStore(StoreModel store);

  /// Shares plain text with an optional subject.
  Future<void> shareText(String text, {String? subject});
}

/// Concrete implementation of [ShareService] using [SharePlus] from package:share_plus.
class SharePlusService implements ShareService {
  final SharePlus _sharePlus;

  SharePlusService({SharePlus? sharePlus})
    : _sharePlus = sharePlus ?? SharePlus.instance;

  @override
  Future<void> shareStore(StoreModel store) async {
    final text = formatStoreShareText(store);
    if (text.isEmpty) return;
    final subject = store.name.trim().isNotEmpty ? store.name.trim() : null;
    await shareText(text, subject: subject);
  }

  @override
  Future<void> shareText(String text, {String? subject}) async {
    await _sharePlus.share(
      ShareParams(text: text, subject: subject, title: subject),
    );
  }
}

/// Riverpod provider for [ShareService].
final shareServiceProvider = Provider<ShareService>((ref) {
  return SharePlusService();
});
