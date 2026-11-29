import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/feedback/shimmer_box.dart';
import '../../../home/data/models/store_model.dart';
import 'search_state_viewport.dart';
import '../../../../core/widgets/store_card.dart';
import 'search_filters_button.dart';
import 'search_active_filter_chip.dart';
import '../../domain/models/store_filters.dart';

/// Stores tab of submitted results: one full-width approved [StoreCard] per
/// row, stacked vertically (cover, overlapping logo, Open/Closed, distance,
/// category, rating, full name and address only when the data provides
/// them). Store filters (separate from product filters) are applied by the
/// store search; [resultCount] is the filtered total across all pages and
/// [totalStores] the count before the filters. Further pages load near the
/// end of the list.
class SearchStoresTab extends StatelessWidget {
  const SearchStoresTab({
    super.key,
    required this.stores,
    required this.capabilities,
    required this.filters,
    required this.onFiltersChanged,
    required this.isLoading,
    required this.onRetry,
    this.errorMessage,
    this.onOpenStore,
    this.isPreviewData = false,
    required this.onOpenFilters,
    this.activeFilterCount = 0,
    int? totalStores,
    int? resultCount,
    this.onClearFilters,
    this.hasMore = false,
    this.isPaginating = false,
    this.paginationErrorMessage,
    this.onLoadMore,
  }) : totalStores = totalStores ?? stores.length,
       resultCount = resultCount ?? stores.length;

  final VoidCallback onOpenFilters;
  final int activeFilterCount;
  final int totalStores;
  final int resultCount;
  final VoidCallback? onClearFilters;
  final bool hasMore;
  final bool isPaginating;
  final String? paginationErrorMessage;
  final VoidCallback? onLoadMore;

  final List<StoreModel> stores;
  final StoreFilterCapabilities capabilities;
  final StoreFilters filters;
  final ValueChanged<StoreFilters> onFiltersChanged;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback onRetry;
  final ValueChanged<String>? onOpenStore;
  final bool isPreviewData;

  TextStyle get _count => GoogleFonts.plusJakartaSans(
    fontSize: 12.5,
    fontWeight: FontWeight.w600,
    color: AppColors.textBody,
  );

  @override
  Widget build(BuildContext context) {
    if (isLoading && stores.isEmpty) {
      return ListView(
        key: const ValueKey('search-stores-loading'),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        children: [
          for (var i = 0; i < 4; i++)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  ShimmerBox(width: 40, height: 40, borderRadius: 20),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ShimmerBox(width: 180, height: 14, borderRadius: 4),
                        SizedBox(height: 6),
                        ShimmerBox(width: 120, height: 10, borderRadius: 4),
                        SizedBox(height: 6),
                        ShimmerBox(width: 150, height: 10, borderRadius: 4),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }
    if (errorMessage != null && stores.isEmpty) {
      return _withHeader(
        SearchStateViewport(
          child: _message(
            icon: Icons.error_outline_rounded,
            title: errorMessage!,
            action: ElevatedButton(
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
          ),
        ),
      );
    }
    if (stores.isEmpty && totalStores > 0) {
      // The search found stores; the store filters hid them all.
      return _withHeader(
        SearchStateViewport(
          child: _message(
            key: const ValueKey('search-stores-filtered-empty'),
            icon: Icons.filter_alt_off_outlined,
            title: 'No stores match these filters',
            body:
                '$totalStores ${totalStores == 1 ? 'store matches' : 'stores match'} your search without them.',
            action: OutlinedButton(
              key: const ValueKey('search-stores-clear-filters'),
              onPressed: onClearFilters,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text('Clear store filters'),
            ),
          ),
        ),
      );
    }
    if (stores.isEmpty) {
      return _withHeader(
        SearchStateViewport(
          child: _message(
            key: const ValueKey('search-stores-empty'),
            icon: Icons.storefront_outlined,
            title: 'No stores match your search',
            body:
                'Store results match store names, categories and areas. '
                'Try a different word or adjust filters.',
          ),
        ),
      );
    }
    return NotificationListener<ScrollNotification>(
      // Bubbles on to the screen's tab-row listener (returns false).
      onNotification: (n) {
        if (n.metrics.axis == Axis.vertical &&
            n.metrics.extentAfter < 400 &&
            hasMore &&
            !isPaginating &&
            paginationErrorMessage == null) {
          onLoadMore?.call();
        }
        return false;
      },
      child: ListView(
        key: const ValueKey('search-stores-list'),
        // Chips carry their own 16 dp inset, exactly as on Products.
        padding: const EdgeInsets.only(bottom: 32),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          _activeChips(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _header(),
          ),
          for (final store in stores)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: StoreCard(
                key: ValueKey('search-store-card-${store.id}'),
                store: store,
                width: double.infinity,
                onTap: () => onOpenStore?.call(store.id),
              ),
            ),
          if (isPaginating)
            const Padding(
              key: ValueKey('search-stores-paginating'),
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: AppColors.secondary,
                  ),
                ),
              ),
            )
          else if (paginationErrorMessage != null)
            Center(
              child: TextButton.icon(
                key: const ValueKey('search-stores-load-more-retry'),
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
        ],
      ),
    );
  }

