import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wearnow_customer/core/commerce/commerce_models.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/features/cart/data/cart_repository.dart';
import 'package:wearnow_customer/features/cart/domain/cart_preview_policy.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/products/data/repositories/supabase_product_repository.dart';
import 'package:wearnow_customer/features/products/domain/models/product_details.dart';
import 'package:wearnow_customer/features/products/domain/repositories/product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';

class MemoryDisk implements CartLocalStore {
  String? value;
  bool fail = false;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async {
    if (fail) throw StateError('disk failure');
    this.value = value;
  }
}

class CartCatalog implements ProductRepository {
  ProductDetails? details;
  bool fail = false;
  @override
  Future<ProductDetails?> getById(String id) async {
    if (fail) throw StateError('offline');
    return details;
  }
}

ProductDetails fixture(String name) => SupabaseProductRepository.parse(
  Map<String, dynamic>.from(
    jsonDecode(
      File('test/features/products/fixtures/get_product_details_$name.json')
          .readAsStringSync(),
    ) as Map,
  ),
);

void main() {
  late MemoryDisk disk;
  late CartCatalog catalog;
  String? user;
  late CartLine line;
  const options = CartOptions(size: 'S', color: 'Red');
  const empty = {'lines': <Object?>[], 'validation_passed': true};
  CartRepository repo({ProductRpc? rpc, CartLocalStore? store}) =>
      CartRepository(
        local: store ?? disk,
        products: catalog,
        rpc: rpc,
        currentUserId: () => user,
      );
  setUp(() {
    disk = MemoryDisk();
    catalog = CartCatalog()..details = fixture('local_contract');
    user = null;
    line = CartPreviewPolicy.resolveCurrent(
      catalog.details!.product.id,
      catalog.details,
      options,
    );
  });

  test('actual preferences restore guest identity quantity and integer price after restart', () async {
    SharedPreferences.setMockInitialValues({});
    await repo(store: PreferencesCartLocalStore())
        .saveGuest([line.copyWith(quantity: 3)]);
    final restored = await repo(store: PreferencesCartLocalStore()).load();
    expect(restored.lines.single.selection, line.selection);
    expect(restored.lines.single.quantity, 3);
    expect(restored.lines.single.unitPrice.unitMinor, 219900);
    expect(restored.lines.single.issue, isNull);
  });

  test('offline deleted and unknown stock keep visible removable selections and block totals', () async {
    await repo().saveGuest([line.copyWith(quantity: 2)]);
    catalog.fail = true;
    var saved = (await repo().load()).lines.single;
    expect(saved.selection, line.selection);
    expect(saved.quantity, 2);
    expect(saved.issue, isNotNull);
    expect(CartSummary.forLines([saved]).subtotal, isNull);
    catalog.fail = false;
    catalog.details = null;
    saved = (await repo().load()).lines.single;
    expect(saved.selection, line.selection);
    expect(saved.issue, isNotNull);
  });

  test('no-option offer keeps original ID without artificial variant and permits one unit', () async {
    final details = fixture('devfx-tote-plain');
    catalog.details = details;
    final plain = CartPreviewPolicy.resolveCurrent(
      details.product.id,
      details,
      const CartOptions(),
    );
    expect(plain.variant, isNull);
    expect(plain.selection.variantId, isNull);
    expect(plain.selection.offerId, details.offerId);
    expect(plain.limit, 1);
    await repo().saveGuest([plain]);
    expect((await repo().load()).lines.single.variant, isNull);
    final unknown = ProductDetails(
      offerId: details.offerId,
      listing: ProductCardData.fromMoney(
        details.product,
        money: details.listing.money,
      ),
    );
    expect(
      () => CartPreviewPolicy.resolveCurrent(
        details.product.id,
        unknown,
        const CartOptions(),
      ),
      throwsA(isA<CartRuleViolation>()),
    );
  });

  test('merge retries exact persisted request after restart without duplicate application', () async {
    await repo().saveGuest([line.copyWith(quantity: 2)]);
    user = 'account-a';
    final requests = <String>[];
    final applied = <String>{};
    var count = 4; // Existing server units must survive the merge.
    var loseResponse = true;
    Future<Object?> rpc(String name, Map<String, Object?> params) async {
      expect(name, 'cart_merge_guest');
      final id = params['p_request_id'] as String;
      requests.add(id);
      if (applied.add(id)) count += 2;
      if (loseResponse) throw TimeoutException('response lost');
      return {...empty, 'merged': true};
    }

    expect((await repo(rpc: rpc).load()).notice, isNotNull);
    expect((jsonDecode(disk.value!) as Map)['lines'], hasLength(1));
    loseResponse = false;
    await repo(rpc: rpc).load();
    expect(count, 6);
    expect(requests.toSet(), hasLength(1));
    expect((jsonDecode(disk.value!) as Map)['lines'], isEmpty);
  });

  test(
    'ambiguous merge stays bound to A across switch B and guest editing',
    () async {
      await repo().saveGuest([line]);
      user = 'account-a';
      var calls = 0;
      Future<Object?> rpc(String _, Map<String, Object?> params) async {
        calls++;
        throw TimeoutException('lost');
      }

      await repo(rpc: rpc).load();
      final retained = disk.value;
      user = 'account-b';
      await expectLater(
        repo(rpc: rpc).load(),
        throwsA(isA<CartRuleViolation>()),
      );
      await expectLater(
        repo().saveGuest([]),
        throwsA(isA<CartRuleViolation>()),
      );
      expect(calls, 1);
      expect(disk.value, retained);
    },
  );

  test('atomic merge rejection preserves every guest item and permits quantity repair', () async {
    await repo().saveGuest([line]);
    user = 'account-a';
    final snapshot = await repo(
      rpc: (_, _) async => throw const PostgrestException(
        message: 'Stock changed',
        code: '22023',
      ),
    ).load();
    expect(snapshot.notice, contains('Stock changed'));
    expect(snapshot.lines, hasLength(1));
    expect((jsonDecode(disk.value!) as Map)['merge'], isNull);
    await repo().saveGuest([line]);
  });

  test(
    'normal add retry reuses mutation UUID and account changes cannot reuse it',
    () async {
      user = 'account-a';
      final ids = <Object?>[];
      var lost = true;
      Future<Object?> rpc(String _, Map<String, Object?> params) async {
        ids.add(params['p_request_id']);
        if (lost) throw TimeoutException('response lost');
        return empty;
      }

      await expectLater(
        repo(rpc: rpc).mutate('add', offerId: 'offer', quantity: 1),
        throwsA(isA<TimeoutException>()),
      );
      user = 'account-b';
      await expectLater(
        repo(rpc: rpc).mutate('add', offerId: 'offer', quantity: 1),
        throwsA(isA<CartRuleViolation>()),
      );
      expect(ids, hasLength(1));
      user = 'account-a';
      lost = false;
      await repo(rpc: rpc).mutate('add', offerId: 'offer', quantity: 1);
      expect(ids.toSet(), hasLength(1));
      expect((jsonDecode(disk.value!) as Map)['mutation'], isNull);
    },
  );

  test('server snapshots never persisted as guest and A cannot publish after account switch', () async {
    user = 'account-a';
    final pending = Completer<Object?>();
    final repository = repo(rpc: (_, _) => pending.future);
    final load = repository.load();
    await Future<void>.delayed(Duration.zero);
    user = 'account-b';
    pending.complete(empty);
    await expectLater(load, throwsA(isA<CartRuleViolation>()));
    expect(disk.value, isNull);
  });

  test('controller failed persistence never reports successful add or leaks optimistic state', () async {
    final container = ProviderContainer(
      overrides: [
        cartRepositoryProvider.overrideWithValue(repo()),
        productRepositoryProvider.overrideWithValue(catalog),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(cartControllerProvider.notifier);
    await controller.reload();
    disk.fail = true;
    expect(
      (await controller.add(line.selection.productId, options)).changed,
      isFalse,
    );
    expect(container.read(cartTotalQuantityProvider), 0);
    disk.fail = false;
    expect(
      (await controller.add(line.selection.productId, options)).changed,
      isTrue,
    );
    expect((await repo().load()).lines, hasLength(1));
  });

  test(
    'controller enforces ten units and retains unknown items on restart',
    () async {
      final variant = catalog.details!.variants.firstWhere(
        (v) => v.id == line.selection.variantId,
      );
      catalog.details = ProductDetails(
        offerId: line.selection.offerId,
        listing: line.details.listing,
        variants: [
          ProductVariant(
            id: variant.id,
            productId: variant.productId,
            name: variant.name,
            size: variant.size,
            colorName: variant.colorName,
            money: variant.money,
            availability: variant.availability,
            stockQuantity: 99,
          ),
        ],
      );
      final container = ProviderContainer(
        overrides: [
          cartRepositoryProvider.overrideWithValue(repo()),
          productRepositoryProvider.overrideWithValue(catalog),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(cartControllerProvider.notifier);
      await controller.add(line.selection.productId, options);
      expect(
        (await controller.setQuantity(line.selection, 10)).changed,
        isTrue,
      );
      expect(
        (await controller.setQuantity(line.selection, 11)).changed,
        isFalse,
      );
      expect(container.read(cartTotalQuantityProvider), 10);
      catalog.fail = true;
      await controller.reload();
      expect(container.read(cartTotalQuantityProvider), 10);
      expect(
        container.read(cartControllerProvider).lines.values.single.issue,
        isNotNull,
      );
    },
  );

  test(
    'price warning survives unrelated disk saves until explicit refresh',
    () async {
      await repo().saveGuest([line]);
      final original = catalog.details!;
      final variant = original.variants.firstWhere(
        (v) => v.id == line.selection.variantId,
      );
      catalog.details = ProductDetails(
        offerId: original.offerId,
        listing: original.listing,
        variants: [
          ProductVariant(
            id: variant.id,
            productId: variant.productId,
            name: variant.name,
            size: variant.size,
            colorName: variant.colorName,
            money: const Money(currency: 'INR', unitMinor: 12345),
            stockQuantity: 4,
            availability: ProductCardAvailability.available,
          ),
        ],
      );
      final restored = (await repo().load()).lines.single;
      expect(restored.issue, contains('Price changed'));
      await repo().saveGuest([restored]);
      expect(
        (await repo().load()).lines.single.issue,
        contains('Price changed'),
      );
      final container = ProviderContainer(
        overrides: [
          cartRepositoryProvider.overrideWithValue(repo()),
          productRepositoryProvider.overrideWithValue(catalog),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(cartControllerProvider.notifier);
      await controller.reload();
      expect(
        (await controller.setQuantity(line.selection, 2)).changed,
        isFalse,
      );
      expect(
        container.read(cartControllerProvider).lines.values.single.issue,
        contains('price changed'),
      );
      expect((await controller.refresh(line.selection)).changed, isTrue);
      expect((await repo().load()).lines.single.issue, isNull);
    },
  );

  test('guest repository rejects oversized line or cart without overwriting saved selections', () async {
    await repo().saveGuest([line]);
    final retained = disk.value;
    await expectLater(
      repo().saveGuest([line.copyWith(quantity: 11)]),
      throwsA(isA<CartRuleViolation>()),
    );
    await expectLater(
      repo().saveGuest(List.filled(51, line)),
      throwsA(isA<CartRuleViolation>()),
    );
    expect(disk.value, retained);
  });

  test('server refresh accepts price using identity only and server result never reaches guest disk', () async {
    user = 'account-a';
    final detailJson = jsonDecode(
      File(
        'test/features/products/fixtures/get_product_details_local_contract.json',
      ).readAsStringSync(),
    );
    final row = {
      'offer_id': line.selection.offerId,
      'product_id': line.selection.productId,
      'store_id': line.selection.storeId,
      'variant_id': line.selection.variantId,
      'quantity': 2,
      'unit_price_paise': 219900,
      'observed_price_paise': 210000,
      'currency': 'INR',
      'stock_quantity': 4,
      'availability': 'AVAILABLE',
      'price_changed': true,
      'product_details': detailJson,
    };
    final calls = <Map<String, Object?>>[];
    final repository = repo(
      rpc: (name, params) async {
        calls.add({'name': name, ...params});
        return {
          'lines': [row],
        };
      },
    );
    final container = ProviderContainer(
      overrides: [
        cartRepositoryProvider.overrideWithValue(repository),
        productRepositoryProvider.overrideWithValue(catalog),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(cartControllerProvider.notifier);
    await controller.reload();
    await controller.refresh(line.selection);
    final refresh = calls.lastWhere((call) => call['name'] == 'cart_mutate');
    expect(refresh['p_operation'], 'refresh');
    expect(refresh['p_quantity'], isNull);
    expect(refresh['p_offer_id'], line.selection.offerId);
    expect(refresh['p_variant_id'], line.selection.variantId);
    expect((jsonDecode(disk.value!) as Map)['lines'], isEmpty);
  });

  test('server validate on success returns checkout intent for valid store cart', () async {
    user = 'account-a';
    final detailJson = jsonDecode(
      File(
        'test/features/products/fixtures/get_product_details_local_contract.json',
      ).readAsStringSync(),
    );
    final row = {
      'offer_id': line.selection.offerId,
      'product_id': line.selection.productId,
      'store_id': line.selection.storeId,
      'variant_id': line.selection.variantId,
      'quantity': 2,
      'unit_price_paise': 219900,
      'observed_price_paise': 219900,
      'currency': 'INR',
      'stock_quantity': 4,
      'availability': 'AVAILABLE',
      'price_changed': false,
      'product_details': detailJson,
    };
    final calls = <Map<String, Object?>>[];
    final repository = repo(
      rpc: (name, params) async {
        calls.add({'name': name, ...params});
        return {
          'lines': [row],
          'validation_passed': true,
        };
      },
    );
    final container = ProviderContainer(
      overrides: [
        cartRepositoryProvider.overrideWithValue(repository),
        productRepositoryProvider.overrideWithValue(catalog),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(cartControllerProvider.notifier);
    await controller.reload();
    final result = await controller.previewCheckout(line.selection.storeId);
    expect(result.checkout, isNotNull);
    expect(result.checkout!.storeId, line.selection.storeId);
    expect(result.checkout!.lines.single.quantity, 2);
    final validateCall = calls.lastWhere((call) => call['name'] == 'cart_validate');
    expect(validateCall['p_store_id'], line.selection.storeId);
  });
}
