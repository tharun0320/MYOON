import 'package:flutter/material.dart' hide SearchController;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/widgets/app_search_bar.dart';
import '../../domain/models/search_suggestion_model.dart';
import '../providers/search_controller.dart';
import '../providers/search_providers.dart';
import '../providers/search_state.dart';
import '../widgets/recent_searches_view.dart';
import '../widgets/search_filter_sheet.dart';
import '../widgets/search_results_tabs.dart';
import '../widgets/search_results_view.dart';
import '../widgets/search_stores_tab.dart';
import '../widgets/store_filter_sheet.dart';
import '../providers/store_search_controller.dart';
import '../widgets/search_suggestions_view.dart';
import '../widgets/search_preview_notice.dart';
import '../widgets/search_state_viewport.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';

class SearchScreen extends ConsumerStatefulWidget {
  final String? initialQuery;
  final String? initialStoreId;

  /// Opens with the structured category filter (catalog category id), as
  /// a category suggestion does; [initialCategoryName] labels its chip.
  final String? initialCategoryId;
  final String? initialCategoryName;
  final ValueChanged<String>? onOpenProduct;

  /// Opens Store Details from a store suggestion; when null, the suggestion
  /// keeps scoping product search to that store.
  final ValueChanged<String>? onOpenStore;

  const SearchScreen({
    super.key,
    this.initialQuery,
    this.initialStoreId,
    this.initialCategoryId,
    this.initialCategoryName,
    this.onOpenProduct,
    this.onOpenStore,
  });

  /// Catalog category ids are lowercase slugs (`cat-footwear`); anything
  /// else from a link is ignored rather than sent to the backend.
  static String? validCategoryId(String? value) {
    final id = value?.trim();
    return id != null &&
            RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$').hasMatch(id) &&
            id.length <= 64
        ? id
        : null;
  }

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final ScrollController _scrollController;
  final ValueNotifier<double> _tabsExtent = ValueNotifier(1);
  final GlobalKey _tabsKey = GlobalKey();

  /// Products first; the choice is kept while editing or changing the query.
  SearchResultsTab _tab = SearchResultsTab.products;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _scrollController.addListener(_handleScroll);

