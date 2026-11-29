import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/widgets/primary_auth_button.dart';

const _hero = Key('login_fashion_hero');
const _collage = 'assets/images/auth/fashion_hero_collage.png';

Future<void> _pump(
  WidgetTester tester, {
  required Size size,
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            padding: const EdgeInsets.only(top: 48, bottom: 24),
            textScaler: TextScaler.linear(scale),
          ),
          child: const LoginScreen(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Iterable<String> _assetsIn(WidgetTester tester) => tester
    .widgetList<Image>(find.byType(Image))
    .map((image) => image.image)
    .whereType<AssetImage>()
    .map((image) => image.assetName);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('hero displays the owner-supplied fashion collage', (
    tester,
  ) async {
    await _pump(tester, size: const Size(412, 1100));
    expect(find.byKey(_hero), findsOneWidget);
    expect(_assetsIn(tester), contains(_collage));
    final hero = tester.getRect(find.byKey(_hero));
    expect(hero.height, greaterThan(250));
    expect(hero.width / hero.height, closeTo(819.0 / 1024.0, 0.01));
    expect(
      hero.bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(PrimaryAuthButton)).top),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('branding and actions are visible before entrance timers run', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(theme: AppTheme.light, home: const LoginScreen()),
      ),
    );
    for (final content in [
      find.text('Myoon.'),
      find.byType(PrimaryAuthButton),
    ]) {
      final fades = tester.widgetList<Opacity>(
        find.ancestor(of: content, matching: find.byType(Opacity)),
      );
      expect(fades.every((fade) => fade.opacity == 1), isTrue);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pixel 8 keeps every action and the footer on one screen', (
    tester,
  ) async {
    await _pump(tester, size: const Size(412, 915));
    expect(find.byType(SingleChildScrollView), findsNothing);
    for (final finder in [
      find.text('Continue with Mobile'),
      find.byKey(const Key('login_google_button')),
      find.byKey(const Key('login_email_button')),
      find.text('Privacy Policy'),
    ]) {
      expect(finder.hitTestable(), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('brand copy avoids local or neighbourhood positioning', (
    tester,
  ) async {
    await _pump(tester, size: const Size(412, 1100));
    final copy = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => (t.data ?? t.textSpan?.toPlainText() ?? '').toLowerCase())
        .join(' ');
    for (final word in ['local', 'neighbourhood', 'neighborhood', 'nearby']) {
      expect(copy, isNot(contains(word)), reason: word);
    }
    expect(copy, contains('find your next'));
    expect(copy, contains('discover standout styles'));
  });

  testWidgets('landscape drops the hero and keeps actions in view', (
    tester,
  ) async {
    await _pump(tester, size: const Size(800, 600));
    expect(find.byKey(_hero), findsNothing);
    expect(find.text('Continue with Mobile').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (size, scale) in [
    (const Size(320, 480), 1.0),
    (const Size(360, 640), 1.0),
    (const Size(412, 915), 2.0),
  ]) {
    testWidgets('short or large-text layout scrolls at $size / ${scale}x', (
      tester,
    ) async {
      await _pump(tester, size: size, scale: scale);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      expect(find.byKey(_hero), findsOneWidget);
      await tester.ensureVisible(find.text('Privacy Policy'));
      await tester.pumpAndSettle();
      expect(find.text('Privacy Policy').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
