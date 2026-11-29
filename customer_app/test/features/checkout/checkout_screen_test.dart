import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wearnow_customer/core/commerce/commerce_models.dart';
import 'package:wearnow_customer/core/widgets/animated_number.dart';
import 'package:wearnow_customer/features/addresses/data/address_repository.dart';
import 'package:wearnow_customer/features/addresses/domain/saved_address.dart';
import 'package:wearnow_customer/features/addresses/presentation/address_provider.dart';
import 'package:wearnow_customer/features/cart/data/cart_repository.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/cart/presentation/screens/cart_screen.dart';
import 'package:wearnow_customer/features/checkout/data/checkout_capability_repository.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_models.dart';
import 'package:wearnow_customer/features/checkout/presentation/providers/checkout_draft_provider.dart';
import 'package:wearnow_customer/features/checkout/presentation/screens/checkout_screen.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';

const moksha = 'store-nungam-02';
const amethyst = 'store-alwarpet-03';

/// Test-only address fixtures (not real people or places).
const fixtureA = DeliveryAddress(
  name: 'Fixture Recipient A',
  phone: '9000000001',
  line1: '1 Fixture Street',
  city: 'Chennai',
  region: 'Tamil Nadu',
  postalCode: '600001',
);
const fixtureB = DeliveryAddress(
  name: 'Fixture Recipient B',
  phone: '8000000002',
  line1: '2 Fixture Road',
  city: 'Chennai',
  region: 'Tamil Nadu',
  postalCode: '600002',
);

class _NoCapabilities implements CheckoutCapabilityRepository {
  const _NoCapabilities();
  @override
  CheckoutCapabilities forStore(String storeId) => const CheckoutCapabilities(
    deliveryPreview: false,
    pickupPreview: false,
    onlinePaymentPreview: false,
    cashOnDeliveryPreview: false,
  );
}

class _NoDisk implements CartLocalStore {
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String value) async {}
}

/// The in-memory session cart, regardless of the repository override.
class _SessionCart extends CartController {
  @override
  CartState build() => CartState();
}

class _LoadingCart extends CartController {
  @override
  CartState build() => CartState(isInitializing: true);
}

class _FailedCart extends CartController {
  int retries = 0;
  @override
  CartState build() => CartState(loadError: 'Check your connection.');
  @override
  Future<void> reload() {
    retries++;
    return super.reload();
  }
}

const _all = CheckoutCapabilities(
  deliveryPreview: true,
  pickupPreview: true,
  onlinePaymentPreview: true,
  cashOnDeliveryPreview: true,
);

