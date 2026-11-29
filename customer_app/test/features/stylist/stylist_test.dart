import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/navigation/original_bottom_navigation_bar.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/features/stylist/domain/stylist_repository.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/wishlist/presentation/providers/wishlist_provider.dart';
import 'package:wearnow_customer/features/stylist/presentation/stylist_components.dart';
import 'package:wearnow_customer/features/stylist/presentation/stylist_controller.dart';
import 'package:wearnow_customer/features/stylist/presentation/stylist_screen.dart';

class _FakeRepository implements StylistRepository {
  _FakeRepository(this._handler);
  final Future<StylistReply> Function(String prompt) _handler;
  final prompts = <String>[];

  @override
  Future<StylistReply> reply(String prompt) {
    prompts.add(prompt);
    return _handler(prompt);
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  previewCatalogTests();

  Future<ProviderContainer> pump(
    WidgetTester tester,
    StylistRepository repository, {
    ValueChanged<String>? onOpenProduct,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [stylistRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          home: Scaffold(
            body: StylistScreen(onOpenProduct: onOpenProduct ?? (_) {}),
          ),
        ),
      ),
    );
    return ProviderScope.containerOf(
      tester.element(find.byType(StylistScreen)),
    );
  }

  testWidgets('empty state offers prompts and no fabricated results', (
    tester,
  ) async {
    await pump(
      tester,
      _FakeRepository((_) async => const StylistReply(message: 'x')),
    );
    expect(find.text('Find your perfect look'), findsOneWidget);
    expect(find.text('College look'), findsOneWidget);
    expect(find.textContaining('Preview · Recommendations'), findsOneWidget);
    expect(find.text('Available Nearby'), findsNothing);
  });

