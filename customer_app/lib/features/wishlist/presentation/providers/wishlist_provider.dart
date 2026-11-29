import 'package:flutter_riverpod/flutter_riverpod.dart';

final wishlistProvider = NotifierProvider<WishlistNotifier, Set<String>>(
  WishlistNotifier.new,
);

class WishlistNotifier extends Notifier<Set<String>> {
  // Catalog seed metadata must never undo a customer's local decision on refresh.
  final _editedIds = <String>{};

  @override
  Set<String> build() => const {};

  void initialize(List<String> wishlistedIds) {
    state = Set.unmodifiable({
      ...state,
      ...wishlistedIds.where(
        (id) => id.trim().isNotEmpty && !_editedIds.contains(id),
      ),
    });
  }

  void remove(String productId) {
    _editedIds.add(productId);
    state = Set.unmodifiable({...state}..remove(productId));
  }

  Future<void> toggleWishlist(
    String productId, {
    required void Function(String message) onError,
  }) async {
    if (productId.trim().isEmpty) return;
    _editedIds.add(productId);
    // Frontend session only. There is no authenticated persistence or sync.
    if (state.contains(productId)) {
      remove(productId);
    } else {
      state = Set.unmodifiable({...state, productId});
    }
  }
}
