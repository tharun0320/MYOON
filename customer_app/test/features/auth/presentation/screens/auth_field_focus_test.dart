import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/auth/domain/auth_state.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/email_login_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/reset_password_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/set_new_password_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/widgets/auth_flow_chrome.dart';
import 'package:wearnow_customer/features/auth/presentation/widgets/primary_auth_button.dart';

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
    initialLocation: path,
    routes: [
      GoRoute(
        path: '/login/email',
        builder: (context, state) => const EmailLoginScreen(),
      ),
      GoRoute(
        path: '/login/reset-password',
        builder: (context, state) => const ResetPasswordScreen(),
      ),
      GoRoute(
        path: '/set-new-password',
        builder: (context, state) => const SetNewPasswordScreen(oobCode: ''),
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
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

/// The border colour each field is actually drawing right now, read from
/// Flutter's InputDecorator in the same order it applies its states.
List<Color> _borders(WidgetTester tester) {
  return tester.widgetList<InputDecorator>(find.byType(InputDecorator)).map((
    decorator,
  ) {
    final d = decorator.decoration;
    final InputBorder? border;
    if (d.errorText != null) {
      border = decorator.isFocused ? d.focusedErrorBorder : d.errorBorder;
    } else {
      border = decorator.isFocused ? d.focusedBorder : d.enabledBorder;
    }
    return border!.borderSide.color;
  }).toList();
}

const _neutral = AppColors.border;
const _orange = AppColors.primary;

Future<void> _focus(WidgetTester tester, int index) async {
  await tester.tap(find.byType(TextField).at(index));
  await tester.pumpAndSettle();
}

Future<void> _tapOutside(WidgetTester tester) async {
  // Empty area between the form and the screen bottom.
  await tester.tapAt(const Offset(200, 880));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('Email Login focus outline', () {
    testWidgets('no focus: every field is neutral', (tester) async {
      await _start(tester);
      expect(_borders(tester), [_neutral, _neutral]);
    });

    testWidgets('only the focused field is orange, even when switching', (
      tester,
    ) async {
      await _start(tester);
      await _focus(tester, 0);
      expect(_borders(tester), [_orange, _neutral]);
      await _focus(tester, 1);
      expect(_borders(tester), [_neutral, _orange]);
      for (var i = 0; i < 3; i++) {
        await _focus(tester, 0);
        expect(_borders(tester), [_orange, _neutral]);
        await _focus(tester, 1);
        expect(_borders(tester), [_neutral, _orange]);
      }
    });

    testWidgets('tapping outside clears focus and keeps entered text', (
      tester,
    ) async {
      await _start(tester);
      await _focus(tester, 0);
      await tester.enterText(find.byType(TextField).at(0), 'asha@example.test');
      await tester.pump();
      await _focus(tester, 1);
      await tester.enterText(find.byType(TextField).at(1), 'local input');
      await tester.pump();
      await _tapOutside(tester);
      expect(
        FocusManager.instance.primaryFocus?.context?.widget,
        isNot(isA<EditableText>()),
      );
      expect(_borders(tester), [_neutral, _neutral]);
      // A filled field is not orange just because it holds a value.
      expect(find.text('asha@example.test'), findsOneWidget);
      expect(find.text('local input'), findsOneWidget);
    });

    testWidgets(
      'visibility toggle keeps focus and keeps password hidden first',
      (tester) async {
        await _start(tester);
        await _focus(tester, 1);
        EditableText password() =>
            tester.widget<EditableText>(find.byType(EditableText).at(1));
        expect(password().obscureText, isTrue);
        await tester.tap(find.byTooltip('Show password'));
        await tester.pumpAndSettle();
        expect(password().obscureText, isFalse);
        expect(_borders(tester), [_neutral, _orange]);
        await tester.tap(find.byTooltip('Hide password'));
        await tester.pumpAndSettle();
        expect(password().obscureText, isTrue);
      },
    );

    testWidgets('validation error stays distinct from focus', (tester) async {
      await _start(tester);
      await tester.enterText(find.byType(TextField).at(0), 'bad@host');
      await tester.enterText(find.byType(TextField).at(1), 'local input');
      await tester.pump();
      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email address'), findsOneWidget);
      await _tapOutside(tester);
      // Error persists without focus; the other field stays neutral.
      expect(find.text('Enter a valid email address'), findsOneWidget);
      expect(_borders(tester), [AppColors.error, _neutral]);
      await _focus(tester, 1);
      expect(_borders(tester), [AppColors.error, _orange]);
    });
  });

  testWidgets('Create Account: each field is orange only while focused', (
    tester,
  ) async {
    await _start(tester);
    await tester.tap(find.text('Create one'));
    await tester.pumpAndSettle();
    expect(_borders(tester), [_neutral, _neutral, _neutral]);
    await _focus(tester, 0);
    expect(_borders(tester), [_orange, _neutral, _neutral]);
    await _focus(tester, 1);
    expect(_borders(tester), [_neutral, _orange, _neutral]);
    await _focus(tester, 2);
    expect(_borders(tester), [_neutral, _neutral, _orange]);
  });

  testWidgets('Reset Password: orange only while focused', (tester) async {
    await _start(tester, path: '/login/reset-password');
    expect(_borders(tester), [_neutral]);
    await _focus(tester, 0);
    expect(_borders(tester), [_orange]);
    await _tapOutside(tester);
    expect(_borders(tester), [_neutral]);
  });

  group('Create New Password', () {
    testWidgets('matches the reference structure', (tester) async {
      final semantics = tester.ensureSemantics();
      await _start(tester, path: '/set-new-password');
      expect(find.bySemanticsLabel('Create a new password'), findsOneWidget);
      expect(find.text('Create a new\npassword'), findsOneWidget);
      expect(
        find.text('Set a strong password to secure your account.'),
        findsOneWidget,
      );
      expect(find.text('NEW PASSWORD'), findsOneWidget);
      expect(find.text('CONFIRM PASSWORD'), findsOneWidget);
      expect(find.text('Update password'), findsOneWidget);
      expect(find.text('Back to login'), findsOneWidget);
      expect(find.byTooltip('Back to login'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsNWidgets(2));
      semantics.dispose();
    });

    testWidgets('focus moves the outline between the two fields', (
      tester,
    ) async {
      await _start(tester, path: '/set-new-password');
      expect(_borders(tester), [_neutral, _neutral]);
      await _focus(tester, 0);
      expect(_borders(tester), [_orange, _neutral]);
      await _focus(tester, 1);
      expect(_borders(tester), [_neutral, _orange]);
      await _tapOutside(tester);
      expect(_borders(tester), [_neutral, _neutral]);
    });

    testWidgets('both fields hide input by default and toggle independently', (
      tester,
    ) async {
      await _start(tester, path: '/set-new-password');
      EditableText field(int i) =>
          tester.widget<EditableText>(find.byType(EditableText).at(i));
      expect(field(0).obscureText, isTrue);
      expect(field(1).obscureText, isTrue);
      await tester.tap(find.byTooltip('Show password').first);
      await tester.pumpAndSettle();
      expect(field(0).obscureText, isFalse);
      expect(field(1).obscureText, isTrue);
    });

    testWidgets('button needs matching passwords; values survive focus moves', (
      tester,
    ) async {
      await _start(tester, path: '/set-new-password');
      bool disabled() => tester
          .widget<PrimaryAuthButton>(find.byType(PrimaryAuthButton))
          .disabled;
      expect(disabled(), isTrue);
      await tester.enterText(find.byType(TextField).at(0), 'first-value');
      await tester.enterText(find.byType(TextField).at(1), 'other-value');
      await tester.pump();
      expect(disabled(), isTrue);
      await _focus(tester, 0);
      await _focus(tester, 1);
      await _tapOutside(tester);
      EditableText field(int i) =>
          tester.widget<EditableText>(find.byType(EditableText).at(i));
      expect(field(0).controller.text, 'first-value');
      expect(field(1).controller.text, 'other-value');
      await tester.enterText(find.byType(TextField).at(1), 'first-value');
      await tester.pump();
      expect(disabled(), isFalse);
    });

    testWidgets('update stays preview-only without a recovery session', (
      tester,
    ) async {
      final container = await _start(tester, path: '/set-new-password');
      final states = <AuthState>[];
      container.listen<AuthState>(
        authControllerProvider,
        (_, next) => states.add(next),
      );
      await tester.enterText(find.byType(TextField).at(0), 'first-value');
      await tester.enterText(find.byType(TextField).at(1), 'first-value');
      await tester.pump();
      await tester.tap(find.text('Update password'));
      await tester.pumpAndSettle();
      expect(states.whereType<AuthAuthenticated>(), isEmpty);
      expect(states.whereType<AuthPasswordResetCompleted>(), isEmpty);
      expect(find.text('Password updated'), findsNothing);
      expect(container.read(authRepositoryProvider).currentUser, isNull);
    });

    testWidgets('an open keyboard does not move the background shapes', (
      tester,
    ) async {
      List<Rect> shapes() => tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: find.byType(AuthFlowBackground),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((box) => tester.getRect(find.byWidget(box)))
          .toList();
      await _start(tester, path: '/set-new-password');
      final closed = shapes();
      expect(closed, isNotEmpty);
      await _start(
        tester,
        path: '/set-new-password',
        viewInsets: const EdgeInsets.only(bottom: 320),
      );
      expect(shapes(), closed);
      // The form still reaches the action above the keyboard.
      await tester.ensureVisible(find.text('Update password'));
      await tester.pumpAndSettle();
      expect(find.text('Update password').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final (size, scale) in [
      (const Size(320, 480), 1.0),
      (const Size(360, 640), 2.0),
      (const Size(412, 915), 3.0),
    ]) {
      testWidgets('fits without overflow at $size / ${scale}x', (tester) async {
        await _start(
          tester,
          path: '/set-new-password',
          size: size,
          scale: scale,
        );
        await tester.ensureVisible(find.text('Back to login'));
        await tester.pumpAndSettle();
        expect(find.text('Back to login').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
