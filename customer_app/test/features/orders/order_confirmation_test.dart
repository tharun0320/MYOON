import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wearnow_customer/app/navigation/navigation_access.dart';
import 'package:wearnow_customer/core/commerce/commerce_models.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_models.dart';
import 'package:wearnow_customer/features/checkout/presentation/providers/checkout_draft_provider.dart';
import 'package:wearnow_customer/features/checkout/presentation/screens/checkout_screen.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/orders/data/fixtures/order_confirmation_preview_fixture.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_confirmation.dart';
import 'package:wearnow_customer/features/orders/presentation/providers/order_confirmation_provider.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/order_confirmation_screen.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';

class _Record implements ConfirmedOrderRecord {
  _Record(this.base, this.quote);
  final OrderConfirmationViewModel base;
  @override
  final CheckoutQuote? quote;
  @override
  String get reference => 'supplied-record-reference';
  @override
  String get storeId => base.storeId;
  @override
  String get storeName => base.storeName;
  @override
  List<ConfirmationItem> get items => base.items;
  @override
  FulfillmentMethod get fulfillment => base.fulfillment;
  @override
  String? get pickupAddress => base.pickupAddress;
  @override
  DeliveryAddress? get deliveryAddress => base.deliveryAddress;
  @override
  CheckoutPaymentMethod? get paymentMethod => base.paymentMethod;
  @override
  DateTime? get placedAt => DateTime(2026, 10, 26);
  @override
  String? get orderStatus => 'Supplied status';
  @override
  String? get paymentStatus => null;
  @override
  String? get fulfillmentStatus => null;
}

