import 'package:flutter/material.dart' hide SearchController;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wearnow_customer/core/errors/app_error.dart';
import 'package:wearnow_customer/core/widgets/app_search_bar.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/features/home/data/models/home_metadata.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/search/data/repositories/memory_recent_searches_repository.dart';
import 'package:wearnow_customer/features/search/domain/models/search_cancellation.dart';
import 'package:wearnow_customer/features/search/domain/models/search_page_model.dart';
import 'package:wearnow_customer/features/search/domain/models/search_product_model.dart';
import 'package:wearnow_customer/features/search/domain/models/search_suggestion_model.dart';
import 'package:wearnow_customer/features/search/domain/models/store_filters.dart';
import 'package:wearnow_customer/features/search/domain/repositories/search_repository.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_controller.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_providers.dart';
import 'package:wearnow_customer/features/search/presentation/screens/search_screen.dart';
import 'package:wearnow_customer/features/search/presentation/widgets/search_active_filter_chip.dart';

/// Final Search UX audit: interaction paths the other Search suites do not
/// already pin down (debounce, recents, failures, retry, scroll memory).

StoreModel _store(int i) => StoreModel(
  id: 's$i',
  name: 'Audit Boutique $i',
  imageUrl: '',
  category: 'Silk',
  address: 'T. Nagar, Chennai',
  openStatus: const StoreOpenStatus(
    status: StoreOpenState.open,
    source: HomeDataSource.demo,
  ),
);

SearchProductModel _product(String id) => SearchProductModel.fromJson({
  'id': id,
  'name': 'Silk product $id',
  'imageUrl': '',
  'brand': 'Nalli Silks',
  'price': 1850,
  'currency': 'INR',
  'money': {'currency': 'INR', 'unitMinor': 185000},
  'availabilitySummary': {'status': 'AVAILABLE', 'canAdd': true},
  'fashionGroups': ['womenswear'],
  'isDemoData': true,
  'store': {'id': 's0', 'name': 'Audit Boutique 0'},
});

class _AuditRepo implements SearchRepository {
  _AuditRepo({this.productCount = 4, this.storeCount = 2, this.pageSize});

  final int productCount;
  final int storeCount;

  /// When set, results come in pages of this size with a cursor.
  final int? pageSize;

