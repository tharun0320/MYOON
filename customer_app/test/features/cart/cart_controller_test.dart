import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/app/navigation/navigation_access.dart';
import 'package:wearnow_customer/core/commerce/commerce_models.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';
import 'package:wearnow_customer/features/products/domain/models/product_details.dart';
import 'package:wearnow_customer/features/products/domain/repositories/product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';

class MutableCartCatalog implements ProductRepository {
  final base = const PreviewProductRepository(PreviewHomeRepository());
  final records = <String, ProductDetails?>{};
  bool fail = false;
  @override
  Future<ProductDetails?> getById(String id) async {
    if (fail) throw StateError('test catalog unavailable');
    return records.containsKey(id) ? records[id] : base.getById(id);
  }
}

ProductDetails altered(
  ProductDetails original, {
  int? limit,
  int? minor,
  ProductCardAvailability? availability,
  bool demo = true,
  bool unknownLimit = false,
  String currency = 'INR',
}) => ProductDetails(
  listing: original.listing,
  store: original.store,
  isDemoData: demo,
  colors: original.colors,
  sizes: original.sizes,
  variants: [
    for (final variant in original.variants)
      ProductVariant(
        id: variant.id,
        productId: variant.productId,
        name: variant.name,
        colorName: variant.colorName,
        size: variant.size,
        images: variant.images,
        stockQuantity: unknownLimit ? null : limit ?? variant.stockQuantity,
        availability: availability ?? variant.availability,
        money: Money(
          currency: currency,
          unitMinor: minor ?? variant.money!.unitMinor,
        ),
      ),
  ],
);

