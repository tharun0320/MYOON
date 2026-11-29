import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/account/data/repositories/preview_profile_repository.dart';
import 'package:wearnow_customer/features/account/domain/models/customer_profile.dart';
import 'package:wearnow_customer/features/auth/domain/models/auth_user.dart';

void main() {
  group('CustomerProfile domain model', () {
    const user = AuthUser(
      id: 'usr-12345',
      displayName: 'Maya Sundaram',
      email: 'maya@example.com',
      phoneNumber: '+919876543210',
      photoUrl: 'https://example.com/avatar.jpg',
    );

    test('fromAuthUser maps all fields accurately', () {
      final profile = CustomerProfile.fromAuthUser(user);
      expect(profile.id, 'usr-12345');
      expect(profile.displayName, 'Maya Sundaram');
      expect(profile.email, 'maya@example.com');
      expect(profile.phoneNumber, '+919876543210');
      expect(profile.photoUrl, 'https://example.com/avatar.jpg');
    });

    test('toAuthUser preserves user identity and contact fields', () {
      final profile = CustomerProfile.fromAuthUser(user);
      final mappedUser = profile.toAuthUser();
      expect(mappedUser.id, user.id);
      expect(mappedUser.displayName, user.displayName);
      expect(mappedUser.email, user.email);
      expect(mappedUser.phoneNumber, user.phoneNumber);
      expect(mappedUser.photoUrl, user.photoUrl);
    });

    test('copyWith updates display name immutably while preserving id', () {
      final profile = CustomerProfile.fromAuthUser(user);
      final updated = profile.copyWith(displayName: 'Maya S.');
      expect(updated.id, 'usr-12345');
      expect(updated.displayName, 'Maya S.');
      expect(updated.email, 'maya@example.com');
      expect(profile.displayName, 'Maya Sundaram'); // original intact
    });
  });

  group('PreviewProfileRepository', () {
    late PreviewProfileRepository repository;
    const testUser = AuthUser(
      id: 'usr-preview-01',
      displayName: 'Initial Name',
      email: 'preview@example.com',
      phoneNumber: '+919876500000',
    );

    setUp(() {
      repository = PreviewProfileRepository();
    });

    test('getProfile returns profile projection of AuthUser', () async {
      final profile = await repository.getProfile(user: testUser);
      expect(profile.id, testUser.id);
      expect(profile.displayName, 'Initial Name');
      expect(profile.email, 'preview@example.com');
      expect(profile.phoneNumber, '+919876500000');
    });

    test('updateDisplayName stores valid name and reflects in subsequent getProfile', () async {
      final updated = await repository.updateDisplayName(
        user: testUser,
        displayName: 'Updated Name',
      );
      expect(updated.displayName, 'Updated Name');
      expect(updated.id, testUser.id);

      final fetched = await repository.getProfile(user: testUser);
      expect(fetched.displayName, 'Updated Name');
    });

    test('validation rejects empty or whitespace-only names', () {
      expect(
        () => repository.updateDisplayName(user: testUser, displayName: ''),
        throwsArgumentError,
      );
      expect(
        () => repository.updateDisplayName(user: testUser, displayName: '   '),
        throwsArgumentError,
      );
    });

    test('validation rejects names exceeding 120 characters', () {
      final longName = 'A' * 121;
      expect(
        () =>
            repository.updateDisplayName(user: testUser, displayName: longName),
        throwsArgumentError,
      );
    });

    test('validation rejects names containing control characters', () {
      expect(
        () => repository.updateDisplayName(
          user: testUser,
          displayName: 'Name\x00Bad',
        ),
        throwsArgumentError,
      );
      expect(
        () => repository.updateDisplayName(
          user: testUser,
          displayName: 'Name\x1FBad',
        ),
        throwsArgumentError,
      );
    });

    test('validation accepts 120 character name with valid unicode', () async {
      final validMaxName = 'A' * 120;
      final profile = await repository.updateDisplayName(
        user: testUser,
        displayName: validMaxName,
      );
      expect(profile.displayName, validMaxName);
    });

    test('clear resets custom names', () async {
      await repository.updateDisplayName(
        user: testUser,
        displayName: 'Custom Name',
      );
      repository.clear();
      final reset = await repository.getProfile(user: testUser);
      expect(reset.displayName, 'Initial Name');
    });
  });

  group('Account switching and customer data isolation', () {
    late PreviewProfileRepository repository;
    const userA = AuthUser(
      id: 'usr-customer-a',
      displayName: 'Customer A',
      email: 'a@example.com',
      phoneNumber: '+919876500001',
    );
    const userB = AuthUser(
      id: 'usr-customer-b',
      displayName: 'Customer B',
      email: 'b@example.com',
      phoneNumber: '+919876500002',
    );

    setUp(() {
      repository = PreviewProfileRepository();
    });

    test('account switching never leaks User A data to User B', () async {
      await repository.updateDisplayName(
        user: userA,
        displayName: 'Private A Details',
      );

      final profileB = await repository.getProfile(user: userB);
      expect(profileB.id, userB.id);
      expect(profileB.displayName, 'Customer B');
      expect(profileB.email, 'b@example.com');
      expect(profileB.phoneNumber, '+919876500002');
      expect(profileB.displayName, isNot('Private A Details'));
    });

    test('signing out and clearing cache guarantees pristine default for next session', () async {
      await repository.updateDisplayName(user: userA, displayName: 'Custom A');
      repository.clear();
      final freshA = await repository.getProfile(user: userA);
      expect(freshA.displayName, 'Customer A');
    });
  });
}
