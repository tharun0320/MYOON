import 'dart:async';

import 'package:flutter/material.dart' hide SearchController;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wearnow_customer/core/errors/app_error.dart';
import 'package:wearnow_customer/core/widgets/app_search_bar.dart';
import 'package:wearnow_customer/features/categories/data/fixtures/categories_preview_fixtures.dart';
import 'package:wearnow_customer/features/categories/data/repositories/supabase_categories_repository.dart';
import 'package:wearnow_customer/features/categories/domain/models/category_card_model.dart';
import 'package:wearnow_customer/features/categories/presentation/providers/categories_providers.dart';
import 'package:wearnow_customer/features/categories/presentation/screens/categories_screen.dart';
import 'package:wearnow_customer/features/categories/presentation/widgets/category_card.dart';
import 'package:wearnow_customer/features/home/data/fixtures/home_preview_fixtures.dart';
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

/// Categories backed by the catalog: live rows, stable ids, and the
/// structured category filter in the existing Search.

class _RecordingSearch implements SearchRepository {
  final List<({String? search, String? categoryId, List<String>? ids})> calls =
      [];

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
    calls.add((search: search, categoryId: categoryId, ids: categoryIds));
    final filtered = categoryId != null || (categoryIds?.isNotEmpty ?? false);
    return SearchPageModel(
      products: [
        for (var i = 0; i < (filtered ? 2 : 5); i++)
          SearchProductModel.fromJson({
            'id': 'p$i',
            'name': 'Product $i',
            'imageUrl': '',
            'brand': 'Brand',
            'price': 1000,
            'currency': 'INR',
            'money': {'currency': 'INR', 'unitMinor': 100000},
            'availabilitySummary': {'status': 'AVAILABLE', 'canAdd': true},
            'isDemoData': true,
            'store': {'id': 's1', 'name': 'Store'},
          }),
      ],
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
  }) async => const StoreSearchPage(stores: [], total: 0);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('SupabaseCategoriesRepository', () {
    test(
      'maps published rows in order, skips All Items and bad rows',
      () async {
        final repo = SupabaseCategoriesRepository(
          () async => [
            {
              'id': 'cat-all',
              'name': 'All Items',
              'slug': 'all',
              'fashion_group': 'all',
            },
            {
              'id': 'cat-womenswear',
              'name': 'Womenswear',
              'slug': 'womenswear',
              'fashion_group': 'womenswear',
              'display_order': 1,
              'image_url': null,
            },
            {
              'id': 'cat-footwear',
              'name': ' Footwear & Sneakers ',
              'slug': 'footwear',
              'fashion_group': 'footwear',
              'display_order': 4,
              'image_url': 'https://cdn.invalid/footwear.jpg',
            },
            {'id': '', 'name': 'Broken', 'slug': 'x'},
            {'id': 'cat-x', 'name': 3, 'slug': 'x'},
          ],
        );
        final categories = await repo.getCategories();
        expect(categories.map((c) => c.id), ['cat-womenswear', 'cat-footwear']);
        expect(categories.last.name, 'Footwear & Sneakers');
        expect(categories.last.fashionGroup, 'footwear');
        expect(categories.last.imageUrl, 'https://cdn.invalid/footwear.jpg');
        expect(categories.first.imageUrl, isNull);
        expect(categories.every((c) => c.count == 0), isTrue);
      },
    );

    test('cards follow the catalog display order', () async {
      Map<String, dynamic> row(String slug, int order) => {
        'id': 'cat-$slug',
        'name': slug,
        'slug': slug,
        'fashion_group': slug,
        'display_order': order,
      };
      final repo = SupabaseCategoriesRepository(
        () async => [
          row('accessories', 6),
          row('luxury', 5),
          row('menswear', 2),
          row('footwear', 4),
          row('womenswear', 1),
          row('streetwear', 3),
        ],
      );
      expect((await repo.getCategories()).map((c) => c.slug), [
        'womenswear',
        'menswear',
        'streetwear',
        'footwear',
        'luxury',
        'accessories',
      ]);
    });

    test('failures become typed errors', () async {
      Future<void> expectKind(Object error, AppErrorKind kind) => expectLater(
        SupabaseCategoriesRepository(() => Future.error(error)).getCategories(),
        throwsA(isA<AppError>().having((e) => e.kind, 'kind', kind)),
      );
      await expectKind(
        const PostgrestException(message: 'x', code: '503'),
        AppErrorKind.serviceUnavailable,
      );
      await expectKind(
        const FormatException('bad'),
        AppErrorKind.malformedResponse,
      );
      await expectLater(
        SupabaseCategoriesRepository(
          () => Completer<List<Map<String, dynamic>>>().future,
          timeout: const Duration(milliseconds: 10),
        ).getCategories(),
        throwsA(
          isA<AppError>().having((e) => e.kind, 'kind', AppErrorKind.timeout),
        ),
      );
    });

    test('bundled photos are the fallback when the catalog has none', () {
      for (final slug in [
        'womenswear',
        'menswear',
        'streetwear',
        'footwear',
        'luxury',
        'accessories',
      ]) {
        // A live row without image_url still shows the approved photo.
        final live = CategoryCardModel.fromCatalogRow({
          'id': 'cat-$slug',
          'name': slug,
          'slug': slug,
          'fashion_group': slug,
        })!;
        expect(live.imageAsset, isNull);
        expect(
          CategoryArtwork.of(live)!.$1,
          'assets/images/categories/cat_$slug.jpg',
        );
      }
    });
  });

  test('preview categories use the catalog ids Search filters by', () {
    final catalogIds = {
      for (final c in HomePreviewFixtures.initialHomeData.categories)
        c.id: c.fashionGroup,
    };
    for (final category in CategoriesPreviewFixtures.categories) {
      expect(
        catalogIds[category.id],
        category.fashionGroup,
        reason: category.id,
      );
      expect(category.fashionGroup, category.slug);
    }
  });

  test('live and preview category sources stay separate', () {
    final container = ProviderContainer(
      overrides: [categoriesUseLiveBackendProvider.overrideWithValue(false)],
    );
    addTearDown(container.dispose);
    expect(
      container.read(categoriesRepositoryProvider),
      isNot(isA<SupabaseCategoriesRepository>()),
    );
  });

  group('Search opened from a category', () {
    Future<ProviderContainer> open(
      WidgetTester t,
      _RecordingSearch repo, {
      String? id = 'cat-footwear',
      String? name = 'Footwear',
    }) async {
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
              initialCategoryId: id,
              initialCategoryName: name,
              onOpenProduct: (_) {},
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      return ProviderScope.containerOf(t.element(find.byType(SearchScreen)));
    }

    testWidgets('filters by the category id, never by its words', (t) async {
      final repo = _RecordingSearch();
      final container = await open(t, repo);

      expect(repo.calls, hasLength(1));
      final call = repo.calls.single;
      expect(call.search, isNull, reason: 'no free-text query');
      expect({call.categoryId, ...?call.ids}..remove(null), {'cat-footwear'});
      expect(find.text('Category: Footwear'), findsOneWidget);
      expect(find.text('2 products'), findsOneWidget);
      expect(
        container.read(searchControllerProvider).committedSpec!.query,
        isNull,
      );
      // Products tab is selected and no keyboard opens over the results.
      final field = t.widget<TextField>(
        find.descendant(
          of: find.byType(AppSearchBar),
          matching: find.byType(TextField),
        ),
      );
      expect(field.focusNode?.hasFocus ?? false, isFalse);
      expect(field.controller?.text ?? '', isEmpty);
    });

    testWidgets('the category chip can be removed', (t) async {
      final repo = _RecordingSearch();
      await open(t, repo);
      await t.tap(find.bySemanticsLabel('Remove Category: Footwear filter'));
      await t.pumpAndSettle();
      expect(find.text('Category: Footwear'), findsNothing);
      final last = repo.calls.last;
      expect(last.categoryId, isNull);
      expect(last.ids ?? const [], isEmpty);
      expect(find.text('5 products'), findsOneWidget);
    });

    testWidgets('a malformed category id is ignored', (t) async {
      final repo = _RecordingSearch();
      await open(t, repo, id: "cat-x'; drop table", name: 'X');
      expect(repo.calls, isEmpty);
      expect(SearchScreen.validCategoryId(' cat-luxury '), 'cat-luxury');
      expect(SearchScreen.validCategoryId('Cat Luxury'), isNull);
      expect(SearchScreen.validCategoryId(null), isNull);
    });

    test('Categories builds the structured Search location', () {
      final footwear = CategoriesPreviewFixtures.categories.firstWhere(
        (c) => c.slug == 'footwear',
      );
      expect(
        CategoriesScreen.searchLocation(footwear),
        '/search?categoryId=cat-footwear&categoryName=Footwear',
      );
    });
  });
}
