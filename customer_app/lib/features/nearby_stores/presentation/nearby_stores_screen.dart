import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_search_bar.dart';
import '../../../core/widgets/cart_button.dart';
import '../../../core/widgets/store_card.dart';
import '../../location/presentation/controllers/location_controller.dart';
import '../../location/presentation/controllers/location_state.dart';
import '../../search/presentation/providers/search_providers.dart';
import 'nearby_stores_controller.dart';
import 'store_listing_filter_sheet.dart';

class NearbyStoresScreen extends ConsumerStatefulWidget {
  const NearbyStoresScreen({super.key, this.onOpenStore});

  final ValueChanged<String>? onOpenStore;

  @override
  ConsumerState<NearbyStoresScreen> createState() => _NearbyStoresScreenState();
}

class _NearbyStoresScreenState extends ConsumerState<NearbyStoresScreen> {
  final _scroll = ScrollController();
  final _notices = GlobalKey<ScaffoldMessengerState>();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _filters() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final state = ref.read(nearbyStoresControllerProvider);
    final filters = await StoreListingFilterSheet.show(
      context,
      initialFilters: state.filters,
      stores: state.stores,
    );
    if (!mounted || filters == null) return;
    ref.read(nearbyStoresControllerProvider.notifier).applyFilters(filters);
  }

  void _select(String id) {
    final valid = ref
        .read(nearbyStoresControllerProvider.notifier)
        .selectStore(id);
    if (valid && widget.onOpenStore != null) {
      widget.onOpenStore!(id);
      return;
    }
    _notices.currentState!
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            valid
                ? 'Store Details is not available in this frontend preview.'
                : ref.read(catalogUsesPreviewProvider)
                ? 'This store is unavailable in the preview catalog.'
                : 'This store is no longer available.',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(nearbyStoresControllerProvider);
    final controller = ref.read(nearbyStoresControllerProvider.notifier);
    final location = switch (ref.watch(locationControllerProvider)) {
      LocationSelected(:final location) => location,
      LocationResolved(:final location) => location,
      _ => null,
    };
    ref.listen(
      nearbyStoresControllerProvider.select((s) => (s.query, s.filters)),
      (previous, next) {
        if (previous != next && _scroll.hasClients) _scroll.jumpTo(0);
      },
    );
    final stores = state.visibleStores;
    final previewCatalog = ref.watch(catalogUsesPreviewProvider);
    return ScaffoldMessenger(
      key: _notices,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            children: [
              // 1. Refined Header: 44-48dp back button, prominent title, and selected shopping location
              Container(
                decoration: const BoxDecoration(
                  color: AppColors.surface,
                  border: Border(
                    bottom: BorderSide(color: AppColors.divider, width: 1),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      style: IconButton.styleFrom(
                        fixedSize: const Size(44, 44),
                        minimumSize: const Size(44, 44),
                        backgroundColor: AppColors.surfaceMuted,
                        shape: const CircleBorder(),
                        padding: EdgeInsets.zero,
                      ),
                      onPressed: () => context.canPop()
                          ? context.pop()
                          : context.go('/home'),
                      icon: const Icon(
                        Icons.arrow_back,
                        size: 20,
                        color: AppColors.secondary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Nearby Stores',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                              letterSpacing: -0.3,
                              height: 1.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (location != null) ...[
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                const Icon(
                                  Icons.location_on_outlined,
                                  size: 13,
                                  color: AppColors.secondary,
                                ),
                                const SizedBox(width: 3),
                                Expanded(
                                  child: Text(
                                    'Stores near ${location.displayAddress}',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.textBody,
                                      height: 1.2,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    const CartButton(size: 44, iconSize: 20),
                  ],
                ),
              ),
              Expanded(
                child: CustomScrollView(
                  key: const PageStorageKey('nearby-stores-scroll'),
                  controller: _scroll,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    // 2. Pinned Search & Filter Controls (keeps controls accessible while scrolling)
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _NearbyStoresFilterHeaderDelegate(
                        height: 68,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
                          child: Row(
                            children: [
                              Expanded(
                                child: AppSearchBar(
                                  height: 50,
                                  borderRadius: 16,
                                  fontSize: 13,
                                  iconSize: 18,
                                  value: state.query,
                                  onChange: controller.setQuery,
                                  placeholder: 'Search boutiques or styles',
                                ),
                              ),
                              const SizedBox(width: 10),
                              IconButton(
                                tooltip: 'Store filters',
                                onPressed: state.isLoading ? null : _filters,
                                style: IconButton.styleFrom(
                                  fixedSize: const Size(50, 50),
                                  minimumSize: const Size(50, 50),
                                  maximumSize: const Size(50, 50),
                                  padding: EdgeInsets.zero,
                                  backgroundColor: AppColors.lavenderTint,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                    side: BorderSide(
                                      color: state.filters.activeCount > 0
                                          ? AppColors.primary
                                          : AppColors.lavenderBorder,
                                      width: state.filters.activeCount > 0
                                          ? 1.5
                                          : 1.0,
                                    ),
                                  ),
                                ),
                                icon: Badge(
                                  isLabelVisible: state.filters.activeCount > 0,
                                  backgroundColor: AppColors.primary,
                                  label: Text(
                                    '${state.filters.activeCount}',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.tune,
                                    size: 20,
                                    color: AppColors.secondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // 3. Results Count Section with Preview Data Label
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      sliver: SliverToBoxAdapter(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                state.isLoading
                                    ? 'Loading nearby boutiques…'
                                    : '${stores.length} nearby boutiques',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                  color: AppColors.textSecondary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            // Live catalog data is not a preview: the label
                            // appears only over the debug preview adapter.
                            if (previewCatalog) ...[
                              const SizedBox(width: 8),
                              Container(
                                key: const ValueKey(
                                  'nearby-stores-preview-label',
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceMuted,
                                  borderRadius: BorderRadius.circular(9999),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.info_outline_rounded,
                                      size: 11,
                                      color: AppColors.secondary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Preview catalog',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textBody,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (state.isLoading)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverList.builder(
                          itemCount: 3,
                          itemBuilder: (_, index) => Container(
                            key: ValueKey('store-skeleton-$index'),
                            height: 240,
                            margin: const EdgeInsets.only(bottom: 14),
                            decoration: BoxDecoration(
                              color: AppColors.border,
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                        ),
                      )
                    else if (state.error != null)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _message(
                          Icons.error_outline,
                          state.error!,
                          'Try again',
                          controller.load,
                        ),
                      )
                    else if (stores.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _message(
                          Icons.store_outlined,
                          'No fashion boutiques found nearby',
                          'Reset all filters',
                          controller.reset,
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverList.separated(
                          itemCount: stores.length,
                          separatorBuilder: (_, index) =>
                              const SizedBox(height: 14),
                          itemBuilder: (_, index) => Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 560),
                              child: StoreCard(
                                key: ValueKey(
                                  'nearby-store-${stores[index].id}',
                                ),
                                store: stores[index],
                                width: double.infinity,
                                onTap: () => _select(stores[index].id),
                              ),
                            ),
                          ),
                        ),
                      ),
                    const SliverToBoxAdapter(child: SizedBox(height: 32)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _message(
    IconData icon,
    String title,
    String action,
    VoidCallback onTap,
  ) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 36, color: AppColors.secondary),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: onTap, child: Text(action)),
      ],
    ),
  );
}

/// Persistent header delegate keeping Search Bar & Filter Button pinned at the top during scrolling.
class _NearbyStoresFilterHeaderDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  final double height;

  _NearbyStoresFilterHeaderDelegate({
    required this.child,
    required this.height,
  });

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: AppColors.background,
        border: overlapsContent
            ? const Border(
                bottom: BorderSide(color: AppColors.border, width: 1),
              )
            : null,
        boxShadow: overlapsContent
            ? [
                BoxShadow(
                  color: AppColors.textPrimary.withAlpha(10), // 0.04 opacity
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: child,
    );
  }

  @override
  bool shouldRebuild(covariant _NearbyStoresFilterHeaderDelegate oldDelegate) {
    return oldDelegate.height != height || oldDelegate.child != child;
  }
}
