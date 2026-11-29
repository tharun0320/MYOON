import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/widgets/animated_text_link.dart';
import 'package:wearnow_customer/features/auth/presentation/widgets/primary_auth_button.dart';
import 'package:wearnow_customer/shared/widgets/entrance_transition.dart';

Future<void> _pumpWelcome(
  WidgetTester tester, {
  Size size = const Size(412, 915),
  double scale = 1,
  bool reducedMotion = false,
  LoginScreen screen = const LoginScreen(),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final router = GoRouter(
    initialLocation: '/login',
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => MediaQuery(
          data: MediaQueryData(
            size: size,
            padding: const EdgeInsets.only(top: 48, bottom: 24),
            textScaler: TextScaler.linear(scale),
            disableAnimations: reducedMotion,
          ),
          child: screen,
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _legalButton(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byType(AnimatedTextLink),
);

void main() {
  testWidgets('wordmark text and accessible name are configurable', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pumpWelcome(
      tester,
      screen: const LoginScreen(appName: 'Future Brand'),
    );

    expect(find.text('Future Brand.'), findsOneWidget);
    expect(find.bySemanticsLabel('Future Brand'), findsOneWidget);
    expect(find.text('Find Your Next'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('Pixel 8 keeps aligned actions and the entire footer visible', (
    tester,
  ) async {
    await _pumpWelcome(tester);
    final primary = tester.getRect(find.byType(PrimaryAuthButton));
    final google = tester.getRect(find.byKey(const Key('login_google_button')));
    final email = tester.getRect(find.byKey(const Key('login_email_button')));
    for (final circle in [google, email]) {
      expect(circle.width, greaterThanOrEqualTo(48));
      expect(circle.height, circle.width);
      expect(circle.top, greaterThan(primary.bottom));
    }
    // One row, centred under the primary action.
    expect(google.top, email.top);
    expect(
      (google.left + email.right) / 2,
      moreOrLessEquals(primary.center.dx, epsilon: 1),
    );
    expect(
      tester.getRect(find.byKey(const Key('login_fashion_hero'))).bottom,
      lessThanOrEqualTo(primary.top),
    );
    expect(primary.height, greaterThanOrEqualTo(56));
    expect(find.text('Continue with Mobile').hitTestable(), findsOneWidget);
    expect(find.text('Terms of Service').hitTestable(), findsOneWidget);
    expect(find.text('Privacy Policy').hitTestable(), findsOneWidget);
    expect(
      tester.getBottomRight(_legalButton('Privacy Policy')).dy,
      lessThanOrEqualTo(915 - 24),
    );
  });

  testWidgets(
    'original inline legal paragraph keeps readable links and semantics',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpWelcome(tester);
      for (final label in ['Terms of Service', 'Privacy Policy']) {
        expect(find.text(label).hitTestable(), findsOneWidget);
        final text = tester.widget<Text>(find.text(label));
        final contrast =
            (AppColors.background.computeLuminance() + 0.05) /
            (text.style!.color!.computeLuminance() + 0.05);
        expect(contrast, greaterThanOrEqualTo(4.5));
      }
      final body = tester.widget<Text>(
        find.textContaining('By continuing, you agree to our'),
      );
      final bodyContrast =
          (AppColors.background.computeLuminance() + 0.05) /
          (body.textSpan!.style!.color!.computeLuminance() + 0.05);
      expect(bodyContrast, greaterThanOrEqualTo(4.5));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    },
  );

  testWidgets('legal links activate with the keyboard', (tester) async {
    await _pumpWelcome(tester);
    for (final label in ['Terms of Service', 'Privacy Policy']) {
      Focus.of(tester.element(find.text(label))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('dragging away from a legal link cancels activation', (
    tester,
  ) async {
    await _pumpWelcome(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(_legalButton('Terms of Service')),
    );
    await gesture.moveBy(const Offset(0, -100));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('reduced motion bypasses entrance and legal press transforms', (
    tester,
  ) async {
    await _pumpWelcome(tester, reducedMotion: true);
    for (final opacity in tester.widgetList<Opacity>(
      find.descendant(
        of: find.byType(EntranceTransition),
        matching: find.byType(Opacity),
      ),
    )) {
      expect(opacity.opacity, 1);
    }
    final gesture = await tester.startGesture(
      tester.getCenter(_legalButton('Terms of Service')),
    );
    await tester.pump(const Duration(milliseconds: 60));
    for (final opacity in tester.widgetList<Opacity>(
      find.descendant(
        of: find.byType(AnimatedTextLink),
        matching: find.byType(Opacity),
      ),
    )) {
      expect(opacity.opacity, 1);
    }
    for (final transform in tester.widgetList<Transform>(
      find.descendant(
        of: find.byType(AnimatedTextLink),
        matching: find.byType(Transform),
      ),
    )) {
      expect(transform.transform.getMaxScaleOnAxis(), 1);
    }
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(320, 480), const Size(412, 915)]) {
    for (final scale in [2.0, 3.0]) {
      testWidgets(
        'original labels and legal links remain reachable at $size / $scale',
        (tester) async {
          await _pumpWelcome(tester, size: size, scale: scale);
          final context = tester.element(find.byType(LoginScreen));
          expect(MediaQuery.textScalerOf(context).scale(10), scale * 10);
          final text = tester.widget<Text>(find.text('Continue with Mobile'));
          expect(text.maxLines, isNull);
          await tester.ensureVisible(find.text('Continue with Mobile'));
          await tester.pumpAndSettle();
          expect(
            find.text('Continue with Mobile').hitTestable(),
            findsOneWidget,
          );
          for (final key in ['login_google_button', 'login_email_button']) {
            await tester.ensureVisible(find.byKey(Key(key)));
            await tester.pumpAndSettle();
            expect(find.byKey(Key(key)).hitTestable(), findsOneWidget);
          }
          await tester.ensureVisible(_legalButton('Privacy Policy'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Privacy Policy'));
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
