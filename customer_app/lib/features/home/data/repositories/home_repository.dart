import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../../../../core/dev/dev_failure_simulation.dart';
import '../models/home_data.dart';
import 'dev_failure_home_repository.dart';
import 'preview_home_repository.dart';
import 'supabase_home_repository.dart';

/// Live Home data from the development backend. Off unless the build passes
/// both the approved Supabase development configuration and
/// `--dart-define=MYOON_HOME_BACKEND=true` (set once the Home catalog
/// migration is applied to that project).
abstract final class HomeBackendConfig {
  static const enabled =
      bool.fromEnvironment('MYOON_HOME_BACKEND') &&
      bool.fromEnvironment('WEARNOW_NEW_DEV_AUTH_APPROVED');
}

final homeRepositoryProvider = Provider<HomeRepository>((ref) {
  if (HomeBackendConfig.enabled) {
    return SupabaseHomeRepository.client(Supabase.instance.client);
  }
  if (DevFailureControls.enabled) {
    return DevFailureHomeRepository(
      const PreviewHomeRepository(),
      () => ref.read(devFailureConfigProvider),
    );
  }
  return const PreviewHomeRepository();
});

abstract class HomeRepository {
  Future<HomeData> getHomeData({
    double? lat,
    double? lng,
    String? fashionGroup,
  });
}
