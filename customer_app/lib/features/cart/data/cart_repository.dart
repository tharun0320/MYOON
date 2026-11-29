import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/commerce/commerce_models.dart';
import '../../../core/models/product_card_data.dart';
import '../../home/data/models/product_model.dart';
import '../../products/data/repositories/supabase_product_repository.dart';
import '../../products/domain/models/product_details.dart';
import '../../products/domain/repositories/product_repository.dart';
import '../domain/cart_models.dart';
import '../domain/cart_preview_policy.dart';

abstract final class CartBackendConfig {
  static const enabled =
      bool.fromEnvironment('MYOON_CART_BACKEND') &&
      bool.fromEnvironment('WEARNOW_NEW_DEV_AUTH_APPROVED');
}

/// Only guest selections and an account-bound request journal go on disk.
/// Server snapshots are memory-only and may never become guest selections.
abstract interface class CartLocalStore {
  Future<String?> read();
  Future<void> write(String value);
}

class PreferencesCartLocalStore implements CartLocalStore {
  static const key = 'myoon.cart.guest.v1';
  @override
  Future<String?> read() async =>
      (await SharedPreferences.getInstance()).getString(key);
  @override
  Future<void> write(String value) async {
    if (!await (await SharedPreferences.getInstance()).setString(key, value)) {
      throw const CartRuleViolation(
        'Your cart could not be saved on this device. Try again.',
      );
    }
  }
}

class CartSnapshot {
  const CartSnapshot(this.lines, {this.notice, this.validationPassed = false});
  final List<CartLine> lines;
  final String? notice;
  final bool validationPassed;
}

/// Serializes disk read-modify-write and merge acknowledgement across root
/// ProviderScope recreation. A timeout keeps the exact account, UUID and payload.
class CartRepository {
  CartRepository({
    required this.local,
    required this.products,
    this.rpc,
    required this.currentUserId,
  });
  final CartLocalStore local;
  final ProductRepository products;
  final ProductRpc? rpc;
  final String? Function() currentUserId;
  bool usingGuest = true;
  bool needsReconciliation = false;
  static Future<void> _diskTail = Future.value();

