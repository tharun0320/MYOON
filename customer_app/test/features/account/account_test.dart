import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/app/navigation/navigation_access.dart';
import 'package:wearnow_customer/app/navigation/original_bottom_navigation_bar.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/account/presentation/providers/account_profile_provider.dart';
import 'package:wearnow_customer/features/account/presentation/screens/account_screen.dart';
import 'package:wearnow_customer/features/account/presentation/widgets/account_components.dart';
import 'package:wearnow_customer/features/auth/data/repositories/preview_auth_repository.dart';
import 'package:wearnow_customer/features/auth/domain/models/auth_user.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/login_screen.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/categories/presentation/screens/categories_screen.dart';
import 'package:wearnow_customer/features/orders/presentation/providers/orders_provider.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_list_entry.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/orders_screen.dart';
import 'package:wearnow_customer/features/wishlist/presentation/providers/wishlist_provider.dart';
import 'package:wearnow_customer/features/wishlist/presentation/screens/wishlist_screen.dart';
import 'package:wearnow_customer/features/addresses/presentation/address_screens.dart';
import 'package:wearnow_customer/features/support/help_support_screen.dart';
import 'package:wearnow_customer/features/settings/settings_screen.dart';

class _SessionRepository extends PreviewAuthRepository {
  AuthUser? user;
  final changes = StreamController<AuthUser?>.broadcast();
  int signOutCalls = 0;
  bool failSignOut = false;
  @override
  AuthUser? get currentUser => user;
  @override
  Stream<AuthUser?> get authStateChanges => changes.stream;
  @override
  Future<void> signOut() async {
    signOutCalls++;
    if (failSignOut) throw StateError('Unavailable test service');
    user = null;
    changes.add(null);
  }

  @override
  void dispose() {
    changes.close();
    super.dispose();
  }
}

