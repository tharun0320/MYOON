import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../../../../core/dev/dev_failure_simulation.dart';
import '../../../home/data/repositories/home_repository.dart';
import '../../data/repositories/dev_failure_categories_repository.dart';
import '../../data/repositories/preview_categories_repository.dart';
import '../../data/repositories/supabase_categories_repository.dart';
import '../../domain/repositories/categories_repository.dart';
import 'categories_controller.dart';
import 'categories_state.dart';

/// Categories are rows of the same catalog Home reads, so they go live with
/// the Home backend (`MYOON_HOME_BACKEND` + the approved dev config). A live
/// failure is shown as an error; it never falls back to preview data.
final categoriesUseLiveBackendProvider = Provider<bool>(
  (ref) => HomeBackendConfig.enabled,
);

final categoriesRepositoryProvider = Provider<CategoriesRepository>((ref) {
  if (ref.watch(categoriesUseLiveBackendProvider)) {
    return SupabaseCategoriesRepository.client(Supabase.instance.client);
  }
  if (DevFailureControls.enabled) {
    return DevFailureCategoriesRepository(
      const PreviewCategoriesRepository(),
      () => ref.read(devFailureConfigProvider),
    );
  }
  return const PreviewCategoriesRepository();
});

final categoriesControllerProvider =
    NotifierProvider<CategoriesController, CategoriesState>(
      CategoriesController.new,
    );

final categoriesScrollControllerProvider =
    Provider.autoDispose<ScrollController>((ref) {
      final controller = ScrollController();
      ref.onDispose(controller.dispose);
      return controller;
    });
