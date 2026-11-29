import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/auth/domain/auth_state.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/email_login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/reset_password_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/widgets/legal_text.dart';
import 'package:wearnow_customer/features/auth/presentation/widgets/password_field.dart';
import 'package:wearnow_customer/features/auth/presentation/widgets/primary_auth_button.dart';

/// Pumps the real email and reset screens on their real paths, under a
/// welcome stub so back navigation has somewhere to go.
Future<ProviderContainer> _start(
  WidgetTester tester, {
  String path = '/login/email',
  Size size = const Size(412, 915),
  double scale = 1,
  EdgeInsets viewInsets = EdgeInsets.zero,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final container = ProviderContainer();
  addTearDown(container.dispose);
  final router = GoRouter(
    initialLocation: '/login',
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const Scaffold(body: Text('Welcome stub')),
        routes: [
          GoRoute(
            path: 'email',
            builder: (context, state) => const EmailLoginScreen(),
          ),
          GoRoute(
            path: 'reset-password',
            builder: (context, state) => const ResetPasswordScreen(),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            viewInsets: viewInsets,
          ),
          child: child!,
        ),
      ),
    ),
  );
  router.push(path);
  await tester.pumpAndSettle();
  return container;
}

Future<void> _tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

bool _disabled(WidgetTester tester) =>
    tester.widget<PrimaryAuthButton>(find.byType(PrimaryAuthButton)).disabled;

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('Email Login', () {
    testWidgets('matches the reference structure with orange fields', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _start(tester);
      expect(find.bySemanticsLabel('Welcome back'), findsOneWidget);
      expect(find.text('Enter your details to continue'), findsOneWidget);
      expect(find.text('EMAIL ADDRESS'), findsOneWidget);
      expect(find.text('PASSWORD'), findsOneWidget);
      expect(find.text('Forgot password?'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
      expect(find.text('Create one'), findsOneWidget);
      expect(find.byTooltip('Back'), findsOneWidget);
      // The reference keeps the legal line for account creation only.
      expect(find.byType(LegalText), findsNothing);
      semantics.dispose();
    });

    testWidgets('requires both fields and rejects an invalid email', (
      tester,
    ) async {
      await _start(tester);
      expect(_disabled(tester), isTrue);
      await tester.enterText(find.byType(TextField).at(0), 'bad@host');
      await tester.enterText(find.byType(TextField).at(1), 'local input');
      await tester.pump();
      expect(_disabled(tester), isFalse);
      await _tapText(tester, 'Continue');
      expect(find.text('Enter a valid email address'), findsOneWidget);
    });

    testWidgets('password is hidden by default and toggles', (tester) async {
      await _start(tester);
      EditableText password() => tester.widget<EditableText>(
        find.descendant(
          of: find.byType(PasswordField),
          matching: find.byType(EditableText),
        ),
      );
      expect(password().obscureText, isTrue);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(password().obscureText, isFalse);
      await tester.tap(find.byTooltip('Hide password'));
      await tester.pump();
      expect(password().obscureText, isTrue);
    });

    testWidgets('valid sign-in stays preview-only and creates no session', (
      tester,
    ) async {
      final container = await _start(tester);
      final states = <AuthState>[];
      container.listen<AuthState>(
        authControllerProvider,
        (_, next) => states.add(next),
      );
      await tester.enterText(find.byType(TextField).at(0), 'alex@example.com');
      await tester.enterText(find.byType(TextField).at(1), 'local input');
      await tester.pump();
      await _tapText(tester, 'Continue');
      expect(states.whereType<AuthAuthenticated>(), isEmpty);
      expect(container.read(authRepositoryProvider).currentUser, isNull);
      expect(find.byType(EmailLoginScreen), findsOneWidget);
    });

    testWidgets('Forgot password opens reset and Back to login returns', (
      tester,
    ) async {
      await _start(tester);
      await _tapText(tester, 'Forgot password?');
      expect(find.byType(ResetPasswordScreen), findsOneWidget);
      await _tapText(tester, 'Back to login');
      expect(find.byType(EmailLoginScreen), findsOneWidget);
    });

    testWidgets('back arrow returns to the welcome step', (tester) async {
      await _start(tester);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Welcome stub'), findsOneWidget);
    });
  });

  group('Create Account', () {
    testWidgets('Create one shows the registration form and legal line', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _start(tester);
      await _tapText(tester, 'Create one');
      expect(find.bySemanticsLabel('Create an account'), findsOneWidget);
      expect(find.text('Enter your details to get started'), findsOneWidget);
      expect(find.text('FULL NAME'), findsOneWidget);
      expect(find.text('Create Account'), findsOneWidget);
      expect(find.text('Forgot password?'), findsNothing);
      expect(find.byType(LegalText), findsOneWidget);

      await _tapText(tester, 'Log in');
      expect(find.bySemanticsLabel('Welcome back'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('full name is required and registration stays preview', (
      tester,
    ) async {
      final container = await _start(tester);
      await _tapText(tester, 'Create one');
      await tester.enterText(find.byType(TextField).at(1), 'alex@example.com');
      await tester.enterText(find.byType(TextField).at(2), 'local input');
      await tester.pump();
      expect(_disabled(tester), isTrue);

      await tester.enterText(find.byType(TextField).at(0), 'Alex');
      await tester.pump();
      expect(_disabled(tester), isFalse);
      await _tapText(tester, 'Create Account');
      expect(container.read(authRepositoryProvider).currentUser, isNull);
      expect(find.byType(EmailLoginScreen), findsOneWidget);
    });
  });

  group('Reset Password', () {
    testWidgets('matches the reference and validates the email', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _start(tester, path: '/login/reset-password');
      expect(find.bySemanticsLabel('Reset your password'), findsOneWidget);
      expect(find.textContaining('send you a reset link'), findsOneWidget);
      expect(_disabled(tester), isTrue);
      await tester.enterText(find.byType(TextField), 'not-an-email');
      await tester.pump();
      await _tapText(tester, 'Send reset link');
      expect(find.text('Enter a valid email address'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a valid request is honest that no email was sent', (
      tester,
    ) async {
      await _start(tester, path: '/login/reset-password');
      await tester.enterText(find.byType(TextField), 'alex@example.com');
      await tester.pump();
      await _tapText(tester, 'Send reset link');
      expect(
        find.text('Frontend preview: no reset email was sent to'),
        findsOneWidget,
      );
      expect(find.textContaining('sent you'), findsNothing);
    });
  });

  for (final (size, scale) in [
    (const Size(320, 480), 1.0),
    (const Size(360, 640), 2.0),
    (const Size(412, 915), 3.0),
  ]) {
    for (final path in ['/login/email', '/login/reset-password']) {
      testWidgets('$path fits at $size / ${scale}x', (tester) async {
        await _start(tester, path: path, size: size, scale: scale);
        final action = path == '/login/email' ? 'Continue' : 'Send reset link';
        await tester.ensureVisible(find.text(action));
        await tester.pumpAndSettle();
        expect(find.text(action).hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('keyboard inset keeps the form scrollable', (tester) async {
    await _start(tester, viewInsets: const EdgeInsets.only(bottom: 320));
    await _tapText(tester, 'Create one');
    await tester.ensureVisible(find.text('Create Account'));
    await tester.pumpAndSettle();
    expect(find.text('Create Account').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