void main() {
  late OrderConfirmationViewModel delivery, pickup;
  setUpAll(() async {
    const catalog = PreviewProductRepository(PreviewHomeRepository());
    delivery = await loadOrderConfirmationPreview(catalog, 'delivery');
    pickup = await loadOrderConfirmationPreview(catalog, 'pickup');
  });

  Future<void> mount(
    WidgetTester tester,
    OrderConfirmationViewModel data, {
    double scale = 1,
    bool reducedMotion = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.development,
        home: MediaQuery(
          data: MediaQueryData(
            size: tester.view.physicalSize / tester.view.devicePixelRatio,
            textScaler: TextScaler.linear(scale),
            disableAnimations: reducedMotion,
          ),
          child: OrderConfirmationScreen(data: data),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> reveal(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(
      target,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  test(
    'sample projection uses stable shared product, variant, store and Money',
    () {
      expect(delivery.isPreview, isTrue);
      expect(delivery.storeId, 'store-nungam-02');
      expect(delivery.storeName, 'Moksha Designer Studio');
      expect(delivery.items.single.productId, 'prod-chennai-01');
      expect(delivery.items.single.variantId, 'prod-chennai-01-red-m');
      expect(delivery.items.single.size, 'M');
      expect(delivery.items.single.color, 'Red');
      expect(delivery.items.single.quantity, 2);
      expect(delivery.items.single.unitPrice!.unitMinor, 349900);
      expect(delivery.amounts.subtotal!.unitMinor, 699800);
      expect(delivery.reference, isNull);
      expect(delivery.placedAt, isNull);
      expect(delivery.orderStatus, isNull);
      expect(delivery.paymentStatus, isNull);
      expect(delivery.fulfillmentStatus, isNull);
      expect(delivery.amounts.total, isNull);
    },
  );

  test(
    'only matching complete authoritative amounts produce a final total',
    () {
      CheckoutQuote quote({
        String? store,
        bool sample = false,
        Money? tax = const Money(currency: 'INR', unitMinor: 300),
      }) => CheckoutQuote(
        storeId: store ?? delivery.storeId,
        fulfillment: delivery.fulfillment,
        subtotal: delivery.amounts.subtotal!,
        fulfillmentFee: const Money(currency: 'INR', unitMinor: 1200),
        tax: tax,
        otherCharges: const Money(currency: 'INR', unitMinor: 0),
        discount: const Money(currency: 'INR', unitMinor: 500),
        isSample: sample,
      );
      final record = OrderConfirmationViewModel.fromRecord(
        _Record(delivery, quote()),
      );
      expect(record.amounts.total!.unitMinor, 700800);
      expect(record.amounts.total!.formatted, '₹7,008');
      expect(record.reference, 'supplied-record-reference');
      expect(record.placedAt, DateTime(2026, 10, 26));
      for (final invalid in [
        quote(store: 'different-store'),
        quote(tax: null),
        quote(sample: true),
        quote(tax: const Money(currency: 'USD', unitMinor: 300)),
      ]) {
        expect(
          OrderConfirmationViewModel.fromRecord(_Record(delivery, invalid))
              .amounts
              .total,
          isNull,
        );
      }
      final sample = OrderConfirmationViewModel.preview(
        storeId: delivery.storeId,
        storeName: delivery.storeName,
        items: delivery.items,
        fulfillment: delivery.fulfillment,
        quote: quote(sample: true),
      );
      expect(sample.amounts.quote!.fulfillmentFee!.unitMinor, 1200);
      expect(sample.amounts.total, isNull);
    },
  );

  test('cross-store and duplicate product variants are rejected', () {
    for (final items in [
      [delivery.items.single, delivery.items.single],
      [
        const ConfirmationItem(
          storeId: 'other-store',
          productId: 'p',
          variantId: 'v',
          name: 'Test',
          quantity: 1,
        ),
      ],
    ]) {
      expect(
        () => OrderConfirmationViewModel.preview(
          storeId: delivery.storeId,
          storeName: delivery.storeName,
          items: items,
          fulfillment: delivery.fulfillment,
        ),
        throwsArgumentError,
      );
    }
  });

  test('all confirmation preview links are denied in release/profile', () {
    for (final path in [
      '/order-confirmation',
      '/order-confirmation/preview/delivery',
      '/order-confirmation/preview/pickup',
    ]) {
      expect(navigationPreviewRedirect(path, isDebugBuild: false), '/login');
      expect(navigationPreviewRedirect(path, isDebugBuild: true), isNull);
    }
  });

  testWidgets(
    'delivery preview labels every sample and displays variants/pricing',
    (tester) async {
      await mount(tester, delivery);
      expect(find.text('DEVELOPMENT PREVIEW'), findsOneWidget);
      expect(find.text('Order confirmation preview'), findsOneWidget);
      expect(find.textContaining('No order has been placed'), findsOneWidget);
      expect(find.text('Moksha Designer Studio'), findsOneWidget);
      expect(find.textContaining('sample address'), findsOneWidget);
      await reveal(tester, find.text('Pure Raw Silk Kanjivaram Kurta'));
      expect(find.text('Color: Red · Size: M'), findsOneWidget);
      expect(find.text('Qty 2 · ₹3,499 each'), findsOneWidget);
      await reveal(tester, find.text('Order Summary'));
      expect(find.text('Pending quote'), findsOneWidget);
      expect(find.textContaining('Order reference:'), findsNothing);
      expect(find.textContaining('Arriving'), findsNothing);
      expect(find.textContaining('Payment approved'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pickup uses supplied boutique address without delivery promises',
    (tester) async {
      await mount(tester, pickup);
      expect(find.text('STORE PICKUP'), findsOneWidget);
      expect(find.text(pickup.pickupAddress!), findsOneWidget);
      expect(find.textContaining('Sample recipient'), findsNothing);
      await reveal(tester, find.text('Order Summary'));
      expect(find.text('Pickup fee'), findsOneWidget);
      expect(find.text('Pending quote'), findsOneWidget);
      expect(find.textContaining('Ready in'), findsNothing);
    },
  );

  testWidgets('missing address, price, reference and payment remain truthful', (
    tester,
  ) async {
    final data = OrderConfirmationViewModel.preview(
      storeId: delivery.storeId,
      storeName: delivery.storeName,
      fulfillment: FulfillmentMethod.homeDelivery,
      items: [
        ConfirmationItem(
          storeId: delivery.storeId,
          productId: 'missing-price',
          variantId: 'v',
          name: 'Test item',
          quantity: 1,
        ),
      ],
    );
    await mount(tester, data);
    expect(find.text('Delivery address not supplied'), findsOneWidget);
    await reveal(tester, find.text('Order Summary'));
    expect(
      find.text('Sample selection: Payment method not supplied'),
      findsOneWidget,
    );
    expect(find.text('Unavailable'), findsOneWidget);
    expect(find.text('Pending quote'), findsOneWidget);
    expect(find.textContaining('Order reference:'), findsNothing);
  });

  testWidgets(
    'preview navigation preserves checkout draft and all saved carts',
    (tester) async {
      final container = ProviderContainer(
        overrides: [
          orderConfirmationPreviewProvider('delivery')
              .overrideWith((ref) => delivery),
        ],
      );
      addTearDown(container.dispose);
      await tester.runAsync(() async {
        final cart = container.read(cartControllerProvider.notifier);
        await cart.add(
          'prod-chennai-01',
          const CartOptions(size: 'M', color: 'Red'),
        );
        await cart.add('prod-chennai-02', const CartOptions(size: 'M'));
        cart.selectStore(delivery.storeId);
      });
      final router = GoRouter(
        initialLocation: '/checkout/${delivery.storeId}',
        routes: [
          GoRoute(
            path: '/checkout/:id',
            builder: (_, state) =>
                CheckoutScreen(storeId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: '/order-confirmation/preview/delivery',
            builder: (_, _) =>
                const OrderConfirmationPreviewScreen(scenario: 'delivery'),
          ),
          GoRoute(
            path: '/home',
            builder: (_, _) =>
                const Scaffold(body: Text('Existing Home destination')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      container
          .read(checkoutDraftProvider(delivery.storeId).notifier)
          .updateAddress(const DeliveryAddress(name: 'Retained draft'));
      final before = container.read(cartControllerProvider);
      final draft = container.read(checkoutDraftProvider(delivery.storeId));
      router.push('/order-confirmation/preview/delivery');
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const Key('confirmation-view-orders')));
      await tester.tap(find.byKey(const Key('confirmation-view-orders')));
      await tester.pumpAndSettle();
      expect(find.textContaining('My Orders is not available'), findsOneWidget);
      ScaffoldMessenger.of(tester.element(find.byType(OrderConfirmationScreen)))
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
      expect(container.read(cartControllerProvider), same(before));
      expect(
        container.read(checkoutDraftProvider(delivery.storeId)),
        same(draft),
      );
      router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(CheckoutScreen), findsOneWidget);
      expect(
        container.read(checkoutDraftProvider(delivery.storeId)).address.name,
        'Retained draft',
      );
      router.push('/order-confirmation/preview/delivery');
      await tester.pumpAndSettle();
      await reveal(
        tester,
        find.byKey(const Key('confirmation-continue-shopping')),
      );
      await tester.tap(find.byKey(const Key('confirmation-continue-shopping')));
      await tester.pumpAndSettle();
      expect(find.text('Existing Home destination'), findsOneWidget);
      expect(container.read(cartControllerProvider), same(before));
      expect(container.read(cartControllerProvider).stores.length, 2);
    },
  );

  testWidgets(
    'reduced motion displays the illustration without an entrance transition',
    (tester) async {
      await mount(tester, delivery, reducedMotion: true);
      final animation = tester.widget<TweenAnimationBuilder<double>>(
        find.byKey(const Key('confirmation-entrance')),
      );
      expect(animation.duration, Duration.zero);
      await mount(tester, delivery);
      expect(
        tester
            .widget<TweenAnimationBuilder<double>>(
              find.byKey(const Key('confirmation-entrance')),
            )
            .duration,
        const Duration(milliseconds: 500),
      );
    },
  );

  for (final size in [
    const Size(320, 580),
    const Size(412, 915),
    const Size(800, 600),
  ]) {
    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets('confirmation fits $size at $scale text', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await mount(tester, delivery, scale: scale);
        await reveal(
          tester,
          find.byKey(const Key('confirmation-continue-shopping')),
        );
        expect(tester.takeException(), isNull);
        expect(
          tester
              .getSize(find.byKey(const Key('confirmation-continue-shopping')))
              .height,
          greaterThanOrEqualTo(48),
        );
      });
    }
  }
}