  /// Count and Filters above the list, matching the Products tab.
  Widget _header() => Padding(
    key: const ValueKey('search-stores-header'),
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$resultCount ${resultCount == 1 ? 'store' : 'stores'}',
                key: const ValueKey('search-stores-count'),
                style: _count,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (isPreviewData)
                Text(
                  'Local preview · no live inventory',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textMuted,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        SearchFiltersButton(
          activeCount: activeFilterCount,
          onTap: onOpenFilters,
        ),
      ],
    ),
  );

  Widget _withHeader(Widget body) => Column(
    children: [
      _activeChips(),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: _header(),
      ),
      Expanded(child: body),
    ],
  );

  Widget _activeChips() {
    final caps = capabilities;
    final showCategory =
        filters.category != null && caps.categories.contains(filters.category);
    final showDistance = filters.maxDistanceKm != null && caps.distances;
    final showRating = filters.minRating != null && caps.ratings;
    final showOpen = filters.openOnly && caps.openStatus;
    final showNearest = filters.sort == StoreSort.nearest && caps.distances;
    if (!showCategory &&
        !showDistance &&
        !showRating &&
        !showOpen &&
        !showNearest) {
      return const SizedBox.shrink();
    }
    return SearchActiveFilterChips(
      key: const ValueKey('search-store-active-filters'),
      clearAllKey: const ValueKey('store-filters-clear-all'),
      onClearAll: onClearFilters ?? () {},
      items: [
        if (showCategory)
          (
            key: const ValueKey('store-chip-category'),
            label: 'Category: ${filters.category}',
            onRemove: () =>
                onFiltersChanged(filters.copyWith(clearCategory: true)),
          ),
        if (showDistance)
          (
            key: const ValueKey('store-chip-distance'),
            label: 'Distance: ${filters.maxDistanceKm!.toStringAsFixed(0)} km',
            onRemove: () =>
                onFiltersChanged(filters.copyWith(clearDistance: true)),
          ),
        if (showRating)
          (
            key: const ValueKey('store-chip-rating'),
            label: 'Rating: ${filters.minRating!.toStringAsFixed(1)}+',
            onRemove: () =>
                onFiltersChanged(filters.copyWith(clearRating: true)),
          ),
        if (showOpen)
          (
            key: const ValueKey('store-chip-open'),
            label: 'Open now',
            onRemove: () => onFiltersChanged(filters.copyWith(openOnly: false)),
          ),
        if (showNearest)
          (
            key: const ValueKey('store-chip-nearest'),
            label: 'Nearest',
            onRemove: () =>
                onFiltersChanged(filters.copyWith(sort: StoreSort.recommended)),
          ),
      ],
    );
  }

  Widget _message({
    Key? key,
    required IconData icon,
    required String title,
    String? body,
    Widget? action,
  }) => Center(
    key: key,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: AppColors.secondary),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          if (body != null) ...[
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color: AppColors.textBody,
              ),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 16), action],
        ],
      ),
    ),
  );
}
