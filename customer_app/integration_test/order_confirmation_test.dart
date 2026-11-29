import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_models.dart';
import 'package:wearnow_customer/features/checkout/presentation/providers/checkout_draft_provider.dart';
import 'package:wearnow_customer/features/checkout/presentation/screens/checkout_screen.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/order_confirmation_screen.dart';
import 'package:wearnow_customer/features/orders/presentation/widgets/order_confirmation_sections.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Pixel 8 isolated confirmation preview preserves checkout and carts',
    (tester) async {
      var converted = false;
      Future<void> settle() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 650));
        await tester.pump(const Duration(milliseconds: 500));
      }

      Future<void> shot(String name) async {
        expect(tester.takeException(), isNull);
        ScaffoldMessenger.of(tester.element(find.byType(Scaffold).last))
            .removeCurrentSnackBar();
        if (!converted) {
          await binding.convertFlutterSurfaceToImage();
          converted = true;
        }
        await binding.reassembleApplication();
        await tester.pump(const Duration(milliseconds: 300));
        final frames = Timer.periodic(
          const Duration(milliseconds: 100),
          (_) => binding.scheduleFrame(),
        );
        try {
          await binding
              .takeScreenshot(name)
              .timeout(const Duration(seconds: 30));
        } finally {
          frames.cancel();
        }
      }

      Future<void> reveal(Finder target) async {
        await tester.scrollUntilVisible(
          target,
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await settle();
      }

      entry.main();
      await settle();
      await tester.tap(find.byKey(const Key('debug_explore_home_button')));
      await settle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final cart = container.read(cartControllerProvider.notifier);
      // Shared frontend API, no injected catalog, order or payment record.
      await cart.add(
        'prod-chennai-01',
        const CartOptions(size: 'M', color: 'Red'),
      );
      await cart.add('prod-chennai-02', const CartOptions(size: 'M'));
      cart.selectStore('store-nungam-02');
      final router = container.read(appRouterProvider);
      router.push('/checkout/store-nungam-02');
      await settle();
      const id = 'store-nungam-02';
      final capabilities = container
          .read(checkoutCapabilityRepositoryProvider)
          .forStore(id);
      final draftController = container.read(
        checkoutDraftProvider(id).notifier,
      );
      draftController.selectFulfillment(
        FulfillmentMethod.storePickup,
        capabilities,
      );
      draftController.selectPayment(CheckoutPaymentMethod.online, capabilities);
      draftController.updateAddress(
        const DeliveryAddress(name: 'Retained local draft'),
      );
      await settle();
      await tester.tap(find.byKey(const Key('checkout-review-action')));
      await settle();
      expect(find.byType(OrderConfirmationScreen), findsNothing);
      final savedCart = container.read(cartControllerProvider);
      final savedDraft = container.read(checkoutDraftProvider(id));

      // Explicit debug route only; never reached through Checkout's action.
      router.push('/order-confirmation/preview/delivery');
      await settle();
      expect(find.text('DEVELOPMENT PREVIEW'), findsOneWidget);
      await shot('01_confirmation_top_delivery');
      await reveal(find.byType(ConfirmationItemsCard));
      await shot('02_boutique_and_products');
      await reveal(find.byType(ConfirmationPaymentSummary));
      await shot('03_payment_summary');
      await reveal(find.byKey(const Key('confirmation-continue-shopping')));
      await shot('04_confirmation_actions');
      await tester.tap(find.byKey(const Key('confirmation-view-orders')));
      await settle();
      expect(find.textContaining('My Orders is not available'), findsOneWidget);
      ScaffoldMessenger.of(tester.element(find.byType(OrderConfirmationScreen)))
          .removeCurrentSnackBar();
      router.pop();
      await settle();
      expect(find.byType(CheckoutScreen), findsOneWidget);
      expect(container.read(cartControllerProvider), same(savedCart));
      expect(container.read(checkoutDraftProvider(id)), same(savedDraft));

      router.push('/order-confirmation/preview/pickup');
      await settle();
      await shot('05_store_pickup_top');
      await reveal(find.byType(ConfirmationPaymentSummary));
      await shot('06_pickup_summary');
      await reveal(find.byKey(const Key('confirmation-continue-shopping')));
      await tester.tap(find.byKey(const Key('confirmation-continue-shopping')));
      await settle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(container.read(cartControllerProvider), same(savedCart));
      expect(savedCart.stores.length, 2);

      // Remove the Home shell before scaling the isolated confirmation screen.
      router.go('/order-confirmation/preview/delivery');
      await settle();
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await settle();
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await settle();
      await shot('07_large_text_top');
      await reveal(find.byKey(const Key('confirmation-continue-shopping')));
      await shot('08_large_text_summary_actions');
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      await settle();
      router.go('/home');
      await settle();
      expect(container.read(cartControllerProvider), same(savedCart));
      expect(tester.takeException(), isNull);
    },
  );
}
