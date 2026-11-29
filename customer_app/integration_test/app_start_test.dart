import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/login_screen.dart';
import 'package:wearnow_customer/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Android starts with Screen 01: Login / Welcome screen', (
    tester,
  ) async {
    app.main();
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Find Your Next'), findsOneWidget);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Continue with Mobile'), findsOneWidget);
    expect(find.text('Continue with Email'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Terms of Service'), findsOneWidget);
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byType(BottomNavigationBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Screen 02: Phone login flow on Android', (tester) async {
    app.main();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue with Mobile'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your\nmobile number'), findsOneWidget);
    expect(find.text('Send OTP'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '9876543210');
    await tester.pumpAndSettle();

    expect(find.text('9876543210'), findsOneWidget);

    await tester.tap(find.byTooltip('Back to welcome'));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
  });
}