  testWidgets('suggested prompt shows thinking, then the reply', (
    tester,
  ) async {
    final completer = Completer<StylistReply>();
    final repo = _FakeRepository((_) => completer.future);
    await pump(tester, repo);

    await tester.tap(find.byKey(const ValueKey('stylist-prompt-College look')));
    await tester.pump();
    expect(repo.prompts, ['Can you suggest an outfit for a college event?']);
    expect(find.byKey(const ValueKey('stylist-thinking')), findsOneWidget);
    expect(find.text('College look'), findsOneWidget);

    completer.complete(const StylistReply(message: 'Preview reply'));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('stylist-thinking')), findsNothing);
    expect(find.text('Preview reply'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('stylist-prompt-Casual dresses')),
      findsOneWidget,
    );
  });

  testWidgets('typed prompt sends once, ignores blanks, and New resets', (
    tester,
  ) async {
    final repo = _FakeRepository(
      (_) async => const StylistReply(message: 'ok'),
    );
    final container = await pump(tester, repo);

    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('stylist-send')));
    await tester.pump();
    expect(repo.prompts, isEmpty);

    await tester.enterText(
      find.byKey(const ValueKey('stylist-input')),
      '  blazer  ',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('stylist-send')));
    await tester.pump();
    await tester.pump();
    expect(repo.prompts, ['blazer']);
    expect(container.read(stylistControllerProvider).messages, hasLength(2));

    await tester.tap(find.byKey(const ValueKey('stylist-new-chat')));
    await tester.pump();
    expect(container.read(stylistControllerProvider).isEmpty, isTrue);
    expect(find.text('Find your perfect look'), findsOneWidget);
  });

  testWidgets('failure shows retry which resends without duplicating', (
    tester,
  ) async {
    var calls = 0;
    final repo = _FakeRepository((_) async {
      calls++;
      if (calls == 1) throw StateError('offline');
      return const StylistReply(message: 'Recovered');
    });
    final container = await pump(tester, repo);

    await tester.tap(find.byKey(const ValueKey('stylist-prompt-Office look')));
    await tester.pump();
    await tester.pump();
    expect(
      find.text('Something went wrong. Please try again.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('stylist-retry')));
    await tester.pump();
    await tester.pump();
    expect(find.text('Recovered'), findsOneWidget);
    expect(find.text('What can I wear to the office?'), findsOneWidget);
    expect(container.read(stylistControllerProvider).messages, hasLength(2));
  });

  StylistComposerBorderPainter borderPainter(WidgetTester tester) {
    final customPaint = tester.widget<CustomPaint>(
      find.byKey(const ValueKey('stylist-composer-shell')),
    );
    return customPaint.painter! as StylistComposerBorderPainter;
  }

  testWidgets(
    'composer animates continuously in idle state, loops seamlessly, and sustains rotation for 20+ seconds',
    (tester) async {
      await pump(
        tester,
        _FakeRepository((_) async => const StylistReply(message: 'x')),
      );

      expect(find.byTooltip('Add photo'), findsNothing);
      expect(find.byIcon(LucideIcons.camera), findsNothing);
      expect(find.text('Ask about outfits or styles...'), findsOneWidget);

      final painter = borderPainter(tester);
      // Continuous animation starts immediately when screen opens.
      expect(painter.isAnimating, isTrue);
      expect(painter.highlight, 0.0);

      final initialAngles = List.generate(4, painter.layerAngle);
      expect(initialAngles[0], closeTo(60, 0.01));
      expect(initialAngles[1], closeTo(82, 0.01));
      expect(initialAngles[2], closeTo(70, 0.01));
      expect(initialAngles[3], closeTo(83, 0.01));

      // After 2 seconds with NO interaction, angles have smoothly advanced.
      await tester.pump(const Duration(seconds: 2));
      expect(painter.isAnimating, isTrue);
      expect(painter.highlight, 0.0);
      final twoSecAngles = List.generate(4, painter.layerAngle);
      // Layer 2 (8s cycle) moves 90 degrees: (70 + 90) = 160.
      expect(twoSecAngles[2], closeTo(160.0, 0.5));
      // Layer 1 (11s cycle) moves slower (~65.45 deg): (82 + 65.45) = 147.45.
      expect(twoSecAngles[1], closeTo(147.45, 0.5));
      // Layers move independently at different speeds.
      expect(twoSecAngles[2] - initialAngles[2], isNot(twoSecAngles[1] - initialAngles[1]));

      // After 8 seconds total, Layer 2 completes a seamless 360° loop back to starting angle.
      await tester.pump(const Duration(seconds: 6));
      expect(painter.layerAngle(2), closeTo(70.0, 0.5));

      // Idle rotation continues for at least 20 seconds without stopping.
      await tester.pump(const Duration(seconds: 12));
      expect(painter.isAnimating, isTrue);
      expect(painter.highlight, 0.0);
    },
  );

  testWidgets(
    'focus smoothly increases glow intensity without restarting animation phase, and unfocus preserves rotation',
    (tester) async {
      await pump(
        tester,
        _FakeRepository((_) async => const StylistReply(message: 'x')),
      );

      final painter = borderPainter(tester);
      final input = find.byKey(const ValueKey('stylist-input'));
      final send = find.byKey(const ValueKey('stylist-send'));
      final sendCenter = tester.getCenter(send);

      // Advance rotation by 2 seconds into idle motion.
      await tester.pump(const Duration(seconds: 2));
      final angleBeforeTap = painter.layerAngle(2);

      // Tap to focus: animation continues forward WITHOUT restarting its phase.
      await tester.tap(input);
      await tester.pump();
      expect(painter.isAnimating, isTrue);

      // At 200ms halfway through 400ms focus ramp:
      await tester.pump(const Duration(milliseconds: 200));
      expect(painter.highlight, inExclusiveRange(0.0, 1.0));
      // Angle continued moving forward from angleBeforeTap, never resetting to 70.
      expect(painter.layerAngle(2), isNot(closeTo(angleBeforeTap, 0.01)));
      expect(painter.layerAngle(2), isNot(closeTo(70.0, 0.01)));

      // At 400ms focus ramp completes: full highlight intensity and rotation continues.
      await tester.pump(const Duration(milliseconds: 200));
      expect(painter.highlight, 1.0);
      expect(painter.isAnimating, isTrue);
      expect(tester.getCenter(send), sendCenter);

      // Unfocus: glow gradually reduces, but rotation NEVER freezes.
      final node = tester.widget<TextField>(input).focusNode!;
      node.unfocus();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(painter.highlight, inExclusiveRange(0.0, 1.0));
      expect(painter.isAnimating, isTrue);

      // After 400ms unfocus transition settles back to resting intensity while still rotating.
      await tester.pump(const Duration(milliseconds: 200));
      expect(painter.highlight, 0.0);
      expect(painter.isAnimating, isTrue);

      // Idle rotation continues.
      await tester.pump(const Duration(seconds: 5));
      expect(painter.isAnimating, isTrue);
      expect(painter.highlight, 0.0);
    },
  );

  testWidgets('hover modulates intensity smoothly and send does not interrupt continuous rotation', (
    tester,
  ) async {
    final repo = _FakeRepository((_) async => const StylistReply(message: 'x'));
    await pump(tester, repo);
    final painter = borderPainter(tester);
    final input = find.byKey(const ValueKey('stylist-input'));
    final send = find.byKey(const ValueKey('stylist-send'));

    expect(painter.isAnimating, isTrue);

    // Mouse hover modulates intensity to subtle level (0.25).
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(0, 0));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(input));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(painter.highlight, inInclusiveRange(0.2, 0.45));
    expect(painter.isAnimating, isTrue);

    // Enter text and send: sending never halts the continuous rotation.
    await tester.enterText(input, 'silk scarf');
    await tester.pump();
    await tester.tap(send);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(painter.isAnimating, isTrue);
  });

  testWidgets(
    'composer respects reduced motion and centers a fixed 48dp send button',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            stylistRepositoryProvider.overrideWithValue(
              _FakeRepository((_) async => const StylistReply(message: 'ok')),
            ),
          ],
          child: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              home: Scaffold(body: StylistScreen(onOpenProduct: (_) {})),
            ),
          ),
        ),
      );

      final painter = borderPainter(tester);
      // When reduced motion is requested, continuous rotation is halted.
      expect(painter.isAnimating, isFalse);

      final input = find.byKey(const ValueKey('stylist-input'));
      await tester.tap(input);
      await tester.pump();
      expect(painter.highlight, 1.0);
      expect(painter.isAnimating, isFalse);

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      expect(painter.highlight, 0.0);
      expect(painter.isAnimating, isFalse);

      final send = find.byKey(const ValueKey('stylist-send'));
      final icon = find.descendant(
        of: send,
        matching: find.byIcon(LucideIcons.send),
      );
      expect(tester.getSize(send), const Size.square(48));
      expect(tester.getSize(icon), const Size.square(22));
      expect(tester.getCenter(icon), tester.getCenter(send));
      expect(tester.widget<IconButton>(send).onPressed, isNull);

      await tester.enterText(input, 'linen shirt');
      await tester.pump();
      final button = tester.widget<IconButton>(send);
      expect(button.style?.backgroundColor?.resolve({}), AppColors.primary);
      expect(button.onPressed, isNotNull);
      expect(tester.getCenter(icon), tester.getCenter(send));

      await tester.tap(send);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('linen shirt'), findsOneWidget);
    },
  );

  testWidgets(
    'long conversation and app lifecycle pause/resume preserve composer stability',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 560);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      var turn = 0;
      final repo = _FakeRepository((prompt) async {
        turn++;
        return StylistReply(message: 'Stylist reply #$turn for $prompt');
      });
      final container = await pump(tester, repo);

      for (var i = 1; i <= 8; i++) {
        await container
            .read(stylistControllerProvider.notifier)
            .send('Outfit request number $i for a festive evening');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 260));
      }
      expect(container.read(stylistControllerProvider).messages, hasLength(16));
      expect(tester.takeException(), isNull);

      final painter = borderPainter(tester);
      expect(painter.isAnimating, isTrue);

      // Pause rotation when app lifecycle is inactive.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(painter.isAnimating, isFalse);

      final pausedAngle = painter.layerAngle(0);
      await tester.pump(const Duration(seconds: 1));
      expect(painter.layerAngle(0), pausedAngle);

      // Resume continuous rotation when app is resumed.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(painter.isAnimating, isTrue);

      await tester.pump(const Duration(seconds: 1));
      expect(painter.layerAngle(0), isNot(pausedAngle));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'shared recommendation card fits at 320dp and keeps catalog data and actions',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final source = ProviderContainer();
      addTearDown(source.dispose);
      final reply = await tester.runAsync(
        () => source.read(stylistRepositoryProvider).reply('silk kurta'),
      );
      final result = reply!;
      final product = result.products.first;
      final opened = <String>[];
      final container = await pump(
        tester,
        _FakeRepository((_) async => result),
        onOpenProduct: opened.add,
      );
      final prompt = find.byKey(const ValueKey('stylist-prompt-College look'));
      await tester.ensureVisible(prompt);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(prompt);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ProductCard), findsWidgets);
      expect(find.text(product.name), findsOneWidget);
      expect(find.text(product.money!.formatted), findsOneWidget);
      final card = find.byKey(ValueKey('stylist-product-${product.id}'));
      expect(tester.getSize(card).width, closeTo(193.2, .01));
      final cardData = tester.widget<ProductCard>(card).data;
      expect(cardData.product, same(product.product));
      expect(cardData.money?.unitMinor, product.money?.unitMinor);
      expect(
        cardData.money?.originalUnitMinor,
        product.money?.originalUnitMinor,
      );
      expect(cardData.availability, product.availability);
      Finder heart(String label) =>
          find.descendant(of: card, matching: find.bySemanticsLabel(label));
      final add = heart('Add to wishlist');
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pump();
      expect(container.read(wishlistProvider), contains(product.id));
      expect(opened, isEmpty);
      await tester.tap(heart('Remove from wishlist'));
      await tester.pump();
      expect(container.read(wishlistProvider), isNot(contains(product.id)));
      expect(opened, isEmpty);
      final productName = find.text(product.name);
      await tester.ensureVisible(productName);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(productName);
      expect(opened, [product.id]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'narrow screen with large text and keyboard keeps composer usable',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 560);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetViewInsets);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final repo = _FakeRepository(
        (_) async => const StylistReply(message: 'No matching products.'),
      );
      await pump(tester, repo);
      final input = find.byKey(const ValueKey('stylist-input'));
      await tester.showKeyboard(input);
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.getBottomLeft(input).dy, lessThanOrEqualTo(300));
      final singleLineHeight = tester.getSize(input).height;
      await tester.enterText(
        input,
        'Looking for a breathable pastel cotton kurta outfit for a long summer college event in Chennai',
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(input).height, greaterThan(singleLineHeight));
      expect(tester.getBottomLeft(input).dy, lessThanOrEqualTo(300));
      await tester.enterText(input, 'dresses');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(repo.prompts, ['dresses']);
      expect(find.text('No matching products.'), findsOneWidget);
      expect(find.byType(ProductCard), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('account change clears draft, history and in-flight results', (
    tester,
  ) async {
    final scope =
        NotifierProvider<_TestAccount, ({bool configured, String? id})>(
          _TestAccount.new,
        );
    final lateReply = Completer<StylistReply>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          stylistAccountProvider.overrideWith((ref) => ref.watch(scope)),
          stylistRepositoryProvider.overrideWithValue(
            _FakeRepository((_) => lateReply.future),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(body: StylistScreen(onOpenProduct: (_) {})),
        ),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(StylistScreen)),
    );
    final input = find.byKey(const ValueKey('stylist-input'));
    await tester.enterText(input, 'first account draft');
    container.read(scope.notifier).switchTo('first');
    await tester.pump();
    expect(tester.widget<TextField>(input).controller!.text, isEmpty);
    final request = container
        .read(stylistControllerProvider.notifier)
        .send('private prompt');
    await tester.pump();
    container.read(scope.notifier).switchTo('second');
    await tester.pump();
    lateReply.complete(const StylistReply(message: 'private reply'));
    await request;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(container.read(stylistControllerProvider).isEmpty, isTrue);
    expect(find.text('private prompt'), findsNothing);
    expect(find.text('private reply'), findsNothing);
    expect(find.textContaining('Preview · Recommendations'), findsNothing);
  });
  testWidgets('Stylist tab opens the screen inside the shell', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: CustomerApp()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('debug_explore_home_button')),
    );
    await tester.tap(find.byKey(const Key('debug_explore_home_button')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.byKey(const ValueKey('nav-tab-ai')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(StylistScreen), findsOneWidget);
    expect(
      GoRouterState.of(tester.element(find.byType(StylistScreen))).uri.path,
      '/stylist',
    );
    expect(
      tester
          .widget<OriginalBottomNavigationBar>(
            find.byType(OriginalBottomNavigationBar),
          )
          .currentIndex,
      2,
    );
    expect(tester.takeException(), isNull);
  });
}

