import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/widgets/product_card.dart';
import '../../../wishlist/presentation/providers/wishlist_provider.dart';
import '../../domain/models/search_product_model.dart';
import '../providers/search_state.dart';
import 'search_filters_button.dart';
import 'search_active_filter_chip.dart';
import 'search_preview_notice.dart';
import 'search_state_viewport.dart';

import '../../../../core/theme/app_colors.dart';

class SearchResultsView extends ConsumerWidget {
  final List<SearchProductModel> products;
  final bool isLoading;
  final bool isPaginating;
  final String? errorMessage;
  final String? paginationErrorMessage;
  final SearchSpec spec;
  final VoidCallback onRetry;
  final VoidCallback onLoadMore;
  final VoidCallback onOpenFilters;
  final Function(String type, [String? value]) onRemoveFilter;
  final VoidCallback onResetFilters;
  final ScrollController scrollController;
  final ValueChanged<String>? onOpenProduct;

  /// True only when results come from the on-device preview catalog; adds a
  /// quiet label beside the count. Live results never show it.
  final bool isPreviewData;

  const SearchResultsView({
    super.key,
    required this.products,
    this.isPreviewData = false,
    required this.isLoading,
    required this.isPaginating,
    this.errorMessage,
    this.paginationErrorMessage,
    required this.spec,
    required this.onRetry,
    required this.onLoadMore,
    required this.onOpenFilters,
    required this.onRemoveFilter,
    required this.onResetFilters,
    required this.scrollController,
    this.onOpenProduct,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (isLoading && products.isEmpty) {
      return _buildSkeletonGrid();
    }

    if (errorMessage != null && products.isEmpty) {
      return Column(
        children: [
          if (spec.hasAnyFilter) _buildActiveFilterChips(),
          _buildControlBar(context),
          Expanded(child: SearchStateViewport(child: _buildErrorState())),
        ],
      );
    }

    if (products.isEmpty && !isLoading) {
      // Same removable chips as the Stores empty state, so one filter can be
      // dropped without resetting them all.
      return Column(
        children: [
          if (spec.hasAnyFilter) _buildActiveFilterChips(),
          _buildControlBar(context),
          Expanded(child: SearchStateViewport(child: _buildEmptyState())),
        ],
      );
    }

    final rowCount = (products.length + 1) ~/ 2;

    return CustomScrollView(
      controller: scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (spec.hasAnyFilter) _buildActiveFilterChips(),
              _buildControlBar(context),
            ],
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate((context, rowIndex) {
              final i = rowIndex * 2;
              return Padding(
                padding: EdgeInsets.only(
                  bottom: i + 2 < products.length ? 12 : 0,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: ProductCard(
                        key: ValueKey('search_card_${products[i].id}'),
                        data: products[i].cardData,
                        onTap: () {
                          if (onOpenProduct != null) {
                            onOpenProduct!(products[i].id);
                          } else {
                            showSearchPreviewNotice(
                              context,
                              'Product Details: Screen not implemented yet',
                            );
                          }
                        },
                        onFavoriteToggle: () {
                          ref
                              .read(wishlistProvider.notifier)
                              .toggleWishlist(
                                products[i].id,
                                onError: (msg) {
                                  if (msg ==
                                      'Please sign in to add to wishlist') {
                                    context.push('/login');
                                  } else {
                                    ScaffoldMessenger.of(context)
                                        .clearSnackBars();
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          msg,
                                          style: GoogleFonts.plusJakartaSans(),
                                        ),
                                      ),
                                    );
                                  }
                                },
                              );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: i + 1 < products.length
                          ? ProductCard(
                              key: ValueKey(
                                'search_card_${products[i + 1].id}',
                              ),
                              data: products[i + 1].cardData,
                              onTap: () {
                                if (onOpenProduct != null) {
                                  onOpenProduct!(products[i + 1].id);
                                } else {
                                  showSearchPreviewNotice(
                                    context,
                                    'Product Details: Screen not implemented yet',
                                  );
                                }
                              },
                              onFavoriteToggle: () {
                                ref
                                    .read(wishlistProvider.notifier)
                                    .toggleWishlist(
                                      products[i + 1].id,
                                      onError: (msg) {
                                        if (msg ==
                                            'Please sign in to add to wishlist') {
                                          context.push('/login');
                                        } else {
                                          ScaffoldMessenger.of(context)
                                              .clearSnackBars();
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                msg,
                                                style:
                                                    GoogleFonts.plusJakartaSans(),
                                              ),
                                            ),
                                          );
                                        }
                                      },
                                    );
                              },
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              );
            }, childCount: rowCount),
          ),
        ),
        SliverToBoxAdapter(child: _buildPaginationFooter()),
      ],
    );
  }

  Widget _buildControlBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${products.length} ${products.length == 1 ? 'product' : 'products'}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textBody,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
                if (isPreviewData)
                  Text(
                    'Local preview · no live inventory',
                    key: const ValueKey('search-preview-label'),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textMuted,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SearchFiltersButton(
            activeCount: spec.activeFilterCount,
            onTap: onOpenFilters,
          ),
        ],
      ),
    );
  }

  Widget _buildActiveFilterChips() {
    ({Key? key, String label, VoidCallback onRemove}) chip(
      String label,
      VoidCallback onRemove,
    ) => (key: null, label: label, onRemove: onRemove);
    return SearchActiveFilterChips(
      onClearAll: onResetFilters,
      items: [
        if (spec.storeId != null)
          chip(
            'Store: ${spec.storeName ?? spec.storeId}',
            () => onRemoveFilter('store'),
          ),
        if (spec.allCategoryIds.isNotEmpty)
          chip(
            'Category: ${spec.categoryName ?? '${spec.allCategoryIds.length} selected'}',
            () => onRemoveFilter('category'),
          ),
        if (spec.allFashionGroups.isNotEmpty)
          chip(
            spec.allFashionGroups.join(', '),
            () => onRemoveFilter('fashionGroup'),
          ),
        for (final b in spec.brands) chip(b, () => onRemoveFilter('brand', b)),
        if (spec.minPrice != null || spec.maxPrice != null)
          chip(
            '₹${spec.minPrice ?? '0'} - ₹${spec.maxPrice ?? 'Max'}',
            () => onRemoveFilter('price'),
          ),
        for (final sz in spec.sizes)
          chip('Size: $sz', () => onRemoveFilter('size', sz)),
        if (spec.minRating != null)
          chip('Rating: ${spec.minRating}+', () => onRemoveFilter('rating')),
        if (spec.openStoresOnly)
          chip('Open stores', () => onRemoveFilter('open')),
        if (spec.inStockOnly) chip('In Stock', () => onRemoveFilter('inStock')),
      ],
    );
  }

  Widget _buildPaginationFooter() {
    if (isPaginating) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
            ),
          ),
        ),
      );
    }

    if (paginationErrorMessage != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: TextButton.icon(
            onPressed: onLoadMore,
            icon: const Icon(
              Icons.refresh_rounded,
              size: 16,
              color: AppColors.secondary,
            ),
            label: Text(
              'Failed to load more. Tap to retry',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryDark,
              ),
            ),
          ),
        ),
      );
    }

    return const SizedBox(height: 36);
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.search_off_rounded,
              size: 48,
              color: AppColors.secondary,
            ),
            const SizedBox(height: 16),
            Text(
              'No products match your search',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Try checking your spelling, using different keywords, or resetting active filters.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w400,
                color: AppColors.textBody,
              ),
              textAlign: TextAlign.center,
            ),
            if (spec.hasAnyFilter) ...[
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: onResetFilters,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Reset filters'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 48,
              color: AppColors.primary,
            ),
            const SizedBox(height: 16),
            Text(
              errorMessage ?? 'Something went wrong',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSkeletonGrid() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        children: [
          for (int row = 0; row < 2; row++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildSkeletonCard()),
                  const SizedBox(width: 12),
                  Expanded(child: _buildSkeletonCard()),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSkeletonCard() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 185,
            decoration: const BoxDecoration(
              color: AppColors.surfaceMuted,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(height: 10, width: 60, color: AppColors.surfaceMuted),
                const SizedBox(height: 6),
                Container(
                  height: 12,
                  width: 100,
                  color: AppColors.surfaceMuted,
                ),
                const SizedBox(height: 8),
                Container(height: 14, width: 70, color: AppColors.surfaceMuted),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