void main() {
  const kurta = 'prod-chennai-01';
  const jacket = 'prod-chennai-02';
  const red = CartOptions(color: 'Red', size: 'M');
  const blue = CartOptions(color: 'Aqua Blue', size: 'M');
  late ProviderContainer c;
  late CartController controller;
  late MutableCartCatalog repository;
  setUp(() {
    repository = MutableCartCatalog();
    c = ProviderContainer(
      overrides: [productRepositoryProvider.overrideWithValue(repository)],
    );
    controller = c.read(cartControllerProvider.notifier);
  });
  tearDown(() => c.dispose());

  test('empty session starts with zero actual lines and no checkout state', () {
    expect(c.read(cartControllerProvider).stores, isEmpty);
    expect(c.read(cartTotalQuantityProvider), 0);
    expect(c.read(cartControllerProvider).activeStore, isNull);
    expect(navigationPreviewRedirect('/cart', isDebugBuild: false), '/login');
    expect(navigationPreviewRedirect('/cart', isDebugBuild: true), isNull);
  });
  test('valid demo addition preserves exact product, variant, size, color, image and price', () async {
    final details = (await repository.base.getById(kurta))!;
    repository.records[kurta] = details;
    expect((await controller.add(kurta, red)).changed, isTrue);
    final line = c.read(cartControllerProvider).lines.values.single;
    expect(line.details.product, same(details.product));
    expect(
      line.variant,
      same(details.findVariant(size: 'M', colorName: 'Red')),
    );
    expect(line.selection.productId, kurta);
    expect(line.selection.storeId, 'store-nungam-02');
    expect(line.selection.variantId, '$kurta-red-m');
    expect(line.image, details.imagesForColor('Red').single);
    expect(line.unitPrice.unitMinor, 349900);
    expect(line.totalMinor, 349900);
    expect(c.read(cartTotalQuantityProvider), 1);
    expect(
      () => c.read(cartControllerProvider).lines.clear(),
      throwsUnsupportedError,
    );
  });
  test('required size and color are validated by the cart boundary', () async {
    for (final options in [
      const CartOptions(),
      const CartOptions(size: 'M'),
      const CartOptions(color: 'Red'),
    ]) {
      expect((await controller.add(kurta, options)).changed, isFalse);
    }
    expect(c.read(cartTotalQuantityProvider), 0);
  });
  test('different sizes and colors remain separate lines; effective variant price wins', () async {
    await controller.add(kurta, red);
    await controller.add(kurta, const CartOptions(color: 'Red', size: 'S'));
    await controller.add(kurta, blue);
    final cart = c.read(cartControllerProvider).stores.single;
    expect(cart.lines.length, 3);
    expect(
      cart.lines.map((line) => line.selection.variantId).toSet().length,
      3,
    );
    expect(cart.lines.last.unitPrice.unitMinor, 359900);
    expect(cart.summary.subtotal!.unitMinor, 1059700);
  });
  test(
    'rapid same-variant adds serialize and obey finite sample limits',
    () async {
      final results = await Future.wait(
        List.generate(5, (_) => controller.add(kurta, red)),
      );
      expect(results.where((result) => result.changed).length, 3);
      expect(c.read(cartControllerProvider).lines.length, 1);
      expect(c.read(cartTotalQuantityProvider), 3);
      expect(c.read(cartControllerProvider).isLoading, isFalse);
    },
  );
  test('increase/decrease and explicit remove never produce zero or negative quantities', () async {
    await controller.add(kurta, red);
    final selection = c.read(cartControllerProvider).lines.keys.single;
    await controller.setQuantity(selection, 2);
    expect(c.read(cartTotalQuantityProvider), 2);
    await controller.setQuantity(selection, 1);
    expect(c.read(cartTotalQuantityProvider), 1);
    for (final quantity in [0, -1, 4]) {
      expect(
        (await controller.setQuantity(selection, quantity)).changed,
        isFalse,
      );
      expect(c.read(cartTotalQuantityProvider), 1);
    }
    await controller.remove(selection);
    expect(c.read(cartControllerProvider).lines, isEmpty);
    expect((await controller.setQuantity(selection, 2)).changed, isFalse);
  });
  test('separate saved store carts switch without loss; checkout has one store only', () async {
    await controller.add(kurta, blue);
    await controller.add(jacket, const CartOptions(size: 'M'));
    final state = c.read(cartControllerProvider);
    expect(state.stores.length, 2);
    expect(c.read(cartTotalQuantityProvider), 2);
    controller.selectStore('store-nungam-02');
    expect(
      c
          .read(cartControllerProvider)
          .activeStore!
          .lines
          .single
          .selection
          .productId,
      kurta,
    );
    final result = await controller.previewCheckout('store-nungam-02');
    expect(result.checkout!.storeId, 'store-nungam-02');
    expect(result.checkout!.lines.single.selection.productId, kurta);
    expect(result.checkout!.previewSubtotal.unitMinor, 359900);
    expect(result.message, contains('No order or payment'));
    expect(c.read(cartControllerProvider).lines.length, 2);
    controller.selectStore('store-alwarpet-03');
    expect(
      c.read(cartControllerProvider).activeStore!.summary.subtotal!.unitMinor,
      289900,
    );
    final second = await controller.previewCheckout('store-alwarpet-03');
    expect(second.checkout!.lines.single.selection.productId, jacket);
    expect(second.checkout!.storeId, 'store-alwarpet-03');
    expect(
      () => StoreCart(storeId: 'wrong', lines: state.lines.values),
      throwsArgumentError,
    );
  });
  test('clearing one store preserves the other and chooses a valid remaining store', () async {
    await controller.add(kurta, red);
    await controller.add(jacket, const CartOptions(size: 'M'));
    await controller.clearStore('store-alwarpet-03');
    expect(
      c.read(cartControllerProvider).activeStore!.storeId,
      'store-nungam-02',
    );
    expect(c.read(cartTotalQuantityProvider), 1);
    await controller.clearStore('store-nungam-02');
    expect(c.read(cartControllerProvider).activeStore, isNull);
    expect(
      (await controller.previewCheckout('store-nungam-02')).checkout,
      isNull,
    );
  });
  test('unknown and explicitly sold-out variants cannot be added', () async {
    for (final entry in [
      (kurta, const CartOptions(color: 'Red', size: 'L')),
      ('prod-chennai-03', const CartOptions(color: 'Ivory')),
      ('prod-chennai-06', const CartOptions(size: 'M')),
      ('prod-chennai-04', const CartOptions()),
    ]) {
      expect((await controller.add(entry.$1, entry.$2)).changed, isFalse);
    }
    expect(c.read(cartControllerProvider).lines, isEmpty);
  });
  test('non-demo availability and missing finite limits cannot bypass preview policy', () async {
    final details = (await repository.base.getById(kurta))!;
    for (final replacement in [
      altered(details, demo: false),
      altered(details, unknownLimit: true),
      altered(details, limit: 0),
    ]) {
      repository.records[kurta] = replacement;
      expect((await controller.add(kurta, red)).changed, isFalse);
    }
    expect(c.read(cartTotalQuantityProvider), 0);
  });
  test(
    'fractional rupees use exact integer arithmetic with no invented fees',
    () async {
      repository.records[kurta] = altered(
        (await repository.base.getById(kurta))!,
        minor: 12345,
      );
      await controller.add(kurta, blue);
      final selection = c.read(cartControllerProvider).lines.keys.single;
      await controller.setQuantity(selection, 3);
      final summary = c.read(cartControllerProvider).stores.single.summary;
      expect(summary.subtotal!.unitMinor, 37035);
      expect(summary.subtotal!.formatted, '₹370.35');
      expect(
        (await controller.previewCheckout(selection.storeId))
            .checkout!
            .previewSubtotal
            .unitMinor,
        37035,
      );
    },
  );
  test(
    'invalid or non-INR prices and money overflow do not publish corrupt state',
    () async {
      final details = (await repository.base.getById(kurta))!;
      for (final replacement in [
        altered(details, minor: -1),
        altered(details, minor: 9007199254740991),
        altered(details, currency: 'USD'),
      ]) {
        repository.records[kurta] = replacement;
        expect((await controller.add(kurta, red)).changed, isFalse);
      }
      expect(c.read(cartTotalQuantityProvider), 0);
    },
  );
  test('price changes require review and explicit refresh before a new checkout intent', () async {
    final details = (await repository.base.getById(kurta))!;
    await controller.add(kurta, red);
    repository.records[kurta] = altered(details, minor: 12345);
    final selection = c.read(cartControllerProvider).lines.keys.single;
    expect(
      (await controller.previewCheckout(selection.storeId)).checkout,
      isNull,
    );
    expect(c.read(cartControllerProvider).isStale, isTrue);
    expect(
      c.read(cartControllerProvider).stores.single.summary.subtotal,
      isNull,
    );
    expect(c.read(cartTotalQuantityProvider), 1);
    await controller.refresh(selection);
    expect(c.read(cartControllerProvider).isStale, isFalse);
    expect(
      (await controller.previewCheckout(selection.storeId))
          .checkout!
          .previewSubtotal
          .unitMinor,
      12345,
    );
  });
  test('deleted, sold-out or failed lookups keep removable lines and prevent checkout', () async {
    final details = (await repository.base.getById(kurta))!;
    await controller.add(kurta, red);
    repository.records[kurta] = null;
    expect(
      (await controller.previewCheckout('store-nungam-02')).checkout,
      isNull,
    );
    expect(c.read(cartControllerProvider).lines.length, 1);
    repository.records[kurta] = altered(
      details,
      availability: ProductCardAvailability.outOfStock,
      limit: 0,
    );
    expect(
      (await controller.previewCheckout('store-nungam-02')).checkout,
      isNull,
    );
    repository.fail = true;
    expect(
      (await controller.previewCheckout('store-nungam-02')).checkout,
      isNull,
    );
    await controller.remove(c.read(cartControllerProvider).lines.keys.single);
    expect(c.read(cartTotalQuantityProvider), 0);
  });
  test(
    'reduced stock limits do not become unlimited or clear another store',
    () async {
      final details = (await repository.base.getById(kurta))!;
      await controller.add(kurta, red);
      final selection = c.read(cartControllerProvider).lines.keys.single;
      await controller.setQuantity(selection, 3);
      await controller.add(jacket, const CartOptions(size: 'M'));
      repository.records[kurta] = altered(details, limit: 1);
      expect(
        (await controller.previewCheckout(selection.storeId)).checkout,
        isNull,
      );
      expect(c.read(cartTotalQuantityProvider), 4);
      await controller.setQuantity(selection, 1);
      expect(c.read(cartTotalQuantityProvider), 2);
      expect(c.read(cartControllerProvider).lines[selection]!.issue, isNull);
    },
  );
  test(
    'a new app session has no fake disk or account-synchronized cart',
    () async {
      await controller.add(kurta, red);
      final second = ProviderContainer();
      addTearDown(second.dispose);
      expect(second.read(cartTotalQuantityProvider), 0);
      expect(c.read(cartTotalQuantityProvider), 1);
    },
  );
}
