import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/errors/app_error.dart';
import 'package:wearnow_customer/features/nearby_products/presentation/nearby_products_providers.dart';
import 'package:wearnow_customer/features/nearby_stores/data/search_nearby_stores_repository.dart';
import 'package:wearnow_customer/features/nearby_stores/data/unavailable_nearby_stores_repository.dart';
import 'package:wearnow_customer/features/nearby_stores/presentation/nearby_stores_controller.dart';
import 'package:wearnow_customer/features/search/data/repositories/supabase_search_repository.dart';
import 'package:wearnow_customer/features/search/data/repositories/unavailable_search_repository.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_providers.dart';
import 'package:wearnow_customer/features/stores/data/repositories/search_store_repository.dart';
import 'package:wearnow_customer/features/stores/data/repositories/unavailable_store_repository.dart';
import 'package:wearnow_customer/features/stores/presentation/providers/store_providers.dart';

Map<String, Object?> _store(String id) => {
  'id': id,
  'name': 'Store $id',
  'imageUrl': '',
  'category': 'Fashion',
  'address': 'Chennai',
};

/// Fake `search_stores` backend: [ids] in order, paged by offset/limit.
class _Backend {
  _Backend(this.ids, {this.failure});
  final List<String> ids;
  final Object? failure;
  final calls = <Map<String, Object?>>[];

  Future<Object?> rpc(String function, Map<String, Object?> params) async {
    calls.add(params);
    if (failure != null) throw failure!;
    expect(function, 'search_stores');
    final offset = params['p_offset']! as int;
    final limit = params['p_limit']! as int;
    final page = ids.skip(offset).take(limit).toList();
    final hasMore = offset + limit < ids.length;
    return {
      'stores': [for (final id in page) _store(id)],
      'total': ids.length,
      'hasMore': hasMore,
      'nextOffset': hasMore ? offset + limit : null,
      'effectiveSort': params['p_sort'],
    };
  }
}

SupabaseSearchRepository _search(_Backend b) => SupabaseSearchRepository(b.rpc);

void main() {
  final many = [for (var i = 0; i < 120; i++) 's$i'];

  group('SearchStoreRepository (store by ID)', () {
    test(
      'finds a store absent from the Home carousel on a later page',
      () async {
        final backend = _Backend(many);
        final store = await SearchStoreRepository(_search(backend))
            .getById('s110');
        expect(store?.id, 's110');
        expect(backend.calls.length, 3);
      },
    );

    test('missing or deleted id returns null after bounded paging', () async {
      final backend = _Backend(many);
      final repo = SearchStoreRepository(_search(backend));
      expect(await repo.getById('deleted-store'), isNull);
      expect(backend.calls.length, 3);
      expect(await repo.getById('   '), isNull);
    });

    test('empty catalog returns null', () async {
      expect(
        await SearchStoreRepository(_search(_Backend(const []))).getById('x'),
        isNull,
      );
    });

    test('forwards verified coordinates for distance', () async {
      final backend = _Backend(['a']);
      await SearchStoreRepository(
        _search(backend),
        coordinates: () => (lat: 13.08, lng: 80.27),
      ).getById('a');
      expect(backend.calls.single['p_lat'], 13.08);
      expect(backend.calls.single['p_lng'], 80.27);
    });

    test('network failure surfaces as a typed AppError', () async {
      final repo = SearchStoreRepository(
        _search(_Backend(const [], failure: const SocketException('down'))),
      );
      await expectLater(
        repo.getById('a'),
        throwsA(
          isA<AppError>().having((e) => e.kind, 'kind', AppErrorKind.offline),
        ),
      );
    });
  });

  group('SearchNearbyStoresRepository', () {
    test('located: nearest order with coordinates', () async {
      final backend = _Backend(['a', 'b']);
      final stores = await SearchNearbyStoresRepository(_search(backend))
          .getNearbyStores(lat: 13.0, lng: 80.2);
      expect(stores.map((s) => s.id), ['a', 'b']);
      expect(backend.calls.single['p_sort'], 'nearest');
      expect(backend.calls.single['p_lat'], 13.0);
    });

    test('no location: recommended order, no coordinates sent', () async {
      final backend = _Backend(['a']);
      await SearchNearbyStoresRepository(_search(backend)).getNearbyStores();
      expect(backend.calls.single['p_sort'], 'recommended');
      expect(backend.calls.single['p_lat'], isNull);
    });

    test('empty result is an empty list, not an error', () async {
      expect(
        await SearchNearbyStoresRepository(_search(_Backend(const [])))
            .getNearbyStores(),
        isEmpty,
      );
    });
  });

  group('release without a backend: controlled unavailable, no preview', () {
    final unavailable = isA<AppError>().having(
      (e) => e.kind,
      'kind',
      AppErrorKind.serviceUnavailable,
    );

    test('unavailable repositories throw serviceUnavailable', () async {
      await expectLater(
        const UnavailableStoreRepository().getById('a'),
        throwsA(unavailable),
      );
      await expectLater(
        const UnavailableNearbyStoresRepository().getNearbyStores(),
        throwsA(unavailable),
      );
      await expectLater(
        const UnavailableSearchRepository().searchProducts(),
        throwsA(unavailable),
      );
    });
  });

  group('provider wiring', () {
    test('live backend selects catalog-backed repositories', () {
      final fake = _search(_Backend(const []));
      final c = ProviderContainer(
        overrides: [
          searchUsesLiveBackendProvider.overrideWithValue(true),
          searchRepositoryProvider.overrideWithValue(fake),
        ],
      );
      addTearDown(c.dispose);
      expect(c.read(storeRepositoryProvider), isA<SearchStoreRepository>());
      expect(
        c.read(nearbyStoresRepositoryProvider),
        isA<SearchNearbyStoresRepository>(),
      );
      expect(c.read(nearbyProductsRepositoryProvider), same(fake));
    });
  });
}
