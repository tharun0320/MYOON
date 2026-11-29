import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/commerce/commerce_models.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/features/home/data/fixtures/home_preview_fixtures.dart';
import 'package:wearnow_customer/features/home/data/models/home_data.dart';
import 'package:wearnow_customer/features/home/data/repositories/home_repository.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';
import 'package:wearnow_customer/features/products/domain/models/product_details.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_selection_controller.dart';

class SharedTestCatalog implements HomeRepository {
  HomeData data = HomePreviewFixtures.initialHomeData;
  @override
  Future<HomeData> getHomeData({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async => data;
}

void main() {
  test(
    'details enrich shared IDs while preserving store and exact existing money',
    () async {
      final home = SharedTestCatalog();
      final repository = PreviewProductRepository(home);
      for (final product in home.data.featuredProducts) {
        final detail = (await repository.getById(product.id))!;
        expect(detail.product, same(product));
        expect(
          detail.listing.money!.unitMinor,
          ProductCardData.fromCatalog(product).money!.unitMinor,
        );
        expect(detail.store!.id, product.store.id);
        expect(detail.images, [product.imageUrl]);
        expect(detail.variants.every((v) => v.productId == product.id), isTrue);
        expect(detail.description, startsWith('Sample description:'));
        expect(detail.fabricCare, startsWith('Sample'));
        expect(detail.isDemoData, isTrue);
        expect(detail.listing.availability, ProductCardAvailability.unknown);
      }
      expect(await repository.getById(''), isNull);
      expect(await repository.getById('missing-product'), isNull);
    },
  );

  test(
    'shared catalog changes reach details without a second product list',
    () async {
      final home = SharedTestCatalog();
      final product = home.data.featuredProducts.first.copyWith(price: 1234.56);
      home.data = HomeData(
        banners: home.data.banners,
        categories: home.data.categories,
        nearbyStores: home.data.nearbyStores,
        featuredProducts: [product],
      );
      final detail = (await PreviewProductRepository(home)
          .getById(product.id))!;
      expect(detail.product, same(product));
      expect(detail.listing.money!.formatted, '₹1,234.56');
      expect(detail.listing.money!.unitMinor, 123456);
    },
  );

  test('variant selections require supplied options and never grant cart success', () {
    final product = HomePreviewFixtures.products.first;
    // Test-only typed adapter input; these attributes are never assigned to the
    // actual app catalog. Names mirror the inspected WN_UI option vocabulary.
    final detail = ProductDetails(
      listing: ProductCardData.fromCatalog(product),
      variants: [
        ProductVariant(
          id: 's-black',
          productId: product.id,
          name: 'S / Charcoal Black',
          size: 'S',
          colorName: 'Charcoal Black',
          colorArgb: 0xFF1E293B,
        ),
        ProductVariant(
          id: 'm-oat',
          productId: product.id,
          name: 'M / Warm Oat',
          size: 'M',
          colorName: 'Warm Oat',
          colorArgb: 0xFFE2D4C9,
          availability: ProductCardAvailability.outOfStock,
        ),
        const ProductVariant(
          id: 'foreign',
          productId: 'another-product',
          name: 'Not this product',
        ),
      ],
    );
    expect(detail.variants.length, 2);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final subscription = container.listen(
      productSelectionProvider(product.id),
      (_, next) {},
    );
    addTearDown(subscription.close);
    final controller = container.read(
      productSelectionProvider(product.id).notifier,
    );
    expect(
      controller.attempt(detail, ProductAction.addToCart),
      ProductActionFeedback.selectionRequired,
    );
    controller.selectSize(detail, 'M');
    expect(container.read(productSelectionProvider(product.id)).size, isNull);
    controller.selectSize(detail, 'S');
    controller.selectColor(detail, 'Charcoal Black');
    expect(controller.selectedVariant(detail)!.id, 's-black');
    expect(
      controller.attempt(detail, ProductAction.addToCart),
      ProductActionFeedback.stockUnknown,
    );
    expect(
      controller.attempt(detail, ProductAction.buyNow),
      ProductActionFeedback.stockUnknown,
    );
  });

  test(
    'valid availability still cannot bypass the unavailable commerce boundary',
    () {
      final product = HomePreviewFixtures.products.first;
      final details = ProductDetails(
        listing: ProductCardData.fromMoney(
          product,
          money: const Money(currency: 'INR', unitMinor: 12345),
          availability: ProductCardAvailability.available,
        ),
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final sub = container.listen(
        productSelectionProvider(product.id),
        (_, next) {},
      );
      addTearDown(sub.close);
      final controller = container.read(
        productSelectionProvider(product.id).notifier,
      );
      expect(
        controller.attempt(details, ProductAction.addToCart),
        ProductActionFeedback.cartUnavailable,
      );
      expect(
        controller.attempt(details, ProductAction.buyNow),
        ProductActionFeedback.checkoutUnavailable,
      );
    },
  );
}
