import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/account/presentation/providers/account_profile_provider.dart';
import 'package:wearnow_customer/features/account/presentation/screens/account_screen.dart';
import 'package:wearnow_customer/features/account/presentation/screens/edit_profile_screen.dart';
import 'package:wearnow_customer/features/auth/data/repositories/preview_auth_repository.dart';
import 'package:wearnow_customer/features/auth/domain/models/auth_user.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';

class _SessionRepository extends PreviewAuthRepository {
  AuthUser? user;
  final changes = StreamController<AuthUser?>.broadcast();
  @override
  AuthUser? get currentUser => user;
  @override
  Stream<AuthUser?> get authStateChanges => changes.stream;

  @override
  void dispose() {
    changes.close();
    super.dispose();
  }
}

void main() {
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<ProviderContainer> open(WidgetTester tester, {AuthUser? user}) async {
    final sessionRepo = _SessionRepository()..user = user;
    addTearDown(sessionRepo.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(sessionRepo)],
        child: const CustomerApp(),
      ),
    );
    await settle(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CustomerApp)),
    );
    container.read(appRouterProvider).go('/account');
    await settle(tester);
    await tester.tap(find.text('Edit Profile'));
    await settle(tester);
    return container;
  }

  testWidgets('normal navigation, missing data and unchanged cancel', (
    tester,
  ) async {
    await open(tester);
    expect(find.byType(EditProfileScreen), findsOneWidget);
    expect(find.text('Not supplied'), findsNWidgets(2));
    expect(find.text('Sign in to save'), findsOneWidget);
    expect(
      find.textContaining(
        'You are currently signed out in development preview',
      ),
      findsOneWidget,
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('Back to Account'));
    await settle(tester);
    expect(find.byType(AccountScreen), findsOneWidget);
  });

  testWidgets(
    'supplied profile identity is read-only; save updates profile name',
    (tester) async {
      const user = AuthUser(
        id: 'test-profile',
        displayName: 'Test Name',
        email: 'test@example.invalid',
        phoneNumber: 'Test phone',
      );
      final container = await open(tester, user: user);
      expect(find.text('Test Name'), findsOneWidget);
      for (final key in ['profile-email', 'profile-phone']) {
        expect(
          tester
              .widget<TextField>(
                find.descendant(
                  of: find.byKey(Key(key)),
                  matching: find.byType(TextField),
                ),
              )
              .readOnly,
          isTrue,
        );
      }
      await tester.enterText(
        find.byKey(const Key('profile-name')),
        'Updated Customer Name',
      );
      final save = find.text('Save Changes');
      await settle(tester);
      await tester.ensureVisible(save);
      await settle(tester);
      await tester.tap(save);
      await settle(tester);
      expect(find.text('Profile updated successfully'), findsOneWidget);
      expect(find.byType(AccountScreen), findsOneWidget);

      final profile = await container.read(accountProfileProvider.future);
      expect(profile?.displayName, 'Updated Customer Name');
    },
  );

  testWidgets('invalid name, unsaved keep-editing and discard', (tester) async {
    await open(
      tester,
      user: const AuthUser(id: 'usr-validation', displayName: 'Valid User'),
    );
    await tester.enterText(find.byKey(const Key('profile-name')), ' ');
    final save = find.text('Save Changes');
    await settle(tester);
    await tester.ensureVisible(save);
    await settle(tester);
    await tester.tap(save);
    await settle(tester);
    expect(find.text('Enter your name'), findsWidgets);
    await tester.tap(find.byTooltip('Back to Account'));
    await settle(tester);
    await tester.tap(find.text('Keep editing'));
    await settle(tester);
    expect(find.byType(EditProfileScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Back to Account'));
    await settle(tester);
    await tester.tap(find.text('Discard'));
    await settle(tester);
    expect(find.byType(AccountScreen), findsOneWidget);
  });

  for (final scale in [1.0, 2.0, 3.0]) {
    testWidgets('small screen keyboard and large text $scale', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);

      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await settle(tester);
      await tester.showKeyboard(find.byKey(const Key('profile-name')));
      tester.view.viewInsets = const FakeViewPadding(bottom: 220);
      addTearDown(tester.view.resetViewInsets);
      await settle(tester);
      await tester.ensureVisible(find.text('Cancel'));
      await settle(tester);
      expect(tester.takeException(), isNull);
    });
  }
}
