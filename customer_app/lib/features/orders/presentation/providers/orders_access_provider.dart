import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/domain/auth_state.dart';
import '../../../auth/domain/repositories/auth_repository.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

/// Projection of the existing AuthController, not a second session or SDK client.
final ordersAccountProvider = Provider<String?>((ref) {
  final state = ref.watch(authControllerProvider);
  return state is AuthAuthenticated ? state.user.id : null;
});

final ordersPreviewAllowedProvider = Provider<bool>((ref) {
  if (!kDebugMode || ref.watch(authRepositoryProvider).isConfigured) {
    return false;
  }
  return ref.watch(ordersAccountProvider) == null;
});
