import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/domain/models/auth_user.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import 'account_profile_provider.dart';

/// Validation matching PostgreSQL check constraint `profiles_display_name_valid`.
bool isValidProfileDisplayName(String? name) {
  if (name == null) return false;
  final trimmed = name.trim();
  if (trimmed.isEmpty) return false;
  if (trimmed.characters.length > 120) return false;
  if (RegExp(r'[\x00-\x1F\x7F]').hasMatch(trimmed)) return false;
  return true;
}

enum ProfileCompletionStatus {
  /// User signed out or profile request still loading/error.
  idle,

  /// Eligible: Authenticated user has no valid display name and hasn't dismissed.
  eligible,

  /// Auto-saving verified Google or metadata name in the background.
  autoSaving,

  /// Customer profile already has a valid display name.
  completed,

  /// Customer selected "Maybe later" for the current authenticated session.
  dismissed,
}

class ProfileCompletionState {
  final ProfileCompletionStatus status;
  final String? activeUserId;
  final bool isDialogShowing;
  final String? errorMessage;

  const ProfileCompletionState({
    required this.status,
    this.activeUserId,
    this.isDialogShowing = false,
    this.errorMessage,
  });

  ProfileCompletionState copyWith({
    ProfileCompletionStatus? status,
    String? activeUserId,
    bool? isDialogShowing,
    String? errorMessage,
    bool clearError = false,
  }) => ProfileCompletionState(
    status: status ?? this.status,
    activeUserId: activeUserId ?? this.activeUserId,
    isDialogShowing: isDialogShowing ?? this.isDialogShowing,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProfileCompletionState &&
          status == other.status &&
          activeUserId == other.activeUserId &&
          isDialogShowing == other.isDialogShowing &&
          errorMessage == other.errorMessage;

  @override
  int get hashCode =>
      Object.hash(status, activeUserId, isDialogShowing, errorMessage);
}

class ProfileCompletionNotifier extends Notifier<ProfileCompletionState> {
  final Set<String> _sessionDismissedUsers = {};
  bool _isAutoSaving = false;
  String? _activeUserId;
  bool _isDialogShowing = false;

  @override
  ProfileCompletionState build() {
    final auth = ref.watch(authRepositoryProvider);

    final sub = auth.authStateChanges.listen((_) {
      if (ref.mounted) {
        ref.invalidateSelf();
      }
    });
    ref.onDispose(sub.cancel);

    final currentUser = auth.currentUser;

    // 1. Signed-out preview: never show popup, clear state
    if (currentUser == null) {
      _sessionDismissedUsers.clear();
      _isAutoSaving = false;
      _activeUserId = null;
      _isDialogShowing = false;
      return const ProfileCompletionState(status: ProfileCompletionStatus.idle);
    }

    // 2. Account switching: if the user changed, reset autoSaving flag
    if (_activeUserId != null && _activeUserId != currentUser.id) {
      _isAutoSaving = false;
      _isDialogShowing = false;
    }
    _activeUserId = currentUser.id;

    // 3. Watch authenticated profile
    final profileAsync = ref.watch(accountProfileProvider);

    // Never show the popup merely because a profile request is loading, temporarily unavailable or failed
    if (profileAsync.isLoading || profileAsync.hasError) {
      return ProfileCompletionState(
        status: ProfileCompletionStatus.idle,
        activeUserId: currentUser.id,
        isDialogShowing: _isDialogShowing,
      );
    }

    final profile = profileAsync.value;
    if (profile == null) {
      return ProfileCompletionState(
        status: ProfileCompletionStatus.idle,
        activeUserId: currentUser.id,
        isDialogShowing: _isDialogShowing,
      );
    }

    // 4. Saved name check: If public.profiles has a valid name, do not show popup
    if (isValidProfileDisplayName(profile.displayName)) {
      return ProfileCompletionState(
        status: ProfileCompletionStatus.completed,
        activeUserId: currentUser.id,
        isDialogShowing: _isDialogShowing,
      );
    }

    // 5. If name is missing, inspect verified authentication metadata (e.g. Google full_name/name)
    if (isValidProfileDisplayName(currentUser.displayName)) {
      if (!_isAutoSaving) {
        _isAutoSaving = true;
        Future.microtask(() => _autoInitializeMetadataName(currentUser));
      }
      return ProfileCompletionState(
        status: ProfileCompletionStatus.autoSaving,
        activeUserId: currentUser.id,
        isDialogShowing: _isDialogShowing,
      );
    }

    // 6. No valid name in profile or auth metadata
    // Check if dismissed for the current session
    if (_sessionDismissedUsers.contains(currentUser.id)) {
      return ProfileCompletionState(
        status: ProfileCompletionStatus.dismissed,
        activeUserId: currentUser.id,
        isDialogShowing: _isDialogShowing,
      );
    }

    // Eligible for one-time prompt
    return ProfileCompletionState(
      status: ProfileCompletionStatus.eligible,
      activeUserId: currentUser.id,
      isDialogShowing: _isDialogShowing,
    );
  }

  Future<void> _autoInitializeMetadataName(AuthUser user) async {
    try {
      final name = user.displayName?.trim() ?? '';
      if (isValidProfileDisplayName(name)) {
        await ref.read(accountProfileProvider.notifier).updateDisplayName(name);
      }
    } catch (_) {
      // Auto-initialization failure should not crash; user will be offered manual prompt
    } finally {
      _isAutoSaving = false;
    }
  }

  /// Customer tapped "Maybe later": dismiss for the current session without saving placeholder
  void dismissForSession() {
    final currentUser = ref.read(authRepositoryProvider).currentUser;
    if (currentUser != null) {
      _sessionDismissedUsers.add(currentUser.id);
    }
    state = state.copyWith(
      status: ProfileCompletionStatus.dismissed,
      isDialogShowing: false,
      clearError: true,
    );
  }

  /// Sets whether the popup dialog is currently mounted on screen
  void setDialogShowing(bool showing) {
    _isDialogShowing = showing;
    if (state.isDialogShowing != showing) {
      state = state.copyWith(isDialogShowing: showing);
    }
  }

  /// Saves the customer's chosen name through ProfileRepository
  Future<void> submitName(String rawName) async {
    final trimmed = rawName.trim();
    if (!isValidProfileDisplayName(trimmed)) {
      throw ArgumentError(
        'Please provide a valid display name (1–120 characters).',
      );
    }

    state = state.copyWith(clearError: true);
    try {
      await ref
          .read(accountProfileProvider.notifier)
          .updateDisplayName(trimmed);
      state = state.copyWith(
        status: ProfileCompletionStatus.completed,
        isDialogShowing: false,
        clearError: true,
      );
    } catch (e) {
      final message = e is StateError
          ? e.message
          : 'Could not save profile name. Please retry.';
      state = state.copyWith(errorMessage: message);
      rethrow;
    }
  }
}

final profileCompletionProvider =
    NotifierProvider<ProfileCompletionNotifier, ProfileCompletionState>(
      ProfileCompletionNotifier.new,
    );
