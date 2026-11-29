import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/features/products/presentation/widgets/animated_buy_now_button.dart';
import 'package:wearnow_customer/features/products/presentation/widgets/product_shopping_actions.dart';

/// Buy Now microinteraction: a 0.98 press and a 7 dp arrow nudge over
/// 360 ms. No bags, packages, lines, colour flashes or label swaps, and no
/// checkout.
void main() {
  final buy = find.byKey(const ValueKey('product-buy-now'));
  final add = find.byKey(const ValueKey('product-add-cart'));
  final arrow = find.byKey(const ValueKey('buy-now-arrow'));

  Future<void> pumpBar(
    WidgetTester t, {
    bool Function()? validate,
    bool reducedMotion = false,
    double scale = 1,
    double width = 320,
  }) async {
    t.view.physicalSize = Size(width, 700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 700),
            textScaler: TextScaler.linear(scale),
            disableAnimations: reducedMotion,
          ),
          child: Scaffold(
            bottomNavigationBar: ProductShoppingActions(
              money: null,
              localCartPreview: true,
              onAdd: () async => throw StateError('Buy Now called Add to Cart'),
              onBuy: () => throw StateError('Preview tried to check out'),
              onBuyPreview: validate,
            ),
          ),
        ),
      ),
    );
  }

  double arrowDx(WidgetTester t) => t
      .widget<Transform>(
        find.ancestor(of: arrow, matching: find.byType(Transform)).first,
      )
      .transform
      .getTranslation()
      .x;

  double buttonScale(WidgetTester t) => t
      .widget<Transform>(find.byKey(const ValueKey('buy-now-press')))
      .transform
      .storage[0]; // x scale (getMaxScaleOnAxis would include z = 1)

  testWidgets('default: Blueberry button, white label, Turquoise arrow', (
    t,
  ) async {
    await pumpBar(t, validate: () => true);
    final button = t.widget<FilledButton>(buy);
    expect(button.style!.backgroundColor!.resolve({}), AppColors.primary);
    expect(
      t.widget<Text>(find.text('Buy Now')).style!.color,
      AppColors.onPrimary,
    );
    expect(t.widget<Icon>(arrow).icon, LucideIcons.arrowRight);
    expect(t.widget<Icon>(arrow).color, AppColors.secondary);
    expect(t.getSize(buy).height, greaterThanOrEqualTo(48));
    expect(arrowDx(t), 0);
    expect(buttonScale(t), 1);
  });

  testWidgets('tap: press to 0.98, arrow nudges ~7 dp, both settle in 360 ms', (
    t,
  ) async {
    var validations = 0;
    await pumpBar(
      t,
      validate: () {
        validations++;
        return true;
      },
    );
    final buyRect = t.getRect(buy);
    final addRect = t.getRect(add);
    await t.tap(buy);
    var minScale = 1.0;
    var maxDx = 0.0;
    for (var ms = 0; ms < 360; ms += 20) {
      await t.pump(const Duration(milliseconds: 20));
      minScale = minScale < buttonScale(t) ? minScale : buttonScale(t);
      maxDx = maxDx > arrowDx(t) ? maxDx : arrowDx(t);
      // The label stays put and readable the whole time.
      expect(find.text('Buy Now'), findsOneWidget);
      expect(find.textContaining('Checkout'), findsNothing);
      // Layout never changes (Transform does not resize the button).
      // Layout size never changes; the pressed button only shrinks inside
      // its own bounds.
      expect(t.getSize(buy).width, closeTo(buyRect.width, .5));
      expect(t.getSize(buy).height, closeTo(buyRect.height, .5));
      expect(
        buyRect.inflate(.5).expandToInclude(t.getRect(buy)),
        buyRect.inflate(.5),
      );
      expect(t.getRect(add), addRect);
    }
    expect(minScale, closeTo(AnimatedBuyNowButton.pressedScale, .003));
    expect(maxDx, inInclusiveRange(6, 8));
    await t.pumpAndSettle();
    expect(arrowDx(t), 0);
    expect(buttonScale(t), 1);
    expect(validations, 1);
    // None of the old effects exist.
    expect(find.byIcon(LucideIcons.shoppingBag), findsNothing);
    expect(find.byKey(const ValueKey('buy-preview-motion')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('rapid taps during the motion are one action', (t) async {
    var validations = 0;
    await pumpBar(
      t,
      validate: () {
        validations++;
        return true;
      },
    );
    await t.tap(buy);
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 60));
      await t.tap(buy, warnIfMissed: false);
    }
    await t.pumpAndSettle();
    expect(validations, 1);
    await t.tap(buy);
    await t.pumpAndSettle();
    expect(validations, 2, reason: 'a later deliberate tap acts again');
  });

  testWidgets('rejected selection: no motion', (t) async {
    await pumpBar(t, validate: () => false);
    await t.tap(buy);
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 60));
      expect(arrowDx(t), 0);
      expect(buttonScale(t), 1);
    }
  });

  testWidgets('reduced motion: acts once, nothing moves', (t) async {
    var validations = 0;
    await pumpBar(
      t,
      reducedMotion: true,
      validate: () {
        validations++;
        return true;
      },
    );
    await t.tap(buy);
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 60));
      expect(arrowDx(t), 0);
      expect(buttonScale(t), 1);
    }
    expect(validations, 1);
  });

  for (final scenario in [
    (width: 320.0, scale: 1.0),
    (width: 320.0, scale: 1.5),
    (width: 320.0, scale: 2.0),
    (width: 412.0, scale: 2.0),
  ]) {
    testWidgets('no overflow and stable bar while moving: $scenario', (
      t,
    ) async {
      await pumpBar(
        t,
        validate: () => true,
        width: scenario.width,
        scale: scenario.scale,
      );
      final bar = t.getRect(find.byType(ProductShoppingActions));
      final buyRect = t.getRect(buy);
      final addRect = t.getRect(add);
      expect(buyRect.overlaps(addRect), isFalse);
      await t.tap(buy);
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

      for (var ms = 0; ms <= 400; ms += 40) {
        await t.pump(const Duration(milliseconds: 40));
        expect(t.getRect(find.byType(ProductShoppingActions)), bar);
        expect(t.getSize(buy).width, closeTo(buyRect.width, .5));
        expect(t.getSize(buy).height, closeTo(buyRect.height, .5));
        expect(
          buyRect.inflate(.5).expandToInclude(t.getRect(buy)),
          buyRect.inflate(.5),
        );
        visit(t.binding.rootElement!.renderObject!);
      }
      expect(overflowing, isEmpty);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('disposing mid-motion is safe', (t) async {
    await pumpBar(t, validate: () => true);
    await t.tap(buy);
    await t.pump(const Duration(milliseconds: 100));
    await t.pumpWidget(const MaterialApp(home: Text('Elsewhere')));
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull);
  });

  testWidgets('outside the preview, checkout stays honestly unavailable', (
    t,
  ) async {
    await pumpBar(t);
    expect(t.widget<FilledButton>(buy).onPressed, isNull);
    expect(find.text('Buy Now · Coming soon'), findsOneWidget);
    expect(arrow, findsNothing);
  });
}
