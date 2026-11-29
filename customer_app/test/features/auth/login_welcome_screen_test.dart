import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/widgets/legal_text.dart';
import 'package:wearnow_customer/features/auth/presentation/widgets/primary_auth_button.dart';
import 'package:flutter_svg/flutter_svg.dart';

Widget _buildTestApp({GoRouter? router}) {
  final defaultRouter =
      router ??
      GoRouter(
        initialLocation: '/login',
        routes: [
          GoRoute(
            path: '/login',
            builder: (context, state) => const LoginScreen(),
            routes: [
              GoRoute(
                path: 'phone',
                builder: (context, state) =>
                    const Scaffold(body: Text('Phone Login Target')),
              ),
              GoRoute(
                path: 'email',
                builder: (context, state) =>
                    const Scaffold(body: Text('Email Login Target')),
              ),
            ],
          ),
        ],
      );

  return ProviderScope(
    child: MaterialApp.router(
      theme: AppTheme.light,
      routerConfig: defaultRouter,
    ),
  );
}

void main() {
  group('LoginScreen UI Elements', () {
    testWidgets(
      'renders all primary branding, headers, buttons and legal text',
      (tester) async {
        await tester.pumpWidget(_buildTestApp());
        await tester.pumpAndSettle();

        expect(find.text('Myoon.'), findsOneWidget);
        expect(find.text('Find Your Next'), findsOneWidget);
        expect(find.text('Favourite Look'), findsOneWidget);
        expect(
          find.text(
            'Discover standout styles, fresh finds, and everyday favourites, '
            'all in one place.',
          ),
          findsOneWidget,
        );
        // The default 800x600 test window is landscape, where the decorative
        // hero is dropped; portrait coverage is in login_reference_hero_test.
        expect(find.byKey(const Key('login_fashion_hero')), findsNothing);

        expect(find.byType(PrimaryAuthButton), findsOneWidget);
        expect(find.text('Continue with Mobile'), findsOneWidget);
        expect(find.byIcon(Icons.phone_rounded), findsOneWidget);

        expect(find.text('or continue with'), findsOneWidget);

        // Only providers the app supports: Google and Email, no Apple.
        expect(find.byTooltip('Continue with Email'), findsOneWidget);
        expect(find.byTooltip('Continue with Google'), findsOneWidget);
        expect(find.byTooltip('Continue with Apple'), findsNothing);
        expect(find.byType(SvgPicture), findsOneWidget);

        expect(find.byType(LegalText), findsOneWidget);
        expect(
          find.textContaining('By continuing, you agree to our'),
          findsOneWidget,
        );
        expect(find.text('Terms of Service'), findsOneWidget);
        expect(find.text('Privacy Policy'), findsOneWidget);
      },
    );

    testWidgets('tapping Continue with Mobile navigates to /login/phone', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Continue with Mobile'));

      await tester.pumpAndSettle();

      await tester.tap(find.text('Continue with Mobile'));
      await tester.pumpAndSettle();

      expect(find.text('Phone Login Target'), findsOneWidget);
    });

    testWidgets('tapping Continue with Email navigates to /login/email', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('login_email_button')));

      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('login_email_button')));
      await tester.pumpAndSettle();

      expect(find.text('Email Login Target'), findsOneWidget);
    });

    testWidgets('tapping Continue with Google shows preview mode snackbar', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('login_google_button')));

      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('login_google_button')));
      // Pump past debounce/delay
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Google Sign-In is preview-only. Backend authentication is not connected at this stage.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('tapping Terms of Service opens preview dialog', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Terms of Service'));

      await tester.pumpAndSettle();

      await tester.tap(find.text('Terms of Service'));
      await tester.pumpAndSettle();

      expect(find.text('Terms of Service'), findsWidgets);
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('tapping Privacy Policy opens preview dialog', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Privacy Policy'));

      await tester.pumpAndSettle();

      await tester.tap(find.text('Privacy Policy'));
      await tester.pumpAndSettle();

      expect(find.text('Privacy Policy'), findsWidgets);
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  group('LoginScreen Responsive Layout', () {
    for (final size in [
      const Size(412, 915), // Pixel 8
      const Size(360, 640), // Compact Android
      const Size(320, 480), // Small screen
      const Size(640, 360), // Landscape
    ]) {
      for (final scale in [1.0, 1.5, 2.0]) {
        testWidgets('renders cleanly at $size with text scale $scale', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = size;
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPhysicalSize);

          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp.router(
                theme: AppTheme.light,
                routerConfig: GoRouter(
                  initialLocation: '/login',
                  routes: [
                    GoRoute(
                      path: '/login',
                      builder: (context, state) => MediaQuery(
                        data: MediaQueryData(
                          size: size,
                          textScaler: TextScaler.linear(scale),
                        ),
                        child: const LoginScreen(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(LoginScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
