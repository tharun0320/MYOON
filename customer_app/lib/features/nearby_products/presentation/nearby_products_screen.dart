import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../location/presentation/controllers/location_controller.dart';
import '../../location/presentation/controllers/location_state.dart';
import '../../search/presentation/providers/search_providers.dart';
import '../../search/presentation/providers/search_state.dart';
import '../../search/presentation/widgets/search_filter_sheet.dart';
import '../../search/presentation/widgets/search_results_view.dart';
import 'nearby_products_providers.dart';

/// WN_UI's Home action opens Search's product discovery view. Reuse that view
/// here with an explicit nearby scope and heading, without its query-entry flow.
class NearbyProductsScreen extends ConsumerStatefulWidget {
  const NearbyProductsScreen({super.key, required this.onOpenProduct});

  final ValueChanged<String> onOpenProduct;

  @override
  ConsumerState<NearbyProductsScreen> createState() =>
      _NearbyProductsScreenState();
}

class _NearbyProductsScreenState extends ConsumerState<NearbyProductsScreen> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_loadMore);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref
            .read(nearbyProductsControllerProvider.notifier)
            .applyFilters(const SearchSpec());
      }
    });
  }

  void _loadMore() {
    if (_scroll.hasClients && _scroll.position.extentAfter < 300) {
      ref.read(nearbyProductsControllerProvider.notifier).loadMore();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(nearbyProductsControllerProvider);
    final controller = ref.read(nearbyProductsControllerProvider.notifier);
    final location = switch (ref.watch(locationControllerProvider)) {
      LocationSelected(:final location) => location,
      LocationResolved(:final location) => location,
      _ => null,
    };
    ref.listen(
      nearbyProductsControllerProvider.select((s) => s.committedSpec),
      (previous, next) {
        if (previous != next && _scroll.hasClients) _scroll.jumpTo(0);
      },
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              color: AppColors.surface,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () =>
                        context.canPop() ? context.pop() : context.go('/home'),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Nearby Products',
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        if (location != null)
                          Text(
                            location.displayAddress,
                            style: const TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // Preview disclaimer only over the debug preview adapter; live
            // catalog distances and stock come from the server.
            if (ref.watch(catalogUsesPreviewProvider))
              const Padding(
                key: ValueKey('nearby-products-preview-label'),
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  'Nearby preview · sample distances · no live inventory',
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              )
            else
              const SizedBox(height: 8),
            Expanded(
              child: SearchResultsView(
                products: state.products,
                isLoading:
                    state.committedSpec == null || state.isProductsLoading,
                isPaginating: state.isPaginating,
                errorMessage: state.productsError,
                paginationErrorMessage: state.paginationError,
                spec: state.committedSpec ?? const SearchSpec(),
                onRetry: controller.retry,
                onLoadMore: controller.loadMore,
                onOpenFilters: () => SearchFilterSheet.show(
                  context,
                  initialSpec: state.committedSpec ?? const SearchSpec(),
                  facets: state.facets,
                  loadFacets: controller.fetchFacets,
                  catalogFiltersOnly: true,
                  supportedSorts: const {
                    'recommended',
                    'price_asc',
                    'price_desc',
                  },
                  onApply: controller.applyFilters,
                ),
                onRemoveFilter: controller.removeFilterTag,
                onResetFilters: controller.resetFilters,
                scrollController: _scroll,
                onOpenProduct: widget.onOpenProduct,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
