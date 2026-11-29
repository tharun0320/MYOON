import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_error.dart';
import '../../../../core/errors/section_status.dart';
import 'categories_providers.dart';
import 'categories_state.dart';

/// Sections Categories loads. Only the category grid since the Nearby
/// Boutiques section was removed (6 Nov 2026).
enum CategoriesSection { categories }

class CategoriesController extends Notifier<CategoriesState> {
  static const requestTimeout = Duration(seconds: 20);

  /// Taps closer together than this are one gesture, not two navigations.
  static const tapGuard = Duration(milliseconds: 400);

  final Map<CategoriesSection, int> _revisions = {};
  final Map<CategoriesSection, Future<void>> _inFlight = {};
  final Stopwatch _sinceLastOpen = Stopwatch();

  @override
  CategoriesState build() {
    ref.onDispose(() {
      _revisions.clear();
      _inFlight.clear();
    });
    Future.microtask(() => loadCategories());
    return const CategoriesState(categoriesStatus: SectionStatus.loading);
  }

  Future<void> loadCategories() async {
    if (!ref.mounted) return;
    await Future.wait([
      for (final section in CategoriesSection.values) _load(section),
    ]);
  }

  /// Development simulator only: a changed scenario must not reuse a request
  /// started under the old one. Its late response is ignored as outdated.
  void abandonRequests() => _inFlight.clear();

  /// Re-runs only the section that failed.
  Future<void> retrySection(CategoriesSection section) => _load(section);

  /// A request already running is reused rather than duplicated. Only the
  /// newest request for a section may change its state.
  Future<void> _load(CategoriesSection section) {
    final pending = _inFlight[section];
    if (pending != null) return pending;
    final revision = (_revisions[section] ?? 0) + 1;
    _revisions[section] = revision;
    state = _withStatus(section, SectionStatus.loading);
    final request = _fetch(section, revision);
    _inFlight[section] = request;
    return request.whenComplete(() {
      if (identical(_inFlight[section], request)) _inFlight.remove(section);
    });
  }

  Future<void> _fetch(CategoriesSection section, int revision) async {
    bool outdated() => !ref.mounted || _revisions[section] != revision;
    final repository = ref.read(categoriesRepositoryProvider);
    try {
      switch (section) {
        case CategoriesSection.categories:
          final categories = await repository.getCategories().timeout(
            requestTimeout,
          );
          if (outdated()) return;
          final selected = state.selectedCategoryName;
          state = state.copyWith(
            categoriesStatus: SectionStatus.idle,
            categories: categories,
            // A category removed from the catalog must not stay selected.
            clearSelection:
                selected != null && !categories.any((c) => c.name == selected),
          );
      }
    } catch (error, stack) {
      if (outdated()) return;
      final appError = AppError.from(error);
      logAppError('categories.${section.name}', appError, stack);
      state = _withStatus(section, SectionStatus(error: appError));
    }
  }

  CategoriesState _withStatus(
    CategoriesSection section,
    SectionStatus status,
  ) => switch (section) {
    CategoriesSection.categories => state.copyWith(categoriesStatus: status),
  };

  void selectCategory(String? name) {
    state = name == null
        ? state.copyWith(clearSelection: true)
        : state.copyWith(selectedCategoryName: name);
  }

  /// Selects a category for opening. Returns false for a second tap inside
  /// [tapGuard], and throws away the selection if the category is gone.
  CategoryOpenResult openCategory(String name) {
    if (_sinceLastOpen.isRunning && _sinceLastOpen.elapsed < tapGuard) {
      return CategoryOpenResult.ignored;
    }
    if (!state.categories.any((category) => category.name == name)) {
      selectCategory(null);
      unawaited(_load(CategoriesSection.categories));
      return CategoryOpenResult.removed;
    }
    _sinceLastOpen
      ..reset()
      ..start();
    selectCategory(name);
    return CategoryOpenResult.opened;
  }

  Future<void> refresh() => loadCategories();
}

enum CategoryOpenResult { opened, ignored, removed }
