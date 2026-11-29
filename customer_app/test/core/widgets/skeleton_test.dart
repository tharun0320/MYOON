import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/widgets/feedback/skeleton.dart';

void main() {
  Future<void> mount(
    WidgetTester t,
    Widget child, {
    bool reduceMotion = false,
  }) => t.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: Scaffold(body: child),
      ),
    ),
  );

  double opacity(WidgetTester t) => t
      .widget<FadeTransition>(
        find.descendant(
          of: find.byType(Skeleton),
          matching: find.byType(FadeTransition),
        ),
      )
      .opacity
      .value;

  testWidgets('the placeholder breathes slowly, announced once', (t) async {
    await mount(
      t,
      const Skeleton(
        label: 'Loading your cart',
        child: SkeletonBlock(width: 80, height: 20),
      ),
    );
    final start = opacity(t);
    await t.pump(const Duration(milliseconds: 550));
    expect(opacity(t), isNot(closeTo(start, .01)));
    expect(find.bySemanticsLabel('Loading your cart'), findsOneWidget);
    // Ends the repeating pulse before the test closes.
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('reduced motion holds the placeholder still', (t) async {
    await mount(
      t,
      const Skeleton(child: SkeletonBlock(width: 80, height: 20)),
      reduceMotion: true,
    );
    final start = opacity(t);
    await t.pump(const Duration(milliseconds: 550));
    expect(opacity(t), start);
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('blocks use rounded Soft Lavender shapes', (t) async {
    await mount(
      t,
      const Column(
        children: [
          SkeletonBlock(width: 40, height: 40, circle: true),
          SkeletonBlock(width: 120, height: 14, radius: 7),
        ],
      ),
    );
    final boxes = t
        .widgetList<Container>(find.byType(Container))
        .map((c) => c.decoration as BoxDecoration)
        .toList();
    expect(boxes.first.shape, BoxShape.circle);
    expect(boxes.last.borderRadius, BorderRadius.circular(7));
    expect(boxes.every((d) => d.color == SkeletonBlock.color), isTrue);
  });

  testWidgets('switcher cross-fades skeleton to content in 200 ms', (t) async {
    final loading = ValueNotifier(true);
    await mount(
      t,
      ValueListenableBuilder<bool>(
        valueListenable: loading,
        builder: (_, value, _) => SkeletonSwitcher(
          loading: value,
          skeleton: const Text('skeleton'),
          child: const Text('content'),
        ),
      ),
    );
    loading.value = false;
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('skeleton'), findsOneWidget);
    expect(find.text('content'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 120));
    expect(find.text('skeleton'), findsNothing);
    expect(find.text('content'), findsOneWidget);
  });

  testWidgets('switcher swaps instantly with reduced motion', (t) async {
    final loading = ValueNotifier(true);
    await mount(
      t,
      ValueListenableBuilder<bool>(
        valueListenable: loading,
        builder: (_, value, _) => SkeletonSwitcher(
          loading: value,
          skeleton: const Text('skeleton'),
          child: const Text('content'),
        ),
      ),
      reduceMotion: true,
    );
    loading.value = false;
    await t.pump();
    await t.pump();
    expect(find.text('skeleton'), findsNothing);
    expect(find.text('content'), findsOneWidget);
  });
}
