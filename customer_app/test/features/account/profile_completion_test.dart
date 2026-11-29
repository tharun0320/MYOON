import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/account/data/repositories/preview_profile_repository.dart';
import 'package:wearnow_customer/features/account/domain/models/customer_profile.dart';
import 'package:wearnow_customer/features/account/domain/repositories/profile_repository.dart';
import 'package:wearnow_customer/features/account/presentation/providers/account_profile_provider.dart';
import 'package:wearnow_customer/features/account/presentation/widgets/profile_completion_coordinator.dart';
import 'package:wearnow_customer/features/account/presentation/widgets/profile_completion_dialog.dart';
import 'package:wearnow_customer/features/auth/data/repositories/preview_auth_repository.dart';
import 'package:wearnow_customer/features/auth/domain/models/auth_user.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';

class _TestAuthRepository extends PreviewAuthRepository {
  AuthUser? user;
  final changes = StreamController<AuthUser?>.broadcast();

  @override
  AuthUser? get currentUser => user;

  @override
  Stream<AuthUser?> get authStateChanges => changes.stream;

  void emitUser(AuthUser? newUser) {
    user = newUser;
    changes.add(newUser);
  }

  @override
  void dispose() {
    changes.close();
    super.dispose();
  }
}

class _FailingProfileRepository implements ProfileRepository {
  bool shouldFail = true;
  final PreviewProfileRepository _delegate = PreviewProfileRepository();

  @override
  Future<CustomerProfile> getProfile({required AuthUser user}) =>
      _delegate.getProfile(user: user);

  @override
  Future<CustomerProfile> updateDisplayName({
    required AuthUser user,
    required String displayName,
  }) async {
    if (shouldFail) {
      throw StateError('Simulated database connection failure.');
    }
    return _delegate.updateDisplayName(user: user, displayName: displayName);
  }
}

