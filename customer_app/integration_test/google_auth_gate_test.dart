import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as entry;

/// Configured Android negative path only; never enables a remote provider.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('unapproved Google configuration stays on Login', (tester) async {
    await entry.main();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('login_google_button')));
    await tester.pumpAndSettle();
    expect(find.text('Continue with Google?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login_google_button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('login_google_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Continue'));
    await tester.pumpAndSettle();
    expect(
      find.text('Google sign-in is not configured for this development build.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('login_google_button')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
