import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/core/widgets/feedback/app_feedback.dart';
import 'package:wearnow_customer/core/widgets/feedback/shimmer_box.dart';

import '../../../dev_tools/dev_failure_controls.dart';
import '../../domain/models/category_card_model.dart';
import '../providers/categories_controller.dart';
import '../providers/categories_providers.dart';
import '../providers/categories_state.dart';
import '../widgets/categories_header.dart';
import '../widgets/categories_section_header.dart';
import '../widgets/category_card.dart';
import '../widgets/category_skeleton.dart';

/// Categories tab: a focused fashion-browsing screen with the six-category
/// featured grid. Store browsing lives on Home and Search.
class CategoriesScreen extends ConsumerWidget {
  /// Opens a category; receives the catalog category (stable id).
  final ValueChanged<CategoryCardModel>? onCategoryTap;
  final VoidCallback? onCartTap;

  const CategoriesScreen({super.key, this.onCategoryTap, this.onCartTap});

  /// Search location for a category: the structured category filter by
  /// stable id, with the card's friendly name for the filter chip.
  static String searchLocation(CategoryCardModel category) => Uri(
    path: '/search',
    queryParameters: {
      'categoryId': category.id,
      'categoryName': CategoryCardCopy.of(category).$1,
    },
  ).toString();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(categoriesControllerProvider);
    final blockingError = state.blockingError;
    void signIn() => GoRouter.maybeOf(context)?.go('/login');

    ref.listen<CategoriesState>(categoriesControllerProvider, (previous, next) {
      if (next.isSessionExpired && !(previous?.isSessionExpired ?? false)) {
        showSessionExpiredPrompt(context, onSignIn: signIn);
      }
      if (next.hasStaleContent && !(previous?.hasStaleContent ?? false)) {
        showAppErrorNotice(
          context,
          'Couldn’t refresh. Showing earlier results.',
        );
      }
    });

    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: DevFailureControls.enabled
          ? const DevFailureButton()
          : null,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Centered Header with Cart Button
            CategoriesHeader(
              onCartTap:
                  onCartTap ?? () => _showUnavailable(context, 'Shopping cart'),
            ),

            // Scrollable Content
            Expanded(
              child: blockingError != null
                  ? AppFullScreenError(
                      error: blockingError,
                      onRetry: () => ref
                          .read(categoriesControllerProvider.notifier)
                          .refresh(),
                      onSignIn: signIn,
                    )
                  : RefreshIndicator(
                      onRefresh: () => ref
                          .read(categoriesControllerProvider.notifier)
                          .refresh(),
                      color: AppColors.primary,
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (state.isOffline)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: AppOfflineNotice(
                                  onRetry: () => ref
                                      .read(
                                        categoriesControllerProvider.notifier,
                                      )
                                      .refresh(),
                                ),
                              ),
                            const CategoriesSectionHeader(
                              title: 'Explore Categories',
                            ),
                            const SizedBox(height: 14),
                            _buildCategoriesGrid(context, ref, state),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoriesGrid(
    BuildContext context,
    WidgetRef ref,
    CategoriesState state,
  ) {
    final categories = state.categories;
    final status = state.categoriesStatus;
    void retry() => ref
        .read(categoriesControllerProvider.notifier)
        .retrySection(CategoriesSection.categories);

    if (status.isLoading && categories.isEmpty) {
      return const LoadingSemantics(
        label: 'Loading categories',
        child: CategorySkeletonGrid(),
      );
    }

    // A failure with nothing loaded is the full-screen error (blockingError).
    if (state.isEmpty) {
      return const AppEmptyState(message: 'No categories found');
    }

    return Column(
      children: [
        if (status.hasError)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppStaleContentNotice(onRetry: retry),
          ),
        // Featured + grid: Women and Men large, the rest two per row.
        CategoryFeaturedGrid(
          categories: categories,
          onTap: (cat) {
            final result = ref
                .read(categoriesControllerProvider.notifier)
                .openCategory(cat.name);
            switch (result) {
              case CategoryOpenResult.ignored:
                return;
              case CategoryOpenResult.removed:
                showAppErrorNotice(
                  context,
                  'This category is no longer available.',
                );
              case CategoryOpenResult.opened:
                if (onCategoryTap != null) {
                  onCategoryTap!(cat);
                } else {
                  context.push(searchLocation(cat));
                }
            }
          },
        ),
      ],
    );
  }

  void _showUnavailable(BuildContext context, String feature) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text('$feature: Screen not implemented yet'),
          duration: const Duration(seconds: 2),
        ),
      );
  }
}