void main() {
  late ProviderContainer container;
  final productOverride = productRepositoryProvider.overrideWithValue(
    const PreviewProductRepository(PreviewHomeRepository()),
  );

  ProviderContainer newContainer([List<Override> extra = const []]) {
    final created = ProviderContainer(overrides: [productOverride, ...extra]);
    addTearDown(created.dispose);
    return created;
  }

  setUp(() => container = newContainer());

  Future<void> addCarts([ProviderContainer? target]) async {
    final cart = (target ?? container).read(cartControllerProvider.notifier);
    expect(
      (await cart.add(
        'prod-chennai-01',
        const CartOptions(color: 'Red', size: 'M'),
      )).changed,
      isTrue,
    );
    expect(
      (await cart.add('prod-chennai-02', const CartOptions(size: 'M'))).changed,
      isTrue,
    );
  }

  Future<GoRouter> mount(
    WidgetTester tester, {
    String initial = '/checkout/$amethyst',
    ProviderContainer? target,
    bool reduceMotion = false,
    bool settle = true,
  }) async {
    final router = GoRouter(
      initialLocation: initial,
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
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: reduceMotion),
            child: child!,
          ),
        ),
      ),
    );
    settle ? await tester.pumpAndSettle() : await tester.pump();
    return router;
  }

  /// Brings [target] into view, scrolling up or down as needed.
  Future<void> reveal(WidgetTester tester, Finder target) async {
    final list = find.byKey(const Key('checkout-scroll'));
    // The list builds lazily: look upward first, then downward.
    for (final dy in [240.0, -240.0]) {
      for (var i = 0; i < 30 && target.evaluate().isEmpty; i++) {
        await tester.drag(list, Offset(0, dy));
        await tester.pump();
      }
    }
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Finder target) async {
    await reveal(tester, target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  /// A container whose session address book already holds [addresses] and
  /// whose carts are filled. The repository is seeded directly so the address
  /// book controller itself is created under the test's fake clock.
  Future<ProviderContainer> seeded(
    WidgetTester tester,
    List<DeliveryAddress> addresses,
  ) async {
    final repository = MemoryAddressRepository();
    final target = newContainer([
      addressRepositoryProvider.overrideWithValue(repository),
    ]);
    await tester.runAsync(() async {
      for (final (index, address) in addresses.indexed) {
        await repository.save(
          address,
          index.isEven ? AddressType.home : AddressType.work,
        );
      }
      await addCarts(target);
    });
    return target;
  }

  CheckoutDraft draftOf([ProviderContainer? target]) =>
      (target ?? container).read(checkoutDraftProvider(amethyst));

  test(
    'pricing requires a matching complete quote and uses minor units',
    () async {
      await addCarts();
      final cart = container.read(cartControllerProvider).activeStore!;
      final subtotal = cart.summary.subtotal!;
      final pending = CheckoutPricing.forCart(
        cart,
        FulfillmentMethod.homeDelivery,
      );
      expect(pending.subtotal!.unitMinor, 289900);
      expect(pending.total, isNull);
      final quote = CheckoutQuote(
        storeId: cart.storeId,
        fulfillment: FulfillmentMethod.homeDelivery,
        subtotal: subtotal,
        fulfillmentFee: const Money(currency: 'INR', unitMinor: 1200),
        tax: const Money(currency: 'INR', unitMinor: 300),
        otherCharges: const Money(currency: 'INR', unitMinor: 0),
        discount: const Money(currency: 'INR', unitMinor: 500),
        isSample: true,
      );
      expect(
        CheckoutPricing.forCart(
          cart,
          FulfillmentMethod.homeDelivery,
          quote: quote,
        ).total!.unitMinor,
        290900,
      );
      expect(
        CheckoutPricing.forCart(
          cart,
          FulfillmentMethod.storePickup,
          quote: quote,
        ).total,
        isNull,
      );
      final otherCart = container.read(cartControllerProvider).stores.first;
      expect(
        CheckoutPricing.forCart(
          otherCart,
          FulfillmentMethod.homeDelivery,
          quote: quote,
        ).total,
        isNull,
      );
    },
  );

  testWidgets('header, preview indicator, store card and Cart-style items', (
    tester,
  ) async {
    await tester.runAsync(addCarts);
    await mount(tester);
    expect(find.text('Checkout'), findsOneWidget);
    expect(find.byTooltip('Back to Cart'), findsOneWidget);
    // One compact debug-only indicator; the old paragraph is gone.
    expect(find.byKey(const Key('checkout-preview-indicator')), findsOneWidget);
    expect(find.textContaining('service availability'), findsNothing);
    expect(find.byKey(const Key('checkout-boutique-name')), findsOneWidget);
    expect(find.byKey(const Key('checkout-store-address')), findsOneWidget);
    await reveal(
      tester,
      find.byKey(const Key('checkout-product-prod-chennai-02')),
    );
    expect(find.text('Handloom Linen Nehru Jacket'), findsOneWidget);
    expect(find.text('Pure Raw Silk Kanjivaram Kurta'), findsNothing);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('checkout-unit-prod-chennai-02')))
          .data,
      '₹2,899',
    );
    expect(find.text('Qty 1'), findsOneWidget);
    expect(find.text('Size · M', findRichText: true), findsOneWidget);
    expect(find.text('Item total ₹2,899', findRichText: true), findsOneWidget);
    expect(find.text('Place Order'), findsOneWidget);
    expect(
      find.text('Preview · no order or payment will be placed'),
      findsOneWidget,
    );
  });

  testWidgets(
    'home delivery is fixed; pickup is absent and stale input rejected',
    (tester) async {
      await tester.runAsync(addCarts);
      await mount(tester);
      expect(find.text('Home Delivery'), findsOneWidget);
      expect(find.byKey(const Key('checkout-pickup')), findsNothing);
      expect(find.byKey(const Key('checkout-pickup-address')), findsNothing);
      container
          .read(checkoutDraftProvider(amethyst).notifier)
          .selectFulfillment(FulfillmentMethod.storePickup, _all);
      expect(draftOf().fulfillment, FulfillmentMethod.homeDelivery);
      await tester.tap(find.byKey(const Key('checkout-review-action')));
      await tester.pumpAndSettle();
      expect(draftOf().feedback, contains('delivery address'));
      expect(container.read(cartControllerProvider).lines.length, 2);
    },
  );

  testWidgets('delivery validates local address and payment before preview', (
    tester,
  ) async {
    await tester.runAsync(addCarts);
    await mount(tester);
    await tester.tap(find.byKey(const Key('checkout-review-action')));
    await tester.pumpAndSettle();
    expect(draftOf().feedback, contains('delivery address'));
    expect(find.text('Store Pickup'), findsNothing);
    await tester.tap(find.byKey(const Key('checkout-delivery')));
    await tester.pumpAndSettle();
    // Nothing saved yet: the new-address form is open directly.
    expect(find.byKey(const Key('checkout-address-form')), findsOneWidget);
    expect(find.byKey(const Key('checkout-address-cancel')), findsNothing);
    await tester.tap(find.byKey(const Key('checkout-review-action')));
    await tester.pumpAndSettle();
    expect(draftOf().feedback, contains('delivery address'));
    await reveal(tester, find.byKey(const Key('checkout-address-phone')));
    expect(find.text('Enter a valid 10-digit mobile number'), findsOneWidget);
    final values = <String, String>{
      'name': 'Preview Customer',
      'phone': '9876543210',
      'line1': '12 Example Street',
      'city': 'Chennai',
      'region': 'Tamil Nadu',
      'postalCode': '600017',
    };
    for (final field in values.entries) {
      final target = find.byKey(Key('checkout-address-${field.key}'));
      await reveal(tester, target);
      await tester.enterText(target, field.value);
      await tester.pumpAndSettle();
    }
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    expect(draftOf().address.errors, isEmpty);
    expect(find.text('Enter a valid 10-digit mobile number'), findsNothing);
    await tester.tap(find.byKey(const Key('checkout-review-action')));
    await tester.pumpAndSettle();
    expect(draftOf().feedback, contains('payment preview'));
    await tapVisible(
      tester,
      find.byKey(const Key('checkout-payment-cashOnDelivery')),
    );
    expect(draftOf().payment, CheckoutPaymentMethod.cashOnDelivery);
    await tester.tap(find.byKey(const Key('checkout-review-action')));
    await tester.pumpAndSettle();
    expect(draftOf().feedback, contains('Checkout preview only'));
    expect(container.read(cartControllerProvider).lines.length, 2);
    container
        .read(checkoutDraftProvider(amethyst).notifier)
        .selectFulfillment(FulfillmentMethod.storePickup, _all);
    expect(draftOf().payment, CheckoutPaymentMethod.cashOnDelivery);
    expect(draftOf().fulfillment, FulfillmentMethod.homeDelivery);
  });

  testWidgets('one valid saved address is selected automatically', (
    tester,
  ) async {
    container = await seeded(tester, [fixtureA]);
    await mount(tester);
    await tester.pumpAndSettle();
    expect(draftOf().address.name, fixtureA.name);
    expect(find.byKey(const Key('checkout-address-form')), findsNothing);
    expect(find.text('Home Delivery'), findsOneWidget);
  });

  testWidgets('saved addresses come first; select, edit, add and cancel', (
    tester,
  ) async {
    container = await seeded(tester, [fixtureA, fixtureB]);
    await mount(tester);
    await tester.tap(find.byKey(const Key('checkout-delivery')));
    await tester.pumpAndSettle();
    final ids = container
        .read(addressBookProvider)
        .value!
        .addresses
        .map((entry) => entry.id)
        .toList();
    expect(find.byKey(Key('checkout-saved-address-${ids[0]}')), findsOneWidget);
    expect(find.byKey(Key('checkout-saved-address-${ids[1]}')), findsOneWidget);
    expect(find.byKey(const Key('checkout-address-form')), findsNothing);
    expect(find.byKey(const Key('checkout-address-add')), findsOneWidget);
    // No automatic default selection.
    expect(draftOf().address.errors, isNotEmpty);
    await tester.tap(find.byKey(const Key('checkout-review-action')));
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const Key('checkout-address-required')));

    await tapVisible(
      tester,
      find.byKey(Key('checkout-saved-address-${ids[1]}')),
    );
    expect(draftOf().address.name, fixtureB.name);
    expect(find.byKey(const Key('checkout-address-required')), findsNothing);

    // Edit the first address in place; it becomes the selection.
    await tapVisible(
      tester,
      find.byKey(Key('checkout-address-edit-${ids[0]}')),
    );
    expect(find.text('Edit address'), findsOneWidget);
    expect(find.text(fixtureA.name), findsWidgets);
    final name = find.byKey(const Key('checkout-address-name'));
    await reveal(tester, name);
    await tester.enterText(name, 'Fixture Recipient C');
    await tester.pumpAndSettle();
    await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Work'));
    await tapVisible(tester, find.byKey(const Key('checkout-address-save')));
    expect(find.byKey(const Key('checkout-address-form')), findsNothing);
    final book = container.read(addressBookProvider).value!;
    expect(book.addresses.first.address.name, 'Fixture Recipient C');
    expect(book.addresses.first.type, AddressType.work);
    expect(draftOf().address.name, 'Fixture Recipient C');

    // Add New: invalid input is rejected with field errors; Cancel restores.
    await tapVisible(tester, find.byKey(const Key('checkout-address-add')));
    expect(find.text('New address'), findsOneWidget);
    expect(draftOf().address.name, isEmpty);
    final phone = find.byKey(const Key('checkout-address-phone'));
    await reveal(tester, phone);
    await tester.enterText(phone, '12345');
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('checkout-address-save')));
    await reveal(tester, phone);
    expect(find.text('Enter a valid 10-digit mobile number'), findsOneWidget);
    expect(find.text('Enter a valid 6-digit PIN code'), findsOneWidget);
    expect(container.read(addressBookProvider).value!.addresses, hasLength(2));
    await tapVisible(tester, find.byKey(const Key('checkout-address-cancel')));
    expect(find.byKey(const Key('checkout-address-form')), findsNothing);
    expect(draftOf().address.name, 'Fixture Recipient C');

    // Add a valid new address: saved for the session and selected.
    await tapVisible(tester, find.byKey(const Key('checkout-address-add')));
    final values = <String, String>{
      'name': 'Fixture Recipient D',
      'phone': '7000000004',
      'line1': '4 Fixture Lane',
      'city': 'Chennai',
      'region': 'Tamil Nadu',
      'postalCode': '600004',
    };
    for (final field in values.entries) {
      final target = find.byKey(Key('checkout-address-${field.key}'));
      await reveal(tester, target);
      await tester.enterText(target, field.value);
      await tester.pumpAndSettle();
    }
    await tapVisible(tester, find.byKey(const Key('checkout-address-save')));
    expect(container.read(addressBookProvider).value!.addresses, hasLength(3));
    expect(draftOf().address.name, 'Fixture Recipient D');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a complete matching quote shows rolling Total payable', (
    tester,
  ) async {
    final quoted = newContainer([
      checkoutQuoteProvider.overrideWith((ref, storeId) {
        final cart = ref.watch(cartControllerProvider).activeStore;
        if (cart == null) return null;
        return CheckoutQuote(
          storeId: storeId,
          fulfillment: FulfillmentMethod.homeDelivery,
          subtotal: cart.summary.subtotal!,
          fulfillmentFee: const Money(currency: 'INR', unitMinor: 1200),
          tax: const Money(currency: 'INR', unitMinor: 300),
          otherCharges: const Money(currency: 'INR', unitMinor: 0),
          discount: const Money(currency: 'INR', unitMinor: 500),
          isSample: true,
        );
      }),
    ]);
    await tester.runAsync(() => addCarts(quoted));
    await mount(tester, target: quoted);
    await reveal(tester, find.byKey(const Key('checkout-total')));
    final total = tester.widget<AnimatedNumber>(
      find.byKey(const Key('checkout-total')),
    );
    expect(total.value, 290900);
    expect(total.text, '₹2,909');
    expect(
      tester.widget<AnimatedNumber>(find.byKey(const Key('checkout-fee'))).text,
      '₹12',
    );
    expect(find.text('Sample quote · not a payable amount'), findsOneWidget);
    expect(find.text('−₹5'), findsOneWidget);
    expect(find.text('Other charges'), findsNothing);
    expect(
      tester
          .widget<AnimatedNumber>(find.byKey(const Key('checkout-subtotal')))
          .value,
      289900,
    );
  });

  testWidgets('live mode keeps Place Order disabled with a reason', (
    tester,
  ) async {
    // A repository flagged as serving the account cart, with the session
    // cart controller (no network) holding the lines.
    final server = CartRepository(
      local: _NoDisk(),
      products: const PreviewProductRepository(PreviewHomeRepository()),
      currentUserId: () => 'test-user',
    )..usingGuest = false;
    final live = newContainer([
      cartRepositoryProvider.overrideWithValue(server),
      cartControllerProvider.overrideWith(_SessionCart.new),
    ]);
    await tester.runAsync(() => addCarts(live));
    await mount(tester, target: live);
    final button = tester.widget<ButtonStyleButton>(
      find.byKey(const Key('checkout-review-action')),
    );
    expect(button.onPressed, isNull);
    expect(
      find.text(
        'Ordering is not available yet · orders and payments are not connected',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('checkout-review-action')));
    await tester.pumpAndSettle();
    await reveal(
      tester,
      find.text(
        'Payment availability is not confirmed. Checkout is not connected yet.',
      ),
    );
    expect(find.byKey(const Key('checkout-payment-online')), findsNothing);
    expect(
      find.byKey(const Key('checkout-payment-cashOnDelivery')),
      findsNothing,
    );
    expect(draftOf(live).feedback, isNull);
    expect(live.read(cartControllerProvider).lines.length, 2);
  });

  testWidgets('a device guest cart keeps the labelled preview action', (
    tester,
  ) async {
    final guest = newContainer([
      cartRepositoryProvider.overrideWithValue(
        CartRepository(
          local: _NoDisk(),
          products: const PreviewProductRepository(PreviewHomeRepository()),
          currentUserId: () => null,
        ),
      ),
      cartControllerProvider.overrideWith(_SessionCart.new),
    ]);
    await tester.runAsync(() => addCarts(guest));
    await mount(tester, target: guest);
    final button = tester.widget<ButtonStyleButton>(
      find.byKey(const Key('checkout-review-action')),
    );
    expect(button.onPressed, isNotNull);
    expect(
      find.text('Preview · no order or payment will be placed'),
      findsOneWidget,
    );
  });

  testWidgets('initial load shows a Checkout-shaped skeleton', (tester) async {
    final loading = newContainer([
      cartControllerProvider.overrideWith(_LoadingCart.new),
    ]);
    await mount(tester, target: loading, settle: false);
    expect(find.byKey(const Key('checkout-skeleton')), findsOneWidget);
    expect(find.bySemanticsLabel('Loading checkout'), findsOneWidget);
    expect(find.text('This boutique cart changed'), findsNothing);
    expect(find.byKey(const Key('checkout-review-action')), findsNothing);
  });

  testWidgets('load failure offers Retry and then fails closed', (
    tester,
  ) async {
    late _FailedCart failed;
    final broken = newContainer([
      cartControllerProvider.overrideWith(() => failed = _FailedCart()),
    ]);
    await mount(tester, target: broken);
    expect(find.byKey(const Key('checkout-load-error')), findsOneWidget);
    expect(find.text('Check your connection.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('checkout-retry')));
    await tester.pumpAndSettle();
    expect(failed.retries, 1);
    expect(find.text('This boutique cart changed'), findsOneWidget);
  });

  testWidgets('missing and switched carts fail closed', (tester) async {
    await mount(tester);
    expect(find.text('This boutique cart changed'), findsOneWidget);
    await tester.runAsync(addCarts);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('checkout-review-action')), findsOneWidget);
    container.read(cartControllerProvider.notifier).selectStore(moksha);
    await tester.pumpAndSettle();
    expect(find.text('This boutique cart changed'), findsOneWidget);
    expect(container.read(cartControllerProvider).lines.length, 2);
  });

  testWidgets('back returns to the Cart with the cart intact', (tester) async {
    await tester.runAsync(addCarts);
    final router = await mount(tester, initial: '/cart');
    router.push('/checkout/$amethyst');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('checkout-review-action')), findsOneWidget);
    await tester.tap(find.byTooltip('Back to Cart'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/cart');
    expect(container.read(cartControllerProvider).lines.length, 2);
  });

  testWidgets('unverified missing capabilities prevent selection', (
    tester,
  ) async {
    final restricted = newContainer([
      checkoutCapabilityRepositoryProvider.overrideWithValue(
        const _NoCapabilities(),
      ),
    ]);
    await tester.runAsync(
      () => restricted
          .read(cartControllerProvider.notifier)
          .add('prod-chennai-02', const CartOptions(size: 'M')),
    );
    await mount(tester, target: restricted);
    await tester.tap(find.byKey(const Key('checkout-delivery')));
    await tester.pumpAndSettle();
    expect(draftOf(restricted).fulfillment, FulfillmentMethod.homeDelivery);
    await reveal(
      tester,
      find.text('No payment option is available for this method.'),
    );
    expect(
      find.text('No payment option is available for this method.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('checkout-payment-online')), findsNothing);
  });

  testWidgets('reduced motion applies selections without animating', (
    tester,
  ) async {
    await tester.runAsync(addCarts);
    await mount(tester, reduceMotion: true);
    expect(find.byKey(const Key('checkout-pickup')), findsNothing);
    await reveal(tester, find.byKey(const Key('checkout-payment-online')));
    await tester.tap(find.byKey(const Key('checkout-payment-online')));
    await tester.pump();
    expect(draftOf().payment, CheckoutPaymentMethod.online);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(320, 580), const Size(412, 915)]) {
    testWidgets('2x text and keyboard remain usable at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      container = await seeded(tester, [fixtureA]);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: const TextScaler.linear(2),
              ),
              child: const CheckoutScreen(storeId: amethyst),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      container
          .read(checkoutDraftProvider(amethyst).notifier)
          .selectFulfillment(FulfillmentMethod.homeDelivery, _all);
      await tester.pumpAndSettle();
      final add = find.byKey(const Key('checkout-address-add'));
      for (var i = 0; i < 16 && add.hitTestable().evaluate().isEmpty; i++) {
        await tester.drag(
          find.byKey(const Key('checkout-scroll')),
          const Offset(0, -180),
        );
        await tester.pumpAndSettle();
      }
      await tester.tap(add);
      await tester.pumpAndSettle();
      final name = find.byKey(const Key('checkout-address-name'));
      expect(name, findsOneWidget);
      await tester.ensureVisible(name);
      await tester.pumpAndSettle();
      await tester.tap(name);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Scroll the whole page; no overflow anywhere.
      for (var i = 0; i < 40; i++) {
        await tester.drag(
          find.byKey(const Key('checkout-scroll')),
          const Offset(0, -240),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('checkout-review-action')), findsOneWidget);
    });
  }
}