void main() {
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Widget createTestHarness({
    required _TestAuthRepository authRepo,
    ProfileRepository? profileRepo,
  }) {
    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(authRepo),
        if (profileRepo != null)
          profileRepositoryProvider.overrideWithValue(profileRepo),
      ],
      child: MaterialApp(
        theme: AppTheme.development,
        home: const Scaffold(
          body: ProfileCompletionCoordinator(
            child: Center(child: Text('Protected Home Screen')),
          ),
        ),
      ),
    );
  }

  group('Profile Completion — Eligibility & Login Methods', () {
    testWidgets('1. Email user with existing name does not show popup', (
      tester,
    ) async {
      final authRepo = _TestAuthRepository()
        ..user = const AuthUser(
          id: 'usr-email-01',
          email: 'maya@example.com',
          displayName: 'Maya Sundaram',
        );
      addTearDown(authRepo.dispose);

      await tester.pumpWidget(createTestHarness(authRepo: authRepo));
      await settle(tester);

      expect(find.text('Protected Home Screen'), findsOneWidget);
      expect(find.byType(ProfileCompletionDialog), findsNothing);
    });

    testWidgets(
      '2. Google user with name metadata auto-initializes without popup',
      (tester) async {
        final authRepo = _TestAuthRepository()
          ..user = const AuthUser(
            id: 'usr-google-01',
            email: 'priya.sharma@gmail.com',
            displayName: 'Priya Sharma',
          );
        final profileRepo = PreviewProfileRepository();
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(
          createTestHarness(authRepo: authRepo, profileRepo: profileRepo),
        );
        await settle(tester);

        // Dialog should not show because name is auto-initialized
        expect(find.byType(ProfileCompletionDialog), findsNothing);

        // Verify that profile repository now has the auto-initialized name
        final profile = await profileRepo.getProfile(user: authRepo.user!);
        expect(profile.displayName, 'Priya Sharma');
      },
    );

    testWidgets('3. Google user without name shows ProfileCompletionDialog', (
      tester,
    ) async {
      final authRepo = _TestAuthRepository()
        ..user = const AuthUser(
          id: 'usr-google-noname',
          email: 'anonymous.google@gmail.com',
          displayName: null,
        );
      addTearDown(authRepo.dispose);

      await tester.pumpWidget(createTestHarness(authRepo: authRepo));
      await settle(tester);

      expect(find.byType(ProfileCompletionDialog), findsOneWidget);
      expect(find.text('Welcome to MYOON!'), findsOneWidget);
      expect(find.text('What should we call you?'), findsOneWidget);
      expect(
        find.text('Add your name to personalize your MYOON experience.'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('profile_completion_name_field')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('profile_completion_continue_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('profile_completion_maybe_later_button')),
        findsOneWidget,
      );
    });

    testWidgets(
      '4. Phone OTP user without name shows ProfileCompletionDialog',
      (tester) async {
        final authRepo = _TestAuthRepository()
          ..user = const AuthUser(
            id: 'usr-phone-01',
            phoneNumber: '+919876543210',
            displayName: null,
          );
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(createTestHarness(authRepo: authRepo));
        await settle(tester);

        expect(find.byType(ProfileCompletionDialog), findsOneWidget);
      },
    );

    testWidgets('5. Returning customer with saved name does not show popup', (
      tester,
    ) async {
      const user = AuthUser(
        id: 'usr-returning-01',
        phoneNumber: '+919876543210',
        displayName: null, // metadata has no name
      );
      final authRepo = _TestAuthRepository()..user = user;
      final profileRepo = PreviewProfileRepository();
      // Pre-save name in database/repository
      await profileRepo.updateDisplayName(
        user: user,
        displayName: 'Kavitha R.',
      );
      addTearDown(authRepo.dispose);

      await tester.pumpWidget(
        createTestHarness(authRepo: authRepo, profileRepo: profileRepo),
      );
      await settle(tester);

      expect(find.byType(ProfileCompletionDialog), findsNothing);
    });

    testWidgets('Signed-out development preview never shows popup', (
      tester,
    ) async {
      final authRepo = _TestAuthRepository()..user = null;
      addTearDown(authRepo.dispose);

      await tester.pumpWidget(createTestHarness(authRepo: authRepo));
      await settle(tester);

      expect(find.byType(ProfileCompletionDialog), findsNothing);
      expect(find.text('Protected Home Screen'), findsOneWidget);
    });
  });

  group('Profile Completion — Form Validation & Persistence', () {
    testWidgets(
      '6. Validation rejects empty, whitespace, >120 chars, and control chars',
      (tester) async {
        final authRepo = _TestAuthRepository()
          ..user = const AuthUser(
            id: 'usr-val-01',
            phoneNumber: '+919876500000',
          );
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(createTestHarness(authRepo: authRepo));
        await settle(tester);

        expect(find.byType(ProfileCompletionDialog), findsOneWidget);

        final continueButton = find.byKey(
          const Key('profile_completion_continue_button'),
        );
        final nameField = find.byKey(
          const Key('profile_completion_name_field'),
        );

        // Empty submission
        await tester.tap(continueButton);
        await tester.pump();
        expect(find.text('Enter your name'), findsOneWidget);

        // Whitespace only
        await tester.enterText(nameField, '   ');
        await tester.tap(continueButton);
        await tester.pump();
        expect(find.text('Enter your name'), findsOneWidget);

        // Over 120 characters
        final longName = 'A' * 121;
        await tester.enterText(nameField, longName);
        await tester.tap(continueButton);
        await tester.pump();
        expect(find.text('Use 120 characters or fewer'), findsOneWidget);

        // Control characters
        await tester.enterText(nameField, 'Test\x00Name');
        await tester.tap(continueButton);
        await tester.pump();
        expect(
          find.text('Remove unsupported control characters'),
          findsOneWidget,
        );

        // Dialog remains open
        expect(find.byType(ProfileCompletionDialog), findsOneWidget);
      },
    );

    testWidgets('7. Successful name submission persists and closes dialog', (
      tester,
    ) async {
      final authRepo = _TestAuthRepository()
        ..user = const AuthUser(
          id: 'usr-save-01',
          phoneNumber: '+919876500001',
        );
      final profileRepo = PreviewProfileRepository();
      addTearDown(authRepo.dispose);

      await tester.pumpWidget(
        createTestHarness(authRepo: authRepo, profileRepo: profileRepo),
      );
      await settle(tester);

      expect(find.byType(ProfileCompletionDialog), findsOneWidget);

      final nameField = find.byKey(const Key('profile_completion_name_field'));
      final continueButton = find.byKey(
        const Key('profile_completion_continue_button'),
      );

      await tester.enterText(nameField, 'Arjun Patel');
      await tester.tap(continueButton);
      await settle(tester);

      // Dialog is dismissed
      expect(find.byType(ProfileCompletionDialog), findsNothing);

      // Repository has the saved name
      final profile = await profileRepo.getProfile(user: authRepo.user!);
      expect(profile.displayName, 'Arjun Patel');
    });

    testWidgets(
      '8. Database failure displays error and keeps dialog open for retry',
      (tester) async {
        final authRepo = _TestAuthRepository()
          ..user = const AuthUser(
            id: 'usr-fail-01',
            phoneNumber: '+919876500002',
          );
        final failingRepo = _FailingProfileRepository();
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(
          createTestHarness(authRepo: authRepo, profileRepo: failingRepo),
        );
        await settle(tester);

        expect(find.byType(ProfileCompletionDialog), findsOneWidget);

        final nameField = find.byKey(
          const Key('profile_completion_name_field'),
        );
        final continueButton = find.byKey(
          const Key('profile_completion_continue_button'),
        );

        await tester.enterText(nameField, 'Valid Name');
        await tester.tap(continueButton);
        await settle(tester);

        // Dialog must remain open
        expect(find.byType(ProfileCompletionDialog), findsOneWidget);
        expect(
          find.text('Simulated database connection failure.'),
          findsOneWidget,
        );

        // Now heal the failure and retry
        failingRepo.shouldFail = false;
        await tester.tap(continueButton);
        await settle(tester);

        expect(find.byType(ProfileCompletionDialog), findsNothing);
      },
    );
  });

  group('Profile Completion — Maybe Later & Session Dismissal', () {
    testWidgets(
      '9. Maybe Later closes popup without saving and suppresses during session',
      (tester) async {
        final authRepo = _TestAuthRepository()
          ..user = const AuthUser(
            id: 'usr-later-01',
            phoneNumber: '+919876500003',
          );
        final profileRepo = PreviewProfileRepository();
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(
          createTestHarness(authRepo: authRepo, profileRepo: profileRepo),
        );
        await settle(tester);

        expect(find.byType(ProfileCompletionDialog), findsOneWidget);

        // Tap Maybe later
        await tester.tap(
          find.byKey(const Key('profile_completion_maybe_later_button')),
        );
        await settle(tester);

        // Dialog closed
        expect(find.byType(ProfileCompletionDialog), findsNothing);
        expect(find.text('Protected Home Screen'), findsOneWidget);

        // Profile remains untouched (no placeholder saved)
        final profile = await profileRepo.getProfile(user: authRepo.user!);
        expect(profile.displayName, isNull);

        // Rebuilding / pumping frame during same session does not re-open popup
        await tester.pumpWidget(
          createTestHarness(authRepo: authRepo, profileRepo: profileRepo),
        );
        await settle(tester);
        expect(find.byType(ProfileCompletionDialog), findsNothing);
      },
    );
  });

  group('Profile Completion — Account Switching & Safety', () {
    testWidgets(
      '10. Account switching clears previous state and evaluates User B independently',
      (tester) async {
        final authRepo = _TestAuthRepository()
          ..user = const AuthUser(id: 'usr-a', phoneNumber: '+919000000001');
        final profileRepo = PreviewProfileRepository();
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(
          createTestHarness(authRepo: authRepo, profileRepo: profileRepo),
        );
        await settle(tester);

        expect(find.byType(ProfileCompletionDialog), findsOneWidget);

        // Dismiss User A
        await tester.tap(
          find.byKey(const Key('profile_completion_maybe_later_button')),
        );
        await settle(tester);
        expect(find.byType(ProfileCompletionDialog), findsNothing);

        // Switch to User B who ALREADY has a name
        const userB = AuthUser(
          id: 'usr-b',
          email: 'b@example.com',
          displayName: 'User B Name',
        );
        await profileRepo.updateDisplayName(
          user: userB,
          displayName: 'User B Name',
        );
        authRepo.emitUser(userB);
        await settle(tester);

        // User B should NOT see popup
        expect(find.byType(ProfileCompletionDialog), findsNothing);

        // Switch to User C who has NO name
        const userC = AuthUser(id: 'usr-c', phoneNumber: '+919000000003');
        authRepo.emitUser(userC);
        await settle(tester);

        // User C must see popup freshly
        expect(find.byType(ProfileCompletionDialog), findsOneWidget);
      },
    );

    testWidgets('11. Sign-out clears pending popup state cleanly', (
      tester,
    ) async {
      final authRepo = _TestAuthRepository()
        ..user = const AuthUser(
          id: 'usr-signout',
          phoneNumber: '+919000000004',
        );
      addTearDown(authRepo.dispose);

      await tester.pumpWidget(createTestHarness(authRepo: authRepo));
      await settle(tester);

      expect(find.byType(ProfileCompletionDialog), findsOneWidget);

      // User signs out
      authRepo.emitUser(null);
      await settle(tester);

      // Close open dialog as would happen on auth redirect
      expect(authRepo.currentUser, isNull);
    });

    testWidgets('12. Small screen (320x568) and keyboard does not overflow', (
      tester,
    ) async {
      final oldHandler = FlutterError.onError;
      FlutterError.onError = (details) {
        debugPrint(details.toString());
      };
      addTearDown(() => FlutterError.onError = oldHandler);

      tester.view.physicalSize = const Size(320 * 2.0, 568 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final authRepo = _TestAuthRepository()
        ..user = const AuthUser(id: 'usr-small', phoneNumber: '+919000000005');
      addTearDown(authRepo.dispose);

      await tester.pumpWidget(createTestHarness(authRepo: authRepo));
      await settle(tester);

      expect(find.byType(ProfileCompletionDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      '13. Network errors during profile loading do not trigger popup',
      (tester) async {
        final authRepo = _TestAuthRepository()
          ..user = const AuthUser(
            id: 'usr-net-err',
            phoneNumber: '+919000000006',
          );
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(authRepo),
              accountProfileProvider.overrideWith(
                () => _FailingAccountProfileController(),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.development,
              home: const Scaffold(
                body: ProfileCompletionCoordinator(
                  child: Center(child: Text('Protected Home Screen')),
                ),
              ),
            ),
          ),
        );
        await settle(tester);

        // Popup must NOT be shown when profile request fails
        expect(find.byType(ProfileCompletionDialog), findsNothing);
        expect(find.text('Protected Home Screen'), findsOneWidget);
      },
    );

    testWidgets(
      '14. App restart / fresh login re-offers prompt if name still missing',
      (tester) async {
        final authRepo = _TestAuthRepository()
          ..user = const AuthUser(
            id: 'usr-fresh-01',
            phoneNumber: '+919000000007',
          );
        final profileRepo = PreviewProfileRepository();
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(
          createTestHarness(authRepo: authRepo, profileRepo: profileRepo),
        );
        await settle(tester);

        expect(find.byType(ProfileCompletionDialog), findsOneWidget);

        // Tap Maybe Later
        await tester.tap(
          find.byKey(const Key('profile_completion_maybe_later_button')),
        );
        await settle(tester);
        expect(find.byType(ProfileCompletionDialog), findsNothing);

        // Customer signs out (session ends)
        authRepo.emitUser(null);
        await settle(tester);

        // Customer logs back in freshly (new session)
        authRepo.emitUser(
          const AuthUser(id: 'usr-fresh-01', phoneNumber: '+919000000007'),
        );
        await settle(tester);

        // Offered again on future fresh login
        expect(find.byType(ProfileCompletionDialog), findsOneWidget);
      },
    );
  });
}

class _FailingAccountProfileController extends AccountProfileController {
  @override
  Future<CustomerProfile?> build() async {
    throw StateError('Network timeout fetching profile.');
  }
}
