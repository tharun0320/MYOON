import '../../../../features/auth/domain/models/auth_user.dart';
import '../models/customer_profile.dart';

/// Contract for fetching and updating customer profiles.
///
/// Respects Supabase Row-Level Security:
/// - Only the authenticated customer can read their own profile.
/// - Only `display_name` can be updated (1–120 characters, non-blank).
/// - Identity (`id`), contact channels, and timestamps cannot be directly forged.
abstract class ProfileRepository {
  /// Fetches the profile for the given [user].
  Future<CustomerProfile> getProfile({required AuthUser user});

  /// Updates the customer's display name.
  ///
  /// Throws [ArgumentError] if the name violates the check constraint
  /// (empty, whitespace-only, over 120 characters, or contains control characters).
  /// Throws [StateError] if no matching authenticated session exists.
  Future<CustomerProfile> updateDisplayName({
    required AuthUser user,
    required String displayName,
  });
}
