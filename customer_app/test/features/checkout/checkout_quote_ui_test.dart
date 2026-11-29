import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/cart/presentation/screens/cart_screen.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_quote_models.dart';
import 'package:wearnow_customer/features/checkout/presentation/providers/checkout_quote_provider.dart';
import 'package:wearnow_customer/features/checkout/presentation/screens/checkout_screen.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';

const _storeId = 'store-alwarpet-03';

class _SessionCart extends CartController {
  @override
  CartState build() => CartState();
}

class _FakeQuoteController extends CheckoutQuoteController {
  _FakeQuoteController(super.storeId, this._initialQuote);
  final ServerCheckoutQuote? _initialQuote;
  int refreshCallCount = 0;

  @override
  Future<ServerCheckoutQuote?> build() async => _initialQuote;

  @override
  Future<void> refreshQuote() async {
    refreshCallCount++;
    state = AsyncData(_initialQuote);
  }
}

void main() {
  late ProviderContainer container;

  final productOverride = productRepositoryProvider.overrideWithValue(
    const PreviewProductRepository(PreviewHomeRepository()),
  );

  ProviderContainer newContainer([List<Override> extra = const []]) {
    final created = ProviderContainer(
      overrides: [
        productOverride,
        cartControllerProvider.overrideWith(_SessionCart.new),
        checkoutQuoteBackendEnabledProvider.overrideWithValue(true),
        ...extra,
      ],
    );
    addTearDown(created.dispose);
    return created;
  }

  setUp(() => container = newContainer());

  Future<void> addCartItem(ProviderContainer target) async {
    final cart = target.read(cartControllerProvider.notifier);
    await cart.add(
      'prod-chennai-01',
      const CartOptions(color: 'Red', size: 'M'),
    );
    await cart.add('prod-chennai-02', const CartOptions(size: 'M'));
    cart.selectStore(_storeId);
  }

  Future<GoRouter> mount(
    WidgetTester tester, {
    ProviderContainer? target,
  }) async {
    final router = GoRouter(
      initialLocation: '/checkout/$_storeId',
      routes: [
        GoRoute(path: '/cart', builder: (_, _) => const CartScreen()),
        GoRoute(
          path: '/checkout/:storeId',
          builder: (_, state) =>
              CheckoutScreen(storeId: state.pathParameters['storeId']!),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: target ?? container,
        child: MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> reveal(WidgetTester tester, Finder target) async {
    final list = find.byKey(const Key('checkout-scroll'));
    for (final dy in [240.0, -240.0]) {
      for (var i = 0; i < 30 && target.evaluate().isEmpty; i++) {
        await tester.drag(list, Offset(0, dy));
        await tester.pump();
      }
    }
    if (target.evaluate().isNotEmpty) {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
    }
  }

  testWidgets(
    'renders READY server quote with live fee and total; Place Order disabled',
    (tester) async {
      final readyQuote = ServerCheckoutQuote(
        status: CheckoutQuoteStatus.ready,
        storeId: _storeId,
        quoteId: '10000000-0000-0000-0000-000000000001',
        requestId: '50000000-0000-0000-0000-000000000001',
        addressId: '30000000-0000-0000-0000-000000000001',
        lifecycle: 'CURRENT',
        createdAt: DateTime.now().toUtc().subtract(const Duration(seconds: 1)),
        serverTime: DateTime.now().toUtc(),
        expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 15)),
        pricing: const ServerQuotePricing(
          subtotalPaise: 289900,
          fulfillmentFeePaise: 10000,
          gstBreakdown: GstBreakdown(
            taxIncludedInSubtotalPaise: 13805,
            addedGoodsTaxPaise: 0,
            cgstPaise: 6903,
            sgstPaise: 6902,
            igstPaise: 0,
            deliveryTaxPaise: 0,
            deliveryCgstPaise: 0,
            deliverySgstPaise: 0,
            deliveryIgstPaise: 0,
            totalTaxInformationalPaise: 13805,
          ),
          otherChargesPaise: 0,
          discountPaise: 0,
          totalPayablePaise: 299900,
          taxModel: 'inclusive',
        ),
      );

      final target = newContainer([
        checkoutQuoteControllerProvider(_storeId)
            .overrideWith(() => _FakeQuoteController(_storeId, readyQuote)),
      ]);

      await tester.runAsync(() => addCartItem(target));
      await mount(tester, target: target);

      // Verify subtotal, delivery fee and total
      await reveal(tester, find.byKey(const Key('checkout-fee')));
      expect(find.byKey(const Key('checkout-fee')), findsOneWidget);
      expect(find.text('₹100'), findsOneWidget); // ₹100 delivery fee
      expect(find.text('₹2,999'), findsOneWidget); // Total payable

      // Verify Place Order button is disabled
      final button = tester.widget<FilledButton>(
        find.byKey(const Key('checkout-review-action')),
      );
      expect(button.onPressed, isNull);
    },
  );

  testWidgets(
    'renders DELIVERY_UNAVAILABLE banner when store does not deliver to PIN',
    (tester) async {
      const unavailableQuote = ServerCheckoutQuote(
        status: CheckoutQuoteStatus.deliveryUnavailable,
        storeId: _storeId,
        reason: 'This boutique does not deliver to PIN code 600019.',
      );

      final target = newContainer([
        checkoutQuoteControllerProvider(
          _storeId,
        ).overrideWith(() => _FakeQuoteController(_storeId, unavailableQuote)),
      ]);

      await tester.runAsync(() => addCartItem(target));
      await mount(tester, target: target);

      await reveal(
        tester,
        find.byKey(const Key('checkout-quote-delivery-unavailable')),
      );
      expect(
        find.byKey(const Key('checkout-quote-delivery-unavailable')),
        findsOneWidget,
      );
      expect(find.text('Delivery Unavailable'), findsOneWidget);
      expect(
        find.text('This boutique does not deliver to the selected PIN code.'),
        findsOneWidget,
      );
      expect(
        find.text('This boutique does not deliver to PIN code 600019.'),
        findsNothing,
      );
    },
  );

  testWidgets('renders MINIMUM_ORDER_NOT_MET banner', (tester) async {
    const minOrderQuote = ServerCheckoutQuote(
      status: CheckoutQuoteStatus.minimumOrderNotMet,
      storeId: _storeId,
      reason: 'Minimum order requirement of ₹500 is not met. Shortfall: ₹250.',
    );

    final target = newContainer([
      checkoutQuoteControllerProvider(_storeId)
          .overrideWith(() => _FakeQuoteController(_storeId, minOrderQuote)),
    ]);

    await tester.runAsync(() => addCartItem(target));
    await mount(tester, target: target);

    await reveal(tester, find.byKey(const Key('checkout-quote-minimum-order')));
    expect(
      find.byKey(const Key('checkout-quote-minimum-order')),
      findsOneWidget,
    );
    expect(find.text('Minimum Order Required'), findsOneWidget);
  });

  testWidgets('renders STOCK_CHANGED banner with Review Cart button', (
    tester,
  ) async {
    const stockQuote = ServerCheckoutQuote(
      status: CheckoutQuoteStatus.stockChanged,
      storeId: _storeId,
      reason: 'One or more items in your cart have stock updates.',
    );

    final target = newContainer([
      checkoutQuoteControllerProvider(_storeId)
          .overrideWith(() => _FakeQuoteController(_storeId, stockQuote)),
    ]);

    await tester.runAsync(() => addCartItem(target));
    final router = await mount(tester, target: target);

    await reveal(tester, find.byKey(const Key('checkout-quote-stock-changed')));
    expect(
      find.byKey(const Key('checkout-quote-stock-changed')),
      findsOneWidget,
    );
    expect(find.text('Stock Changed'), findsOneWidget);

    final reviewCartBtn = find.byKey(
      const Key('checkout-quote-review-cart-btn'),
    );
    expect(reviewCartBtn, findsOneWidget);
    await tester.tap(reviewCartBtn);
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/cart');
  });

  testWidgets('renders PRICE_CHANGED banner with Review Cart button', (
    tester,
  ) async {
    const priceQuote = ServerCheckoutQuote(
      status: CheckoutQuoteStatus.priceChanged,
      storeId: _storeId,
      reason:
          'Catalog prices have updated since items were added to your cart.',
    );

    final target = newContainer([
      checkoutQuoteControllerProvider(_storeId)
          .overrideWith(() => _FakeQuoteController(_storeId, priceQuote)),
    ]);

    await tester.runAsync(() => addCartItem(target));
    final router = await mount(tester, target: target);

    await reveal(tester, find.byKey(const Key('checkout-quote-price-changed')));
    expect(
      find.byKey(const Key('checkout-quote-price-changed')),
      findsOneWidget,
    );
    expect(find.text('Price Changed'), findsOneWidget);

    final reviewCartBtn = find.byKey(
      const Key('checkout-quote-review-cart-btn'),
    );
    expect(reviewCartBtn, findsOneWidget);
    await tester.tap(reviewCartBtn);
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/cart');
  });

  testWidgets('renders QUOTE_EXPIRED banner with Refresh Quote action', (
    tester,
  ) async {
    const expiredQuote = ServerCheckoutQuote(
      status: CheckoutQuoteStatus.quoteExpired,
      storeId: _storeId,
      reason: 'Quote validity period has elapsed.',
    );

    final fakeController = _FakeQuoteController(_storeId, expiredQuote);
    final target = newContainer([
      checkoutQuoteControllerProvider(_storeId)
          .overrideWith(() => fakeController),
    ]);

    await tester.runAsync(() => addCartItem(target));
    await mount(tester, target: target);

    await reveal(tester, find.byKey(const Key('checkout-quote-expired')));
    expect(find.byKey(const Key('checkout-quote-expired')), findsOneWidget);
    expect(find.text('Quote Expired'), findsOneWidget);

    final refreshBtn = find.byKey(const Key('checkout-quote-refresh-btn'));
    expect(refreshBtn, findsOneWidget);
    await tester.tap(refreshBtn);
    await tester.pumpAndSettle();
    expect(fakeController.refreshCallCount, 1);
  });

  testWidgets('renders TAX_CONFIGURATION_INCOMPLETE banner', (tester) async {
    const taxIncompleteQuote = ServerCheckoutQuote(
      status: CheckoutQuoteStatus.taxConfigurationIncomplete,
      storeId: _storeId,
      reason: 'Tax details are not available yet for this store.',
    );

    final target = newContainer([
      checkoutQuoteControllerProvider(
        _storeId,
      ).overrideWith(() => _FakeQuoteController(_storeId, taxIncompleteQuote)),
    ]);

    await tester.runAsync(() => addCartItem(target));
    await mount(tester, target: target);

    await reveal(
      tester,
      find.byKey(const Key('checkout-quote-tax-incomplete')),
    );
    expect(
      find.byKey(const Key('checkout-quote-tax-incomplete')),
      findsOneWidget,
    );
    expect(find.text('Tax Information Pending'), findsOneWidget);
  });

  testWidgets('renders DELIVERY_POLICY_UNAVAILABLE banner', (tester) async {
    const policyUnavailableQuote = ServerCheckoutQuote(
      status: CheckoutQuoteStatus.deliveryPolicyUnavailable,
      storeId: _storeId,
      reason: 'Delivery details are not available yet.',
    );

    final target = newContainer([
      checkoutQuoteControllerProvider(_storeId).overrideWith(
        () => _FakeQuoteController(_storeId, policyUnavailableQuote),
      ),
    ]);

    await tester.runAsync(() => addCartItem(target));
    await mount(tester, target: target);

    await reveal(
      tester,
      find.byKey(const Key('checkout-quote-policy-unavailable')),
    );
    expect(
      find.byKey(const Key('checkout-quote-policy-unavailable')),
      findsOneWidget,
    );
    expect(find.text('Delivery Details Pending'), findsOneWidget);
  });

  testWidgets('verifies Store Pickup is never presented (HOME DELIVERY ONLY)', (
    tester,
  ) async {
    await tester.runAsync(() => addCartItem(container));
    await mount(tester, target: container);

    expect(find.byKey(const Key('checkout-pickup')), findsNothing);
    expect(find.text('Store Pickup'), findsNothing);
    expect(find.text('Home Delivery'), findsWidgets);
  });

  testWidgets(
    'renders READY server quote with Included GST and CGST + SGST breakdown',
    (tester) async {
      final readyQuote = ServerCheckoutQuote(
        status: CheckoutQuoteStatus.ready,
        storeId: _storeId,
        quoteId: '10000000-0000-0000-0000-000000000001',
        requestId: '50000000-0000-0000-0000-000000000001',
        addressId: '30000000-0000-0000-0000-000000000001',
        lifecycle: 'CURRENT',
        createdAt: DateTime.now().toUtc().subtract(const Duration(seconds: 1)),
        serverTime: DateTime.now().toUtc(),
        expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 15)),
        pricing: const ServerQuotePricing(
          subtotalPaise: 289900,
          fulfillmentFeePaise: 10000,
          gstBreakdown: GstBreakdown(
            taxIncludedInSubtotalPaise: 13805,
            addedGoodsTaxPaise: 0,
            cgstPaise: 6903,
            sgstPaise: 6902,
            igstPaise: 0,
            deliveryTaxPaise: 1525,
            deliveryCgstPaise: 763,
            deliverySgstPaise: 762,
            deliveryIgstPaise: 0,
            totalTaxInformationalPaise: 15330,
          ),
          otherChargesPaise: 0,
          discountPaise: 0,
          totalPayablePaise: 299900,
          taxModel: 'inclusive',
        ),
      );

      final target = newContainer([
        checkoutQuoteControllerProvider(_storeId)
            .overrideWith(() => _FakeQuoteController(_storeId, readyQuote)),
      ]);

      await tester.runAsync(() => addCartItem(target));
      await mount(tester, target: target);

      await reveal(tester, find.byKey(const Key('checkout-included-tax')));
      expect(find.byKey(const Key('checkout-included-tax')), findsOneWidget);
      expect(find.text('₹153.30'), findsOneWidget);
      expect(find.byKey(const Key('checkout-gst-breakdown')), findsOneWidget);
      expect(find.text('CGST ₹76.66 + SGST ₹76.64'), findsOneWidget);
    },
  );

  testWidgets(
    'renders READY server quote with Included GST and IGST breakdown for interstate',
    (tester) async {
      final interstateQuote = ServerCheckoutQuote(
        status: CheckoutQuoteStatus.ready,
        storeId: _storeId,
        quoteId: '10000000-0000-0000-0000-000000000002',
        requestId: '50000000-0000-0000-0000-000000000002',
        addressId: '30000000-0000-0000-0000-000000000002',
        lifecycle: 'CURRENT',
        isInterstate: true,
        createdAt: DateTime.now().toUtc().subtract(const Duration(seconds: 1)),
        serverTime: DateTime.now().toUtc(),
        expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 15)),
        pricing: const ServerQuotePricing(
          subtotalPaise: 289900,
          fulfillmentFeePaise: 10000,
          gstBreakdown: GstBreakdown(
            taxIncludedInSubtotalPaise: 13805,
            addedGoodsTaxPaise: 0,
            cgstPaise: 0,
            sgstPaise: 0,
            igstPaise: 13805,
            deliveryTaxPaise: 1525,
            deliveryCgstPaise: 0,
            deliverySgstPaise: 0,
            deliveryIgstPaise: 1525,
            totalTaxInformationalPaise: 15330,
          ),
          otherChargesPaise: 0,
          discountPaise: 0,
          totalPayablePaise: 299900,
          taxModel: 'inclusive',
        ),
      );

      final target = newContainer([
        checkoutQuoteControllerProvider(_storeId)
            .overrideWith(() => _FakeQuoteController(_storeId, interstateQuote)),
      ]);

      await tester.runAsync(() => addCartItem(target));
      await mount(tester, target: target);

      await reveal(tester, find.byKey(const Key('checkout-included-tax')));
      expect(find.byKey(const Key('checkout-included-tax')), findsOneWidget);
      expect(find.text('₹153.30'), findsOneWidget);
      expect(find.byKey(const Key('checkout-gst-breakdown')), findsOneWidget);
      expect(find.text('IGST ₹153.30'), findsOneWidget);
    },
  );

  testWidgets('renders UNAUTHORIZED banner when quote is unauthorized', (
    tester,
  ) async {
    const unauthQuote = ServerCheckoutQuote(
      status: CheckoutQuoteStatus.unauthorized,
      storeId: _storeId,
      reason: 'Authentication session required.',
    );

    final target = newContainer([
      checkoutQuoteControllerProvider(
        _storeId,
      ).overrideWith(() => _FakeQuoteController(_storeId, unauthQuote)),
    ]);

    await tester.runAsync(() => addCartItem(target));
    await mount(tester, target: target);

    await reveal(tester, find.byKey(const Key('checkout-quote-unauthorized')));
    expect(find.byKey(const Key('checkout-quote-unauthorized')), findsOneWidget);
    expect(find.text('Authentication Required'), findsOneWidget);
    expect(
      find.text('Please sign in to confirm delivery quote.'),
      findsOneWidget,
    );
  });
}
