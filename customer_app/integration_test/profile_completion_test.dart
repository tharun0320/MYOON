import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/features/account/domain/models/customer_profile.dart';
import 'package:wearnow_customer/features/account/domain/repositories/profile_repository.dart';
import 'package:wearnow_customer/features/account/presentation/providers/account_profile_provider.dart';
import 'package:wearnow_customer/features/account/presentation/widgets/profile_completion_dialog.dart';
import 'package:wearnow_customer/features/auth/data/repositories/preview_auth_repository.dart';
import 'package:wearnow_customer/features/auth/domain/models/auth_user.dart';
import 'package:wearnow_customer/features/auth/domain/repositories/auth_repository.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';

class _CapturingAuthRepository extends PreviewAuthRepository
    implements ConnectedAuthRepository {
  AuthUser? user;
  final StreamController<AuthUser?> changes =
      StreamController<AuthUser?>.broadcast();

  @override
  bool get isRecoverySession => false;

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

class _CapturingProfileRepository implements ProfileRepository {
  CustomerProfile? profile;

  @override
  Future<CustomerProfile> getProfile({required AuthUser user}) async {
    return profile ??
        CustomerProfile(
          id: user.id,
          displayName: user.displayName,
          phoneNumber: user.phoneNumber,
          photoUrl: user.photoUrl,
        );
  }

  @override
  Future<CustomerProfile> updateDisplayName({
    required AuthUser user,
    required String displayName,
  }) async {
    profile = CustomerProfile(
      id: user.id,
      displayName: displayName,
      phoneNumber: user.phoneNumber,
      photoUrl: user.photoUrl,
    );
    return profile!;
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Pixel 8 Profile Completion Modal Visuals', (tester) async {
    final authRepo = _CapturingAuthRepository()
      ..user = const AuthUser(
        id: 'usr-new-phone-99',
        phoneNumber: '+919876543210',
        displayName: null,
      );
    addTearDown(authRepo.dispose);

    final profileRepo = _CapturingProfileRepository();

    var converted = false;
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> shot(String name) async {
      expect(tester.takeException(), isNull);
      if (!converted) {
        await binding.convertFlutterSurfaceToImage();
        converted = true;
        await tester.pump(const Duration(milliseconds: 500));
      }
      await binding.reassembleApplication();
      await tester.pump(const Duration(milliseconds: 400));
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

    runApp(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepo),
          profileRepositoryProvider.overrideWithValue(profileRepo),
          cartPersistenceEnabledProvider.overrideWithValue(false),
        ],
        child: const CustomerApp(),
      ),
    );

    await settle();
    await tester.pump(const Duration(milliseconds: 600));
    await settle();

    // 1. Popup appears automatically in empty state
    expect(find.byType(ProfileCompletionDialog), findsOneWidget);
    expect(find.text('Welcome to MYOON!'), findsOneWidget);
    expect(find.text('What should we call you?'), findsOneWidget);
    await shot('01_profile_completion_empty');

    // 2. Filled state with name entered
    final nameField = find.byKey(const Key('profile_completion_name_field'));
    await tester.enterText(nameField, 'Tharun Kumar');
    await settle();
    await shot('02_profile_completion_filled');

    // 3. Validation error state: clear text and submit
    await tester.enterText(nameField, '');
    await settle();
    await tester.tap(
      find.byKey(const Key('profile_completion_continue_button')),
    );
    await settle();
    expect(find.text('Enter your name'), findsOneWidget);
    await shot('03_profile_completion_error');
  });
}
