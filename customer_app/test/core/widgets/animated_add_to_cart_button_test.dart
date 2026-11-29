import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:wearnow_customer/core/commerce/commerce_models.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/core/widgets/animated_add_to_cart_button.dart';
import 'package:wearnow_customer/features/products/presentation/widgets/product_shopping_actions.dart';

const _key = ValueKey('add');

Widget _host(
  Widget child, {
  double width = 220,
  bool reduceMotion = false,
  double textScale = 1,
}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(
      disableAnimations: reduceMotion,
      textScaler: TextScaler.linear(textScale),
    ),
    child: Scaffold(
      body: Center(
        child: SizedBox(width: width, child: child),
      ),
    ),
  ),
);

Finder _moving() => find.byKey(const ValueKey('add-to-cart-moving-cart'));
Finder _package() => find.byKey(const ValueKey('add-to-cart-package'));
Finder _added() => find.byKey(const ValueKey('add-to-cart-added'));

void main() {
  testWidgets('initial state: Blueberry button, Turquoise cart, white label', (
    t,
  ) async {
    await t.pumpWidget(
      _host(AnimatedAddToCartButton(buttonKey: _key, onAdd: () async => true)),
    );
    final button = t.widget<FilledButton>(find.byKey(_key));
    expect(button.style!.backgroundColor!.resolve({}), AppColors.primary);
    expect(find.text('Add to Cart'), findsOneWidget);
    final icon = t.widget<Icon>(find.byIcon(LucideIcons.shoppingCart));
    expect(icon.color, AppColors.secondary);
    final label = t.widget<Text>(find.text('Add to Cart'));
    expect(label.style!.color, AppColors.onPrimary);
    expect(t.getSize(find.byKey(_key)).height, greaterThanOrEqualTo(48));
    expect(find.bySemanticsLabel('Add to Cart'), findsOneWidget);
  });

  testWidgets('confirmed add: pending, then cart, package, Added!, reset', (
    t,
  ) async {
    final pending = Completer<bool>();
    var calls = 0;
    await t.pumpWidget(
      _host(
        AnimatedAddToCartButton(
          buttonKey: _key,
          onAdd: () {
            calls++;
            return pending.future;
          },
        ),
      ),
    );
    await t.tap(find.byKey(_key));
    await t.pump();
    // Waiting for the cart: subtle spinner, no celebration yet.
    expect(find.byKey(const ValueKey('add-to-cart-pending')), findsOneWidget);
    expect(_moving(), findsNothing);
    expect(_added(), findsNothing);

    pending.complete(true);
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    expect(_moving(), findsOneWidget, reason: 'cart sliding in');
    expect(_package(), findsNothing, reason: 'package drops after 300 ms');
    await t.pump(const Duration(milliseconds: 350)); // 500 ms
    expect(_package(), findsOneWidget);
    await t.pump(const Duration(milliseconds: 650)); // 1150 ms
    expect(_moving(), findsNothing, reason: 'left to the right by 1100 ms');
    expect(_added(), findsOneWidget);
    expect(find.text('Added!'), findsOneWidget);
    expect(find.bySemanticsLabel('Added to cart'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 700)); // past 1800 ms
    await t.pump();
    expect(_added(), findsNothing);
    expect(find.text('Add to Cart'), findsOneWidget);
    expect(calls, 1, reason: 'resetting never adds again');
  });

  testWidgets('repeated taps while busy add only once', (t) async {
    var calls = 0;
    await t.pumpWidget(
      _host(
        AnimatedAddToCartButton(
          buttonKey: _key,
          onAdd: () async {
            calls++;
            return true;
          },
        ),
      ),
    );
    await t.tap(find.byKey(_key));
    await t.pump();
    for (var i = 0; i < 4; i++) {
      await t.tap(find.byKey(_key), warnIfMissed: false);
      await t.pump(const Duration(milliseconds: 200));
    }
    await t.pumpAndSettle();
    expect(calls, 1);
    // After the reset a deliberate tap adds again.
    await t.tap(find.byKey(_key));
    await t.pumpAndSettle();
    expect(calls, 2);
  });

  testWidgets('validation or cart failure never shows Added!', (t) async {
    for (final onAdd in <Future<bool> Function()>[
      () async => false, // out of stock / selection required
      () async => throw StateError('cart failed'),
    ]) {
      await t.pumpWidget(
        _host(AnimatedAddToCartButton(buttonKey: _key, onAdd: onAdd)),
      );
      await t.tap(find.byKey(_key));
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 100));
        expect(_added(), findsNothing);
        expect(_moving(), findsNothing);
      }
      expect(find.text('Add to Cart'), findsOneWidget);
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('disabled when the product cannot be added', (t) async {
    await t.pumpWidget(
      _host(const AnimatedAddToCartButton(buttonKey: _key, onAdd: null)),
    );
    expect(t.widget<FilledButton>(find.byKey(_key)).onPressed, isNull);
  });

  testWidgets('reduced motion: no moving cart, just the confirmation', (
    t,
  ) async {
    await t.pumpWidget(
      _host(
        AnimatedAddToCartButton(buttonKey: _key, onAdd: () async => true),
        reduceMotion: true,
      ),
    );
    await t.tap(find.byKey(_key));
    var sawCart = false;
    var sawAdded = false;
    for (var i = 0; i < 25; i++) {
      await t.pump(const Duration(milliseconds: 50));
      sawCart |= _moving().evaluate().isNotEmpty;
      sawAdded |= _added().evaluate().isNotEmpty;
    }
    expect(sawCart, isFalse);
    expect(sawAdded, isTrue);
    await t.pumpAndSettle();
    expect(find.text('Add to Cart'), findsOneWidget);
  });

  testWidgets('disposing mid-animation (navigating away) is safe', (t) async {
    await t.pumpWidget(
      _host(AnimatedAddToCartButton(buttonKey: _key, onAdd: () async => true)),
    );
    await t.tap(find.byKey(_key));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpWidget(const MaterialApp(home: Text('Elsewhere')));
    await t.pump(const Duration(seconds: 2));
    expect(t.takeException(), isNull);

    // Also when the cart answers after the screen is gone.
    final late = Completer<bool>();
    await t.pumpWidget(
      _host(AnimatedAddToCartButton(buttonKey: _key, onAdd: () => late.future)),
    );
    await t.tap(find.byKey(_key));
    await t.pump();
    await t.pumpWidget(const MaterialApp(home: Text('Elsewhere')));
    late.complete(true);
    await t.pump(const Duration(seconds: 2));
    expect(t.takeException(), isNull);
  });

  for (final scenario in [
    (width: 320.0, scale: 1.0),
    (width: 320.0, scale: 1.5),
    (width: 320.0, scale: 2.0),
    (width: 412.0, scale: 2.0),
  ]) {
    testWidgets('purchase bar stays intact while animating: $scenario', (
      t,
    ) async {
      t.view.physicalSize = Size(scenario.width, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(scenario.width, 800),
              textScaler: TextScaler.linear(scenario.scale),
            ),
            child: Scaffold(
              bottomNavigationBar: ProductShoppingActions(
                money: const Money(currency: 'INR', unitMinor: 349900),
                localCartPreview: true,
                onAdd: () async => true,
                onBuy: () {},
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final add = find.byKey(const ValueKey('product-add-cart'));
      final buy = find.byKey(const ValueKey('product-buy-now'));
      final addRect = t.getRect(add);
      final buyRect = t.getRect(buy);
      final bar = t.getRect(find.byType(ProductShoppingActions));

      await t.tap(add);
      final overflowing = <String>[];
      void visit(RenderObject o) {
        if (o is RenderFlex && o.hasSize && o.direction == Axis.horizontal) {
          var total = 0.0;
          o.visitChildren((c) {
            if (c is RenderBox && c.hasSize) total += c.size.width;
          });
          if (total > o.size.width + 1) overflowing.add('${o.debugCreator}');
        }
        o.visitChildren(visit);
      }

      for (var ms = 0; ms <= 1900; ms += 100) {
        await t.pump(const Duration(milliseconds: 100));
        // Never resizes the button, overlaps Buy Now or grows the bar.
        expect(t.getRect(add), addRect, reason: '$ms ms');
        expect(t.getRect(buy), buyRect, reason: '$ms ms');
        expect(t.getRect(find.byType(ProductShoppingActions)), bar);
        visit(t.binding.rootElement!.renderObject!);
      }
      expect(addRect.overlaps(buyRect), isFalse);
      expect(overflowing, isEmpty);
      expect(t.takeException(), isNull);
    });
  }
}
