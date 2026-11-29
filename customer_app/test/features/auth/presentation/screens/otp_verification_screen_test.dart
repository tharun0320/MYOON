import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/auth/domain/auth_state.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/otp_verification_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/widgets/primary_auth_button.dart';

const _otp = Key('otp_input');

/// Opens the verification step the way the phone step does: pushed on top
/// of a previous route, so back and edit have somewhere to return to.
Future<ProviderContainer> _open(
  WidgetTester tester, {
  Size size = const Size(412, 915),
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () =>
                    OtpVerificationScreen.show(context, '+919876543210'),
                child: const Text('Phone step'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Phone step'));
  await tester.pumpAndSettle();
  return container;
}

PrimaryAuthButton _verify(WidgetTester tester) =>
    tester.widget<PrimaryAuthButton>(find.byType(PrimaryAuthButton));

String _code(WidgetTester tester) =>
    tester.widget<TextField>(find.byKey(_otp)).controller!.text;

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('full-screen step shows truthful preview copy and number', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _open(tester);
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('Enter verification code'), findsOneWidget);
    expect(find.text('Frontend preview: no SMS was sent to'), findsOneWidget);
    expect(find.text('+91 98765 43210'), findsOneWidget);
    expect(find.bySemanticsLabel('Step 2 of 3'), findsOneWidget);
    expect(find.text('Verify & Continue'), findsOneWidget);
    expect(_verify(tester).disabled, isTrue);
    semantics.dispose();
  });

  testWidgets('one field holds the code: digits only, ordered, max six', (
    tester,
  ) async {
    await _open(tester);
    await tester.enterText(find.byKey(_otp), '48x2719');
    await tester.pump();
    expect(_code(tester), '482719');
    expect(_verify(tester).disabled, isFalse);

    // Deleting a digit disables verification again.
    await tester.enterText(find.byKey(_otp), '48271');
    await tester.pump();
    expect(_verify(tester).disabled, isTrue);
  });

  testWidgets('long press pastes the digits from a copied message', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? <String, dynamic>{'text': 'Your code is 123-456'}
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await _open(tester);
    await tester.longPress(find.bySemanticsLabel(RegExp('Verification code')));
    await tester.pump();
    expect(_code(tester), '123456');
  });

  testWidgets('verifying stays preview-only and never signs anyone in', (
    tester,
  ) async {
    final container = await _open(tester);
    final states = <AuthState>[];
    container.listen<AuthState>(
      authControllerProvider,
      (_, next) => states.add(next),
    );
    await tester.enterText(find.byKey(_otp), '482719');
    await tester.pump();
    await tester.tap(find.text('Verify & Continue'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('OTP verification is unavailable'),
      findsOneWidget,
    );
    expect(find.byType(OtpVerificationScreen), findsOneWidget);
    expect(states.whereType<AuthAuthenticated>(), isEmpty);
    expect(container.read(authRepositoryProvider).currentUser, isNull);
  });

  testWidgets('resend waits for the cooldown and is limited', (tester) async {
    await _open(tester);
    expect(find.textContaining('Resend code in 00:30'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('00:28'), findsOneWidget);

    for (var i = 0; i < OtpVerificationScreen.maxResends; i++) {
      await tester.pump(OtpVerificationScreen.resendCooldown);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Resend code'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Resend code in'), findsOneWidget);
    }
    await tester.pump(OtpVerificationScreen.resendCooldown);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Resend code'), findsNothing);
    expect(find.textContaining('Resend limit reached'), findsOneWidget);
  });

  testWidgets('back and edit both return to the phone step', (tester) async {
    await _open(tester);
    await tester.tap(find.byTooltip('Back to mobile number'));
    await tester.pumpAndSettle();
    expect(find.text('Phone step'), findsOneWidget);

    await tester.tap(find.text('Phone step'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Change mobile number'));
    await tester.pumpAndSettle();
    expect(find.byType(OtpVerificationScreen), findsNothing);
  });

  for (final (size, scale) in [
    (const Size(320, 480), 1.0),
    (const Size(360, 640), 2.0),
    (const Size(412, 915), 3.0),
    (const Size(640, 360), 1.5),
  ]) {
    testWidgets('fits without overflow at $size / ${scale}x', (tester) async {
      await _open(tester, size: size, scale: scale);
      await tester.ensureVisible(find.text('Verify & Continue'));
      expect(find.text('Verify & Continue').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