  static String requestId() {
    final r = Random.secure();
    final bytes = List.generate(16, (_) => r.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<T> _locked<T>(Future<T> Function() action) {
    final result = _diskTail.then((_) => action());
    _diskTail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<Map<String, dynamic>> _read() async {
    final raw = await local.read();
    if (raw == null) return {'version': 1, 'lines': <Object?>[]};
    final data = jsonDecode(raw);
    if (data is! Map || data['version'] != 1 || data['lines'] is! List) {
      throw const CartRuleViolation(
        'Saved cart needs recovery. No saved data was overwritten.',
      );
    }
    return Map<String, dynamic>.from(data);
  }

  static Map<String, Object?> encodeLine(CartLine line) => {
    'product': line.details.product.toJson(),
    'offer_id': line.selection.offerId,
    'variant_id': line.selection.variantId,
    'size': line.options.size,
    'color': line.options.color,
    'quantity': line.quantity,
    'observed_price_paise': (line.observedPrice ?? line.unitPrice).unitMinor,
    'currency': line.unitPrice.currency,
  };

  static CartLine _savedLine(Map<String, dynamic> row) {
    final product = ProductModel.fromJson(
      Map<String, dynamic>.from(row['product'] as Map),
    );
    final money = Money(
      currency: row['currency'] as String,
      unitMinor: jsonInteger(row['observed_price_paise']),
    );
    final details = ProductDetails(
      offerId: row['offer_id'] as String?,
      listing: ProductCardData.fromMoney(product, money: money),
    );
    final variantId = row['variant_id'] as String?;
    return CartLine(
      details: details,
      quantity: jsonInteger(row['quantity']),
      variant: variantId == null
          ? null
          : ProductVariant(
              id: variantId,
              productId: product.id,
              name: variantId,
              size: row['size'] as String?,
              colorName: row['color'] as String?,
            ),
      issue: 'Availability has not been verified. Refresh or remove this item.',
    );
  }

  Future<List<CartLine>> _guestLines(Map<String, dynamic> data) async {
    final result = <CartLine>[];
    for (final item in data['lines'] as List) {
      final saved = _savedLine(Map<String, dynamic>.from(item as Map));
      try {
        final details = await products.getById(saved.selection.productId);
        final latest = details?.offerId == null && details?.isDemoData == true
            ? CartPreviewPolicy.resolve(
                saved.selection.productId,
                details,
                saved.options,
              )
            : CartPreviewPolicy.resolveCurrent(
                saved.selection.productId,
                details,
                saved.options,
              );
        if (latest.selection != saved.selection) {
          throw const CartRuleViolation(
            'This offer changed. Review or remove this saved item.',
          );
        }
        final changed =
            latest.unitPrice.unitMinor != saved.unitPrice.unitMinor ||
            latest.unitPrice.currency != saved.unitPrice.currency;
        result.add(
          latest.copyWith(
            quantity: saved.quantity,
            observedPrice: saved.unitPrice,
            issue: changed
                ? 'Price changed. Refresh this item to review the new price.'
                : saved.quantity > latest.limit
                ? 'Quantity exceeds current availability. Reduce it or remove this item.'
                : null,
          ),
        );
      } on CartRuleViolation catch (e) {
        result.add(saved.copyWith(issue: e.message));
      } catch (_) {
        result.add(saved);
      }
    }
    return result;
  }

  Future<void> saveGuest(Iterable<CartLine> lines) => _locked(() async {
    final saved = lines.toList();
    if (saved.length > 50 ||
        saved.any((line) => line.quantity < 1 || line.quantity > 10)) {
      throw const CartRuleViolation(
        'Cart limit is 10 units per item and 50 different items.',
      );
    }
    final data = await _read();
    if (data['merge'] != null || data['mutation'] != null) {
      throw const CartRuleViolation(
        'A previous sign-in cart merge needs retry before editing guest items. Nothing was removed.',
      );
    }
    await local.write(
      jsonEncode({'version': 1, 'lines': saved.map(encodeLine).toList()}),
    );
  });

  void _sameAccount(String userId) {
    if (currentUserId() != userId) {
      throw const CartRuleViolation('Account changed. Reload your cart.');
    }
  }

  Future<Object?> _call(
    String function,
    Map<String, Object?> params,
    String userId,
  ) async {
    _sameAccount(userId);
    if (rpc == null) {
      throw const CartRuleViolation(
        'Cart sync is awaiting development database approval. Your guest cart was kept.',
      );
    }
    final response = await rpc!(
      function,
      params,
    ).timeout(const Duration(seconds: 15));
    _sameAccount(userId);
    return response;
  }

  Future<CartSnapshot> load() => _locked(() async {
    final data = await _read();
    final userId = currentUserId();
    usingGuest = true;
    final pending = data['merge'];
    final mutation = data['mutation'];
    needsReconciliation = pending != null || mutation != null;
    if (mutation is Map) {
      if (mutation['user_id'] != userId || userId == null || rpc == null) {
        throw const CartRuleViolation(
          'A cart update for a previous sign-in needs reconciliation. Sign in to that account and retry.',
        );
      }
      await _call(
        'cart_mutate',
        Map<String, Object?>.from(mutation['params'] as Map),
        userId,
      );
      data.remove('mutation');
      await local.write(jsonEncode(data));
      needsReconciliation = false;
    }
    if (pending is Map && pending['user_id'] != userId) {
      throw const CartRuleViolation(
        'A cart merge for a previous sign-in needs reconciliation. Sign in to that account and retry. Your saved cart was kept.',
      );
    }
    if (userId == null || rpc == null) {
      return CartSnapshot(await _guestLines(data));
    }
    if ((data['lines'] as List).isNotEmpty) {
      final merge = pending is Map
          ? Map<String, dynamic>.from(pending)
          : {
              'request_id': requestId(),
              'user_id': userId,
              'items': [
                for (final item in data['lines'] as List)
                  {
                    'offer_id': (item as Map)['offer_id'],
                    'variant_id': item['variant_id'],
                    'quantity': item['quantity'],
                    'observed_price_paise': item['observed_price_paise'],
                  },
              ],
            };
      if (pending == null) {
        data['merge'] = merge;
        await local.write(jsonEncode(data));
      }
      needsReconciliation = true;
      try {
        final response = await _call('cart_merge_guest', {
          'p_request_id': merge['request_id'],
          'p_items': merge['items'],
        }, userId);
        final snapshot = parse(response);
        if (response is! Map || response['merged'] != true) {
          throw const CartRuleViolation(
            'Cart merge was not acknowledged. Your guest cart was kept. Retry.',
          );
        }
        // Clear only this persisted operation after a successful acknowledgement.
        await local.write(jsonEncode({'version': 1, 'lines': <Object?>[]}));
        usingGuest = false;
        needsReconciliation = false;
        return snapshot;
      } on PostgrestException catch (e) {
        // A server rejection is an atomic rollback. Let the customer fix guest
        // lines; ambiguous transport errors deliberately keep the journal.
        if (e.code == '22023') {
          data.remove('merge');
          await local.write(jsonEncode(data));
          needsReconciliation = false;
        }
        return CartSnapshot(
          await _guestLines(data),
          notice:
              'Guest cart merge could not finish. ${_message(e)} Your guest items were kept. Retry after reviewing them.',
        );
      } catch (_) {
        return CartSnapshot(
          await _guestLines(data),
          notice: 'Guest cart sync could not be confirmed. Your items were kept. Retry with the same account to reconcile.',
        );
      }
    }
    usingGuest = false;
    final snapshot = parse(await _call('cart_get', {}, userId));
    return snapshot;
  });

  Future<CartSnapshot> mutate(
    String operation, {
    String? offerId,
    String? variantId,
    int? quantity,
    String? storeId,
    String? id,
  }) => _locked(() async {
    final userId = currentUserId();
    if (userId == null) throw const CartRuleViolation('Please sign in again.');
    final data = await _read();
    if (data['merge'] != null) {
      throw const CartRuleViolation(
        'Retry the pending guest cart merge first.',
      );
    }
    final requested = <String, Object?>{
      'p_operation': operation,
      'p_offer_id': offerId,
      'p_variant_id': variantId,
      'p_quantity': quantity,
      'p_store_id': storeId,
    };
    final pending = data['mutation'];
    late Map<String, Object?> params;
    if (pending is Map) {
      if (pending['user_id'] != userId) {
        throw const CartRuleViolation(
          'Sign in to the previous account to reconcile its cart update.',
        );
      }
      params = Map<String, Object?>.from(pending['params'] as Map);
      if (requested.entries.any((entry) => params[entry.key] != entry.value)) {
        throw const CartRuleViolation(
          'A previous cart update could not be confirmed. Retry that update or reload before editing.',
        );
      }
    } else {
      params = {...requested, 'p_request_id': id ?? requestId()};
      data['mutation'] = {'user_id': userId, 'params': params};
      await local.write(jsonEncode(data));
    }
    needsReconciliation = true;
    try {
      final snapshot = parse(await _call('cart_mutate', params, userId));
      data.remove('mutation');
      await local.write(jsonEncode(data));
      needsReconciliation = false;
      return snapshot;
    } on PostgrestException catch (e) {
      if (e.code == '22023') {
        data.remove('mutation');
        await local.write(jsonEncode(data));
        needsReconciliation = false;
      }
      throw CartRuleViolation(_message(e));
    }
  });

  Future<CartSnapshot> validate(String storeId) async {
    final userId = currentUserId();
    if (userId == null) throw const CartRuleViolation('Please sign in again.');
    return parse(await _call('cart_validate', {'p_store_id': storeId}, userId));
  }

  static String _message(PostgrestException e) =>
      e.code == '22023' ? e.message : 'Cart sync failed. Try again.';

  static CartSnapshot parse(Object? payload) {
    if (payload is! Map || payload['lines'] is! List) {
      throw const FormatException('Invalid cart response');
    }
    final lines = <CartLine>[];
    for (final value in payload['lines'] as List) {
      final row = Map<String, dynamic>.from(value as Map);
      final rawDetails = row['product_details'];
      ProductDetails details;
      if (rawDetails is Map) {
        details = SupabaseProductRepository.parse(
          Map<String, dynamic>.from(rawDetails),
        );
      } else {
        // Actual server identities and last observed price, never a fabricated
        // catalog/variant/stock record. Unpublished items stay removable.
        final product = ProductModel(
          id: row['product_id'] as String,
          name: row['product_id'] as String,
          imageUrl: '',
          brand: '',
          price: 0,
          currency: row['currency'] as String,
          isWishlisted: false,
          category: '',
          subCategory: '',
          store: StoreSnippet(
            id: row['store_id'] as String,
            name: row['store_id'] as String,
          ),
        );
        details = ProductDetails(
          offerId: row['offer_id'] as String,
          listing: ProductCardData.fromMoney(product, money: null),
        );
      }
      if (details.offerId != row['offer_id'] ||
          details.product.id != row['product_id'] ||
          details.product.store.id != row['store_id']) {
        throw const FormatException('Cart offer identity mismatch');
      }
      final variantId = row['variant_id'] as String?;
      final variant = details.variants
          .where((v) => v.id == variantId)
          .firstOrNull;
      var issue = row['availability_issue'] as String?;
      if (rawDetails == null || (variantId != null && variant == null)) {
        issue ??= 'This item is unavailable. Remove it or retry.';
      }
      if (row['price_changed'] == true) {
        issue ??= 'Price changed. Refresh this item to review its new price.';
      }
      final price = Money(
        currency: row['currency'] as String,
        originalUnitMinor: row['original_price_paise'] == null
            ? null
            : jsonInteger(row['original_price_paise']),
        unitMinor: jsonInteger(
          row['unit_price_paise'] ?? row['observed_price_paise'],
        ),
      );
      final line = CartLine(
        details: details,
        variant: variant,
        variantIdentity: variantId,
        quantity: jsonInteger(row['quantity']),
        price: price,
        verifiedLimit: row['stock_quantity'] == null
            ? 1
            : jsonInteger(row['stock_quantity']),
        issue: issue,
      );
      if (row['availability'] != 'AVAILABLE') {
        issue ??= 'Availability is not verified. Refresh or remove this item.';
      }
      lines.add(line.copyWith(issue: issue));
    }
    if (lines.length > 50 ||
        lines.any((l) => l.quantity < 1 || l.quantity > 10)) {
      throw const FormatException('Invalid cart limits');
    }
    return CartSnapshot(
      lines,
      validationPassed: payload['validation_passed'] == true,
    );
  }
}
