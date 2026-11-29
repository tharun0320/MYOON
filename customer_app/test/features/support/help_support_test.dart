import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/account/presentation/screens/account_screen.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/orders_screen.dart';
import 'package:wearnow_customer/features/support/help_support_screen.dart';

Future<void> settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets(
    'Account Help, FAQ expand collapse, unavailable contact, Orders and Back',
    (t) async {
      await t.pumpWidget(const ProviderScope(child: CustomerApp()));
      await settle(t);
      final c = ProviderScope.containerOf(t.element(find.byType(CustomerApp)));
      final r = c.read(appRouterProvider)..go('/account');
      await settle(t);
      final account = t.state(find.byType(AccountScreen));
      final helpTarget = find.byWidgetPredicate(
        (w) =>
            w is Text &&
            (w.data == 'Help & Support' || w.data == 'Myoon Support & FAQ'),
      );
      await t.ensureVisible(helpTarget);
      await settle(t);
      await t.tap(helpTarget);
      await settle(t);
      expect(find.byType(HelpSupportScreen), findsOneWidget);
      final q = find.text('Can I shop from multiple boutiques?');
      final answer = find.textContaining('Items from different boutiques');
      expect(answer, findsNothing);
      await t.tap(q);
      await settle(t);
      expect(answer, findsOneWidget);
      await t.tap(q);
      await settle(t);
      expect(answer, findsNothing);
      await t.scrollUntilVisible(find.text('Support contact unavailable'), 200);
      await settle(t);
      expect(find.textContaining('No verified support email'), findsOneWidget);
      expect(find.textContaining('Launch blocker'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await t.scrollUntilVisible(find.text('My Orders'), 200);
      await settle(t);
      await t.tap(find.text('My Orders'));
      await settle(t);
      expect(find.byType(OrdersScreen), findsOneWidget);
      r.go('/account');
      await settle(t);
      expect(t.state(find.byType(AccountScreen)), same(account));
      r.push('/account/help');
      await settle(t);
      await t.tap(find.byTooltip('Back'));
      await settle(t);
      expect(t.state(find.byType(AccountScreen)), same(account));
    },
  );
  for (final scale in [1.0, 2.0, 3.0]) {
    testWidgets('FAQ and contact fit 320dp at $scale text', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 568);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: const HelpSupportScreen(),
          ),
        ),
      );
      await t.scrollUntilVisible(
        find.text('Can I check out from multiple boutiques together?'),
        150,
      );
      await settle(t);
      await t.tap(
        find.text('Can I check out from multiple boutiques together?'),
      );
      await settle(t);
      expect(
        find.textContaining('Each checkout is for one boutique'),
        findsOneWidget,
      );
      await t.scrollUntilVisible(find.text('Support contact unavailable'), 200);
      await settle(t);
      expect(t.takeException(), isNull);
    });
  }
}
