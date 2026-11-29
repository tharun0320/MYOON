import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/app/navigation/original_bottom_navigation_bar.dart';
import 'package:wearnow_customer/features/account/presentation/screens/account_screen.dart';
import 'package:wearnow_customer/features/account/presentation/widgets/account_components.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/login_screen.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/orders_screen.dart';
import 'package:wearnow_customer/features/wishlist/presentation/screens/wishlist_screen.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Pixel 8 Account landing, normal menus, tabs and safe preview exit',
    (tester) async {
      var converted = false;
      Future<void> settle() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 650));
        await tester.pump(const Duration(milliseconds: 500));
      }

      Future<void> shot(String name) async {
        expect(tester.takeException(), isNull);
        ScaffoldMessenger.of(tester.element(find.byType(AccountScreen)))
            .removeCurrentSnackBar();
        if (!converted) {
          await binding.convertFlutterSurfaceToImage();
          converted = true;
        }
        await binding.reassembleApplication();
        await tester.pump(const Duration(milliseconds: 300));
        final frames = Timer.periodic(
          const Duration(milliseconds: 100),
          (_) => binding.scheduleFrame(),
        );
        try {
          await binding
              .takeScreenshot(name)
              .timeout(const Duration(seconds: 30));
        } finally {
          frames.cancel();
        }
      }

      Future<void> tap(String title) async {
        final target = find.descendant(
          of: find.byType(AccountScreen),
          matching: find.text(title),
        );
        await tester.ensureVisible(target);
        await settle();
        await tester.tap(target);
        await settle();
      }

      Future<void> tab(String id) async {
        await tester.tap(find.byKey(ValueKey('nav-tab-$id')));
        await settle();
      }

      entry.main();
      await settle();
      await tester.tap(find.byKey(const Key('debug_explore_home_button')));
      await settle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final home = tester.state(find.byType(HomeScreen));
      await container
          .read(cartControllerProvider.notifier)
          .add('prod-chennai-01', const CartOptions(size: 'M', color: 'Red'));
      final cart = container.read(cartControllerProvider);
      await tab('account');
      expect(find.byType(AccountScreen), findsOneWidget);
      expect(find.text('Signed out'), findsOneWidget);
      expect(find.text('Development preview · Signed out'), findsOneWidget);
      expect(find.byType(AccountSettingRow), findsNWidgets(11));
      expect(
        tester
            .widget<OriginalBottomNavigationBar>(
              find.byType(OriginalBottomNavigationBar),
            )
            .currentIndex,
        4,
      );
      expect(container.read(authRepositoryProvider).currentUser, isNull);
      await shot('01_account_profile_and_selected_tab');
      await tap('Edit Profile');
      expect(find.text('Keep preview draft'), findsOneWidget);
      await tester.tap(find.byTooltip('Back to Account'));
      await settle();
      for (final title in ['Password & Security']) {
        await tap(title);
        expect(find.textContaining('$title: coming soon.'), findsOneWidget);
      }
      await tester.ensureVisible(find.text('Wishlist & Saved Items'));
      await settle();
      await shot('02_account_and_shopping_menu');
      await tap('Wishlist & Saved Items');
      expect(find.byType(WishlistScreen), findsOneWidget);
      container.read(appRouterProvider).pop();
      await settle();
      await tap('Orders');
      expect(find.byType(OrdersScreen), findsOneWidget);
      final orders = tester.state(find.byType(OrdersScreen));
      await tab('account');
      for (final title in [
        'Saved Payment Methods',
        'Style & Size Preferences',
      ]) {
        await tap(title);
        expect(find.textContaining('$title: coming soon.'), findsOneWidget);
      }
      await tester.ensureVisible(find.text('Log Out'));
      await settle();
      await shot('03_preferences_support_and_logout');
      final account = tester.state(find.byType(AccountScreen));
      final scroll = find.byKey(const PageStorageKey('account-scroll'));
      final position = tester
          .state<ScrollableState>(
            find.descendant(of: scroll, matching: find.byType(Scrollable)),
          )
          .position;
      final offset = position.pixels;
      await tab('home');
      expect(tester.state(find.byType(HomeScreen)), same(home));
      await tab('categories');
      await tab('orders');
      expect(tester.state(find.byType(OrdersScreen)), same(orders));
      await tab('account');
      expect(tester.state(find.byType(AccountScreen)), same(account));
      expect(position.pixels, closeTo(offset, .1));
      await tab('ai');
      expect(
        find.text('Stylist AI: Screen not implemented yet'),
        findsOneWidget,
      );
      expect(find.byType(AccountScreen), findsOneWidget);
      // Complete scroll sequence: top, middle and lower screenshots cover the page.
      position.jumpTo(0);
      await settle();
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      await settle();
      await shot('04_large_text_profile');
      await tester.ensureVisible(find.text('Log Out'));
      await settle();
      await shot('05_large_text_lower_content');
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      await settle();
      await tap('Log Out');
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(
        find.textContaining('No authenticated session was active.'),
        findsOneWidget,
      );
      expect(container.read(cartControllerProvider), same(cart));
      expect(container.read(authRepositoryProvider).currentUser, isNull);
      // The verified exit notice temporarily overlays Login's debug button.
      ScaffoldMessenger.of(tester.element(find.byType(LoginScreen)))
          .removeCurrentSnackBar();
      await settle();
      await tester.ensureVisible(
        find.byKey(const Key('debug_explore_home_button')),
      );
      await tester.tap(find.byKey(const Key('debug_explore_home_button')));
      await settle();
      await tab('account');
      expect(container.read(authRepositoryProvider).currentUser, isNull);
      expect(tester.takeException(), isNull);
    },
  );
}
