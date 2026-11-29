import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/errors/app_error.dart';
import '../../../../core/services/share_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/cart_button.dart';
import '../../../../core/widgets/floating_back_button.dart';
import '../../../../core/widgets/product_card.dart';
import '../../../../core/widgets/share_button.dart';
import '../../../home/data/models/store_model.dart';
import '../../../search/presentation/providers/search_providers.dart';
import '../../../search/presentation/providers/search_state.dart';
import '../../../search/presentation/widgets/search_filter_sheet.dart';
import '../../../wishlist/presentation/providers/wishlist_provider.dart';
import '../providers/store_providers.dart';
import '../widgets/store_information.dart';

class StoreDetailsScreen extends ConsumerStatefulWidget {
  const StoreDetailsScreen({super.key, required this.storeId});
  final String storeId;

  @override
  ConsumerState<StoreDetailsScreen> createState() => _StoreDetailsScreenState();
}

class _StoreDetailsScreenState extends ConsumerState<StoreDetailsScreen> {
  final _notices = GlobalKey<ScaffoldMessengerState>();

  void _notice(String message) => _notices.currentState!
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final result = ref.watch(storeDetailsProvider(widget.storeId));
    return ScaffoldMessenger(
      key: _notices,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: result.when(
          loading: () => const Center(
            child: CircularProgressIndicator(
              key: ValueKey('store-profile-loading'),
            ),
          ),
          error: (error, stack) => _StoreMessage(
            key: const ValueKey('store-profile-error'),
            title: 'Unable to load this store.',
            // Typed, kind-based copy only: never raw backend text.
            description: AppError.from(error).message,
            action: 'Try again',
            onTap: () => ref.invalidate(storeDetailsProvider(widget.storeId)),
          ),
          data: (store) => store == null || store.id != widget.storeId
              ? _StoreMessage(
                  key: const ValueKey('store-profile-not-found'),
                  title: 'Store not found',
                  description: ref.watch(catalogUsesPreviewProvider)
                      ? 'This store is not available in the preview catalog.'
                      : 'This store is unavailable or no longer listed.',
                  action: 'Back to Home',
                  onTap: () => context.go('/home'),
                )
              : _StoreContent(
                  key: ValueKey(store.id),
                  store: store,
                  onNotice: _notice,
                ),
        ),
      ),
    );
  }
}

class _StoreContent extends ConsumerStatefulWidget {
  const _StoreContent({super.key, required this.store, required this.onNotice});
  final StoreModel store;
  final ValueChanged<String> onNotice;
  @override
  ConsumerState<_StoreContent> createState() => _StoreContentState();
}

