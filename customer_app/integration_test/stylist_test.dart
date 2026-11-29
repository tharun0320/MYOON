import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:wearnow_customer/app/navigation/original_bottom_navigation_bar.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/stylist/presentation/stylist_components.dart';
import 'package:wearnow_customer/features/stylist/presentation/stylist_screen.dart';
import 'package:wearnow_customer/main.dart' as entry;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets('Pixel 8 opens Stylist, chats, saves and opens catalog details', (
    tester,
  ) async {
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> shot(String name) async {
      await settle();
      expect(tester.takeException(), isNull);
      debugPrint('STYLIST_CAPTURE:$name');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 4)),
      );
    }

    void reportFrameTiming(String label, List<FrameTiming> frames) {
      final stamps = frames
          .map((frame) => frame.timestampInMicroseconds(FramePhase.vsyncStart))
          .toList();
      if (stamps.length < 2) {
        debugPrint('STYLIST_TIMING:$label frames=${stamps.length}');
        return;
      }
      final span = stamps.last - stamps.first;
      final fps = (stamps.length - 1) * 1000000 / span;
      final gaps = [
        for (var i = 1; i < stamps.length; i++) stamps[i] - stamps[i - 1],
      ]..sort();
      final p95 = gaps[(gaps.length * 0.95).ceil() - 1] / 1000;
      debugPrint(
        'STYLIST_TIMING:$label frames=${frames.length} fps=${fps.toStringAsFixed(1)} '
        'p95_gap_ms=${p95.toStringAsFixed(1)} max_gap_ms=${(gaps.last / 1000).toStringAsFixed(1)}',
      );
    }

    await entry.main();
    await settle();
    final preview = find.byKey(const Key('debug_explore_home_button'));
    await tester.ensureVisible(preview);
    await tester.tap(preview);
    await settle();
    expect(find.byType(HomeScreen), findsOneWidget);

    const id = 'prod-chennai-01';
    final homeCard = find.descendant(
      of: find.byType(HomeScreen),
      matching: find.byWidgetPredicate(
        (widget) => widget is ProductCard && widget.data.product.id == id,
      ),
    );
    await tester.ensureVisible(homeCard);
    await settle();
    final homeSize = tester.getSize(homeCard);
    await shot('01_home_reference');

    final tab = find.byKey(const ValueKey('nav-tab-ai'));
    await tester.tap(tab);
    await settle();
    final stylist = find.byType(StylistScreen);
    expect(stylist, findsOneWidget);
    expect(
      tester
          .widget<OriginalBottomNavigationBar>(
            find.byType(OriginalBottomNavigationBar),
          )
          .currentIndex,
      2,
    );
    expect(find.text('AI Stylist'), findsOneWidget);
    expect(find.text('Find your perfect look'), findsOneWidget);
    expect(find.byTooltip('Add photo'), findsNothing);
    expect(find.byIcon(LucideIcons.camera), findsNothing);

    final shell = find.byKey(const ValueKey('stylist-composer-shell'));
    StylistComposerBorderPainter painter() =>
        tester.widget<CustomPaint>(shell).painter!
            as StylistComposerBorderPainter;
    expect(painter().highlight, 0.0);
    final send = find.byKey(const ValueKey('stylist-send'));
    final plane = find.descendant(
      of: send,
      matching: find.byIcon(LucideIcons.send),
    );
    expect(tester.getSize(send), const Size.square(48));
    expect(tester.getSize(plane), const Size.square(22));
    expect(tester.getCenter(plane), tester.getCenter(send));

    await shot('01_composer_resting');

    final input = find.byKey(const ValueKey('stylist-input'));
    final restAngles = List.generate(4, painter().layerAngle);
    final sendCenter = tester.getCenter(send);
    Future<void> waitForFrame(Duration duration) async {
      await tester.runAsync(() => Future<void>.delayed(duration));
      await tester.pump();
    }

    final frames = <FrameTiming>[];
    final captureFrames = frames.addAll;
    final scheduler = SchedulerBinding.instance;
    scheduler.addTimingsCallback(captureFrames);
    try {
      debugPrint('STYLIST_RECORD_START');
      await waitForFrame(const Duration(milliseconds: 850));
      expect(painter().isAnimating, isTrue);
      await tester.tap(input);
      await waitForFrame(const Duration(milliseconds: 300));
      expect(painter().isAnimating, isTrue);
      debugPrint('STYLIST_CAPTURE:02_composer_focus_start');

      // Hide the keyboard for a clear view of the border while keeping focus.
      await waitForFrame(const Duration(milliseconds: 450));
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      await waitForFrame(const Duration(milliseconds: 1200));
      expect(painter().highlight, 1.0);
      expect(List.generate(4, painter().layerAngle), isNot(restAngles));
      debugPrint('STYLIST_CAPTURE:03_composer_focus_halfway');

      await waitForFrame(const Duration(milliseconds: 2300));
      expect(painter().highlight, 1.0);
      expect(painter().isAnimating, isTrue);
      expect(tester.getCenter(send), sendCenter);
      debugPrint('STYLIST_CAPTURE:04_composer_focused');
      await waitForFrame(const Duration(milliseconds: 900));

      final node = tester.widget<TextField>(input).focusNode!;
      node.unfocus();
      await waitForFrame(const Duration(milliseconds: 200));
      debugPrint('STYLIST_CAPTURE:05_composer_blur');
      await waitForFrame(const Duration(milliseconds: 500));
      expect(painter().highlight, 0.0);
      expect(painter().isAnimating, isTrue);
      debugPrint('STYLIST_RECORD_STOP');
      reportFrameTiming('focus_and_blur', frames);
    } finally {
      scheduler.removeTimingsCallback(captureFrames);
    }

    await waitForFrame(const Duration(seconds: 1));
    await tester.enterText(input, 'kurta');
    await tester.pump(const Duration(milliseconds: 300));
    await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    await settle();
    expect(tester.widget<IconButton>(send).onPressed, isNotNull);
    final sendRect = tester.getRect(send);
    final ratio = tester.view.devicePixelRatio;
    debugPrint(
      'STYLIST_SEND_RECT:${(sendRect.left * ratio).round()},${(sendRect.top * ratio).round()},${(sendRect.width * ratio).round()}',
    );
    await shot('07_send_enabled');
    await tester.tap(send);
    await settle();
    await waitForFrame(const Duration(seconds: 1));
    expect(painter().highlight, 0.0);
    expect(find.text('kurta'), findsOneWidget);
    expect(find.byType(ProductCard), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('stylist-new-chat')));
    await settle();
    await tester.tap(find.byKey(const ValueKey('stylist-prompt-College look')));
    await settle();
    expect(
      find.text('Can you suggest an outfit for a college event?'),
      findsOneWidget,
    );
    final cards = find.descendant(
      of: stylist,
      matching: find.byType(ProductCard),
    );
    expect(cards, findsNWidgets(3));
    final card = find.byKey(const ValueKey('stylist-product-$id'));
    final stylistSize = tester.getSize(card);
    expect(stylistSize.width, closeTo(homeSize.width, .01));
    expect(stylistSize.height, closeTo(homeSize.height, .01));
    await shot('04_recommendations');

    Finder heart(String label) =>
        find.descendant(of: card, matching: find.bySemanticsLabel(label));
    final add = heart('Add to wishlist');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pump();
    expect(heart('Remove from wishlist'), findsOneWidget);
    expect(find.byType(ProductDetailsScreen), findsNothing);
    await tester.tap(heart('Remove from wishlist'));
    await tester.pump();
    expect(add, findsOneWidget);

    final carousel = find.byKey(const ValueKey('stylist-products'));
    final thirdCard = cards.last;
    final beforeSwipe = tester.getTopLeft(thirdCard).dx;
    await tester.drag(carousel, const Offset(-250, 0));
    await settle();
    expect(tester.getTopLeft(thirdCard).dx, lessThan(beforeSwipe));
    await shot('05_carousel_scrolled');

    final name = tester.widget<ProductCard>(card).data.product.name;
    final details = find.descendant(of: card, matching: find.text(name));
    await tester.ensureVisible(details);
    await tester.tap(details);
    await settle();
    expect(find.byType(ProductDetailsScreen), findsOneWidget);
    expect(find.text(name), findsWidgets);
    await shot('06_product_details');
    Navigator.of(tester.element(find.byType(ProductDetailsScreen))).pop();
    await settle();
    expect(stylist, findsOneWidget);
    expect(
      find.text('Can you suggest an outfit for a college event?'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('nav-tab-home')));
    await settle();
    expect(find.byType(HomeScreen), findsOneWidget);
    await tester.tap(tab);
    await settle();
    expect(stylist, findsOneWidget);
    expect(
      find.text('Can you suggest an outfit for a college event?'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
