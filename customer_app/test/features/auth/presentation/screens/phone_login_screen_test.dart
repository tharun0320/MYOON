import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/phone_login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/otp_verification_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/widgets/auth_flow_chrome.dart';
import 'package:wearnow_customer/features/auth/presentation/widgets/phone_field.dart';
import 'package:wearnow_customer/features/auth/presentation/widgets/primary_auth_button.dart';

Widget _buildTestApp({
  String initialLocation = '/login/phone',
  GoRouter? router,
}) {
  final defaultRouter =
      router ??
      GoRouter(
        initialLocation: initialLocation,
        routes: [
          GoRoute(
            path: '/login',
            builder: (context, state) =>
                const Scaffold(body: Text('Welcome Screen')),
            routes: [
              GoRoute(
                path: 'phone',
                builder: (context, state) => const PhoneLoginScreen(),
              ),
              GoRoute(
                path: 'otp',
                builder: (context, state) {
                  final phone = state.uri.queryParameters['phone'] ?? '';
                  return Scaffold(body: Text('OTP Screen Target: $phone'));
                },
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
  group('PhoneLoginScreen UI Rendering & Initial State', () {
    testWidgets('renders all expected widgets and initial disabled state', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();

      expect(find.byType(PhoneLoginScreen), findsOneWidget);
      expect(find.byType(AuthTwoToneTitle), findsOneWidget);
      expect(find.text('Enter your\nmobile number'), findsOneWidget);
      expect(
        find.text('We’ll send you a verification code on this number.'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Step 1 of 3'), findsOneWidget);
      // Only +91 is supported, so there is no country dropdown affordance.
      expect(find.byIcon(Icons.keyboard_arrow_down), findsNothing);
      expect(find.byKey(const Key('phone_keypad')), findsOneWidget);

      expect(find.byType(PhoneField), findsOneWidget);
      expect(find.text('🇮🇳'), findsOneWidget);
      expect(find.text('+91'), findsOneWidget);
      expect(find.text('98765 43210'), findsOneWidget);

      // Back button
      expect(find.byTooltip('Back to welcome'), findsOneWidget);

      // Submit button is disabled initially
      final buttonFinder = find.byType(PrimaryAuthButton);
      expect(buttonFinder, findsOneWidget);
      expect(find.text('Send OTP'), findsOneWidget);
      final primaryButton = tester.widget<PrimaryAuthButton>(buttonFinder);
      expect(primaryButton.disabled, isTrue);
    });

    testWidgets('back button pops to previous screen', (tester) async {
      final router = GoRouter(
        initialLocation: '/login',
        routes: [
          GoRoute(
            path: '/login',
            builder: (context, state) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => context.push('/login/phone'),
                  child: const Text('Go to Phone'),
                ),
              ),
            ),
            routes: [
              GoRoute(
                path: 'phone',
                builder: (context, state) => const PhoneLoginScreen(),
              ),
            ],
          ),
        ],
      );

      await tester.pumpWidget(_buildTestApp(router: router));
      await tester.pumpAndSettle();

      // Navigate to phone
      await tester.tap(find.text('Go to Phone'));
      await tester.pumpAndSettle();
      expect(find.byType(PhoneLoginScreen), findsOneWidget);

      // Tap back button
      await tester.tap(find.byTooltip('Back to welcome'));
      await tester.pumpAndSettle();
      expect(find.text('Go to Phone'), findsOneWidget);
    });
  });

  group('PhoneLoginScreen Validation & User Input', () {
    testWidgets('keeps digits only and caps the number at ten digits', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();

      final inputFinder = find.byType(TextField);
      await tester.enterText(inputFinder, 'abc!@#98765xyz43210extra999');
      await tester.pumpAndSettle();

      // Digits only, capped at the ten-digit Indian mobile length.
      expect(find.text('9876543210'), findsOneWidget);
      final primaryButton = tester.widget<PrimaryAuthButton>(
        find.byType(PrimaryAuthButton),
      );
      expect(primaryButton.disabled, isFalse);
    });

    testWidgets('normalises a pasted number with its country code', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();

      final inputFinder = find.byType(TextField);
      await tester.enterText(inputFinder, '+91 98765 43210');
      await tester.pumpAndSettle();

      expect(find.text('9876543210'), findsOneWidget);
    });

    testWidgets('shows error for invalid starting digit on blur or submit', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();

      final inputFinder = find.byType(TextField);
      await tester.enterText(inputFinder, '5876543210');
      await tester.pumpAndSettle();

      // The button remains disabled for invalid start digit
      final primaryButton = tester.widget<PrimaryAuthButton>(
        find.byType(PrimaryAuthButton),
      );
      expect(primaryButton.disabled, isTrue);

      // Trigger submit via field submission
      FocusScope.of(tester.element(find.byType(TextField))).unfocus();
      await tester.pumpAndSettle();

      expect(find.text('Enter a valid mobile number'), findsOneWidget);
    });

    testWidgets('shows error for incomplete short number on blur', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();

      final inputFinder = find.byType(TextField);
      await tester.enterText(inputFinder, '98765');
      await tester.pumpAndSettle();

      // Trigger submit
      FocusScope.of(tester.element(find.byType(TextField))).unfocus();
      await tester.pumpAndSettle();

      expect(find.text('Enter a valid mobile number'), findsOneWidget);

      // Typing more clears the error
      await tester.enterText(inputFinder, '9876543210');
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid mobile number'), findsNothing);
    });

    testWidgets('erasing the original field disables submit', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();

      final inputFinder = find.byType(TextField);
      await tester.enterText(inputFinder, '9876543210');
      await tester.pumpAndSettle();

      await tester.enterText(inputFinder, '');
      await tester.pumpAndSettle();

      expect(find.text('9876543210'), findsNothing);
      final primaryButton = tester.widget<PrimaryAuthButton>(
        find.byType(PrimaryAuthButton),
      );
      expect(primaryButton.disabled, isTrue);
    });
  });

  group('PhoneLoginScreen keypad', () {
    Future<void> press(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(ValueKey('keypad-$key')));
      await tester.pump();
    }

    String fieldText(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;

    testWidgets('digits, delete and long-press clear edit the one field', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();

      for (final d in '98765'.split('')) {
        await press(tester, d);
      }
      expect(fieldText(tester), '98765');
      await press(tester, 'delete');
      expect(fieldText(tester), '9876');
      await tester.longPress(find.byKey(const ValueKey('keypad-delete')));
      await tester.pump();
      expect(fieldText(tester), '');
    });

    testWidgets('stops at ten digits and enables Send OTP only when valid', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();

      for (final d in '987654321099'.split('')) {
        await press(tester, d);
      }
      expect(fieldText(tester), '9876543210');
      expect(
        tester
            .widget<PrimaryAuthButton>(find.byType(PrimaryAuthButton))
            .disabled,
        isFalse,
      );
    });

    testWidgets(
      'a complete number with an invalid lead digit shows the error',
      (tester) async {
        await tester.pumpWidget(_buildTestApp());
        await tester.pumpAndSettle();

        for (final d in '5876543210'.split('')) {
          await press(tester, d);
        }
        expect(find.text('Enter a valid mobile number'), findsOneWidget);
        expect(
          tester
              .widget<PrimaryAuthButton>(find.byType(PrimaryAuthButton))
              .disabled,
          isTrue,
        );
        await press(tester, 'delete');
        expect(find.text('Enter a valid mobile number'), findsNothing);
      },
    );

    testWidgets('the field never asks for the system keyboard', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.keyboardType, TextInputType.none);
      expect(
        field.autofillHints,
        contains(AutofillHints.telephoneNumberNational),
      );
    });

    testWidgets('keys expose accessible labels', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('7'), findsOneWidget);
      expect(find.bySemanticsLabel('Delete'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('PhoneLoginScreen Submission & OTP Navigation', () {
    testWidgets(
      'a valid number opens full-screen verification without sending SMS',
      (tester) async {
        await tester.pumpWidget(_buildTestApp());
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), '9876543210');
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Send OTP'));
        await tester.tap(find.text('Send OTP'));
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();

        expect(find.byType(OtpVerificationScreen), findsOneWidget);
        expect(find.byType(Dialog), findsNothing);
        expect(find.text('Enter verification code'), findsOneWidget);
        expect(
          find.textContaining('Frontend preview: no SMS was sent'),
          findsOneWidget,
        );
        expect(find.text('+91 98765 43210'), findsOneWidget);
        expect(find.textContaining('OTP Screen Target:'), findsNothing);

        // Editing the number returns to the same filled phone step.
        await tester.tap(find.byTooltip('Change mobile number'));
        await tester.pumpAndSettle();
        expect(find.byType(OtpVerificationScreen), findsNothing);
        expect(find.text('9876543210'), findsOneWidget);
        expect(find.bySemanticsLabel('Step 1 of 3'), findsOneWidget);
      },
    );
  });

  group('PhoneLoginScreen Responsive Layout & Keyboard Insets', () {
    for (final size in [
      const Size(412, 915),
      const Size(360, 640),
      const Size(320, 480),
      const Size(640, 360),
    ]) {
      for (final scale in [1.0, 1.5, 2.0]) {
        testWidgets('renders at $size / scale $scale without overflow', (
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
                  initialLocation: '/login/phone',
                  routes: [
                    GoRoute(
                      path: '/login/phone',
                      builder: (context, state) => MediaQuery(
                        data: MediaQueryData(
                          size: size,
                          textScaler: TextScaler.linear(scale),
                        ),
                        child: const PhoneLoginScreen(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(PhoneLoginScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('renders cleanly with 300dp virtual keyboard inset', (
      tester,
    ) async {
      const size = Size(412, 915);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: GoRouter(
              initialLocation: '/login/phone',
              routes: [
                GoRoute(
                  path: '/login/phone',
                  builder: (context, state) => const MediaQuery(
                    data: MediaQueryData(
                      size: size,
                      viewInsets: EdgeInsets.only(bottom: 300),
                    ),
                    child: PhoneLoginScreen(),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PhoneLoginScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
