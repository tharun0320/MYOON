import 'package:flutter/foundation.dart';

import '../../../../core/errors/app_error.dart';
import '../../../../core/errors/section_status.dart';
import '../../domain/models/category_card_model.dart';

/// Categories screen state: the category grid only.
@immutable
class CategoriesState {
  final SectionStatus categoriesStatus;
  final List<CategoryCardModel> categories;
  final String? selectedCategoryName;

  const CategoriesState({
    this.categoriesStatus = SectionStatus.idle,
    this.categories = const [],
    this.selectedCategoryName,
  });

  bool get isLoading => categoriesStatus.isLoading;

  /// Set only when loading failed and there is nothing to show.
  AppError? get blockingError {
    if (isLoading || categories.isNotEmpty) return null;
    return categoriesStatus.error;
  }

  bool get hasError => blockingError != null;
  String? get errorMessage => blockingError?.message;

  /// A loaded, successful, empty list; never a failure.
  bool get isEmpty =>
      !categoriesStatus.isLoading &&
      !categoriesStatus.hasError &&
      categories.isEmpty;

  bool get isOffline => categoriesStatus.error?.kind == AppErrorKind.offline;

  bool get isSessionExpired =>
      categoriesStatus.error?.kind == AppErrorKind.unauthorized;

  /// Earlier results stayed on screen after a refresh failed.
  bool get hasStaleContent =>
      categoriesStatus.hasError && categories.isNotEmpty;

  CategoriesState copyWith({
    SectionStatus? categoriesStatus,
    List<CategoryCardModel>? categories,
    String? selectedCategoryName,
    bool clearSelection = false,
  }) {
    return CategoriesState(
      categoriesStatus: categoriesStatus ?? this.categoriesStatus,
      categories: categories ?? this.categories,
      selectedCategoryName: clearSelection
          ? null
          : selectedCategoryName ?? this.selectedCategoryName,
    );
  }
}