void main() {
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<ProviderContainer> app(
    WidgetTester tester, {
    _SessionRepository? repository,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (repository != null)
            authRepositoryProvider.overrideWithValue(repository),
        ],
        child: const CustomerApp(),
      ),
    );
    await settle(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CustomerApp)),
    );
    container.read(appRouterProvider).go('/account');
    await settle(tester);
    return container;
  }

  Future<void> tapRow(WidgetTester tester, String title) async {
    final target = find.descendant(
      of: find.byType(AccountScreen),
      matching: find.text(title),
    );
    await tester.ensureVisible(target);
    await settle(tester);
    await tester.tap(target);
    await settle(tester);
  }

  test(
    'existing preview auth stays signed out and release guard denies Account',
    () async {
      final repository = PreviewAuthRepository();
      addTearDown(repository.dispose);
      expect(repository.currentUser, isNull);
      expect(
        navigationPreviewRedirect('/account', isDebugBuild: false),
        '/login',
      );
      expect(navigationPreviewRedirect('/account', isDebugBuild: true), isNull);
    },
  );

  test(
    'profile projection follows existing repository without another session',
    () async {
      final repository = _SessionRepository()
        ..user = const AuthUser(id: 'test-user', displayName: 'Test Name');
      final container = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(repository.dispose);
      addTearDown(container.dispose);
      final subscription = container.listen(accountProfileProvider, (_, _) {});
      addTearDown(subscription.close);
      final profile = await container.read(accountProfileProvider.future);
      expect(profile?.displayName, 'Test Name');
      expect(profile?.id, 'test-user');
      repository.user = null;
      repository.changes.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(await container.read(accountProfileProvider.future), isNull);
    },
  );

  testWidgets('source structure, signed-out fallback and exact menu ordering', (
    tester,
  ) async {
    final container = await app(tester);
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Signed out'), findsOneWidget);
    expect(find.text('No authenticated profile'), findsOneWidget);
    expect(find.text('Development preview · Signed out'), findsOneWidget);
    expect(find.text('Edit Profile'), findsOneWidget);
    expect(
      tester
          .widgetList<AccountGroupCard>(find.byType(AccountGroupCard))
          .map((c) => c.title),
      ['Shopping & Activity', 'Support & Privacy'],
    );
    expect(
      tester
          .widgetList<AccountSettingRow>(find.byType(AccountSettingRow))
          .map((r) => r.title),
      [
        'My Orders',
        'Saved Addresses',
        'Wishlist',
        'Help & Support',
        'Privacy and Account',
      ],
    );
    expect(find.textContaining('Alex Vance'), findsNothing);
    expect(find.textContaining('VIP Member'), findsNothing);
    expect(find.textContaining('4821'), findsNothing);
    expect(find.textContaining('Push & SMS enabled'), findsNothing);
    expect(container.read(authRepositoryProvider).currentUser, isNull);
    expect(
      tester
          .widget<OriginalBottomNavigationBar>(
            find.byType(OriginalBottomNavigationBar),
          )
          .currentIndex,
      4,
    );
  });

  for (final user in [
    const AuthUser(
      id: 'test-supplied',
      displayName: 'Test Customer',
      phoneNumber: 'Test phone',
      email: 'test@example.invalid',
    ),
    const AuthUser(
      id: 'test-missing',
      displayName: ' ',
      email: '',
      phoneNumber: '',
    ),
    const AuthUser(id: 'test-email', email: 'test@example.invalid'),
  ]) {
    testWidgets('profile shows only supplied fields: ${user.id}', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.development,
          home: Scaffold(
            body: AccountProfileHeader(user: user, onEdit: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (user.id == 'test-supplied') {
        expect(find.text('Test Customer'), findsOneWidget);
        expect(find.text('TC'), findsOneWidget);
        expect(find.text('Test phone'), findsOneWidget);
        expect(find.text('test@example.invalid'), findsOneWidget);
      } else {
        expect(find.text('Customer'), findsOneWidget);
        expect(find.byIcon(Icons.person), findsNothing);
        if (user.id == 'test-email') {
          expect(find.text('test@example.invalid'), findsOneWidget);
        } else {
          expect(find.text('No contact details supplied'), findsOneWidget);
        }
      }
      expect(find.textContaining('VIP'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'photo failure falls back to source initials without layout errors',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AccountProfileHeader(
              user: const AuthUser(
                id: 'test-image',
                displayName: 'Test Photo',
                photoUrl: 'https://example.invalid/test.png',
              ),
              onEdit: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('TP'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'existing Wishlist and Orders destinations, shared dynamic counts',
    (tester) async {
      final container = await app(tester);
      await container
          .read(wishlistProvider.notifier)
          .toggleWishlist('prod-chennai-01', onError: (_) {});
      await settle(tester);
      expect(find.text('1 saved item'), findsOneWidget);
      expect(find.text('0 orders'), findsOneWidget);
      await tapRow(tester, 'Wishlist');
      expect(find.byType(WishlistScreen), findsOneWidget);
      container.read(appRouterProvider).pop();
      await settle(tester);
      expect(find.byType(AccountScreen), findsOneWidget);
      await tapRow(tester, 'My Orders');
      expect(find.byType(OrdersScreen), findsOneWidget);
      expect(
        tester
            .widget<OriginalBottomNavigationBar>(
              find.byType(OriginalBottomNavigationBar),
            )
            .currentIndex,
        3,
      );
    },
  );

  testWidgets('addresses, help, and settings destinations connect accurately', (
    tester,
  ) async {
    final container = await app(tester);
    await tapRow(tester, 'Saved Addresses');
    expect(find.byType(SavedAddressesScreen), findsOneWidget);
    container.read(appRouterProvider).pop();
    await settle(tester);
    expect(find.byType(AccountScreen), findsOneWidget);

    await tapRow(tester, 'Help & Support');
    expect(find.byType(HelpSupportScreen), findsOneWidget);
    container.read(appRouterProvider).pop();
    await settle(tester);
    expect(find.byType(AccountScreen), findsOneWidget);

    await tapRow(tester, 'Privacy and Account');
    expect(find.byType(SettingsScreen), findsOneWidget);
    container.read(appRouterProvider).pop();
    await settle(tester);
    expect(find.byType(AccountScreen), findsOneWidget);
  });

  testWidgets(
    'leaving preview retains carts and saved IDs without remote signout',
    (tester) async {
      final repository = _SessionRepository();
      addTearDown(repository.dispose);
      final container = await app(tester, repository: repository);
      await tester.runAsync(
        () => container
            .read(cartControllerProvider.notifier)
            .add('prod-chennai-01', const CartOptions(size: 'M', color: 'Red')),
      );
      await container
          .read(wishlistProvider.notifier)
          .toggleWishlist('prod-chennai-01', onError: (_) {});
      final cart = container.read(cartControllerProvider);
      await tapRow(tester, 'Log Out');
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(
        find.textContaining('No authenticated session was active.'),
        findsOneWidget,
      );
      expect(repository.signOutCalls, 0);
      expect(container.read(cartControllerProvider), same(cart));
      expect(container.read(wishlistProvider), contains('prod-chennai-01'));
      expect(repository.currentUser, isNull);
    },
  );

  testWidgets(
    'supported session signout uses existing repository and handles failure',
    (tester) async {
      final repository = _SessionRepository()
        ..user = const AuthUser(id: 'test-session')
        ..failSignOut = true;
      addTearDown(repository.dispose);
      await app(tester, repository: repository);
      await tapRow(tester, 'Log Out');
      expect(repository.signOutCalls, 1);
      expect(
        find.text('Sign out is unavailable. Please try again.'),
        findsOneWidget,
      );
      expect(find.byType(AccountScreen), findsOneWidget);
      repository.failSignOut = false;
      await tapRow(tester, 'Log Out');
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(repository.user, isNull);
    },
  );

  testWidgets(
    'tab switch retains Home, Categories, Orders filters and Account scroll',
    (tester) async {
      await tester.pumpWidget(const ProviderScope(child: CustomerApp()));
      await settle(tester);
      await tester.tap(find.byKey(const Key('debug_explore_home_button')));
      await settle(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final homeState = tester.state(find.byType(HomeScreen));
      await tester.tap(find.byKey(const ValueKey('nav-tab-categories')));
      await settle(tester);
      final categoryState = tester.state(find.byType(CategoriesScreen));
      await tester.tap(find.byKey(const ValueKey('nav-tab-orders')));
      await settle(tester);
      final ordersState = tester.state(find.byType(OrdersScreen));
      container.read(ordersTabProvider.notifier).select(OrdersTab.past);
      await tester.tap(find.byKey(const ValueKey('nav-tab-account')));
      await settle(tester);
      final accountState = tester.state(find.byType(AccountScreen));
      final scroll = find.byKey(const PageStorageKey('account-scroll'));
      await tester.drag(scroll, const Offset(0, -650));
      await settle(tester);
      final position = tester
          .state<ScrollableState>(
            find.descendant(of: scroll, matching: find.byType(Scrollable)),
          )
          .position;
      final offset = position.pixels;
      expect(offset, greaterThan(0));
      for (final tab in ['home', 'categories', 'orders']) {
        await tester.tap(find.byKey(ValueKey('nav-tab-$tab')));
        await settle(tester);
        if (tab == 'home') {
          expect(tester.state(find.byType(HomeScreen)), same(homeState));
        }
        if (tab == 'categories') {
          expect(
            tester.state(find.byType(CategoriesScreen)),
            same(categoryState),
          );
        }
        if (tab == 'orders') {
          expect(tester.state(find.byType(OrdersScreen)), same(ordersState));
        }
      }
      await tester.tap(find.byKey(const ValueKey('nav-tab-account')));
      await settle(tester);
      expect(tester.state(find.byType(AccountScreen)), same(accountState));
      expect(position.pixels, closeTo(offset, .1));
      expect(container.read(ordersTabProvider), OrdersTab.past);
      expect(container.read(authRepositoryProvider).currentUser, isNull);
    },
  );

  testWidgets(
    'menu semantics, keyboard activation and accessible minimum height',
    (tester) async {
      var taps = 0;
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AccountSettingRow(
              title: 'Test row',
              icon: Icons.person,
              onTap: () => taps++,
            ),
          ),
        ),
      );
      expect(
        tester.getSize(find.byType(AccountSettingRow)).height,
        greaterThanOrEqualTo(60),
      );
      expect(
        tester.getSemantics(find.byType(AccountSettingRow)),
        matchesSemantics(
          label: 'Test row',
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(taps, 1);
      semantics.dispose();
    },
  );

  for (final size in [
    const Size(320, 568),
    const Size(412, 915),
    const Size(800, 600),
  ]) {
    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets('scrollable responsive Account $size at $scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        // Exercise Account at unrestricted text scales without redesigning the
        // existing fixed-height bottom bar (its baseline supports up to 1.5x).
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(home: Scaffold(body: AccountScreen())),
          ),
        );
        await settle(tester);
        await tester.ensureVisible(find.text('Log Out'));
        await settle(tester);
        expect(find.text('Log Out').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
