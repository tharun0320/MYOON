import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/core/widgets/app_search_bar.dart';
import 'package:wearnow_customer/core/widgets/filter_sheet_components.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/features/home/data/models/home_metadata.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/search/domain/models/search_cancellation.dart';
import 'package:wearnow_customer/features/search/domain/models/search_page_model.dart';
import 'package:wearnow_customer/features/search/domain/models/search_product_model.dart';
import 'package:wearnow_customer/features/search/domain/models/search_suggestion_model.dart';
import 'package:wearnow_customer/features/search/domain/repositories/search_repository.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_providers.dart';
import 'package:wearnow_customer/features/search/presentation/screens/search_screen.dart';
import 'package:wearnow_customer/features/search/domain/models/store_filters.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_controller.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_state.dart';
import 'package:wearnow_customer/features/search/presentation/widgets/search_active_filter_chip.dart';

const longStore = StoreModel(
  id: 'store-long',
  name: 'Nalli Silks & Contemporary Handloom House of Chennai',
  imageUrl: '',
  category: 'Boutique Silk & Handloom',
  address: 'Panagal Park, T. Nagar, Chennai',
  openStatus: StoreOpenStatus(
    status: StoreOpenState.closed,
    source: HomeDataSource.demo,
  ),
);

SearchProductModel product(String id) => SearchProductModel.fromJson({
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
  'store': {'id': 'store-long', 'name': longStore.name},
});

class FakeLiveSearch implements SearchRepository {
  FakeLiveSearch({
    this.products = const [],
    this.stores = const [longStore],
    this.capabilities = const SearchFacetsModel(),
  });

