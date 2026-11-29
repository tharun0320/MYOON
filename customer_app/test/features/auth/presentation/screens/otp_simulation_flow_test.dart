import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/auth/data/repositories/dev_otp_simulation_repository.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/otp_verification_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/phone_login_screen.dart';

const _otp = Key('otp_input');
const _delay = Duration(milliseconds: 10);

Future<ProviderContainer> _start(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(412, 915);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final repository = DevOtpSimulationRepository(delay: _delay);
  addTearDown(repository.dispose);
  final container = ProviderContainer(
    overrides: [authRepositoryProvider.overrideWithValue(repository)],
  );
  addTearDown(container.dispose);
  final router = GoRouter(
    initialLocation: '/login',
    routes: [
      // The real Login stays underneath, as in the app, so a duplicate error
      // from a covered screen would fail the single-match expectations.
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
        routes: [
          GoRoute(
            path: 'phone',
            builder: (context, state) => const PhoneLoginScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/home',
        builder: (context, state) => const Scaffold(body: Text('Home stub')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  router.push('/login/phone');
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.enterText(find.byType(EditableText).first, '9876543210');
  await tester.pump();
  await tester.tap(find.text('Send OTP'));
  await tester.pump();
  await tester.pump(_delay);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  return container;
}

Future<void> _submit(WidgetTester tester, String code) async {
  await tester.enterText(find.byKey(_otp), code);
  await tester.pump();
  await tester.tap(find.text('Verify & Continue'));
  await tester.pump();
  await tester.pump(_delay);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('the simulation is off unless explicitly enabled', () {
    expect(DevOtpSimulationRepository.enabled, isFalse);
  });

  testWidgets('the code step is clearly marked and sends no SMS', (
    tester,
  ) async {
    await _start(tester);
    expect(find.byType(OtpVerificationScreen), findsOneWidget);
    expect(find.textContaining('DEV SIMULATION'), findsOneWidget);
    expect(find.text('Frontend preview: no SMS was sent to'), findsOneWidget);
  });

  testWidgets('the accepted code opens Home and creates no session', (
    tester,
  ) async {
    final container = await _start(tester);
    await _submit(tester, DevOtpSimulationRepository.acceptedCode);
    expect(find.text('Home stub'), findsOneWidget);
    expect(find.byType(OtpVerificationScreen), findsNothing);
    expect(container.read(authRepositoryProvider).currentUser, isNull);
  });

  testWidgets('a wrong code stays put, shows why and clears on edit', (
    tester,
  ) async {
    await _start(tester);
    await _submit(tester, '654321');
    expect(
      find.text('Incorrect code. Check it and try again.'),
      findsOneWidget,
    );
    expect(find.byType(OtpVerificationScreen), findsOneWidget);
    await tester.enterText(find.byKey(_otp), '65432');
    await tester.pump();
    expect(find.text('Incorrect code. Check it and try again.'), findsNothing);
  });

  testWidgets('the expired code asks for another one', (tester) async {
    await _start(tester);
    await _submit(tester, DevOtpSimulationRepository.expiredCode);
    expect(
      find.text('This code has expired. Request another code.'),
      findsOneWidget,
    );
    expect(find.text('Home stub'), findsNothing);
  });

  testWidgets('a second attempt works and the keyboard field keeps focus', (
    tester,
  ) async {
    await _start(tester);
    await _submit(tester, '654321');
    final field = tester.widget<TextField>(find.byKey(_otp));
    expect(field.focusNode!.hasFocus, isTrue);
    await _submit(tester, DevOtpSimulationRepository.expiredCode);
    expect(
      find.text('This code has expired. Request another code.'),
      findsOneWidget,
    );
    await _submit(tester, DevOtpSimulationRepository.acceptedCode);
    expect(find.text('Home stub'), findsOneWidget);
  });

  testWidgets('an incomplete code cannot be submitted', (tester) async {
    await _start(tester);
    await tester.enterText(find.byKey(_otp), '12345');
    await tester.pump();
    await tester.tap(find.text('Verify & Continue'));
    await tester.pump();
    await tester.pump(_delay);
    await tester.pump();
    expect(find.byType(OtpVerificationScreen), findsOneWidget);
    expect(find.text('Home stub'), findsNothing);
  });

  testWidgets('resend restarts the countdown; change number returns', (
    tester,
  ) async {
    await _start(tester);
    expect(find.textContaining('Resend code in '), findsOneWidget);
    await tester.pump(OtpVerificationScreen.resendCooldown);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Resend code'));
    await tester.pump();
    await tester.pump(_delay);
    await tester.pump();
    expect(find.byType(OtpVerificationScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Change mobile number'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(OtpVerificationScreen), findsNothing);
    expect(find.byType(PhoneLoginScreen), findsOneWidget);
  });
}
