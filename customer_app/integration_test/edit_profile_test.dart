import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/features/account/presentation/screens/account_screen.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Edit Profile normal entry, draft, discard and back', (
    tester,
  ) async {
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    bool converted = false;
    Future<void> shot(String name) async {
      if (!converted) {
        await binding.convertFlutterSurfaceToImage();
        converted = true;
      }
      await binding.reassembleApplication();
      await tester.pump(const Duration(milliseconds: 400));
      final timer = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => binding.scheduleFrame(),
      );
      try {
        await binding.takeScreenshot(name);
      } finally {
        timer.cancel();
      }
    }

    entry.main();
    await settle();
    await tester.tap(find.byKey(const Key('debug_explore_home_button')));
    await settle();
    await tester.tap(find.byKey(const ValueKey('nav-tab-account')));
    await settle();
    final account = tester.state(find.byType(AccountScreen));
    await tester.tap(find.text('Edit Profile'));
    await settle();
    await shot('01_edit_profile');
    await tester.enterText(
      find.byKey(const Key('profile-name')),
      'Preview draft',
    );
    await settle();
    await shot('02_keyboard');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle();
    await tester.ensureVisible(find.text('Keep preview draft'));
    await tester.tap(find.text('Keep preview draft'));
    await settle();
    expect(find.textContaining('No account was updated.'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('profile-name')));
    await settle();
    await tester.tap(find.byKey(const Key('profile-name')));
    await settle();
    await tester.enterText(
      find.byKey(const Key('profile-name')),
      'Unsaved draft',
    );
    await settle();
    FocusManager.instance.primaryFocus?.unfocus();
    await settle();
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(const Key('profile-name')),
              matching: find.byType(TextField),
            ),
          )
          .controller!
          .text,
      'Unsaved draft',
    );
    await tester.tap(find.byTooltip('Back to Account'));
    await settle();
    await shot('03_unsaved_changes');
    await tester.tap(find.text('Discard'));
    await settle();
    expect(tester.state(find.byType(AccountScreen)), same(account));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CustomerApp)),
    );
    expect(container.read(authRepositoryProvider).currentUser, isNull);
    await tester.tap(find.text('Edit Profile'));
    await settle();
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(const Key('profile-name')),
              matching: find.byType(TextField),
            ),
          )
          .controller!
          .text,
      isEmpty,
    );
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await settle();
    await shot('04_large_text');
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await settle();
    expect(tester.takeException(), isNull);
  });
}
