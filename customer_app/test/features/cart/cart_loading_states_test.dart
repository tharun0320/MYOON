import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/cart/presentation/screens/cart_screen.dart';

/// A cart that has not finished loading (as a persistent cart will be).
class _LoadingCart extends CartController {
  @override
  CartState build() => CartState(isInitializing: true);
}

/// A cart whose load failed; retry succeeds and shows the (empty) cart.
class _FailedCart extends CartController {
  @override
  CartState build() => CartState(loadError: 'Check your connection.');
}

void main() {
  Future<ProviderContainer> mount(
    WidgetTester t,
    CartController Function() controller, {
    bool reduceMotion = false,
    Size size = const Size(412, 915),
    double scale = 1,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final container = ProviderContainer(
      overrides: [cartControllerProvider.overrideWith(controller)],
    );
    addTearDown(container.dispose);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.development,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: reduceMotion,
              textScaler: TextScaler.linear(scale),
            ),
            child: child!,
          ),
          home: const CartScreen(),
        ),
      ),
    );
    return container;
  }

  testWidgets('initial load shows a Cart-shaped skeleton, not a spinner', (
    t,
  ) async {
    await mount(t, _LoadingCart.new);
    await t.pump();
    expect(find.byKey(const Key('cart-skeleton')), findsOneWidget);
    expect(find.bySemanticsLabel('Loading your cart'), findsOneWidget);
    // Placed where the content will appear: directly under the app bar.
    final bar = t.getRect(find.byType(AppBar));
    final skeleton = t.getRect(find.byKey(const Key('cart-skeleton')));
    expect(skeleton.top, closeTo(bar.bottom, 1));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byKey(const Key('cart-checkout')), findsNothing);
    expect(find.text('Your cart is empty'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('skeleton fades to content in 200 ms once loaded', (t) async {
    final container = await mount(t, _LoadingCart.new);
    await t.pump();
    await container.read(cartControllerProvider.notifier).reload();
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    // Mid cross-fade both are present.
    expect(find.byKey(const Key('cart-skeleton')), findsOneWidget);
    expect(find.text('Your cart is empty'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 120));
    expect(find.byKey(const Key('cart-skeleton')), findsNothing);
    expect(find.text('Your cart is empty'), findsOneWidget);
  });

  testWidgets('reduced motion: static skeleton and instant swap', (t) async {
    final container = await mount(t, _LoadingCart.new, reduceMotion: true);
    await t.pump();
    expect(find.byKey(const Key('cart-skeleton')), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    await container.read(cartControllerProvider.notifier).reload();
    await t.pump();
    await t.pump();
    expect(find.byKey(const Key('cart-skeleton')), findsNothing);
  });

  testWidgets('a failed load offers Try again, which reloads', (t) async {
    await mount(t, _FailedCart.new);
    await t.pumpAndSettle();
    expect(find.text('We couldn’t load your cart'), findsOneWidget);
    expect(find.text('Check your connection.'), findsOneWidget);
    expect(find.byKey(const Key('cart-checkout')), findsNothing);
    await t.tap(find.byKey(const Key('cart-retry')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('cart-load-error')), findsNothing);
    expect(find.text('Your cart is empty'), findsOneWidget);
  });

  for (final size in [const Size(320, 568), const Size(412, 915)]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('skeleton fits $size at ${scale}x text', (t) async {
        await mount(t, _LoadingCart.new, size: size, scale: scale);
        await t.pump();
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      });
    }
  }
}