  final List<SearchProductModel> products;
  final List<StoreModel> stores;
  final SearchFacetsModel capabilities;
  final Map<String, Completer<List<SearchSuggestionItem>>> pending = {};
  final List<String> suggestionQueries = [];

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
  }) {
    suggestionQueries.add(query);
    return (pending[query] ??= Completer()).future;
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
  }) async => SearchPageModel(
    products: products,
    stores: stores,
    hasMore: false,
    effectiveSort: sort,
    facets: includeFacets ? capabilities : null,
  );

  final List<StoreFilters> storeSearches = [];

  /// Same filter rules as the `search_stores` RPC, over [stores].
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
    storeSearches.add(filters);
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

  Future<List<String>> open(
    WidgetTester t,
    SearchRepository repo, {
    bool live = true,
  }) async {
    final opened = <String>[];
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          searchUsesLiveBackendProvider.overrideWithValue(live),
          searchRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          home: SearchScreen(onOpenStore: opened.add, onOpenProduct: (_) {}),
        ),
      ),
    );
    await t.pumpAndSettle();
    return opened;
  }

  Future<void> submit(WidgetTester t, String term) async {
    await t.enterText(field(), term);
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
  }

  testWidgets('live mode shows no preview label, before or after a search', (
    t,
  ) async {
    // Live: no label anywhere, before or after a search; DEMO labels stay.
    await open(t, FakeLiveSearch(products: [product('p1')]));
    expect(find.text('Local preview · no live inventory'), findsNothing);
    await submit(t, 'silk');
    expect(find.text('Local preview · no live inventory'), findsNothing);
    expect(find.text('DEMO'), findsWidgets);
  });

  testWidgets(
    'preview label: nothing under the header; quiet label on preview results',
    (t) async {
      await open(t, FakeLiveSearch(products: [product('p1')]), live: false);
      expect(find.text('Local preview · no live inventory'), findsNothing);
      await submit(t, 'silk');
      final label = find.byKey(const ValueKey('search-preview-label'));
      expect(label, findsOneWidget);
      expect(
        t.getRect(label).top,
        greaterThan(
          t.getRect(find.byKey(const ValueKey('search-header'))).bottom,
        ),
      );
      expect(t.widget<Text>(label).style!.color, AppColors.textMuted);
    },
  );

  group('Search header', () {
    Future<void> sized(WidgetTester t, Size size, double scale) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    }

    testWidgets('one toolbar: 44 dp back, 8 dp gap, 48 dp Pearl field', (
      t,
    ) async {
      await sized(t, const Size(360, 640), 1);
      await open(t, FakeLiveSearch());
      final back = t.getRect(find.byKey(const ValueKey('search-back')));
      final bar = find.byType(AppSearchBar);
      final field = t.getRect(bar);
      final header = t.getRect(find.byKey(const ValueKey('search-header')));
      expect(back.size, const Size(44, 44));
      expect(field.height, 48);
      expect(field.left - back.right, 8);
      // Vertically centred together, filling the rest of the width.
      expect(back.center.dy, closeTo(field.center.dy, .5));
      expect(header.right - field.right, 16);
      expect(back.left, 6);
      // Pearl White field with a Silver outline; Turquoise arrow and search.
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      final box = t.widget<AnimatedContainer>(
        find.descendant(of: bar, matching: find.byType(AnimatedContainer)),
      );
      final decoration = box.decoration! as BoxDecoration;
      expect(decoration.color, AppColors.surface);
      expect(
        (decoration.border! as Border).top.color.toARGB32() & 0xFFFFFF,
        AppColors.border.toARGB32() & 0xFFFFFF,
      );
      expect(
        t.widget<Icon>(find.byIcon(Icons.arrow_back_rounded)).color,
        AppColors.secondary,
      );
      // The toolbar shares the page background: no separate band.
      expect(
        t
            .widget<Material>(
              find
                  .ancestor(
                    of: find.byKey(const ValueKey('search-header')),
                    matching: find.byType(Material),
                  )
                  .first,
            )
            .color,
        AppColors.background,
      );
    });

    for (final (width, scale) in [
      (320.0, 1.0),
      (320.0, 1.3),
      (360.0, 1.5),
      (412.0, 1.5),
    ]) {
      testWidgets('long query, clear and Back at ${width}dp, ${scale}x', (
        t,
      ) async {
        await sized(t, Size(width, 640), scale);
        final repo = FakeLiveSearch(products: [product('p1')]);
        final opened = await open(t, repo);
        final long =
            'a very long hand embroidered silk kanjivaram saree query '
            'that keeps going';
        await t.enterText(field(), long);
        await t.pump(const Duration(milliseconds: 300));
        expect(t.takeException(), isNull);
        expect(t.getSize(find.byType(AppSearchBar)).height, 48);
        expect(
          t.getRect(find.byType(AppSearchBar)).right,
          lessThanOrEqualTo(width),
        );
        // Clear empties the field and the toolbar keeps its shape.
        await t.tap(find.byKey(const ValueKey('clear_btn')));
        await t.pumpAndSettle();
        expect(t.widget<TextField>(field()).controller!.text, isEmpty);
        expect(t.getSize(find.byKey(const ValueKey('search-back'))).width, 44);
        expect(opened, isEmpty);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('keyboard open and closed keeps the header intact; autofocus', (
      t,
    ) async {
      await sized(t, const Size(360, 640), 1);
      await open(t, FakeLiveSearch(products: [product('p1')]));
      expect(t.widget<TextField>(field()).focusNode!.hasFocus, isTrue);
      final before = t.getRect(find.byKey(const ValueKey('search-header')));
      t.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(t.view.resetViewInsets);
      await t.pumpAndSettle();
      expect(t.getRect(find.byKey(const ValueKey('search-header'))), before);
      await submit(t, 'silk');
      // Submitting unfocuses, as before, and the header does not move.
      expect(t.widget<TextField>(field()).focusNode!.hasFocus, isFalse);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      expect(
        t.getRect(find.byKey(const ValueKey('search-header'))).top,
        before.top,
      );
      expect(t.takeException(), isNull);
    });

    testWidgets('Back pops the route', (t) async {
      await sized(t, const Size(360, 640), 1);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: TextButton(
                onPressed: () => context.push('/search'),
                child: const Text('open search'),
              ),
            ),
          ),
          GoRoute(path: '/search', builder: (_, _) => const SearchScreen()),
        ],
      );
      addTearDown(router.dispose);
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            searchUsesLiveBackendProvider.overrideWithValue(true),
            searchRepositoryProvider.overrideWithValue(FakeLiveSearch()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await t.tap(find.text('open search'));
      await t.pumpAndSettle();
      expect(find.byType(SearchScreen), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('search-back')));
      await t.pumpAndSettle();
      expect(find.byType(SearchScreen), findsNothing);
    });
  });

  Finder tab(String name) => find.byKey(ValueKey('search-tab-$name'));

  Color tabColor(WidgetTester t, String name) =>
      (t
                  .widget<AnimatedContainer>(
                    find.descendant(
                      of: tab(name),
                      matching: find.byType(AnimatedContainer),
                    ),
                  )
                  .decoration!
              as BoxDecoration)
          .color!;

  testWidgets('Products tab is selected by default and keeps the grid', (
    t,
  ) async {
    await open(t, FakeLiveSearch(products: [product('p1'), product('p2')]));
    await submit(t, 'silk');
    expect(find.byKey(const ValueKey('search-results-tabs')), findsOneWidget);
    expect(tabColor(t, 'products'), AppColors.primary);
    expect(tabColor(t, 'stores'), AppColors.surface);
    expect(find.byType(ProductCard), findsNWidgets(2));
    expect(find.text('2 products'), findsOneWidget);
    expect(find.text('Filters'), findsOneWidget);
    // Stores are not mixed into the Products tab any more.
    expect(find.byKey(const ValueKey('store-card-store-long')), findsNothing);
  });

  StoreModel store(String id, String name) => StoreModel(
    id: id,
    name: name,
    imageUrl: '',
    category: 'Boutique Silk & Handloom',
    address: 'Panagal Park, T. Nagar, Chennai',
    openStatus: const StoreOpenStatus(
      status: StoreOpenState.closed,
      source: HomeDataSource.demo,
    ),
  );

  testWidgets(
    'Stores tab: one full-width StoreCard per row, full name, Closed badge',
    (t) async {
      t.view.physicalSize = const Size(320, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final repo = FakeLiveSearch(products: [product('p1')]);
      final opened = await open(t, repo);
      await submit(t, 'silk');
      await t.tap(tab('stores'));
      await t.pumpAndSettle();
      expect(tabColor(t, 'stores'), AppColors.primary);
      expect(tabColor(t, 'products'), AppColors.surface);
      expect(find.byType(ProductCard), findsNothing);
      expect(find.text('1 store'), findsOneWidget);
      // Count and Filters above the list.
      final header = find.byKey(const ValueKey('search-stores-header'));
      expect(
        find.descendant(of: header, matching: find.text('Filters')),
        findsOneWidget,
      );

      // The approved rectangular StoreCard spans the content width.
      final card = find.byKey(const ValueKey('store-card-store-long'));
      expect(find.byType(StoreCard), findsOneWidget);
      expect(t.getSize(card).width, 320 - 32);
      expect(
        t.getRect(card).top,
        greaterThanOrEqualTo(t.getRect(header).bottom),
      );

      final name = find.byKey(const ValueKey('store-name-store-long'));
      expect(t.widget<Text>(name).maxLines, isNull);
      expect(t.renderObject<RenderParagraph>(name).didExceedMaxLines, isFalse);
      expect(find.text('BOUTIQUE SILK & HANDLOOM'), findsOneWidget);
      expect(find.text('Panagal Park, T. Nagar, Chennai'), findsOneWidget);
      // No distance or rating invented when the data has none.
      expect(
        find.byKey(const ValueKey('store-distance-store-long')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('store-rating-store-long')),
        findsNothing,
      );
      expect(find.text('No reviews yet'), findsOneWidget);
      // Closed badge from the StoreCard, not an error colour.
      expect(
        find.byKey(const ValueKey('store-status-store-long')),
        findsOneWidget,
      );
      final closed = t.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('store-status-store-long')),
          matching: find.text('Closed'),
        ),
      );
      expect(closed.style!.color, AppColors.statusClosed);

      await t.tap(card);
      expect(opened, ['store-long']);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('several stores stack one per row and scroll vertically', (
    t,
  ) async {
    t.view.physicalSize = const Size(360, 700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final stores = [
      for (var i = 0; i < 5; i++) store('s$i', 'Boutique number $i'),
    ];
    await open(t, FakeLiveSearch(stores: stores));
    await submit(t, 'boutique');
    await t.tap(tab('stores'));
    await t.pumpAndSettle();
    expect(find.text('5 stores'), findsOneWidget);
    final first = t.getRect(find.byKey(const ValueKey('store-card-s0')));
    final second = t.getRect(find.byKey(const ValueKey('store-card-s1')));
    // One per row: same left edge and width, stacked with a 14 dp gap.
    expect(second.left, first.left);
    expect(second.width, first.width);
    expect(second.top - first.bottom, 14);
    // The last card is reachable by scrolling down.
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('store-card-s4')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('search-stores-list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.byKey(const ValueKey('store-card-s4')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  group('Store filters', () {
    test('store sorts are Recommended and Nearest only', () {
      expect(StoreSort.values, [StoreSort.recommended, StoreSort.nearest]);
      expect(StoreSort.fromApi('highest_rated'), StoreSort.recommended);
      expect(const StoreFilters().activeCount, 0);
    });
    StoreModel rich(
      String id, {
      String category = 'Boutique Silk & Handloom',
      double? km,
      double? rating,
      StoreOpenState open = StoreOpenState.closed,
    }) => StoreModel(
      id: id,
      name: 'Store $id',
      imageUrl: '',
      category: category,
      address: 'Chennai',
      distanceKm: km,
      openStatus: StoreOpenStatus(status: open, source: HomeDataSource.demo),
      ratingSummary: rating == null
          ? null
          : RatingSummary(
              averageRating: rating,
              ratingCount: 10,
              source: HomeDataSource.verified,
            ),
    );

    final mixed = [
      rich('a', km: 0.5, rating: 4.2, open: StoreOpenState.open),
      rich('b', category: 'Contemporary Ethnic', km: 2, rating: 4.7),
      rich('c', km: 6, open: StoreOpenState.unknown),
      rich('d', category: 'Contemporary Ethnic'),
    ];

    List<String> shown(WidgetTester t) => [
      for (final e in find.byType(StoreCard).evaluate())
        (e.widget as StoreCard).store.id,
    ];

    Finder storeFilters() => find.descendant(
      of: find.byKey(const ValueKey('search-stores-header')),
      matching: find.text('Filters'),
    );

    Future<void> openSheet(WidgetTester t, List<StoreModel> stores) async {
      t.view.physicalSize = const Size(400, 4000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await open(t, FakeLiveSearch(products: [product('p1')], stores: stores));
      await submit(t, 'store');
      await t.tap(tab('stores'));
      await t.pumpAndSettle();
      await t.tap(storeFilters());
      await t.pumpAndSettle();
    }

    String applyLabel(WidgetTester t) =>
        t.widget<Text>(find.byKey(const ValueKey('store-filter-apply'))).data!;

    Future<void> pick(WidgetTester t, String row, String option) async {
      await t.tap(find.text(row));
      await t.pumpAndSettle();
      await t.tap(find.text(option).last);
      await t.pumpAndSettle();
    }

    Future<void> showResults(WidgetTester t) async {
      await t.tap(find.byKey(const ValueKey('store-filter-apply')));
      await t.pumpAndSettle();
    }

    testWidgets('five rows in order with a live result count', (t) async {
      await openSheet(t, mixed);
      expect(
        find.descendant(
          of: find.byType(FilterSheetHeader),
          matching: find.text('Filters'),
        ),
        findsOneWidget,
      );
      expect(find.text('Highest Rated'), findsNothing);
      final rows = [
        'Sort',
        'Category',
        'Distance',
        'Rating',
        'Open Stores Only',
      ];
      final tops = [for (final r in rows) t.getRect(find.text(r)).top];
      expect(tops, [...tops]..sort());
      expect(find.text('Recommended'), findsOneWidget);
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Any distance'), findsOneWidget);
      expect(find.text('Any rating'), findsOneWidget);
      expect(applyLabel(t), 'Show Results (4)');
      // Product-only rows stay in the product sheet.
      expect(find.text('Brand'), findsNothing);
      expect(find.text('Price'), findsNothing);
    });

    testWidgets('category lists only the real categories and filters', (
      t,
    ) async {
      await openSheet(t, mixed);
      await t.tap(find.text('Category'));
      await t.pumpAndSettle();
      expect(find.text('Boutique Silk & Handloom'), findsOneWidget);
      await t.tap(find.text('Contemporary Ethnic'));
      await t.pumpAndSettle();
      expect(applyLabel(t), 'Show Results (2)');
      await showResults(t);
      expect(shown(t), ['b', 'd']);
      expect(find.text('2 stores'), findsOneWidget);
      expect(find.text('Category: Contemporary Ethnic'), findsOneWidget);
      final chip = t.widget<SearchActiveFilterChip>(
        find.byKey(const ValueKey('store-chip-category')),
      );
      chip.onRemove();
      await t.pumpAndSettle();
      expect(shown(t), ['a', 'b', 'c', 'd']);
      expect(find.text('4 stores'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('search-store-active-filters')),
        findsNothing,
      );
    });

    testWidgets('distance never lets a store without a distance through', (
      t,
    ) async {
      await openSheet(t, mixed);
      await pick(t, 'Distance', 'Within 3 km');
      expect(applyLabel(t), 'Show Results (2)');
      await showResults(t);
      expect(shown(t), ['a', 'b']);
    });

    testWidgets('rating 4.5 and above uses real reviews', (t) async {
      await openSheet(t, mixed);
      await pick(t, 'Rating', '4.5 and above');
      expect(applyLabel(t), 'Show Results (1)');
      await showResults(t);
      expect(shown(t), ['b']);
    });

    testWidgets('applied distance rating open and sort chips can be removed', (
      t,
    ) async {
      await openSheet(t, mixed);
      await pick(t, 'Sort', 'Nearest');
      await pick(t, 'Distance', 'Within 3 km');
      await pick(t, 'Rating', '4.0 and above');
      await t.tap(find.text('Open Stores Only'));
      await t.pumpAndSettle();
      await showResults(t);
      expect(find.text('Nearest'), findsOneWidget);
      expect(find.text('Distance: 3 km'), findsOneWidget);
      expect(find.text('Rating: 4.0+'), findsOneWidget);
      expect(find.byKey(const ValueKey('store-chip-open')), findsOneWidget);
      expect(find.text('1 store'), findsOneWidget);
      t
          .widget<SearchActiveFilterChip>(
            find.byKey(const ValueKey('store-chip-open')),
          )
          .onRemove();
      await t.pumpAndSettle();
      expect(find.text('2 stores'), findsOneWidget);
      expect(find.byKey(const ValueKey('store-chip-open')), findsNothing);
    });

    testWidgets('Stores chips use the exact Products chip row', (t) async {
      // Products: a store-scoped search shows one product filter chip.
      t.view.physicalSize = const Size(400, 4000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            searchUsesLiveBackendProvider.overrideWithValue(true),
            searchRepositoryProvider.overrideWithValue(
              FakeLiveSearch(products: [product('p1')], stores: mixed),
            ),
          ],
          child: const MaterialApp(home: SearchScreen(initialStoreId: 'x')),
        ),
      );
      await t.pumpAndSettle();
      final productRow = find.byType(SearchActiveFilterChips);
      expect(productRow, findsOneWidget);
      final productChip = t.getRect(find.byType(SearchActiveFilterChip).first);
      final productClear = t.widget<Text>(
        find.descendant(of: productRow, matching: find.text('Clear all')),
      );
      final productGap =
          t.getRect(find.text('1 product')).top - productChip.bottom;

      // Stores: the same widget, inset, chip height, Clear all and gap. A
      // fresh screen, since a store-scoped catalog lists no other stores.
      await t.pumpWidget(const SizedBox());
      await openSheet(t, mixed);
      await pick(t, 'Distance', 'Within 10 km');
      await showResults(t);
      final storeRow = find.byKey(
        const ValueKey('search-store-active-filters'),
      );
      expect(t.widget(storeRow), isA<SearchActiveFilterChips>());
      final storeChip = t.getRect(
        find.byKey(const ValueKey('store-chip-distance')),
      );
      expect(storeChip.left, productChip.left);
      expect(storeChip.left, 16);
      expect(storeChip.height, productChip.height);
      final storeClear = t.widget<Text>(
        find.descendant(of: storeRow, matching: find.text('Clear all')),
      );
      expect(storeClear.style, productClear.style);
      expect(storeClear.style!.color, AppColors.primaryDark);
      expect(
        t.getRect(find.text('3 stores')).top - storeChip.bottom,
        closeTo(productGap, .5),
      );
      // No Material button styling around Clear all.
      expect(
        find.descendant(of: storeRow, matching: find.byType(TextButton)),
        findsNothing,
      );
    });

    testWidgets('many store chips wrap on a small phone without overflow', (
      t,
    ) async {
      await openSheet(t, mixed);
      await pick(t, 'Sort', 'Nearest');
      await pick(t, 'Category', 'Boutique Silk & Handloom');
      await pick(t, 'Distance', 'Within 10 km');
      await pick(t, 'Rating', '4.0 and above');
      await showResults(t);
      t.view.physicalSize = const Size(320, 900);
      await t.pumpAndSettle();
      final row = find.byKey(const ValueKey('search-store-active-filters'));
      final chips = find.descendant(
        of: row,
        matching: find.byType(SearchActiveFilterChip),
      );
      expect(chips, findsNWidgets(4));
      final tops = {
        for (final e in chips.evaluate())
          t.getRect(find.byWidget(e.widget)).top,
      };
      expect(tops.length, greaterThan(1), reason: 'wraps onto more lines');
      for (final e in chips.evaluate()) {
        expect(
          t.getRect(find.byWidget(e.widget)).right,
          lessThanOrEqualTo(304),
        );
      }
      expect(t.takeException(), isNull);
    });

    testWidgets('Clear all clears store filters only and leaves no gap', (
      t,
    ) async {
      await openSheet(t, mixed);
      await showResults(t);
      final headerTop = t
          .getRect(find.byKey(const ValueKey('search-stores-header')))
          .top;
      await t.tap(storeFilters());
      await t.pumpAndSettle();
      await pick(t, 'Distance', 'Within 3 km');
      await showResults(t);
      expect(find.text('2 stores'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('store-filters-clear-all')));
      await t.pumpAndSettle();
      expect(find.text('4 stores'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('search-store-active-filters')),
        findsNothing,
      );
      expect(
        t.getRect(find.byKey(const ValueKey('search-stores-header'))).top,
        headerTop,
      );
      // Products results and filters are untouched.
      await t.tap(tab('products'));
      await t.pumpAndSettle();
      expect(find.byType(ProductCard), findsOneWidget);
      expect(find.byType(SearchActiveFilterChips), findsNothing);
    });

    testWidgets('open only keeps verified open stores, never unknown', (
      t,
    ) async {
      await openSheet(t, mixed);
      await t.tap(find.text('Open Stores Only'));
      await t.pumpAndSettle();
      expect(applyLabel(t), 'Show Results (1)');
      await showResults(t);
      expect(shown(t), ['a']);
    });

    testWidgets('sort by nearest without a Highest Rated option', (t) async {
      await openSheet(t, mixed.reversed.toList());
      await pick(t, 'Sort', 'Nearest');
      await showResults(t);
      expect(shown(t), ['a', 'b', 'c', 'd']);
      await t.tap(storeFilters());
      await t.pumpAndSettle();
      await t.tap(find.text('Sort'));
      await t.pumpAndSettle();
      expect(find.text('Highest Rated'), findsNothing);
      expect(find.text('Recommended'), findsWidgets);
      expect(find.text('Nearest'), findsWidgets);
    });

    testWidgets('selections persist on reopen; Clear All resets', (t) async {
      await openSheet(t, mixed);
      await pick(t, 'Distance', 'Within 10 km');
      await showResults(t);
      expect(shown(t), hasLength(3));
      expect(find.text('Distance: 10 km'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('store-filters-clear-all')));
      await t.pumpAndSettle();
      expect(shown(t), hasLength(4));
      expect(
        find.byKey(const ValueKey('search-store-active-filters')),
        findsNothing,
      );
      await t.tap(storeFilters());
      await t.pumpAndSettle();
      expect(find.text('Any distance'), findsOneWidget);
      expect(applyLabel(t), 'Show Results (4)');
      await t.tap(find.text('Clear All'));
      await t.pumpAndSettle();
      expect(find.text('Any distance'), findsOneWidget);
      expect(applyLabel(t), 'Show Results (4)');
      await showResults(t);
      expect(shown(t), hasLength(4));
      // The Products tab and its filters are untouched.
      await t.tap(tab('products'));
      await t.pumpAndSettle();
      expect(find.byType(ProductCard), findsOneWidget);
    });

    testWidgets('Store clear all preserves applied Product filters', (t) async {
      await open(t, FakeLiveSearch(products: [product('p1')], stores: mixed));
      await submit(t, 'store');
      final container = ProviderScope.containerOf(
        t.element(find.byType(SearchScreen)),
      );
      await container
          .read(searchControllerProvider.notifier)
          .applyFilters(
            const SearchSpec(query: 'store', brands: ['Nalli Silks']),
          );
      await t.pumpAndSettle();
      expect(find.text('Nalli Silks'), findsOneWidget);
      await t.tap(tab('stores'));
      await t.pumpAndSettle();
      await t.tap(storeFilters());
      await t.pumpAndSettle();
      await pick(t, 'Category', 'Contemporary Ethnic');
      await showResults(t);
      expect(find.text('2 stores'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('store-filters-clear-all')));
      await t.pumpAndSettle();
      expect(find.text('4 stores'), findsOneWidget);
      await t.tap(tab('products'));
      await t.pumpAndSettle();
      expect(find.text('Nalli Silks'), findsOneWidget);
    });

    testWidgets('unsupported options are disabled with a reason', (t) async {
      await openSheet(t, [rich('x', open: StoreOpenState.unknown)]);
      await t.tap(find.text('Distance'));
      await t.pumpAndSettle();
      expect(
        t
            .widget<FilterRadioOption>(
              find.widgetWithText(FilterRadioOption, 'Within 1 km'),
            )
            .onTap,
        isNull,
      );
      expect(find.textContaining('Set a shopping location'), findsOneWidget);
      await t.tap(find.text('Rating'));
      await t.pumpAndSettle();
      expect(find.textContaining('no published reviews'), findsOneWidget);
      expect(
        t
            .widget<FilterSwitchRow>(
              find.byWidgetPredicate(
                (w) => w is FilterSwitchRow && w.label == 'Open Stores Only',
              ),
            )
            .onChanged,
        isNull,
      );
      expect(
        find.text('Opening hours unavailable for these stores'),
        findsOneWidget,
      );
      expect(applyLabel(t), 'Show Results (1)');
    });

    testWidgets('all stores filtered out: explains and clears', (t) async {
      await openSheet(t, [rich('a', km: 8)]);
      await pick(t, 'Distance', 'Within 1 km');
      expect(applyLabel(t), 'Show Results (0)');
      await showResults(t);
      expect(
        find.byKey(const ValueKey('search-stores-filtered-empty')),
        findsOneWidget,
      );
      await t.tap(find.byKey(const ValueKey('search-stores-clear-filters')));
      await t.pumpAndSettle();
      expect(shown(t), ['a']);
    });

    testWidgets('no overflow on a small phone at 1.5x text', (t) async {
      await openSheet(t, mixed);
      t.view.physicalSize = const Size(320, 568);
      t.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpAndSettle();
      await t.tap(find.text('Category'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byKey(const ValueKey('store-filter-apply')), findsOneWidget);
    });
  });

  testWidgets('Products stay a two-column grid', (t) async {
    t.view.physicalSize = const Size(360, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await open(t, FakeLiveSearch(products: [product('p1'), product('p2')]));
    await submit(t, 'silk');
    final cards = find.byType(ProductCard);
    expect(t.getRect(cards.at(0)).top, t.getRect(cards.at(1)).top);
    expect(
      t.getRect(cards.at(1)).left,
      greaterThan(t.getRect(cards.at(0)).right),
    );
  });

  testWidgets('switching tabs keeps the query, results and filters', (t) async {
    await open(t, FakeLiveSearch(products: [product('p1')]));
    await submit(t, 'silk');
    await t.tap(tab('stores'));
    await t.pumpAndSettle();
    await t.tap(tab('products'));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(field()).controller!.text, 'silk');
    expect(find.byType(ProductCard), findsOneWidget);
    // Editing the query shows suggestions; the chosen tab is kept for the
    // next results.
    await t.tap(tab('stores'));
    await t.pumpAndSettle();
    await submit(t, 'saree');
    expect(tabColor(t, 'stores'), AppColors.primary);
    expect(find.byKey(const ValueKey('search-stores-list')), findsOneWidget);
  });

  testWidgets('empty Stores tab explains itself; products stay available', (
    t,
  ) async {
    await open(t, FakeLiveSearch(products: [product('p1')], stores: const []));
    await submit(t, 'kurta');
    await t.tap(tab('stores'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('search-stores-empty')), findsOneWidget);
    expect(find.text('No stores match your search'), findsOneWidget);
    await t.tap(tab('products'));
    await t.pumpAndSettle();
    expect(find.byType(ProductCard), findsOneWidget);
  });

  testWidgets('stores-only results: empty Products tab, filled Stores tab', (
    t,
  ) async {
    await open(t, FakeLiveSearch());
    await submit(t, 'nalli');
    expect(find.text('No products match your search'), findsOneWidget);
    await t.tap(tab('stores'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('store-card-store-long')), findsOneWidget);
  });

  for (final (width, scale) in [(320.0, 1.0), (320.0, 1.5), (412.0, 1.3)]) {
    testWidgets('tabs fit at ${width}dp and ${scale}x text', (t) async {
      t.view.physicalSize = Size(width, 640);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await open(t, FakeLiveSearch(products: [product('p1')]));
      await submit(t, 'silk');
      await t.tap(tab('stores'));
      await t.pumpAndSettle();
      final products = t.getRect(tab('products'));
      final stores = t.getRect(tab('stores'));
      expect(products.height, greaterThanOrEqualTo(40));
      expect(stores.right, lessThanOrEqualTo(width - 16));
      expect(stores.left - products.right, 10);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('tabs hide upward and return downward in both result lists', (
    t,
  ) async {
    await open(
      t,
      FakeLiveSearch(
        products: [for (var i = 0; i < 12; i++) product('p$i')],
        stores: [for (var i = 0; i < 12; i++) store('s$i', 'Silk store $i')],
      ),
    );
    await submit(t, 'silk');
    final toolbar = find.byKey(const ValueKey('search-header'));
    final toolbarTop = t.getTopLeft(toolbar);
    final tabsViewport = find.byKey(const ValueKey('search-tabs-viewport'));
    final fullHeight = t.getSize(tabsViewport).height;
    final gesture = await t.startGesture(
      t.getCenter(find.byType(CustomScrollView).first),
    );
    await gesture.moveBy(const Offset(0, -20));
    await t.pump();
    final partialHeight = t.getSize(tabsViewport).height;
    expect(partialHeight, greaterThan(0));
    expect(partialHeight, lessThan(fullHeight));
    await gesture.moveBy(const Offset(0, -20));
    await t.pump();
    expect(t.getSize(tabsViewport).height, lessThan(partialHeight));
    await gesture.moveBy(const Offset(0, 10));
    await t.pump();
    expect(t.getSize(tabsViewport).height, greaterThan(0));
    await gesture.up();
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, -450));
    await t.pumpAndSettle();
    expect(
      t.getSize(find.byKey(const ValueKey('search-tabs-viewport'))).height,
      0,
    );
    expect(t.getTopLeft(toolbar), toolbarTop);
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, -150));
    await t.pumpAndSettle();
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, 80));
    await t.pumpAndSettle();
    expect(
      t.getSize(find.byKey(const ValueKey('search-tabs-viewport'))).height,
      greaterThan(0),
    );
    expect(t.takeException(), isNull);
    final productsOffset = t
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(CustomScrollView).first,
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position
        .pixels;
    await t.tap(tab('stores'));
    await t.pumpAndSettle();
    final storesList = find.byKey(const ValueKey('search-stores-list'));
    await t.drag(storesList, const Offset(0, -500));
    await t.pumpAndSettle();
    expect(
      t.getSize(find.byKey(const ValueKey('search-tabs-viewport'))).height,
      0,
    );
    await t.drag(storesList, const Offset(0, 80));
    await t.pumpAndSettle();
    expect(
      t.getSize(find.byKey(const ValueKey('search-tabs-viewport'))).height,
      greaterThan(0),
    );
    expect(field(), findsOneWidget);
    await t.tap(tab('products'));
    await t.pumpAndSettle();
    expect(
      t
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(CustomScrollView).first,
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position
          .pixels,
      closeTo(productsOffset, 1),
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('result count is singular for one product and plural otherwise', (
    t,
  ) async {
    await open(t, FakeLiveSearch(products: [product('p1')], stores: const []));
    await submit(t, 'silk');
    expect(find.text('1 product'), findsOneWidget);
    expect(find.text('1 products'), findsNothing);
    await open(
      t,
      FakeLiveSearch(
        products: [product('p1'), product('p2')],
        stores: const [],
      ),
    );
    await t.pumpAndSettle();
  });

  testWidgets('plural count for several products and for none', (t) async {
    await open(
      t,
      FakeLiveSearch(
        products: [product('p1'), product('p2'), product('p3')],
        stores: const [],
      ),
    );
    await submit(t, 'silk');
    expect(find.text('3 products'), findsOneWidget);
  });

  testWidgets('zero results read "0 products"', (t) async {
    await open(t, FakeLiveSearch(stores: const []));
    await submit(t, 'zzz');
    expect(find.text('0 products'), findsOneWidget);
  });

  FilterSwitchRow switchRow(WidgetTester t, String label) => t.widget(
    find.byWidgetPredicate((w) => w is FilterSwitchRow && w.label == label),
  );

  Future<void> openFilters(WidgetTester t) async {
    await t.tap(find.text('Filters'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Open Stores Only'),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('filter-body')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.pumpAndSettle();
  }

  testWidgets('unsupported filters stay disabled; Size is hidden', (t) async {
    await open(t, FakeLiveSearch(products: [product('p1')]));
    await submit(t, 'silk');
    await openFilters(t);
    expect(find.text('Size'), findsNothing);
    expect(switchRow(t, 'In Stock Only').onChanged, isNull);
    expect(find.text('Stock availability unavailable'), findsOneWidget);
    expect(switchRow(t, 'Open Stores Only').onChanged, isNull);
    final barrier = t.widget<ModalBarrier>(find.byType(ModalBarrier).last);
    expect(barrier.color, AppColors.scrim);
  });

  testWidgets('backend capabilities enable stock, open-now and rating', (
    t,
  ) async {
    await open(
      t,
      FakeLiveSearch(
        products: [product('p1')],
        capabilities: const SearchFacetsModel(
          verifiedInventory: true,
          verifiedStoreHours: true,
          verifiedRatings: true,
        ),
      ),
    );
    await submit(t, 'silk');
    await openFilters(t);
    expect(switchRow(t, 'In Stock Only').onChanged, isNotNull);
    expect(switchRow(t, 'Open Stores Only').onChanged, isNotNull);
    expect(find.text('Confirmed purchasable inventory'), findsOneWidget);
  });

  testWidgets('rapid typing never shows a stale suggestion list', (t) async {
    final repo = FakeLiveSearch();
    await open(t, repo);
    await t.enterText(field(), 'si');
    await t.pump(const Duration(milliseconds: 300));
    await t.enterText(field(), 'silk');
    await t.pump(const Duration(milliseconds: 300));
    expect(repo.suggestionQueries, ['si', 'silk']);
    // The newer request answers first, then the stale one arrives late.
    repo.pending['silk']!.complete([
      const SearchSuggestionItem(
        kind: SuggestionKind.phrase,
        label: 'Silk saree (new)',
        action: SuggestionAction(type: SuggestionActionType.search),
      ),
    ]);
    await t.pump();
    repo.pending['si']!.complete([
      const SearchSuggestionItem(
        kind: SuggestionKind.phrase,
        label: 'Sizes (stale)',
        action: SuggestionAction(type: SuggestionActionType.search),
      ),
    ]);
    await t.pumpAndSettle();
    expect(find.text('Silk saree (new)'), findsOneWidget);
    expect(find.text('Sizes (stale)'), findsNothing);
  });
}
