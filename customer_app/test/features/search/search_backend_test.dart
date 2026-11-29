import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wearnow_customer/core/commerce/commerce_models.dart';
import 'package:wearnow_customer/core/errors/app_error.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/features/home/data/models/home_metadata.dart';
import 'package:wearnow_customer/features/search/data/repositories/local_recent_searches_repository.dart';
import 'package:wearnow_customer/features/search/data/repositories/supabase_search_repository.dart';
import 'package:wearnow_customer/features/search/domain/models/search_cancellation.dart';
import 'package:wearnow_customer/features/search/domain/models/search_suggestion_model.dart';
import 'package:wearnow_customer/features/search/domain/models/store_filters.dart';

Map<String, Object?> product(String id, {bool inStock = true}) => {
  'id': id,
  'name': 'Product $id',
  'imageUrl': '',
  'brand': 'Nalli Silks',
  'price': 1850,
  'originalPrice': 2400,
  'currency': 'INR',
  'money': {
    'currency': 'INR',
    'unitMinor': 185000,
    'originalUnitMinor': 240000,
  },
  'availabilitySummary': inStock
      ? {'status': 'AVAILABLE', 'canAdd': true}
      : {'status': 'OUT_OF_STOCK', 'canAdd': false},
  'category': 'Womenswear',
  'subCategory': 'Dupattas',
  'categoryId': 'cat-womenswear',
  'fashionGroups': ['womenswear'],
  'styleTags': [],
  'isDemoData': true,
  'distanceKm': null,
  'store': {'id': 'store-tnagar-01', 'name': 'Nalli Silks & Contemporary'},
  'ratingSummary': null,
};

const store = {
  'id': 'store-tnagar-01',
  'name': 'Nalli Silks & Contemporary',
  'imageUrl': '',
  'logoUrl': null,
  'category': 'Boutique Silk & Handloom',
  'fashionGroups': ['womenswear'],
  'address': 'Panagal Park, T. Nagar, Chennai',
  'isDemoData': true,
  'isVerified': false,
  'distanceKm': 0.4,
  'openStatus': {'status': 'CLOSED', 'source': 'DEMO'},
  'ratingSummary': null,
};

