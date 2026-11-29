import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../auth/domain/repositories/auth_repository.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../data/cart_repository.dart';
import '../../domain/cart_models.dart';
import '../../domain/cart_preview_policy.dart';
export '../../domain/cart_models.dart';

/// App entry points explicitly enable disk persistence. Isolated preview/test
/// containers retain the historical disconnected, in-memory adapter.
final cartPersistenceEnabledProvider = Provider<bool>((ref) => false);
final cartRepositoryProvider = Provider<CartRepository?>((ref) {
  if (!ref.watch(cartPersistenceEnabledProvider)) return null;
  final auth = ref.watch(authRepositoryProvider);
  return CartRepository(
    local: PreferencesCartLocalStore(),
    products: ref.watch(productRepositoryProvider),
    currentUserId: () => auth.currentUser?.id,
    rpc: CartBackendConfig.enabled && auth.isConfigured
        ? (function, params) =>
              Supabase.instance.client.rpc(function, params: params)
        : null,
  );
});

final cartControllerProvider = NotifierProvider<CartController, CartState>(
  CartController.new,
);
final cartTotalQuantityProvider = Provider<int>(
  (ref) => ref.watch(
    cartControllerProvider.select((state) => state.cart!.totalQuantity),
  ),
);

/// Sole cart state. Operations re-resolve the shared catalog and run serially.
/// Repositories handle durable guest selections and authenticated RPCs.
class CartController extends Notifier<CartState> {
  Future<void> _tail = Future.value();
  int _pending = 0;
  int _generation = 0;
  CartRepository? _repository;
  bool get _server => _repository != null && !_repository!.usingGuest;
  @override
  CartState build() {
    _repository = ref.watch(cartRepositoryProvider);
    if (_repository == null) return CartState();
    final auth = ref.read(authRepositoryProvider);
    final subscription = auth.authStateChanges.listen(
      (_) {
        _generation++;
        state = CartState(isInitializing: true);
        reload();
      },
      onError: (Object _, StackTrace _) {
        _generation++;
        state = CartState(
          loadError: 'Session unavailable. Sign in again and retry.',
        );
      },
    );
    ref.onDispose(subscription.cancel);
    _tail = Future.microtask(_load);
    return CartState(isInitializing: true);
  }

  Future<CartResult> _run(
    Future<CartResult> Function() operation, {
    CartSelection? target,
  }) {
    final queuedGeneration = _generation;
    _pending++;
    state = state.copyWith(
      isLoading: true,
      pending: target == null ? null : {...state.pending, target},
    );
    final result = _tail.then((_) async {
      if (!ref.mounted) return const CartResult('Cart preview was closed.');
      try {
        if (queuedGeneration != _generation) {
          return const CartResult('Account changed. Reload your cart.');
        }
        final before = state;
        final generation = _generation;
        final result = await operation();
        if (!ref.mounted || generation != _generation) {
          return const CartResult('Account changed. Reload your cart.');
        }
        if (_repository != null &&
            !_server &&
            !identical(before.lines, state.lines)) {
          try {
            await _repository!.saveGuest(state.lines.values);
          } catch (_) {
            if (ref.mounted && generation == _generation) state = before;
            rethrow;
          }
        }
        if (!ref.mounted || generation != _generation) {
          return const CartResult('Account changed. Reload your cart.');
        }
        return result;
      } on CartRuleViolation catch (error) {
        if (ref.mounted &&
            queuedGeneration == _generation &&
            _repository?.needsReconciliation == true) {
          state = state.copyWith(loadError: error.message);
        }
        return CartResult(error.message);
      } catch (_) {
        if (ref.mounted &&
            queuedGeneration == _generation &&
            _repository?.needsReconciliation == true) {
          state = state.copyWith(
            loadError: 'A cart update could not be confirmed. Retry cart sync before editing. Your saved items were kept.',
          );
        }
        return const CartResult(
          'Could not verify this preview selection. Your saved carts were kept. Try again.',
        );
      } finally {
        _pending--;
        if (ref.mounted) {
          state = state.copyWith(
            isLoading: _pending > 0,
            pending: target == null
                ? null
                : ({...state.pending}..remove(target)),
          );
        }
      }
    });
    _tail = result.then((_) {});
    return result;
  }

  /// Loads the cart again after a failed load. The session preview cart has
  /// nothing to fetch; a persistent cart will load here.
  Future<void> reload() async {
    final result = _tail.then((_) => _load());
    _tail = result;
    await result;
  }

  Future<void> _load() async {
    if (!ref.mounted) return;
    if (_repository == null) {
      state = state.copyWith(isInitializing: false, clearLoadError: true);
      return;
    }
    final generation = _generation;
    state = state.copyWith(isInitializing: true, clearLoadError: true);
    try {
      final snapshot = await _repository!.load();
      if (!ref.mounted || generation != _generation) return;
      state = state.copyWith(
        lines: {for (final line in snapshot.lines) line.selection: line},
        isInitializing: false,
        loadError: snapshot.notice,
        clearLoadError: snapshot.notice == null,
      );
    } catch (_) {
      if (ref.mounted && generation == _generation) {
        state = state.copyWith(
          isInitializing: false,
          loadError: 'Your saved cart could not be loaded or reconciled. Nothing was discarded. Retry with the same account.',
        );
      }
    }
  }

