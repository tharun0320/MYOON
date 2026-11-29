import 'package:flutter/widgets.dart';

import '../../../../features/auth/domain/models/auth_user.dart';
import '../../domain/models/customer_profile.dart';
import '../../domain/repositories/profile_repository.dart';

/// In-memory profile repository for preview and testing modes.
///
/// Implements identical validation rules to the database check constraint
/// without attempting network requests or modifying real accounts.
class PreviewProfileRepository implements ProfileRepository {
  final Map<String, String> _customNames = {};

  static String validateDisplayName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Display name cannot be blank.');
    }
    if (trimmed.characters.length > 120) {
      throw ArgumentError('Display name must be 120 characters or fewer.');
    }
    if (RegExp(r'[\x00-\x1F\x7F]').hasMatch(trimmed)) {
      throw ArgumentError('Remove unsupported control characters.');
    }
    return trimmed;
  }

  @override
  Future<CustomerProfile> getProfile({required AuthUser user}) async {
    final customName = _customNames[user.id];
    return CustomerProfile(
      id: user.id,
      displayName: customName ?? user.displayName,
      email: user.email,
      phoneNumber: user.phoneNumber,
      photoUrl: user.photoUrl,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  @override
  Future<CustomerProfile> updateDisplayName({
    required AuthUser user,
    required String displayName,
  }) async {
    final validated = validateDisplayName(displayName);
    _customNames[user.id] = validated;
    return CustomerProfile(
      id: user.id,
      displayName: validated,
      email: user.email,
      phoneNumber: user.phoneNumber,
      photoUrl: user.photoUrl,
      updatedAt: DateTime.now(),
    );
  }

  void clear() {
    _customNames.clear();
  }
}