void main() {
  group('SupabaseSearchRepository', () {
    late List<(String, Map<String, Object?>)> calls;
    late Object? Function(String) respond;

    SupabaseSearchRepository repo({Duration? timeout}) =>
        SupabaseSearchRepository((function, params) async {
          calls.add((function, params));
          final value = respond(function);
          if (value is Future) return await value;
          if (value is Exception) throw value;
          return value;
        }, timeout: timeout ?? const Duration(seconds: 10));

    setUp(() {
      calls = [];
      respond = (_) => {
        'products': [product('p1'), product('p2', inStock: false)],
        'hasMore': true,
        'nextOffset': 20,
        'effectiveSort': 'price_asc',
        'stores': [store],
        'facets': {
          'brands': [
            {'value': 'Nalli Silks', 'label': 'Nalli Silks'},
          ],
          'priceRange': {
            'currency': 'INR',
            'minUnitMinor': 99000,
            'maxUnitMinor': 620000,
          },
          'capabilities': {
            'verifiedRatings': false,
            'verifiedStoreHours': true,
            'verifiedInventory': true,
          },
        },
      };
    });

    test('maps every supported filter to exact RPC parameters', () async {
      await repo().searchProducts(
        search: '  Silk   SAREE ',
        cursor: '20',
        sort: 'price_asc',
        lat: 13.0418,
        lng: 80.2341,
        categoryIds: ['cat-womenswear'],
        fashionGroup: 'luxury',
        brands: ['Nalli Silks'],
        minPrice: '1000',
        maxPrice: '2500.50',
        inStockOnly: true,
        openStoresOnly: true,
        minRating: 4,
        sizes: ['M'],
        colors: ['Red'],
        radiusKm: 2,
        includeFacets: true,
      );
      final (function, params) = calls.single;
      expect(function, 'search_catalog');
      expect(params['p_query'], 'Silk SAREE');
      expect(params['p_offset'], 20);
      expect(params['p_sort'], 'price_asc');
      expect(params['p_lat'], 13.0418);
      expect(params['p_lng'], 80.2341);
      expect(params['p_category_ids'], ['cat-womenswear']);
      expect(params['p_fashion_groups'], ['luxury']);
      expect(params['p_brands'], ['Nalli Silks']);
      expect(params['p_min_price_paise'], 100000);
      expect(params['p_max_price_paise'], 250050);
      expect(params['p_in_stock_only'], isTrue);
      expect(params['p_open_now_only'], isTrue);
      expect(params['p_min_rating'], 4);
      expect(params['p_include_facets'], isTrue);
      // Not the first page: stores are not requested again.
      expect(params['p_include_stores'], isFalse);
      // No catalog data for sizes, colours or radius: never sent.
      expect(
        params.keys.where((k) => k.contains('size') || k.contains('color')),
        isEmpty,
      );
    });

    test('parses products, stock, stores, paging and capabilities', () async {
      final page = await repo().searchProducts(search: 'silk');
      // The Stores tab pages stores through search_stores instead.
      expect(calls.single.$2['p_include_stores'], isFalse);
      expect(calls.single.$2['p_sort'], 'relevance');
      expect(page.products.map((p) => p.id), ['p1', 'p2']);
      expect(
        page.products.first.money,
        isA<Money>().having((m) => m.unitMinor, 'paise', 185000),
      );
      expect(
        page.products.last.availability,
        ProductCardAvailability.outOfStock,
      );
      expect(page.stores.single.name, 'Nalli Silks & Contemporary');
      expect(page.stores.single.openStatus?.status, StoreOpenState.closed);
      expect(page.hasMore, isTrue);
      expect(page.nextCursor, '20');
      expect(page.effectiveSort, 'price_asc');
      expect(page.facets!.verifiedInventory, isTrue);
      expect(page.facets!.verifiedStoreHours, isTrue);
      expect(page.facets!.verifiedRatings, isFalse);
      expect(page.facets!.priceRange!.minUnitMinor, 99000);
    });

    test('store search maps the Stores-tab filters to search_stores', () async {
      respond = (_) => {
        'stores': [store],
        'total': 23,
        'hasMore': true,
        'nextOffset': 40,
        'effectiveSort': 'nearest',
        'facets': {
          'categories': ['Silk Sarees', ' ', 'Handloom'],
          'distances': true,
          'ratings': false,
          'openStatus': true,
          'total': 31,
        },
      };
      final page = await repo().searchStores(
        search: '  silk   house ',
        lat: 13.04,
        lng: 80.23,
        filters: const StoreFilters(
          sort: StoreSort.nearest,
          category: ' Silk Sarees ',
          maxDistanceKm: 3,
          minRating: 4.5,
          openOnly: true,
        ),
        offset: 20,
        limit: 20,
        includeFacets: true,
      );
      final (function, params) = calls.single;
      expect(function, 'search_stores');
      expect(params, {
        'p_query': 'silk house',
        'p_lat': 13.04,
        'p_lng': 80.23,
        'p_category': 'Silk Sarees',
        'p_max_distance_km': 3.0,
        'p_min_rating': 4.5,
        'p_open_now_only': true,
        'p_sort': 'nearest',
        'p_offset': 20,
        'p_limit': 20,
        'p_include_facets': true,
      });
      expect(page.stores.single.name, 'Nalli Silks & Contemporary');
      expect(page.total, 23);
      expect(page.nextOffset, 40);
      expect(page.hasMore, isTrue);
      expect(page.effectiveSort, StoreSort.nearest);
      expect(page.matchedTotal, 31);
      expect(page.capabilities!.categories, ['Silk Sarees', 'Handloom']);
      expect(page.capabilities!.distances, isTrue);
      expect(page.capabilities!.ratings, isFalse);
      expect(page.capabilities!.openStatus, isTrue);
    });

    test('store search never sends out-of-range filters', () async {
      respond = (_) => {
        'stores': const [],
        'total': 0,
        'hasMore': false,
        'nextOffset': null,
        'effectiveSort': 'highest_rated',
      };
      final page = await repo().searchStores(
        search: 'silk',
        lat: 13,
        filters: const StoreFilters(maxDistanceKm: 500, minRating: 9),
        offset: 5000,
        limit: 500,
      );
      final params = calls.single.$2;
      expect(params['p_lat'], isNull);
      expect(params['p_max_distance_km'], isNull);
      expect(params['p_min_rating'], isNull);
      expect(params['p_offset'], 1000);
      expect(params['p_limit'], 50);
      expect(params['p_sort'], 'recommended');
      expect(page.effectiveSort, StoreSort.recommended);
      expect(page.capabilities, isNull);
    });

    test('malformed store payloads and failures become typed errors', () async {
      respond = (_) => {'stores': const [], 'hasMore': false};
      await expectLater(
        repo().searchStores(search: 'silk'),
        throwsA(
          isA<AppError>().having(
            (e) => e.kind,
            'kind',
            AppErrorKind.malformedResponse,
          ),
        ),
      );
      respond = (_) => Completer<Object?>().future;
      await expectLater(
        repo(timeout: const Duration(milliseconds: 10))
            .searchStores(search: 'silk'),
        throwsA(
          isA<AppError>().having((e) => e.kind, 'kind', AppErrorKind.timeout),
        ),
      );
    });

    test('store scope, half coordinates and unknown sorts are safe', () async {
      await repo().searchProducts(
        search: 'silk',
        storeId: 'store-tnagar-01',
        lat: 13,
        sort: 'rating_desc',
      );
      final params = calls.single.$2;
      expect(params['p_include_stores'], isFalse);
      expect(params['p_lat'], isNull);
      expect(params['p_lng'], isNull);
      expect(params['p_sort'], 'relevance');
    });

    test('relevance fallback is reported as recommended', () async {
      respond = (_) => {
        'products': [],
        'hasMore': false,
        'nextOffset': null,
        'effectiveSort': 'relevance',
        'stores': [],
      };
      final page = await repo().searchProducts(sort: 'nearest');
      expect(page.effectiveSort, 'recommended');
      expect(page.products, isEmpty);
      expect(page.nextCursor, isNull);
      expect(page.facets, isNull);
    });

    test('malformed payloads become typed errors', () async {
      for (final payload in <Object?>[
        null,
        'oops',
        {'products': 'x', 'hasMore': false},
        {'products': [], 'hasMore': 'yes'},
      ]) {
        respond = (_) => payload;
        await expectLater(
          repo().searchProducts(search: 'silk'),
          throwsA(
            isA<AppError>().having(
              (e) => e.kind,
              'kind',
              AppErrorKind.malformedResponse,
            ),
          ),
          reason: '$payload',
        );
      }
    });

    test('timeouts and PostgREST failures map without raw text', () async {
      respond = (_) => Completer<Object?>().future;
      await expectLater(
        repo(timeout: const Duration(milliseconds: 20))
            .searchProducts(search: 'silk'),
        throwsA(
          isA<AppError>().having((e) => e.kind, 'kind', AppErrorKind.timeout),
        ),
      );
      respond = (_) => const PostgrestException(
        message: 'function public.search_catalog does not exist',
        code: 'PGRST202',
      );
      await expectLater(
        repo().searchProducts(search: 'silk'),
        throwsA(
          isA<AppError>().having(
            (e) => e.kind,
            'kind',
            AppErrorKind.serviceUnavailable,
          ),
        ),
      );
      respond = (_) =>
          const PostgrestException(message: 'invalid page', code: '22023');
      await expectLater(
        repo().searchProducts(search: 'silk'),
        throwsA(
          isA<AppError>().having(
            (e) => e.kind,
            'kind',
            AppErrorKind.serverFailure,
          ),
        ),
      );
    });

    test('a cancelled request never reaches or returns from the RPC', () async {
      final token = SearchCancellation()..cancel();
      await expectLater(
        repo().searchProducts(search: 'silk', cancelToken: token),
        throwsStateError,
      );
      expect(calls, isEmpty);
    });

    test('suggestions map every list and skip blank queries', () async {
      respond = (_) => {
        'products': [
          {'id': 'p1', 'name': 'Zari Border Tissue Banarasi Dupatta'},
        ],
        'brands': ['Nalli Silks'],
        'categories': [
          {'id': 'cat-womenswear', 'name': 'Womenswear'},
        ],
        'stores': [store],
      };
      final items = await repo().getSuggestions(
        query: 'SIL',
        lat: 13.0418,
        lng: 80.2341,
        limit: 99,
      );
      final params = calls.single.$2;
      expect(calls.single.$1, 'search_suggestions');
      expect(params['p_query'], 'SIL');
      expect(params['p_limit'], 20);
      expect(items.map((i) => i.kind), [
        SuggestionKind.phrase,
        SuggestionKind.brand,
        SuggestionKind.category,
        SuggestionKind.store,
      ]);
      expect(items.last.store!.distanceKm, 0.4);
      expect(items.last.action.storeId, 'store-tnagar-01');
      expect(items[2].action.categoryId, 'cat-womenswear');
      expect(await repo().getSuggestions(query: '   '), isEmpty);
      expect(calls, hasLength(1));
    });

    test('queries are collapsed and bounded like the RPC', () {
      expect(SupabaseSearchRepository.normalizeQuery('  a   b '), 'a b');
      expect(SupabaseSearchRepository.normalizeQuery(''), isNull);
      expect(
        SupabaseSearchRepository.normalizeQuery(
          List.filled(12, 'term').join(' '),
        )!.split(' '),
        hasLength(8),
      );
      expect(
        SupabaseSearchRepository.normalizeQuery('x' * 150)!.length,
        lessThanOrEqualTo(100),
      );
    });
  });

  group('LocalRecentSearchesRepository', () {
    test(
      'persists newest-first per user and restores on a new instance',
      () async {
        SharedPreferences.setMockInitialValues({});
        final first = LocalRecentSearchesRepository();
        for (final term in ['silk', 'saree', 'SILK', 'kurta']) {
          await first.addSearch(term, 'user-1');
        }
        await first.addSearch('guest term', null);
        await pumpEventQueue();
        final second = LocalRecentSearchesRepository();
        expect(await second.getRecentSearches('user-1'), [
          'kurta',
          'SILK',
          'saree',
        ]);
        expect(await second.getRecentSearches(null), ['guest term']);
        expect(await second.getRecentSearches('user-2'), isEmpty);
      },
    );

    test('keeps ten, removes one, clears all and stays cleared', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = LocalRecentSearchesRepository();
      for (var i = 0; i < 12; i++) {
        await repo.addSearch('term $i', null);
      }
      expect(await repo.getRecentSearches(null), hasLength(10));
      expect(
        await repo.removeSearch('TERM 11', null),
        isNot(contains('term 11')),
      );
      await repo.clearAll(null);
      await pumpEventQueue();
      expect(
        await LocalRecentSearchesRepository().getRecentSearches(null),
        isEmpty,
      );
    });

    test('a clear before the saved list loads does not resurrect it', () async {
      SharedPreferences.setMockInitialValues({
        LocalRecentSearchesRepository.storageKey(null): ['old'],
      });
      final repo = LocalRecentSearchesRepository();
      await repo.clearAll(null);
      expect(await repo.getRecentSearches(null), isEmpty);
    });

    test('unavailable storage keeps the in-session list', () async {
      final repo = LocalRecentSearchesRepository(
        prefs: () => Future.error(StateError('no storage')),
      );
      expect(await repo.addSearch('silk', null), ['silk']);
      expect(await repo.getRecentSearches(null), ['silk']);
    });
  });
}