  Future<CartLine> _resolve(String productId, CartOptions options) async {
    final generation = _generation;
    final details = await ref
        .read(productRepositoryProvider)
        .getById(productId);
    if (!ref.mounted || generation != _generation) {
      throw const CartRuleViolation('Account changed. Reload your cart.');
    }
    return _repository != null && details?.offerId != null
        ? CartPreviewPolicy.resolveCurrent(productId, details, options)
        : CartPreviewPolicy.resolve(productId, details, options);
  }

  void _put(CartLine line) {
    if (!ref.mounted) return;
    final next = {...state.lines, line.selection: line};
    for (final id in next.keys.map((key) => key.storeId).toSet()) {
      CartSummary.forLines(
        next.values.where((line) => line.selection.storeId == id).toList(),
      );
    }
    state = state.copyWith(lines: next, activeStoreId: line.selection.storeId);
  }

  @visibleForTesting
  void putForTesting(CartLine line) => _put(line);

  Future<CartResult> add(
    String productId,
    CartOptions options,
  ) => _run(() async {
    final resolved = await _resolve(productId, options);
    if (_server) return _mutate('add', line: resolved, quantity: 1);
    final existing = state.lines[resolved.selection];
    if (existing != null &&
        ((existing.observedPrice ?? existing.unitPrice).unitMinor !=
                resolved.unitPrice.unitMinor ||
            (existing.observedPrice ?? existing.unitPrice).currency !=
                resolved.unitPrice.currency)) {
      _put(
        existing.copyWith(
          issue: 'Preview price changed. Refresh this item before adding more.',
        ),
      );
      return const CartResult(
        'Preview price changed. Refresh this item in Cart to review the new subtotal.',
      );
    }
    final quantity = (existing?.quantity ?? 0) + 1;
    if (existing == null && state.lines.length >= 50) {
      return const CartResult(
        'Your cart can contain at most 50 different items.',
      );
    }
    if (quantity > resolved.limit) {
      return CartResult(
        'Demo quantity limit is ${resolved.limit}. No extra item was added.',
      );
    }
    _put(resolved.copyWith(quantity: quantity));
    return CartResult(
      _repository == null
          ? 'Added to local preview cart. No stock reserved.'
          : 'Added to cart. No stock reserved.',
      changed: true,
    );
  });

  void selectStore(String id) {
    if (state.lines.keys.any((selection) => selection.storeId == id)) {
      state = state.copyWith(activeStoreId: id);
    }
  }

  Future<CartLine> _checked(
    CartLine line, {
    bool acceptNewPrice = false,
  }) async {
    final generation = _generation;
    try {
      final latest = await _resolve(line.selection.productId, line.options);
      if (latest.selection != line.selection) {
        throw const CartRuleViolation(
          'This product moved to another store. Remove it and choose it again.',
        );
      }
      if (!acceptNewPrice &&
          (latest.unitPrice.unitMinor !=
                  (line.observedPrice ?? line.unitPrice).unitMinor ||
              latest.unitPrice.currency !=
                  (line.observedPrice ?? line.unitPrice).currency)) {
        throw const CartRuleViolation(
          'Preview price changed. Refresh this item to review its new price.',
        );
      }
      return latest;
    } on CartRuleViolation catch (error) {
      if (ref.mounted && generation == _generation) {
        _put(line.copyWith(issue: error.message));
      }
      rethrow;
    } catch (_) {
      if (ref.mounted && generation == _generation) {
        _put(
          line.copyWith(
            issue: 'Could not verify this item. Refresh it or remove it.',
          ),
        );
      }
      rethrow;
    }
  }

  Future<CartResult> setQuantity(
    CartSelection selection,
    int quantity,
  ) => _run(() async {
    final line = state.lines[selection];
    if (line == null) {
      return const CartResult('This saved item was already removed.');
    }
    if (quantity < 1) {
      return const CartResult(
        'Quantity must be a positive integer. Use Remove to delete an item.',
      );
    }
    if (_server) return _mutate('set_quantity', line: line, quantity: quantity);
    final latest = await _checked(line);
    if (quantity > latest.limit) {
      return CartResult(
        'Demo quantity limit is ${latest.limit}. Quantity was kept.',
      );
    }
    _put(latest.copyWith(quantity: quantity));
    return const CartResult(
      'Local preview quantity updated. No stock reserved.',
      changed: true,
    );
  }, target: selection);

