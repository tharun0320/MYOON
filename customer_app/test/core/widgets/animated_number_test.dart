import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/commerce/commerce_models.dart';
import 'package:wearnow_customer/core/theme/app_motion.dart';
import 'package:wearnow_customer/core/widgets/animated_number.dart';

Money inr(int paise) => Money(currency: 'INR', unitMinor: paise);

void main() {
  final rolling = find.descendant(
    of: find.byType(AnimatedNumber),
    matching: find.byType(FractionalTranslation),
  );

  Future<ValueNotifier<Widget Function()>> mount(
    WidgetTester t,
    Widget Function() build, {
    bool reduceMotion = false,
  }) async {
    final builder = ValueNotifier(build);
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduceMotion),
          child: Scaffold(
            body: Center(
              child: ValueListenableBuilder(
                valueListenable: builder,
                builder: (_, b, _) => b(),
              ),
            ),
          ),
        ),
      ),
    );
    return builder;
  }

  testWidgets('money keeps Indian rupee grouping from paise', (t) async {
    await mount(t, () => AnimatedNumber.money(inr(12345678)));
    expect(find.text('₹1,23,456.78'), findsOneWidget);
    expect(rolling, findsNothing);
  });

  testWidgets('a change rolls only the changed digits for 200 ms', (t) async {
    final b = await mount(t, () => AnimatedNumber.money(inr(349900)));
    b.value = () => AnimatedNumber.money(inr(699800));
    await t.pump();
    await t.pump(Duration.zero);
    await t.pump(const Duration(milliseconds: 100));
    // "₹3,499" → "₹6,998": the rupee sign and comma stay still.
    expect(rolling, findsWidgets);
    final moving = find.descendant(of: rolling, matching: find.byType(Text));
    final glyphs = moving.evaluate().map((e) => (e.widget as Text).data);
    expect(glyphs, isNot(contains('₹')));
    expect(glyphs, isNot(contains(',')));
    // The final value already defines the layout size (no jump).
    expect(find.text('₹6,998'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 101));
    await t.pump();
    expect(rolling, findsNothing);
    expect(AppMotion.standard, const Duration(milliseconds: 200));
  });

  testWidgets('direction follows the value: up for more, down for less', (
    t,
  ) async {
    Offset newDigitStart(WidgetTester t) {
      final translations = t
          .widgetList<FractionalTranslation>(rolling)
          .map((w) => w.translation)
          .toList();
      return translations.last; // the incoming digit
    }

    final b = await mount(t, () => AnimatedNumber.count(1));
    b.value = () => AnimatedNumber.count(2);
    await t.pump();
    await t.pump(Duration.zero);
    await t.pump(const Duration(milliseconds: 1));
    expect(newDigitStart(t).dy, greaterThan(0)); // enters from below
    await t.pumpAndSettle();
    b.value = () => AnimatedNumber.count(1);
    await t.pump();
    await t.pump(Duration.zero);
    await t.pump(const Duration(milliseconds: 1));
    expect(newDigitStart(t).dy, lessThan(0)); // enters from above
    await t.pumpAndSettle();
  });

  testWidgets('unchanged values never animate', (t) async {
    final b = await mount(t, () => AnimatedNumber.count(3, suffix: ' items'));
    b.value = () => AnimatedNumber.count(3, suffix: ' items');
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    expect(rolling, findsNothing);
    expect(find.text('3 items'), findsOneWidget);
  });

  testWidgets('reduced motion swaps instantly', (t) async {
    final b = await mount(t, () => AnimatedNumber.count(1), reduceMotion: true);
    b.value = () => AnimatedNumber.count(2);
    await t.pump();
    expect(rolling, findsNothing);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('rapid updates settle on the latest value', (t) async {
    final b = await mount(t, () => AnimatedNumber.count(1));
    for (var n = 2; n <= 6; n++) {
      b.value = () => AnimatedNumber.count(n);
      await t.pump(const Duration(milliseconds: 30));
    }
    await t.pumpAndSettle();
    expect(find.text('6'), findsOneWidget);
    expect(rolling, findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('a shorter value never overflows its box mid-roll', (t) async {
    final b = await mount(
      t,
      () => SizedBox(width: 120, child: AnimatedNumber.money(inr(1000000))),
    );
    b.value = () =>
        SizedBox(width: 120, child: AnimatedNumber.money(inr(999900)));
    await t.pump();
    await t.pump(const Duration(milliseconds: 80));
    expect(t.takeException(), isNull);
    await t.pumpAndSettle();
    expect(find.text('₹9,999'), findsOneWidget);
  });
}
