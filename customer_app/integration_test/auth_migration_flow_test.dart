import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/features/auth/domain/auth_state.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/email_login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/phone_login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/set_new_password_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/otp_verification_screen.dart';
import 'package:wearnow_customer/main.dart' as app;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'complete original Flutter authentication UI stays frontend-only',
    (tester) async {
      Future<void> tap(String label) async {
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(label).last);
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }

      Future<void> capture(String name) async {
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: name);
        await binding.takeScreenshot(name);
      }

      Future<void> hideKeyboard() async {
        binding.focusManager.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
      }

      Future<void> clearNotice() async {
        final scaffold = tester.element(find.byType(Scaffold).last);
        ScaffoldMessenger.of(scaffold).hideCurrentSnackBar();
        await tester.pumpAndSettle();
      }

      app.main();
      await tester.pumpAndSettle();
      await binding.convertFlutterSurfaceToImage();
      await capture('01_login');

      await tap('Continue with Mobile');
      expect(find.byType(PhoneLoginScreen), findsOneWidget);
      await capture('02_phone_keyboard');
      await tester.enterText(find.byType(TextField), '9876543210');
      await hideKeyboard();
      await capture('03_phone_valid');
      await tap('Send OTP');
      expect(find.byType(OtpVerificationScreen), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      await hideKeyboard();
      await capture('04_otp_verification');
      final otp = find.descendant(
        of: find.byType(OtpVerificationScreen),
        matching: find.byType(TextField),
      );
      await tester.enterText(otp, '482719');
      await hideKeyboard();
      await tap('Verify & Continue');
      expect(
        find.textContaining('OTP verification is unavailable'),
        findsOneWidget,
      );
      expect(find.byType(OtpVerificationScreen), findsOneWidget);
      await capture('05_otp_unavailable');
      await tester.tap(find.byTooltip('Change mobile number'));
      await tester.pumpAndSettle();
      expect(find.byType(OtpVerificationScreen), findsNothing);
      await tester.tap(find.byTooltip('Back to welcome'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('login_email_button')));
      await tester.pumpAndSettle();
      await capture('06_email_login');
      await tester.enterText(find.byType(TextField).at(0), 'bad@host');
      await tester.enterText(find.byType(TextField).at(1), 'local input');
      await hideKeyboard();
      await tap('Continue');
      expect(find.text('Enter a valid email address'), findsOneWidget);
      await capture('07_email_validation');
      await tester.enterText(
        find.byType(TextField).at(0),
        'preview@example.com',
      );
      await hideKeyboard();
      await tap('Continue');
      expect(
        find.textContaining('email sign-in is unavailable'),
        findsOneWidget,
      );
      await capture('08_email_unavailable');
      await clearNotice();
      await tap('Create one');
      expect(find.text('Create an account'), findsOneWidget);
      await capture('09_registration');
      await tester.enterText(find.byType(TextField).at(0), 'Preview Person');
      await hideKeyboard();
      await tap('Create Account');
      expect(
        find.textContaining('registration is unavailable'),
        findsOneWidget,
      );
      await capture('10_registration_unavailable');
      await clearNotice();
      await tap('Log in');

      await tap('Forgot password?');
      await capture('11_reset_password');
      await tester.enterText(find.byType(TextField), 'preview@example.com');
      await hideKeyboard();
      await tap('Send reset link');
      expect(find.text('Reset link preview'), findsOneWidget);
      expect(find.textContaining('no reset email was sent'), findsOneWidget);
      await capture('12_reset_link_preview');
      await tap('Preview new password');
      expect(find.byType(SetNewPasswordScreen), findsOneWidget);
      await capture('13_new_password');
      await tester.enterText(find.byType(TextField).at(0), 'local input');
      await tester.enterText(find.byType(TextField).at(1), 'local input');
      await hideKeyboard();
      await tap('Update password');
      expect(
        find.textContaining('password updates are unavailable'),
        findsOneWidget,
      );
      expect(find.text('Password updated'), findsNothing);
      await capture('14_password_update_unavailable');
      await clearNotice();
      await tap('Back to login');
      expect(find.byType(EmailLoginScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      final googleButton = find.byKey(const Key('login_google_button'));
      await tester.ensureVisible(googleButton);
      await tester.tap(googleButton);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Google Sign-In is preview-only'),
        findsOneWidget,
      );
      await capture('15_google_unavailable');
      final context = tester.element(find.byType(LoginScreen));
      final container = ProviderScope.containerOf(context);
      expect(
        container.read(authControllerProvider),
        isNot(isA<AuthAuthenticated>()),
      );
      expect(container.read(authRepositoryProvider).currentUser, isNull);
      await clearNotice();
      await capture('16_final_login');
    },
  );
}
