import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/checkout/presentation/screens/checkout_screen.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('P3 isolated offline Checkout payment screenshots', (t) async {
    final c = ProviderContainer(
      overrides: [
        productRepositoryProvider.overrideWithValue(
          const PreviewProductRepository(PreviewHomeRepository()),
        ),
      ],
    );
    addTearDown(c.dispose);
    await t
        .runAsync(
          () => c
              .read(cartControllerProvider.notifier)
              .add('prod-chennai-02', const CartOptions(size: 'M')),
        )
        .timeout(const Duration(seconds: 20));
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: AppTheme.development,
          home: const CheckoutScreen(storeId: 'store-alwarpet-03'),
        ),
      ),
    );
    await t.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 15),
    );
    await t.scrollUntilVisible(
      find.byKey(const Key('checkout-payment-online')),
      250,
      maxScrolls: 20,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('checkout-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 15),
    );

    Future<void> shot(String name) async {
      debugPrint('P3_CAPTURE:$name');
      await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 20)));
    }

    await shot('01_checkout_methods');
    final order = t.widget<FilledButton>(
      find.byKey(const Key('checkout-place-order-disabled')),
    );
    expect(order.onPressed, isNull);
    await t.tap(find.byKey(const Key('checkout-payment-online')));
    await t.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 15),
    );
    await shot('03_selected_payment');
    await t.scrollUntilVisible(
      find.text('Simulate backend update'),
      150,
      maxScrolls: 15,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('checkout-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 15),
    );
    await t.tap(find.text('Simulate backend update'));
    await t.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 15),
    );
    await t.scrollUntilVisible(
      find.text('Simulate client callback · unverified'),
      100,
      maxScrolls: 15,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('checkout-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.tap(find.text('Simulate client callback · unverified'));
    await t.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 15),
    );
    expect(find.text('Pending backend verification'), findsOneWidget);
    await shot('02_checkout_pending_verification');
    expect(t.takeException(), isNull);
  });
}
