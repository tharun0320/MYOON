import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wearnow_customer/core/errors/app_error.dart';
import 'package:wearnow_customer/features/home/data/repositories/supabase_home_repository.dart';

void main() {
  // Shape returned by public.get_home (verified on a local database).
  const payload = {
    'banners': [
      {
        'id': 'banner-1',
        'title': 'Edit',
        'imageUrl': 'https://example.test/b.jpg',
        'position': 1,
        'isDemoData': true,
        'action': {'type': 'HOME_COLLECTION', 'fashionGroup': 'womenswear'},
      },
    ],
    'categories': [
      {
        'id': 'cat-all',
        'name': 'All Items',
        'slug': 'all',
        'fashionGroup': 'all',
        'productCount': 6,
      },
    ],
    'nearbyStores': [
      {
        'id': 'store-1',
        'name': 'Store',
        'imageUrl': '',
        'logoUrl': null,
        'category': 'Boutique',
        'fashionGroups': ['womenswear'],
        'address': 'Chennai',
        'isDemoData': false,
        'isVerified': false,
        'distanceKm': 0.8,
        'openStatus': {
          'status': 'UNKNOWN',
          'timeZone': 'Asia/Kolkata',
          'source': 'VERIFIED',
        },
        'ratingSummary': null,
      },
    ],
    'featuredProducts': [
      {
        'id': 'prod-1',
        'name': 'Kurta',
        'imageUrl': '',
        'brand': 'Brand',
        'price': 3499.00,
        'originalPrice': null,
        'currency': 'INR',
        'isWishlisted': false,
        'category': 'Womenswear',
        'subCategory': 'Festive',
        'fashionGroups': ['womenswear'],
        'styleTags': [],
        'isSeedData': false,
        'isDemoData': false,
        'store': {'id': 'store-1', 'name': 'Store'},
        'ratingSummary': null,
      },
    ],
  };

  test('maps the get_home payload into HomeData', () async {
    late Map<String, Object?> sent;
    final repo = SupabaseHomeRepository((fn, params) async {
      expect(fn, 'get_home');
      sent = params;
      return payload;
    });
    final home = await repo.getHomeData(
      lat: 13.04,
      lng: 80.23,
      fashionGroup: 'all',
    );
    expect(sent, {'p_lat': 13.04, 'p_lng': 80.23, 'p_fashion_group': null});
    expect(home.banners.single.action?.fashionGroup, 'womenswear');
    expect(home.categories.single.id, 'cat-all');
    final store = home.nearbyStores.single;
    expect(store.distanceKm, .8);
    expect(store.logoUrl, isNull);
    expect(store.ratingSummary, isNull);
    expect(home.featuredProducts.single.price, 3499);
    expect(home.featuredProducts.single.originalPrice, isNull);
  });

  test('incomplete or non-finite coordinates are never sent', () async {
    final sent = <Map<String, Object?>>[];
    final repo = SupabaseHomeRepository((fn, params) async {
      sent.add(params);
      return payload;
    });
    await repo.getHomeData(lat: 13.04, fashionGroup: 'menswear');
    await repo.getHomeData(lat: double.nan, lng: 80.2);
    expect(sent[0], {
      'p_lat': null,
      'p_lng': null,
      'p_fashion_group': 'menswear',
    });
    expect(sent[1]['p_lat'], isNull);
  });

  test(
    'timeout, backend and malformed failures become typed AppErrors',
    () async {
      Future<AppErrorKind> kindOf(HomeRpc rpc) async {
        try {
          await SupabaseHomeRepository(
            rpc,
            timeout: const Duration(milliseconds: 20),
          ).getHomeData();
          fail('expected an error');
        } on AppError catch (e) {
          return e.kind;
        }
      }

      expect(
        await kindOf((_, _) => Completer<Object?>().future),
        AppErrorKind.timeout,
      );
      expect(
        await kindOf(
          (_, _) async => throw const PostgrestException(
            message: 'function public.get_home does not exist',
            code: 'PGRST202',
          ),
        ),
        AppErrorKind.serviceUnavailable,
      );
      expect(
        await kindOf(
          (_, _) async =>
              throw const PostgrestException(message: 'x', code: '503'),
        ),
        AppErrorKind.serviceUnavailable,
      );
      expect(
        await kindOf(
          (_, _) async =>
              throw const PostgrestException(message: 'syntax', code: '42601'),
        ),
        AppErrorKind.serverFailure,
      );
      expect(
        await kindOf((_, _) async => 'nope'),
        AppErrorKind.malformedResponse,
      );
    },
  );

  test('typed errors never carry raw database text', () {
    final error = SupabaseHomeRepository.mapPostgrestError(
      const PostgrestException(message: 'relation "x" secret', code: '42P01'),
    );
    expect(error.toString(), isNot(contains('secret')));
    expect(error.title, isNot(contains('relation')));
  });

  test('empty sections are valid and never replaced with fixtures', () async {
    for (final section in payload.keys) {
      final home = await SupabaseHomeRepository(
        (_, _) async => {...payload, section: <Object?>[]},
      ).getHomeData();
      expect(home.toJson()[section], isEmpty, reason: section);
    }
  });

  test(
    'unexpected object and malformed sections become typed errors',
    () async {
      for (final value in <Object?>[
        {},
        {'error': 'raw database error'},
        {...payload, 'nearbyStores': 'wrong type'},
        {
          ...payload,
          'featuredProducts': [42],
        },
        {
          ...payload,
          'categories': [
            {'id': 42},
          ],
        },
      ]) {
        await expectLater(
          SupabaseHomeRepository((_, _) async => value).getHomeData(),
          throwsA(
            isA<AppError>().having(
              (e) => e.kind,
              'kind',
              AppErrorKind.malformedResponse,
            ),
          ),
        );
      }
    },
  );

  test('network unavailable becomes a safe retryable offline error', () async {
    await expectLater(
      SupabaseHomeRepository(
        (_, _) async => throw const SocketException('private hostname'),
      ).getHomeData(),
      throwsA(
        isA<AppError>()
            .having((e) => e.kind, 'kind', AppErrorKind.offline)
            .having((e) => e.isRetryable, 'retryable', isTrue)
            .having(
              (e) => e.toString(),
              'safe text',
              isNot(contains('private')),
            ),
      ),
    );
  });
}