class _TestAccount extends Notifier<({bool configured, String? id})> {
  @override
  ({bool configured, String? id}) build() => (configured: false, id: null);

  void switchTo(String id) => state = (configured: true, id: id);
}

void previewCatalogTests() {
  test('configured catalog mode never falls back to demo products', () async {
    final container = ProviderContainer(
      overrides: [
        stylistAccountProvider.overrideWithValue((
          configured: true,
          id: 'customer',
        )),
      ],
    );
    addTearDown(container.dispose);
    expect(container.read(stylistPreviewProvider), isFalse);
    final reply = await container
        .read(stylistRepositoryProvider)
        .reply('silk kurta');
    expect(reply.products, isEmpty);
    expect(reply.message, contains('loaded catalog'));
  });

  test(
    'local matching preserves exact INR budgets and catalog identifiers',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final reply = await container
          .read(stylistRepositoryProvider)
          .reply('Can you suggest an outfit for a college event under ₹2,000?');
      expect(reply.products, isNotEmpty);
      expect(
        reply.products.every(
          (item) =>
              item.product.isDemoData &&
              item.money!.currency == 'INR' &&
              item.money!.unitMinor < 200000,
        ),
        isTrue,
      );
    },
  );
  test(
    'preview repository finds demo catalog pieces for every suggested prompt',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final repo = container.read(stylistRepositoryProvider);
      for (final prompt in [
        'Silk kurta',
        'Find streetwear',
        'Style my jacket',
        'Evening saree',
      ]) {
        final reply = await repo.reply(prompt);
        expect(reply.products, isNotEmpty, reason: prompt);
        expect(reply.products.length, lessThanOrEqualTo(4));
      }
      final none = await repo.reply('zzzz qqqq');
      expect(none.products, isEmpty);
      expect(none.message, contains('No demo catalog pieces matched'));
    },
  );
}