  Future<CartResult> refresh(CartSelection selection) => _run(() async {
    final line = state.lines[selection];
    if (line == null) {
      return const CartResult('This saved item was already removed.');
    }
    if (_server) {
      return _mutate('refresh', line: line);
    }
    final latest = await _checked(line, acceptNewPrice: true);
    if (line.quantity > latest.limit) {
      _put(
        line.copyWith(
          issue:
              'The demo limit changed. Remove this item and select it again.',
        ),
      );
      return const CartResult(
        'The demo quantity limit changed. Review this item.',
      );
    }
    _put(latest.copyWith(quantity: line.quantity));
    return const CartResult(
      'Preview item refreshed. Review its price; no stock reserved.',
      changed: true,
    );
  });

  Future<CartResult> remove(CartSelection selection) => _run(() async {
    final line = state.lines[selection];
    if (line == null) {
      return const CartResult('This saved item was already removed.');
    }
    final index = state.lines.keys.toList().indexOf(selection);
    if (_server) {
      final result = await _mutate('remove', line: line);
      return CartResult(
        result.message,
        changed: result.changed,
        removed: result.changed ? line : null,
        removedIndex: index,
      );
    }
    state = state.copyWith(lines: {...state.lines}..remove(selection));
    return CartResult(
      'Item removed',
      changed: true,
      removed: line,
      removedIndex: index,
    );
  });

  /// Undo for [remove]: puts the same line back where it was, unless the
  /// customer has meanwhile added that selection again.
  Future<CartResult> restore(CartLine line, {int? index}) => _run(() async {
    if (state.lines.containsKey(line.selection)) {
      return const CartResult('This item is already back in your cart.');
    }
    if (_server) return _mutate('restore', line: line, quantity: line.quantity);
    if (state.lines.length >= 50) {
      return const CartResult(
        'Your cart can contain at most 50 different items.',
      );
    }
    final entries = state.lines.entries.toList();
    final at = (index ?? entries.length).clamp(0, entries.length);
    entries.insert(at, MapEntry(line.selection, line));
    state = state.copyWith(
      lines: Map.fromEntries(entries),
      activeStoreId: line.selection.storeId,
    );
    return const CartResult('Item restored', changed: true);
  });

  Future<CartResult> clearStore(String storeId) => _run(() async {
    if (_server) return _mutate('clear_store', storeId: storeId);
    state = state.copyWith(
      lines: {...state.lines}
        ..removeWhere((selection, _) => selection.storeId == storeId),
    );
    return const CartResult(
      'This store cart was emptied. Other store carts were kept.',
      changed: true,
    );
  });

  Future<CartResult> previewCheckout(String storeId) => _run(() async {
    if (_server) {
      final generation = _generation;
      final snapshot = await _repository!.validate(storeId);
      if (!ref.mounted || generation != _generation) {
        return const CartResult('Account changed. Reload your cart.');
      }
      final next = {...state.lines}
        ..removeWhere((selection, _) => selection.storeId == storeId);
      for (final line in snapshot.lines) {
        next[line.selection] = line;
      }
      state = state.copyWith(lines: next, activeStoreId: storeId);
      final storeCarts = state.stores;
      final cart = storeCarts.any((c) => c.storeId == storeId)
          ? storeCarts.firstWhere((c) => c.storeId == storeId)
          : null;
      if (!snapshot.validationPassed || cart == null) {
        return const CartResult(
          'Review availability, quantity and prices before continuing.',
        );
      }
      return CartResult(
        'Cart validated.',
        checkout: CartCheckoutIntent(cart),
      );
    }
    final lines = state.lines.values
        .where((line) => line.selection.storeId == storeId)
        .toList();
    if (lines.isEmpty) return const CartResult('This store cart is empty.');
    selectStore(storeId);
    for (final line in lines) {
      final latest = await _checked(line);
      if (line.quantity > latest.limit) {
        _put(
          line.copyWith(
            issue: 'The demo limit changed. Refresh or remove this item.',
          ),
        );
        return const CartResult(
          'Review the updated demo quantity limit before continuing.',
        );
      }
      _put(latest.copyWith(quantity: line.quantity));
    }
    final cart = state.stores.firstWhere((cart) => cart.storeId == storeId);
    return CartResult(
      'Checkout is unavailable. No order or payment was created. Your saved store carts are unchanged.',
      checkout: CartCheckoutIntent(cart),
    );
  });

  Future<CartResult> _mutate(
    String operation, {
    CartLine? line,
    int? quantity,
    String? storeId,
  }) async {
    final generation = _generation;
    final snapshot = await _repository!.mutate(
      operation,
      offerId: line?.selection.offerId,
      variantId: line?.selection.variantId,
      quantity: quantity,
      storeId: storeId,
    );
    if (!ref.mounted || generation != _generation) {
      return const CartResult('Account changed. Reload your cart.');
    }
    state = state.copyWith(
      lines: {for (final line in snapshot.lines) line.selection: line},
      clearLoadError: true,
    );
    return const CartResult('Cart updated. No stock reserved.', changed: true);
  }
}
