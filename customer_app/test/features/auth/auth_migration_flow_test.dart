import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/auth/domain/auth_state.dart';
import 'package:wearnow_customer/features/auth/domain/validators/auth_validators.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/email_login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/reset_password_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/set_new_password_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/otp_verification_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/widgets/primary_auth_button.dart';

Future<ProviderContainer> _start(
  WidgetTester tester, {
  String path = '/login',
}) async {
  final container = ProviderContainer();
  addTearDown(container.dispose);
  final router = container.read(appRouterProvider);
  router.go(path);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const CustomerApp()),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text(label).last);
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  test(
    'extracted source validators preserve original accepted values and errors',
    () {
      expect(AuthValidators.email(''), 'Enter an email address');
      expect(AuthValidators.email('bad@host'), 'Enter a valid email address');
      expect(AuthValidators.email(' person+tag@example.co.in '), isNull);
      expect(AuthValidators.phone('5876543210'), 'Enter a valid mobile number');
      expect(
        AuthValidators.phone('919876543210'),
        'Enter a valid mobile number',
      );
      expect(AuthValidators.phone('9876543210'), isNull);
      expect(AuthValidators.password(''), 'Enter your password');
      expect(
        AuthValidators.password('a'),
        isNull,
      ); // Original UI had no local strength rule.
      expect(AuthValidators.fullName(' '), 'Enter your full name');
      expect(
        AuthValidators.confirmPassword('a', 'b'),
        "Your passwords don't match",
      );
    },
  );

  test(
    'all repository-backed preview actions remain unauthenticated',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final states = <AuthState>[];
      container.listen(authControllerProvider, (_, next) => states.add(next));
      final controller = container.read(authControllerProvider.notifier);
      await controller.signInWithGoogle();
      expect(container.read(authControllerProvider), isA<AuthPreviewNotice>());
      await controller.verifyPhoneNumber('+919876543210');
      expect(container.read(authControllerProvider), isA<AuthOtpPreview>());
      await controller.verifyOTP('482719');
      expect(container.read(authControllerProvider), isA<AuthPreviewNotice>());
      await controller.signInWithEmail('preview@example.com', 'local input');
      await controller.signUpWithEmail(
        'preview@example.com',
        'local input',
        'Preview',
      );
      await controller.requestPasswordReset('preview@example.com');
      expect(
        container.read(authControllerProvider),
        isA<AuthPasswordResetPreview>(),
      );
      await controller.confirmPasswordReset('', 'local input');
      expect(states.whereType<AuthAuthenticated>(), isEmpty);
      expect(states.whereType<AuthPasswordResetCompleted>(), isEmpty);
      expect(container.read(authRepositoryProvider).currentUser, isNull);
    },
  );

  testWidgets(
    'phone opens full-screen verification; any six digits stay preview-only',
    (tester) async {
      final container = await _start(tester);
      await _tap(tester, 'Continue with Mobile');
      await tester.enterText(find.byType(TextField), '9876543210');
      await tester.pumpAndSettle();
      await _tap(tester, 'Send OTP');
      expect(find.byType(OtpVerificationScreen), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(
        find.textContaining('Frontend preview: no SMS was sent'),
        findsOneWidget,
      );
      final field = find.descendant(
        of: find.byType(OtpVerificationScreen),
        matching: find.byType(TextField),
      );
      await tester.enterText(field, '48x2719');
      await tester.pumpAndSettle();
      final input = tester.widget<TextField>(field);
      expect(input.controller!.text, '482719');
      await _tap(tester, 'Verify & Continue');
      expect(
        find.textContaining('OTP verification is unavailable'),
        findsOneWidget,
      );
      expect(find.byType(OtpVerificationScreen), findsOneWidget);
      expect(container.read(authRepositoryProvider).currentUser, isNull);
      // Original resend countdown is a local timer, not evidence of an SMS.
      await tester.pump(const Duration(seconds: 31));
      await _tap(tester, 'Resend code');
      expect(find.byType(OtpVerificationScreen), findsOneWidget);
      expect(find.textContaining('Resend code in'), findsOneWidget);
      await tester.tap(find.byTooltip('Change mobile number'));
      await tester.pumpAndSettle();
      expect(find.byType(OtpVerificationScreen), findsNothing);
      expect(find.text('Enter your\nmobile number'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'email validates, reveals password, and switches to source registration',
    (tester) async {
      final container = await _start(tester, path: '/login/email');
      expect(find.byType(EmailLoginScreen), findsOneWidget);
      expect(find.text('Welcome back'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), 'bad@host');
      await tester.enterText(find.byType(TextField).at(1), 'local input');
      await _tap(tester, 'Continue');
      expect(find.text('Enter a valid email address'), findsOneWidget);
      await tester.enterText(
        find.byType(TextField).at(0),
        'preview@example.com',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.visibility_off_outlined));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).at(1)).obscureText,
        isFalse,
      );
      await _tap(tester, 'Continue');
      expect(
        find.textContaining('email sign-in is unavailable'),
        findsOneWidget,
      );
      await _tap(tester, 'Create one');
      expect(find.text('Create an account'), findsOneWidget);
      expect(find.text('FULL NAME'), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(3));
      await tester.enterText(find.byType(TextField).at(0), 'Preview Person');
      await tester.pumpAndSettle();
      await _tap(tester, 'Create Account');
      expect(
        find.textContaining('registration is unavailable'),
        findsOneWidget,
      );
      expect(container.read(authRepositoryProvider).currentUser, isNull);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await _tap(tester, 'Log in');
      expect(find.text('Welcome back'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'recovery reaches source new-password form without faking an email or update',
    (tester) async {
      final container = await _start(tester, path: '/login/email');
      await _tap(tester, 'Forgot password?');
      expect(find.byType(ResetPasswordScreen), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'preview@example.com');
      await _tap(tester, 'Send reset link');
      expect(find.text('Reset link preview'), findsOneWidget);
      expect(find.textContaining('no reset email was sent'), findsOneWidget);
      await _tap(tester, 'Preview new password');
      expect(find.byType(SetNewPasswordScreen), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), 'local input');
      await tester.enterText(find.byType(TextField).at(1), 'different');
      await tester.pumpAndSettle();
      final update = tester.widget<PrimaryAuthButton>(
        find.byType(PrimaryAuthButton),
      );
      expect(update.disabled, isTrue);
      await tester.enterText(find.byType(TextField).at(1), 'local input');
      await _tap(tester, 'Update password');
      expect(
        find.textContaining('password updates are unavailable'),
        findsOneWidget,
      );
      expect(find.text('Password updated'), findsNothing);
      expect(container.read(authRepositoryProvider).currentUser, isNull);
      await _tap(tester, 'Back to login');
      expect(find.byType(EmailLoginScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final size in [const Size(412, 915), const Size(320, 480)]) {
    for (final scale in [1.0, 2.0]) {
      for (final route in [
        '/login/email',
        '/login/reset-password',
        '/set-new-password',
      ]) {
        testWidgets('source form $route renders at $size / $scale', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = size;
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPhysicalSize);
          final container = ProviderContainer();
          addTearDown(container.dispose);
          container.read(appRouterProvider).go(route);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: TextScaler.linear(scale),
                ),
                child: const CustomerApp(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }
      testWidgets('OTP verification keeps six cells at $size / $scale', (
        tester,
      ) async {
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
                  textScaler: TextScaler.linear(scale),
                ),
                child: const Scaffold(
                  body: OtpVerificationScreen(phoneNumber: '+919876543210'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(find.byType(TextField), findsOneWidget);
        expect(find.text('Enter verification code'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
