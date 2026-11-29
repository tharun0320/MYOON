import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../../../features/auth/domain/models/auth_user.dart';
import '../../domain/models/customer_profile.dart';
import '../../domain/repositories/profile_repository.dart';
import 'preview_profile_repository.dart';

/// Supabase-backed implementation of [ProfileRepository].
///
/// Communicates with `public.profiles` table governed by RLS:
/// - Select permitted only where `(auth.uid() == id)`
/// - Update permitted only on `(display_name)` column where `(auth.uid() == id)`
/// - Check constraint `profiles_display_name_valid` enforced by Postgres
class SupabaseProfileRepository implements ProfileRepository {
  final sb.SupabaseClient client;

  const SupabaseProfileRepository(this.client);

  @override
  Future<CustomerProfile> getProfile({required AuthUser user}) async {
    final sessionUser = client.auth.currentUser;
    if (sessionUser == null || sessionUser.id != user.id) {
      throw StateError('Active session mismatch. Please sign in again.');
    }

    try {
      final response = await client
          .from('profiles')
          .select('id, display_name, created_at, updated_at')
          .eq('id', user.id)
          .maybeSingle();

      if (response == null) {
        // Fallback to metadata if the row was not auto-created yet
        return CustomerProfile(
          id: user.id,
          displayName: user.displayName,
          email: user.email,
          phoneNumber: user.phoneNumber,
          photoUrl: user.photoUrl,
        );
      }

      final dbName = response['display_name'] as String?;
      return CustomerProfile(
        id: user.id,
        displayName: dbName ?? user.displayName,
        email: user.email,
        phoneNumber: user.phoneNumber,
        photoUrl: user.photoUrl,
        createdAt: response['created_at'] != null
            ? DateTime.tryParse(response['created_at'] as String)
            : null,
        updatedAt: response['updated_at'] != null
            ? DateTime.tryParse(response['updated_at'] as String)
            : null,
      );
    } on sb.PostgrestException catch (e) {
      debugPrint('Supabase profile fetch error: ${e.message}');
      throw StateError('Could not load profile: ${e.message}');
    } catch (e) {
      debugPrint('Network error loading profile: $e');
      throw StateError('Profile service unavailable. Please retry.');
    }
  }

  @override
  Future<CustomerProfile> updateDisplayName({
    required AuthUser user,
    required String displayName,
  }) async {
    final validated = PreviewProfileRepository.validateDisplayName(displayName);

    final sessionUser = client.auth.currentUser;
    if (sessionUser == null || sessionUser.id != user.id) {
      throw StateError('Active session mismatch. Please sign in again.');
    }

    try {
      // 1. Update the display_name column in public.profiles table (strictly display_name only)
      await client
          .from('profiles')
          .update({'display_name': validated})
          .eq('id', user.id);

      // 2. Keep Supabase Auth user metadata in sync
      try {
        await client.auth.updateUser(
          sb.UserAttributes(data: {'display_name': validated}),
        );
      } catch (metaErr) {
        debugPrint('Auth metadata sync notice: $metaErr');
      }

      return CustomerProfile(
        id: user.id,
        displayName: validated,
        email: user.email,
        phoneNumber: user.phoneNumber,
        photoUrl: user.photoUrl,
        updatedAt: DateTime.now(),
      );
    } on sb.PostgrestException catch (e) {
      debugPrint('Supabase profile update error: ${e.message}');
      throw StateError('Could not update profile: ${e.message}');
    } catch (e) {
      debugPrint('Network error updating profile: $e');
      throw StateError('Profile update failed. Please retry.');
    }
  }
}
