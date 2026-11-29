import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as app;
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/orders/data/delivery_assignment_preview.dart';
import 'package:wearnow_customer/app/navigation/original_bottom_navigation_bar.dart';
import 'package:wearnow_customer/features/orders/presentation/widgets/delivery_partner_contact_card.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('delivery contact preview and support states on Pixel 8', (
    t,
  ) async {
    Future<void> settle() async {
      await t.pump();
      await t.pump(const Duration(milliseconds: 700));
    }

    var converted = false;
    Future<void> shot(String name) async {
      expect(t.takeException(), isNull);
      if (!converted) {
        await binding.convertFlutterSurfaceToImage();
        converted = true;
      }
      await binding.reassembleApplication();
      await t.pump(const Duration(milliseconds: 300));
      final scrollable = find
          .descendant(
            of: find.byType(SingleChildScrollView).first,
            matching: find.byType(Scrollable),
          )
          .first;
      final position = t.state<ScrollableState>(scrollable).position;
      position.jumpTo(position.maxScrollExtent);
      await t.pump(const Duration(milliseconds: 300));
      final frames = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => binding.scheduleFrame(),
      );
      try {
        await binding.takeScreenshot(name).timeout(const Duration(seconds: 25));
      } finally {
        frames.cancel();
      }
    }

    await app.main();
    await settle();
    await t.tap(find.byKey(const Key('debug_explore_home_button')));
    await settle();
    final container = ProviderScope.containerOf(
      t.element(find.byType(Scaffold).first),
    );
    final router = container.read(appRouterProvider);
    router.go('/orders?preview=sample');
    await settle();
    await settle();
    expect(find.byType(OriginalBottomNavigationBar), findsOneWidget);
    container
        .read(deliveryAssignmentPreviewProvider.notifier)
        .accept('Partner A');
    router.push('/orders/MY-PREVIEW-002?preview=sample');
    await settle();
    await t.scrollUntilVisible(
      find.byType(DeliveryPartnerContactCard),
      300,
      maxScrolls: 15,
    );
    await t.ensureVisible(find.text('Help & Support'));
    await settle();
    expect(find.text('Partner A'), findsOneWidget);
    expect(find.text('Partner assigned · contact available'), findsOneWidget);
    await shot('01_assigned_preview');
    for (final key in ['delivery-call', 'delivery-message']) {
      await t.tap(find.byKey(Key(key)));
      await settle();
      expect(
        find.text('Preview only — no call or message was opened.'),
        findsOneWidget,
      );
      expect(find.text('Order Details'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
    }
    await shot('02_preview_actions_stay_in_myoon');
    router.pop();
    await settle();
    router.push('/orders/MY-PREVIEW-001?preview=sample');
    await settle();
    await t.scrollUntilVisible(
      find.byType(DeliveryPartnerContactCard),
      300,
      maxScrolls: 15,
    );
    await t.ensureVisible(find.text('Help & Support'));
    await settle();
    expect(find.text('Waiting for delivery partner'), findsOneWidget);
    expect(find.byKey(const Key('delivery-call')), findsNothing);
    expect(find.byKey(const Key('delivery-message')), findsNothing);
    await shot('03_unassigned_support');
    await t.tap(find.text('Help & Support'));
    await settle();
    expect(find.byType(DeliveryPartnerContactCard), findsNothing);
    router.pop();
    await settle();
    router.pop();
    await settle();
    router.push('/orders/MY-PREVIEW-004?preview=sample');
    await settle();
    await t.scrollUntilVisible(
      find.byType(DeliveryPartnerContactCard),
      300,
      maxScrolls: 15,
    );
    await t.ensureVisible(find.text('Help & Support'));
    await settle();
    expect(find.text('Delivery completed'), findsOneWidget);
    expect(find.byKey(const Key('delivery-call')), findsNothing);
    await shot('04_completed_support');
    expect(t.takeException(), isNull);
  });
}
