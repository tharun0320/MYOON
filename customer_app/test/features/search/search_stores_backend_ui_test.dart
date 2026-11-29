import 'dart:async';

import 'package:flutter/material.dart' hide SearchController;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wearnow_customer/core/widgets/app_search_bar.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/features/home/data/models/home_metadata.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/search/data/repositories/memory_recent_searches_repository.dart';
import 'package:wearnow_customer/features/search/domain/models/search_cancellation.dart';
import 'package:wearnow_customer/features/search/domain/models/search_page_model.dart';
import 'package:wearnow_customer/features/search/domain/models/search_suggestion_model.dart';
import 'package:wearnow_customer/features/search/domain/models/store_filters.dart';
import 'package:wearnow_customer/features/search/domain/repositories/search_repository.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_controller.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_providers.dart';
import 'package:wearnow_customer/features/search/presentation/providers/store_search_controller.dart';
import 'package:wearnow_customer/features/search/presentation/screens/search_screen.dart';

/// Stores tab backed by `searchStores`: server paging, server-applied store
/// filters, independence from product search and stale-response safety.

StoreModel _store(int i, {String category = 'Silk Sarees'}) => StoreModel(
  id: 's${i.toString().padLeft(2, '0')}',
  name: 'Boutique ${i.toString().padLeft(2, '0')}',
  imageUrl: '',
  category: category,
  address: 'T. Nagar, Chennai',
  distanceKm: i * 0.4,
  openStatus: const StoreOpenStatus(
    status: StoreOpenState.open,
    source: HomeDataSource.verified,
  ),
);

typedef _StoreCall = ({
  String? search,
  StoreFilters filters,
  int offset,
  bool facets,
});

class _StoresRepo implements SearchRepository {
  _StoresRepo(this.stores);

  final List<StoreModel> stores;
  final List<_StoreCall> storeCalls = [];
  final List<String?> productSearches = [];

  /// When non-empty, each store request waits for the next gate.
  final List<Completer<void>> gates = [];

  @override
  Future<List<SearchSuggestionItem>> getSuggestions({
    required String query,
    SearchCancellation? cancelToken,
    double? lat,
    double? lng,
    double? radiusKm,
    String? storeId,
    String? categoryId,
    String? fashionGroup,
    int limit = 8,
  }) async => const [];

  @override
  Future<SearchPageModel> searchProducts({
    String? search,
    String? cursor,
    int limit = 20,
    String sort = 'recommended',
    double? lat,
    double? lng,
    double? radiusKm,
    String? storeId,
    String? categoryId,
    String? fashionGroup,
    List<String>? categoryIds,
    List<String>? fashionGroups,
    double? minRating,
    bool? openStoresOnly,
    List<String>? brands,
    String? minPrice,
    String? maxPrice,
    List<String>? sizes,
    List<String>? colors,
    bool? inStockOnly,
    bool includeFacets = false,
    SearchCancellation? cancelToken,
  }) async {
    productSearches.add('$search|${brands?.join(',') ?? ''}');
    return SearchPageModel(
      products: const [],
      hasMore: false,
      effectiveSort: sort,
      facets: includeFacets ? const SearchFacetsModel() : null,
    );
  }

