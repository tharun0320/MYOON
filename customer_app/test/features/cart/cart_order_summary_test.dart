import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/commerce/commerce_models.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/widgets/animated_number.dart';
import 'package:wearnow_customer/features/cart/domain/cart_models.dart';
import 'package:wearnow_customer/features/cart/domain/cart_order_totals.dart';
import 'package:wearnow_customer/features/cart/domain/cart_preview_policy.dart';
import 'package:wearnow_customer/features/cart/presentation/widgets/cart_order_summary.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';

Money money(int minor, {String currency = 'INR'}) =>
    Money(currency: currency, unitMinor: minor);

void main() {
  late StoreCart moksha, amethyst;
  setUpAll(() async {
    const repo = PreviewProductRepository(PreviewHomeRepository());
    final kurta = (await repo.getById('prod-chennai-01'))!;
    final jacket = (await repo.getById('prod-chennai-02'))!;
    moksha = StoreCart(
      storeId: kurta.product.store.id,
      lines: [
        CartPreviewPolicy.resolve(
          kurta.product.id,
          kurta,
          const CartOptions(size: 'M', color: 'Red'),
        ).copyWith(quantity: 2),
        CartPreviewPolicy.resolve(
          kurta.product.id,
          kurta,
          const CartOptions(size: 'M', color: 'Aqua Blue'),
        ),
      ],
    );
    amethyst = StoreCart(
      storeId: jacket.product.store.id,
      lines: [
        CartPreviewPolicy.resolve(
          jacket.product.id,
          jacket,
          const CartOptions(size: 'M'),
        ),
      ],
    );
  });

  // Explicit test data only; no quote is injected into the running application.
  CartDeliveryQuote quote({
    StoreCart? cart,
    Money? fee,
    Money? tax,
    Money? other,
    Money? discount,
    Money? subtotal,
    CartDeliveryMethod method = CartDeliveryMethod.delivery,
  }) => CartDeliveryQuote(
    storeId: (cart ?? moksha).storeId,
    subtotal: subtotal ?? (cart ?? moksha).summary.subtotal!,
    deliveryFee: fee,
    tax: tax,
    otherCharges: other,
    discount: discount,
    method: method,
  );

  test(
    'subtotal is selected store line totals; absent quote keeps total pending',
    () {
      final first = CartOrderTotals.forStore(moksha);
      final second = CartOrderTotals.forStore(amethyst);
      expect(first.items.subtotal!.unitMinor, 1059700);
      expect(first.items.totalQuantity, 3);
      expect(second.items.subtotal!.unitMinor, 289900);
      expect(first.quote, isNull);
      expect(first.total, isNull);
    },
  );
  test('known delivery does not imply unknown tax or discount is zero', () {
    final totals = CartOrderTotals.forStore(
      moksha,
      quote: quote(fee: money(4550)),
    );
    expect(totals.quote!.deliveryFee!.formatted, '₹45.50');
    expect(totals.total, isNull);
  });
  test('complete charges and discount use exact minor-unit arithmetic', () {
    final totals = CartOrderTotals.forStore(
      moksha,
      quote: quote(
        fee: money(4550),
        tax: money(125),
        other: money(25),
        discount: money(1000),
      ),
    );
    expect(totals.total!.unitMinor, 1063400);
    expect(totals.total!.formatted, '₹10,634');
  });
  test('explicit zero fees and charges yield the subtotal', () {
    final totals = CartOrderTotals.forStore(
      moksha,
      quote: quote(
        fee: money(0),
        tax: money(0),
        other: money(0),
        discount: money(0),
      ),
    );
    expect(totals.total!.unitMinor, moksha.summary.subtotal!.unitMinor);
  });
  test('wrong store and stale subtotal quotes are discarded', () {
    expect(
      CartOrderTotals.forStore(amethyst, quote: quote(fee: money(1))).quote,
      isNull,
    );
    expect(
      CartOrderTotals.forStore(
        moksha,
        quote: quote(subtotal: money(123)),
      ).quote,
      isNull,
    );
  });
  test('mixed currency, negative and out-of-range quotes stay pending', () {
    for (final fee in [
      money(10, currency: 'USD'),
      money(-1),
      money(9007199254740992),
    ]) {
      final totals = CartOrderTotals.forStore(moksha, quote: quote(fee: fee));
      expect(totals.quote, isNull);
      expect(totals.total, isNull);
    }
    expect(
      CartOrderTotals.forStore(
        moksha,
        quote: quote(subtotal: money(1059700, currency: 'USD')),
      ).quote,
      isNull,
    );
  });
  test('overflow and discount above total never expose a payable total', () {
    for (final fee in [0, 9007199254740991]) {
      final totals = CartOrderTotals.forStore(
        moksha,
        quote: quote(
          fee: money(fee),
          tax: money(0),
          other: money(0),
          discount: money(fee == 0 ? 2000000 : 0),
        ),
      );
      expect(totals.total, isNull);
    }
  });
  test('an item needing review invalidates pricing', () {
    final stale = StoreCart(
      storeId: moksha.storeId,
      lines: moksha.lines.map((line) => line.copyWith(issue: 'Review price')),
    );
    final totals = CartOrderTotals.forStore(
      stale,
      quote: quote(fee: money(100)),
    );
    expect(totals.items.subtotal, isNull);
    expect(totals.quote, isNull);
    expect(totals.total, isNull);
  });
  test('existing Money formats Indian grouping and fractional minor units', () {
    expect(money(12345678).formatted, '₹1,23,456.78');
    expect(money(12005).formatted, '₹120.05');
  });

  Future<void> mount(
    WidgetTester t,
    CartOrderTotals totals, {
    double scale = 1,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.development,
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: CartOrderSummary(summary: totals),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'without a quote: the subtotal leads, delivery is calculated at checkout, no total',
    (t) async {
      await mount(t, CartOrderTotals.forStore(moksha));
      expect(find.text('Order Summary'), findsOneWidget);
      expect(find.text('Subtotal (3 items)'), findsOneWidget);
      expect(find.text('₹10,597'), findsOneWidget);
      expect(find.text('Delivery'), findsOneWidget);
      expect(find.text('Calculated at checkout'), findsOneWidget);
      expect(find.text('Same-Day Local Delivery'), findsNothing);
      // Nothing estimated: no Total row, no "Pending quote" headline.
      expect(find.text('Total'), findsNothing);
      expect(find.text('Pending quote'), findsNothing);
      expect(find.byKey(const Key('cart-order-total')), findsNothing);
      final subtotal = t.widget<Text>(
        find.descendant(
          of: find.byKey(const Key('cart-store-subtotal')),
          matching: find.text('₹10,597'),
        ),
      );
      expect(subtotal.style!.fontSize, 20);
      expect(subtotal.style!.fontWeight, FontWeight.w800);
      final container = t.widget<Container>(
        find
            .descendant(
              of: find.byType(CartOrderSummary),
              matching: find.byType(Container),
            )
            .first,
      );
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.color, AppColors.surface);
      expect(decoration.borderRadius, BorderRadius.circular(16));
      expect(container.padding, const EdgeInsets.all(16));
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('an item needing review shows no subtotal amount', (t) async {
    final stale = StoreCart(
      storeId: moksha.storeId,
      lines: moksha.lines.map((line) => line.copyWith(issue: 'Review price')),
    );
    await mount(t, CartOrderTotals.forStore(stale));
    expect(find.text('Review items above'), findsOneWidget);
    expect(find.textContaining('₹'), findsNothing);
  });
  testWidgets(
    'supplied same-day fee and complete quote expose the calculated total',
    (t) async {
      await mount(
        t,
        CartOrderTotals.forStore(
          moksha,
          quote: quote(
            fee: money(4550),
            tax: money(0),
            other: money(0),
            discount: money(0),
            method: CartDeliveryMethod.sameDayLocalDelivery,
          ),
        ),
      );
      expect(find.text('Same-Day Local Delivery'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('cart-delivery-fee')),
          matching: find.text('₹45.50'),
        ),
        findsOneWidget,
      );
      expect(find.text('Total'), findsOneWidget);
      expect(find.text('₹10,642.50'), findsOneWidget);
      final subtotal = find.byKey(const Key('cart-store-subtotal'));
      final total = find.byKey(const Key('cart-order-total'));
      expect(t.getRect(subtotal).right, closeTo(t.getRect(total).right, .1));
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('the subtotal rolls to a new confirmed amount in 200 ms', (
    t,
  ) async {
    final summary = ValueNotifier(CartOrderTotals.forStore(moksha));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: summary,
            builder: (_, value, _) => CartOrderSummary(summary: value),
          ),
        ),
      ),
    );
    final rolling = find.descendant(
      of: find.byType(AnimatedNumber),
      matching: find.byType(FractionalTranslation),
    );
    summary.value = CartOrderTotals.forStore(amethyst);
    await t.pump(); // rebuild with the new amount; the roll starts
    await t.pump(Duration.zero); // first tick: elapsed 0 ms
    await t.pump(const Duration(milliseconds: 100));
    // Mid-roll: changed digits are moving; the final value already sizes it.
    expect(rolling, findsWidgets);
    expect(find.text('₹2,899'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 101)); // 201 ms: complete
    await t.pump();
    expect(rolling, findsNothing);
    expect(find.text('₹2,899'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('tax, charges and discounts are explained when applicable', (
    t,
  ) async {
    await mount(
      t,
      CartOrderTotals.forStore(
        moksha,
        quote: quote(
          fee: money(4550),
          tax: money(125),
          other: money(25),
          discount: money(1000),
        ),
      ),
    );
    expect(find.text('Tax'), findsOneWidget);
    expect(find.text('Other charges'), findsOneWidget);
    expect(find.text('Discount'), findsOneWidget);
    expect(find.text('−₹10'), findsOneWidget);
    expect(find.text('₹10,634'), findsOneWidget);
  });
  for (final width in [280.0, 320.0, 412.0]) {
    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets(
        'summary width $width with $scale text keeps long labels and large values',
        (t) async {
          t.view.physicalSize = Size(width, 900);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.resetPhysicalSize);
          addTearDown(t.view.resetDevicePixelRatio);
          await mount(
            t,
            CartOrderTotals.forStore(
              moksha,
              quote: quote(
                fee: money(12345678),
                tax: money(0),
                other: money(0),
                discount: money(0),
                method: CartDeliveryMethod.sameDayLocalDelivery,
              ),
            ),
            scale: scale,
          );
          expect(find.text('Same-Day Local Delivery'), findsOneWidget);
          expect(find.byKey(const Key('cart-order-total')), findsOneWidget);
          expect(t.takeException(), isNull);
        },
      );
    }
  }
}
