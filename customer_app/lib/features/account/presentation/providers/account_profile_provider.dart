import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/config/supabase_config.dart';
import '../../../auth/domain/repositories/auth_repository.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/repositories/preview_profile_repository.dart';
import '../../data/repositories/supabase_profile_repository.dart';
import '../../domain/models/customer_profile.dart';
import '../../domain/repositories/profile_repository.dart';

/// Provides the active profile repository instance.
final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  final auth = ref.watch(authRepositoryProvider);
  if (auth.isConfigured && SupabaseDevelopmentConfig.environment().enabled) {
    try {
      return SupabaseProfileRepository(Supabase.instance.client);
    } catch (_) {
      return PreviewProfileRepository();
    }
  }
  return PreviewProfileRepository();
});

/// Async controller for the authenticated customer profile.
///
/// Subscribes to auth identity changes and loads or updates customer profile data.
/// Account-scoped state resets automatically on sign-out or identity switches.
class AccountProfileController extends AsyncNotifier<CustomerProfile?> {
  @override
  Future<CustomerProfile?> build() async {
    final auth = ref.watch(authRepositoryProvider);

    // Rebuild when the auth user changes or signs out
    final subscription = auth.authStateChanges.listen((user) {
      if (ref.mounted) {
        ref.invalidateSelf();
      }
    });
    ref.onDispose(subscription.cancel);

    final currentUser = auth.currentUser;
    if (currentUser == null) {
      return null;
    }

    final repo = ref.watch(profileRepositoryProvider);
    return repo.getProfile(user: currentUser);
  }

  /// Updates the customer's display name and syncs with state.
  Future<void> updateDisplayName(String newName) async {
    final auth = ref.read(authRepositoryProvider);
    final currentUser = auth.currentUser;
    if (currentUser == null) {
      throw StateError('You must be signed in to update your profile.');
    }

    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(profileRepositoryProvider);
      return repo.updateDisplayName(user: currentUser, displayName: newName);
    });
    if (state.hasError) {
      throw state.error!;
    }
  }
}

/// Main Riverpod provider exposing the authenticated customer's profile.
final accountProfileProvider =
    AsyncNotifierProvider<AccountProfileController, CustomerProfile?>(
      AccountProfileController.new,
    );