    // Initial query/store commit if provided
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final categoryId = SearchScreen.validCategoryId(widget.initialCategoryId);
      if (categoryId != null) {
        final name = widget.initialCategoryName?.trim();
        ref
            .read(searchControllerProvider.notifier)
            .onSuggestionTapped(
              SearchSuggestionItem(
                kind: SuggestionKind.category,
                label: name == null || name.isEmpty ? 'Category' : name,
                action: SuggestionAction(
                  type: SuggestionActionType.category,
                  categoryId: categoryId,
                ),
              ),
            );
        return;
      }
      if ((widget.initialQuery != null &&
              widget.initialQuery!.trim().isNotEmpty) ||
          (widget.initialStoreId != null &&
              widget.initialStoreId!.trim().isNotEmpty)) {
        final ctrl = ref.read(searchControllerProvider.notifier);
        if (widget.initialQuery != null &&
            widget.initialQuery!.trim().isNotEmpty) {
          ctrl.submitSearch(widget.initialQuery!);
        } else if (widget.initialStoreId != null) {
          ctrl.onSuggestionTapped(
            // Synthetic store suggestion to initialize store-scoped search
            SearchSuggestionItem(
              kind: SuggestionKind.store,
              label: 'Store',
              action: SuggestionAction(
                type: SuggestionActionType.store,
                storeId: widget.initialStoreId,
              ),
            ),
          );
        }
      }
    });
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final currentScroll = _scrollController.position.pixels;
    if (currentScroll >= maxScroll - 300) {
      ref.read(searchControllerProvider.notifier).loadMore();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    _tabsExtent.dispose();
    super.dispose();
  }

  bool _onResultsScroll(ScrollNotification notification) {
    if (notification.metrics.pixels <= notification.metrics.minScrollExtent) {
      _showTabs();
    } else if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null &&
        notification.metrics.maxScrollExtent >
            notification.metrics.minScrollExtent) {
      final height = _tabsKey.currentContext?.size?.height ?? 54;
      _tabsExtent.value =
          (_tabsExtent.value - (notification.scrollDelta ?? 0) / height).clamp(
            0.0,
            1.0,
          );
    }
    return false;
  }

  void _showTabs() => _tabsExtent.value = 1;

  void _handleBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(searchControllerProvider);
    final controller = ref.read(searchControllerProvider.notifier);
    // The live backend searches the real development catalog; DEMO labels on
    // results stay. Only the on-device preview adapter is labelled preview.
    final isPreview = !ref.watch(searchUsesLiveBackendProvider);
    final stores = ref.watch(storeSearchControllerProvider);
    final storeController = ref.read(storeSearchControllerProvider.notifier);
    ref.listen(searchControllerProvider.select((s) => s.committedSpec), (
      previous,
      next,
    ) {
      // Stores follow the committed text, scope and location only; product
      // filters, sorts and pages never reload or reset them.
      if (next != null &&
          (previous?.query != next.query ||
              previous?.storeId != next.storeId ||
              previous?.lat != next.lat ||
              previous?.lng != next.lng)) {
        if (next.storeId != null) {
          storeController.clear();
        } else {
          storeController.search(
            query: next.query,
            lat: next.lat,
            lng: next.lng,
          );
        }
      }
      if (previous != next && _scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
      if (isPreview && next?.sort == 'newest') {
        showSearchPreviewNotice(
          context,
          'Newest is unavailable in local preview; showing catalog order.',
        );
      }
    });

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // One toolbar: a 44 dp back target and a 48 dp field, 8 dp apart,
            // on the page background so the Pearl White field stands out. The
            // arrow icon lines up with the 16 dp content margin.
            Material(
              color: AppColors.background,
              child: Container(
                key: const ValueKey('search-header'),
                padding: const EdgeInsets.fromLTRB(6, 8, 16, 8),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: state.phase == SearchPhase.results
                          ? AppColors.divider
                          : Colors.transparent,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Semantics(
                      button: true,
                      label: 'Go back',
                      child: InkWell(
                        key: const ValueKey('search-back'),
                        onTap: _handleBack,
                        customBorder: const CircleBorder(),
                        child: const SizedBox(
                          width: 44,
                          height: 44,
                          child: Icon(
                            Icons.arrow_back_rounded,
                            size: 24,
                            color: AppColors.secondary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AppSearchBar(
                        value: state.queryText,
                        onChange: controller.onQueryChanged,
                        onSubmit: controller.submitSearch,
                        // No keyboard over results opened from a category.
                        autoFocus:
                            state.phase == SearchPhase.empty &&
                            (widget.initialQuery == null ||
                                widget.initialQuery!.isEmpty) &&
                            SearchScreen.validCategoryId(
                                  widget.initialCategoryId,
                                ) ==
                                null,
                        placeholder: 'Search stores, brands & styles...',
                        height: 48,
                        borderRadius: AppRadius.lg,
                        fontSize: 14,
                        iconSize: 18,
                        borderColor: AppColors.border,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Body depending on phase
            Expanded(
              child: switch (state.phase) {
                SearchPhase.empty => SearchStateViewport(
                  child: RecentSearchesView(
                    recentSearches: state.recentSearches,
                    onSelect: controller.onRecentSearchTapped,
                    onRemove: controller.removeRecentSearch,
                    onClearAll: controller.clearAllRecentSearches,
                  ),
                ),
                SearchPhase.suggestions => SearchSuggestionsView(
                  query: state.queryText,
                  suggestions: state.suggestions,
                  isLoading: state.isSuggestionsLoading,
                  errorMessage: state.suggestionsError,
                  onSelect: controller.onSuggestionTapped,
                  onSubmitDirect: controller.submitSearch,
                  onOpenStore: widget.onOpenStore,
                ),
                // Both result lists stay alive so switching preserves offsets.
                SearchPhase.results => Column(
                  children: [
                    ValueListenableBuilder<double>(
                      valueListenable: _tabsExtent,
                      builder: (context, extent, child) => ClipRect(
                        child: Align(
                          key: const ValueKey('search-tabs-viewport'),
                          alignment: Alignment.bottomCenter,
                          heightFactor: extent,
                          child: child,
                        ),
                      ),
                      child: SearchResultsTabs(
                        key: _tabsKey,
                        selected: _tab,
                        onSelected: (tab) {
                          setState(() => _tab = tab);
                          _showTabs();
                        },
                      ),
                    ),
                    Expanded(
                      child: NotificationListener<ScrollNotification>(
                        onNotification: _onResultsScroll,
                        child: IndexedStack(
                          index: _tab.index,
                          children: [
                            _productsResults(state, controller, isPreview),
                            SearchStoresTab(
                              filters: stores.filters,
                              stores: stores.stores,
                              capabilities: stores.capabilities,
                              totalStores: stores.matchedTotal,
                              resultCount: stores.total,
                              activeFilterCount: stores.filters.activeCount,
                              onClearFilters: storeController.clearFilters,
                              onFiltersChanged: storeController.applyFilters,
                              isLoading: stores.isLoading,
                              errorMessage: stores.error,
                              onRetry: storeController.retry,
                              hasMore: stores.hasMore,
                              isPaginating: stores.isPaginating,
                              paginationErrorMessage: stores.paginationError,
                              onLoadMore: storeController.loadMore,
                              onOpenStore: widget.onOpenStore,
                              isPreviewData: isPreview,
                              onOpenFilters: () {
                                FocusManager.instance.primaryFocus?.unfocus();
                                StoreFilterSheet.show(
                                  context,
                                  capabilities: stores.capabilities,
                                  initial: stores.filters,
                                  initialCount: stores.total,
                                  countFor: storeController.countFor,
                                  onApply: storeController.applyFilters,
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _productsResults(
    SearchState state,
    SearchController controller,
    bool isPreview,
  ) => SearchResultsView(
    // Only the on-device preview adapter says so, next to the
    // results it affects; live results carry no such label.
    isPreviewData: isPreview,
    onOpenProduct: widget.onOpenProduct,
    products: state.products,
    isLoading: state.isProductsLoading,
    isPaginating: state.isPaginating,
    errorMessage: state.productsError,
    paginationErrorMessage: state.paginationError,
    spec: state.committedSpec ?? const SearchSpec(),
    onRetry: controller.retry,
    onLoadMore: controller.loadMore,
    onRemoveFilter: controller.removeFilterTag,
    onResetFilters: controller.resetFilters,
    scrollController: _scrollController,
    onOpenFilters: () => _openFilters(state, controller),
  );

  /// One filter sheet for both tabs; filters apply to the shared results.
  void _openFilters(SearchState state, SearchController controller) {
    FocusManager.instance.primaryFocus?.unfocus();
    SearchFilterSheet.show(
      context,
      initialSpec: state.committedSpec ?? const SearchSpec(),
      facets: state.facets,
      loadFacets: controller.fetchFacets,
      onApply: controller.applyFilters,
    );
  }
}