  /// Each queued error fails one search request, in order.
  final List<Object> failures = [];
  final List<String> suggestionQueries = [];
  final List<String?> searches = [];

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
  }) async {
    suggestionQueries.add(query);
    return const [];
  }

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
    searches.add(cursor == null ? search : 'page:$cursor');
    if (failures.isNotEmpty) throw failures.removeAt(0);
    final all = [for (var i = 0; i < productCount; i++) _product('p$i')];
    final start = int.tryParse(cursor ?? '') ?? 0;
    final size = pageSize ?? all.length;
    final end = (start + size).clamp(0, all.length);
    return SearchPageModel(
      products: all.sublist(start, end),
      stores: storeId != null
          ? const []
          : [for (var i = 0; i < storeCount; i++) _store(i)],
      hasMore: end < all.length,
      nextCursor: end < all.length ? '$end' : null,
      effectiveSort: sort,
      facets: includeFacets ? const SearchFacetsModel() : null,
    );
  }

  /// Each queued error fails one store search, in order.
  final List<Object> storeFailures = [];
  int storeSearches = 0;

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
    storeSearches++;
    if (storeFailures.isNotEmpty) throw storeFailures.removeAt(0);
    return StoreSearchPage.local(
      [for (var i = 0; i < storeCount; i++) _store(i)],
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

  Future<List<String>> open(
    WidgetTester t,
    SearchRepository repo, {
    String? initialStoreId,
  }) async {
    final openedProducts = <String>[];
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          searchUsesLiveBackendProvider.overrideWithValue(true),
          searchRepositoryProvider.overrideWithValue(repo),
          recentSearchesRepositoryProvider.overrideWithValue(
            MemoryRecentSearchesRepository(),
          ),
        ],
        child: MaterialApp(
          home: SearchScreen(
            initialStoreId: initialStoreId,
            onOpenProduct: openedProducts.add,
            onOpenStore: (_) {},
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return openedProducts;
  }

  Future<void> submit(WidgetTester t, String term) async {
    await t.enterText(field(), term);
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
  }

  ScrollPosition position(WidgetTester t, Type list) => t
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byType(list, skipOffstage: false),
              matching: find.byType(Scrollable, skipOffstage: false),
            )
            .first,
      )
      .position;

  testWidgets('rapid typing is debounced into one suggestion request', (
    t,
  ) async {
    final repo = _AuditRepo();
    await open(t, repo);
    for (final text in ['si', 'sil', 'silk', 'silk s', 'silk sa']) {
      await t.enterText(field(), text);
      await t.pump(const Duration(milliseconds: 80));
    }
    expect(repo.suggestionQueries, isEmpty);
    await t.pump(SearchController.debounceDuration);
    await t.pumpAndSettle();
    expect(repo.suggestionQueries, ['silk sa']);
    expect(repo.searches, isEmpty, reason: 'typing never runs a search');
  });

  testWidgets('a submitted search becomes a recent that searches again', (
    t,
  ) async {
    final repo = _AuditRepo();
    await open(t, repo);
    await submit(t, 'silk');
    expect(repo.searches, ['silk']);

    await t.tap(find.bySemanticsLabel('Clear search'));
    await t.pumpAndSettle();
    final recent = find.text('silk');
    expect(recent, findsOneWidget);
    await t.tap(recent);
    await t.pumpAndSettle();
    expect(repo.searches, ['silk', 'silk']);
    expect(find.text('4 products'), findsOneWidget);
  });

  for (final (name, error, message) in [
    ('offline', const AppError(AppErrorKind.offline), 'You’re offline'),
    (
      'timeout',
      const AppError(AppErrorKind.timeout),
      'This is taking too long',
    ),
    ('unknown failure', StateError('raw backend text'), 'Unable to load'),
  ]) {
    testWidgets('$name: both tabs explain it safely and Try again recovers', (
      t,
    ) async {
      final repo = _AuditRepo()
        ..failures.add(error)
        ..storeFailures.add(error);
      await open(t, repo);
      await submit(t, 'silk');

      expect(find.textContaining(message), findsOneWidget);
      expect(find.textContaining('raw backend text'), findsNothing);
      await t.tap(find.text('Try again'));
      await t.pumpAndSettle();
      expect(find.text('4 products'), findsOneWidget);

      // Each tab fails and retries on its own.
      await t.tap(find.text('Stores'));
      await t.pumpAndSettle();
      expect(find.textContaining(message), findsOneWidget);
      expect(find.textContaining('raw backend text'), findsNothing);
      await t.tap(find.text('Try again'));
      await t.pumpAndSettle();
      expect(find.byType(StoreCard), findsNWidgets(2));
      expect(repo.searches, ['silk', 'silk']);
      expect(repo.storeSearches, 2);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a failed next page keeps results and retries that page', (
    t,
  ) async {
    final repo = _AuditRepo(productCount: 30, pageSize: 10);
    await open(t, repo);
    await submit(t, 'silk');
    repo.failures.add(const AppError(AppErrorKind.timeout));

    final grid = position(t, CustomScrollView);
    grid.jumpTo(grid.maxScrollExtent);
    await t.pumpAndSettle();
    expect(repo.searches, ['silk', 'page:10']);
    await t.scrollUntilVisible(
      find.text('Failed to load more. Tap to retry'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.tap(find.text('Failed to load more. Tap to retry'));
    await t.pumpAndSettle();
    // The retried page succeeds; scrolling on may then fetch the next one.
    expect(repo.searches.take(3), ['silk', 'page:10', 'page:10']);
    expect(find.textContaining('Failed to load more'), findsNothing);
  });

  testWidgets('switching tabs sends no request and keeps each scroll offset', (
    t,
  ) async {
    final repo = _AuditRepo(productCount: 16, storeCount: 6);
    await open(t, repo);
    await submit(t, 'silk');

    position(t, CustomScrollView).jumpTo(500);
    await t.pump();
    await t.tap(find.text('Stores'));
    await t.pumpAndSettle();
    position(t, ListView).jumpTo(700);
    await t.pump();

    await t.tap(find.text('Products'));
    await t.pumpAndSettle();
    expect(position(t, CustomScrollView).pixels, 500);
    await t.tap(find.text('Stores'));
    await t.pumpAndSettle();
    expect(position(t, ListView).pixels, 700);
    expect(repo.searches, ['silk']);
  });

  testWidgets('tapping a product opens it by id', (t) async {
    final opened = await open(t, _AuditRepo());
    await submit(t, 'silk');
    await t.tap(find.byKey(const ValueKey('search_card_p1')));
    await t.pumpAndSettle();
    expect(opened, ['p1']);
  });

  testWidgets('dragging the Products grid closes the keyboard like Stores', (
    t,
  ) async {
    await open(t, _AuditRepo());
    await submit(t, 'silk');
    final grid = t.widget<CustomScrollView>(find.byType(CustomScrollView));
    expect(
      grid.keyboardDismissBehavior,
      ScrollViewKeyboardDismissBehavior.onDrag,
    );
  });

  testWidgets('filters that empty Products keep their removable chips', (
    t,
  ) async {
    await open(t, _AuditRepo(productCount: 0), initialStoreId: 's9');
    expect(find.text('No products match your search'), findsOneWidget);
    expect(find.byType(SearchActiveFilterChips), findsOneWidget);
    expect(find.text('Clear all'), findsOneWidget);
  });

  testWidgets('each chip remove button is announced with its filter', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SearchActiveFilterChip(label: 'Nearest', onRemove: () {}),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Remove Nearest filter'), findsOneWidget);
  });
}
