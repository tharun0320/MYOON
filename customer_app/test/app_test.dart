import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/login_screen.dart';
import 'package:wearnow_customer/main.dart' as entrypoint;

void main() {
  testWidgets('entrypoint starts the LoginScreen', (tester) async {
    entrypoint.main();
    await tester.pumpAndSettle();

    expect(find.byType(CustomerApp), findsOneWidget);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Find Your Next'), findsOneWidget);
    expect(find.text('Continue with Mobile'), findsOneWidget);
    expect(find.byTooltip('Continue with Email'), findsOneWidget);
    expect(find.byTooltip('Continue with Google'), findsOneWidget);
    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byType(BottomNavigationBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('router exposes /login and handles redirects cleanly', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const CustomerApp(),
      ),
    );
    await tester.pumpAndSettle();
    final router = container.read(appRouterProvider);

    // Root / redirects to /login
    router.go('/');
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/login');
    expect(find.byType(LoginScreen), findsOneWidget);

    // Unknown links return safely to /login
    // Implemented product/store routes have their own not-found states.
    for (final path in [
      '/unknown',
      '/stores/example',
      '/unsupported/example',
    ]) {
      router.go(path);
      await tester.pumpAndSettle();
      expect(
        router.routeInformationProvider.value.uri.path,
        '/login',
        reason: path,
      );
      expect(find.byType(LoginScreen), findsOneWidget, reason: path);
      expect(tester.takeException(), isNull, reason: path);
    }
    for (final path in ['/store', '/store/example']) {
      router.go(path);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, path);
      expect(find.text('Store not found'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'tapping Continue with Mobile navigates to PhoneLoginScreen and back returns',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CustomerApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Continue with Mobile'));

      await tester.pumpAndSettle();

      await tester.tap(find.text('Continue with Mobile'));
      await tester.pumpAndSettle();

      expect(find.text('Enter your\nmobile number'), findsOneWidget);

      await tester.tap(find.byTooltip('Back to welcome'));
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
    },
  );

  for (final size in [
    const Size(412, 915),
    const Size(320, 480),
    const Size(640, 240),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('renders at $size with text scale $scale without overflow', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        await tester.pumpWidget(
          ProviderScope(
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

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