class _StoreContentState extends ConsumerState<_StoreContent> {
  final _scroll = ScrollController();
  bool _isScrolled = false;
  late final StoreCatalogSession _session = (
    storeId: widget.store.id,
    page: Object(),
  );

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref
            .read(storeCatalogControllerProvider(_session).notifier)
            .applyFilters(
              SearchSpec(
                storeId: widget.store.id,
                storeName: widget.store.name,
              ),
            );
      }
    });
  }

  void _onScroll() {
    _loadMore();
    final topPadding = MediaQuery.paddingOf(context).top;
    final scrolled =
        _scroll.hasClients && _scroll.offset > (208.0 + topPadding - 60);
    if (scrolled != _isScrolled) {
      setState(() => _isScrolled = scrolled);
    }
  }

  void _loadMore() {
    if (_scroll.hasClients && _scroll.position.extentAfter < 300) {
      ref.read(storeCatalogControllerProvider(_session).notifier).loadMore();
    }
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  void _search(String query) {
    final state = ref.read(storeCatalogControllerProvider(_session));
    ref
        .read(storeCatalogControllerProvider(_session).notifier)
        .applyFilters(
          (state.committedSpec ?? const SearchSpec()).copyWith(
            query: query,
            clearQuery: query.trim().isEmpty,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final provider = storeCatalogControllerProvider(_session);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final spec = state.committedSpec ?? SearchSpec(storeId: widget.store.id);
    final products = state.products;
    final loading = state.committedSpec == null || state.isProductsLoading;
    final activeFilters =
        spec.activeFilterCount -
        (spec.storeId != null && spec.storeId!.isNotEmpty ? 1 : 0);
    return Stack(
      children: [
        CustomScrollView(
          key: const PageStorageKey('store-catalog-scroll'),
          controller: _scroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverToBoxAdapter(
              child: StoreInformation(
                store: widget.store,
                previewCatalog: ref.watch(catalogUsesPreviewProvider),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Expanded(
                      child: AppSearchBar(
                        value: spec.query ?? '',
                        onChange: _search,
                        onSubmit: (_) =>
                            FocusManager.instance.primaryFocus?.unfocus(),
                        placeholder: 'Search this store’s catalog...',
                      ),
                    ),
                    const SizedBox(width: 10),
                    IconButton(
                      tooltip: 'Filter catalog',
                      // Reuse Nearby Stores' approved trigger styling. Its 50px
                      // target is adapted to the requested 48px catalog control.
                      style:
                          IconButton.styleFrom(
                            fixedSize: const Size(48, 48),
                            minimumSize: const Size(48, 48),
                            maximumSize: const Size(48, 48),
                            padding: EdgeInsets.zero,
                            backgroundColor: AppColors.lavenderTint,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                color: activeFilters > 0
                                    ? AppColors.primary
                                    : AppColors.lavenderBorder,
                                width: activeFilters > 0 ? 1.5 : 1,
                              ),
                            ),
                          ).copyWith(
                            animationDuration:
                                MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 100),
                          ),
                      onPressed: () {
                        FocusManager.instance.primaryFocus?.unfocus();
                        SearchFilterSheet.show(
                          context,
                          initialSpec: spec,
                          facets: state.facets,
                          loadFacets: controller.fetchFacets,
                          catalogFiltersOnly: true,
                          supportedSorts: const {
                            'recommended',
                            'price_asc',
                            'price_desc',
                          },
                          onApply: controller.applyFilters,
                        );
                      },
                      icon: Badge(
                        isLabelVisible: activeFilters > 0,
                        backgroundColor: AppColors.primary,
                        label: Text(
                          '$activeFilters',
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
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              sliver: SliverToBoxAdapter(
                child: Text(
                  loading
                      ? 'Store Catalog'
                      : 'Store Catalog · ${products.length} ${products.length == 1 ? 'product' : 'products'}',
                  key: const ValueKey('store-catalog-heading'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ),
            if (loading)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(
                    child: CircularProgressIndicator(
                      key: ValueKey('store-catalog-loading'),
                    ),
                  ),
                ),
              )
            else if (state.productsError != null)
              SliverToBoxAdapter(
                child: _StoreMessage(
                  scrollable: false,
                  title: state.productsError!,
                  action: 'Try again',
                  onTap: controller.retry,
                ),
              )
            else if (products.isEmpty)
              SliverToBoxAdapter(
                child: _StoreMessage(
                  scrollable: false,
                  title: 'No matching catalog items',
                  description: 'This store has no products matching the current search or filters.',
                  action: 'Reset all filters',
                  onTap: () => controller.applyFilters(const SearchSpec()),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList.builder(
                  itemCount: (products.length + 1) ~/ 2,
                  itemBuilder: (context, row) => Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var column = 0; column < 2; column++) ...[
                          if (column > 0) const SizedBox(width: 14),
                          Expanded(
                            child: row * 2 + column >= products.length
                                ? const SizedBox.shrink()
                                : ProductCard(
                                    key: ValueKey(
                                      'store-product-${products[row * 2 + column].id}',
                                    ),
                                    data: products[row * 2 + column].cardData,
                                    onTap: () => context.push(
                                      '/product/${Uri.encodeComponent(products[row * 2 + column].id)}',
                                    ),
                                    onFavoriteToggle: () => ref
                                        .read(wishlistProvider.notifier)
                                        .toggleWishlist(
                                          products[row * 2 + column].id,
                                          onError: widget.onNotice,
                                        ),
                                  ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            if (state.isPaginating)
              const SliverToBoxAdapter(
                child: Center(child: CircularProgressIndicator()),
              )
            else if (state.hasMore || state.paginationError != null)
              SliverToBoxAdapter(
                child: TextButton(
                  onPressed: controller.loadMore,
                  child: Text(
                    state.paginationError == null
                        ? 'Load more'
                        : 'Unable to load more. Try again',
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeInOut,
            decoration: BoxDecoration(
              color: _isScrolled
                  ? AppColors.surface.withValues(alpha: 0.95)
                  : null,
              border: Border(
                bottom: BorderSide(
                  color: _isScrolled ? AppColors.border : Colors.transparent,
                  width: 1,
                ),
              ),
              boxShadow: _isScrolled
                  ? const [
                      BoxShadow(
                        color: AppColors.shadowSm,
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    FloatingBackButton(
                      size: 42,
                      iconSize: 20,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/home'),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ShareButton(
                          size: 42,
                          iconSize: 20,
                          onTap: () => ref
                              .read(shareServiceProvider)
                              .shareStore(widget.store),
                        ),
                        const SizedBox(width: 8),
                        CartButton(
                          size: 42,
                          iconSize: 20,
                          onTap: () {
                            final router = GoRouter.maybeOf(context);
                            if (router != null) {
                              router.push('/cart');
                            } else {
                              widget.onNotice(
                                'Shopping cart is unavailable in this frontend preview.',
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _StoreMessage extends StatelessWidget {
  const _StoreMessage({
    super.key,
    required this.title,
    this.description,
    required this.action,
    required this.onTap,
    this.scrollable = true,
  });
  final String title, action;
  final String? description;
  final VoidCallback onTap;
  final bool scrollable;
  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.store_outlined,
            size: 40,
            color: AppColors.secondary,
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          if (description != null) ...[
            const SizedBox(height: 8),
            Text(description!, textAlign: TextAlign.center),
          ],
          const SizedBox(height: 12),
          FilledButton(onPressed: onTap, child: Text(action)),
        ],
      ),
    );
    if (!scrollable) return content;
    // Full-screen state (store error / not found): centred, with the same
    // floating back control as the loaded page so the customer is never stuck.
    return SafeArea(
      child: Stack(
        children: [
          Center(child: SingleChildScrollView(child: content)),
          Positioned(
            top: 8,
            left: 16,
            child: FloatingBackButton(
              size: 42,
              iconSize: 20,
              onTap: () {
                final router = GoRouter.maybeOf(context);
                if (router != null) {
                  router.canPop() ? router.pop() : router.go('/home');
                } else {
                  Navigator.maybePop(context);
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