  @override
  Future<StoreSearchPage> searchStores({
    String? search,
    double? lat,
    double? lng,
    StoreFilters filters = const StoreFilters(),
    int offset = 0,
    int limit = 20,
    bool includeFacets = false,
    SearchCancellation? cancelToken,
  }) async {
    storeCalls.add((
      search: search,
      filters: filters,
      offset: offset,
      facets: includeFacets,
    ));
    if (gates.isNotEmpty) await gates.removeAt(0).future;
    return StoreSearchPage.local(
      stores,
      filters,
      offset: offset,
      limit: limit,
      includeFacets: includeFacets,
    );
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Finder field() => find
      .descendant(
        of: find.byType(AppSearchBar),
        matching: find.byType(TextField),
      )
      .first;

  Future<ProviderContainer> open(WidgetTester t, _StoresRepo repo) async {
    t.view.physicalSize = const Size(412, 915);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          searchUsesLiveBackendProvider.overrideWithValue(true),
          searchRepositoryProvider.overrideWithValue(repo),
          recentSearchesRepositoryProvider.overrideWithValue(
            MemoryRecentSearchesRepository(),
          ),
        ],
        child: const MaterialApp(home: SearchScreen()),
      ),
    );
    await t.pumpAndSettle();
    return ProviderScope.containerOf(t.element(find.byType(SearchScreen)));
  }

  Future<void> submit(WidgetTester t, String term) async {
    await t.enterText(field(), term);
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
  }

  Future<void> storesTab(WidgetTester t) async {
    await t.tap(find.text('Stores'));
    await t.pumpAndSettle();
  }

  testWidgets('stores page beyond the first 20 and count the full total', (
    t,
  ) async {
    final repo = _StoresRepo([for (var i = 1; i <= 45; i++) _store(i)]);
    await open(t, repo);
    await submit(t, 'boutique');
    await storesTab(t);

    expect(find.text('45 stores'), findsOneWidget);
    expect(repo.storeCalls.single.offset, 0);
    expect(repo.storeCalls.single.facets, isTrue);

    final list = find.byKey(const ValueKey('search-stores-list'));
    for (var i = 0; i < 80 && repo.storeCalls.length < 3; i++) {
      await t.drag(list, const Offset(0, -900));
      await t.pumpAndSettle();
    }
    expect(repo.storeCalls.map((c) => c.offset), [0, 20, 40]);
    expect(repo.storeCalls.skip(1).every((c) => !c.facets), isTrue);
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('search-store-card-s45')),
      400,
      scrollable: find.descendant(of: list, matching: find.byType(Scrollable)),
    );
    expect(find.byKey(const ValueKey('search-store-card-s45')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('store filters are sent to the store search, not Products', (
    t,
  ) async {
    final repo = _StoresRepo([
      for (var i = 1; i <= 6; i++)
        _store(i, category: i.isEven ? 'Handloom' : 'Silk Sarees'),
    ]);
    final container = await open(t, repo);
    await submit(t, 'boutique');
    await storesTab(t);
    expect(repo.productSearches, ['boutique|']);

    await container
        .read(storeSearchControllerProvider.notifier)
        .applyFilters(const StoreFilters(category: 'Handloom'));
    await t.pumpAndSettle();
    expect(repo.storeCalls.last.filters.category, 'Handloom');
    expect(find.text('3 stores'), findsOneWidget);
    expect(find.byKey(const ValueKey('store-chip-category')), findsOneWidget);
    expect(repo.productSearches, ['boutique|'], reason: 'Products untouched');

    // A product filter reloads Products only and keeps the store filter.
    final storeCallsBefore = repo.storeCalls.length;
    final spec = container.read(searchControllerProvider).committedSpec!;
    await container
        .read(searchControllerProvider.notifier)
        .applyFilters(spec.copyWith(brands: ['Nalli']));
    await t.pumpAndSettle();
    expect(repo.productSearches.last, 'boutique|Nalli');
    expect(repo.storeCalls, hasLength(storeCallsBefore));
    expect(
      container.read(storeSearchControllerProvider).filters.category,
      'Handloom',
    );

    // Clear all on Stores clears store filters only.
    await t.tap(find.byKey(const ValueKey('store-filters-clear-all')));
    await t.pumpAndSettle();
    expect(find.text('6 stores'), findsOneWidget);
    expect(container.read(searchControllerProvider).committedSpec!.brands, [
      'Nalli',
    ]);

    // A new query starts the Stores tab without filters.
    await container
        .read(storeSearchControllerProvider.notifier)
        .applyFilters(const StoreFilters(openOnly: true));
    await submit(t, 'silk');
    expect(repo.storeCalls.last.search, 'silk');
    expect(repo.storeCalls.last.filters, const StoreFilters());
  });

  testWidgets('the sheet counts a draft through the store search', (t) async {
    final repo = _StoresRepo([for (var i = 1; i <= 12; i++) _store(i)]);
    await open(t, repo);
    await submit(t, 'boutique');
    await storesTab(t);
    await t.tap(
      find.descendant(
        of: find.byKey(const ValueKey('search-stores-header')),
        matching: find.text('Filters'),
      ),
    );
    await t.pumpAndSettle();
    String label() =>
        t.widget<Text>(find.byKey(const ValueKey('store-filter-apply'))).data!;
    expect(label(), 'Show Results (12)');

    await t.tap(find.text('Distance'));
    await t.pumpAndSettle();
    final counting = Completer<void>();
    repo.gates.add(counting);
    await t.tap(find.text('Within 3 km').last);
    await t.pump();
    expect(label(), 'Show Results', reason: 'no stale number while counting');
    counting.complete();
    await t.pumpAndSettle();
    expect(label(), 'Show Results (7)'); // 0.4 km steps: 0.4 ... 2.8 km
    expect(repo.storeCalls.last.filters.maxDistanceKm, 3);

    await t.tap(find.byKey(const ValueKey('store-filter-apply')));
    await t.pumpAndSettle();
    expect(find.text('7 stores'), findsOneWidget);
  });

  testWidgets('a slow older store response never replaces a newer one', (
    t,
  ) async {
    final repo = _StoresRepo([
      for (var i = 1; i <= 6; i++)
        _store(i, category: i.isEven ? 'Handloom' : 'Silk Sarees'),
    ]);
    final container = await open(t, repo);
    await submit(t, 'boutique');
    await storesTab(t);

    final slow = Completer<void>();
    final fast = Completer<void>();
    repo.gates.addAll([slow, fast]);
    final controller = container.read(storeSearchControllerProvider.notifier);
    unawaited(
      controller.applyFilters(const StoreFilters(category: 'Handloom')),
    );
    unawaited(
      controller.applyFilters(const StoreFilters(category: 'Silk Sarees')),
    );
    fast.complete();
    await t.pumpAndSettle();
    slow.complete();
    await t.pumpAndSettle();

    final state = container.read(storeSearchControllerProvider);
    expect(state.filters.category, 'Silk Sarees');
    expect(state.stores.every((s) => s.category == 'Silk Sarees'), isTrue);
    expect(find.byType(StoreCard), findsNWidgets(3));
  });
}
