import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wearnow_customer/core/errors/app_error.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';
import 'package:wearnow_customer/features/products/data/repositories/supabase_product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';

/// Captured from `public.get_product_details` on the disposable local
/// database (proposal 006 + supabase/tests fixtures). Local test data only.
Map<String, dynamic> _contract() => Map<String, dynamic>.from(
  jsonDecode(
    File(
      'test/features/products/fixtures/'
      'get_product_details_local_contract.json',
    ).readAsStringSync(),
  ) as Map,
);

/// The shape returned for an existing catalog product that has no authored
/// details yet (from the same local database, seed product).
Map<String, dynamic> _bare() => {
  'offer': {'id': 'offer-p1', 'inStock': true, 'storeId': 'store-a'},
  'store': {'id': 'store-a', 'name': 'Store A', 'category': 'Silk'},
  'images': <Object>[],
  'product': {
    'id': 'prod-p1',
    'name': 'Plain Kurta',
    'brand': 'Brand',
    'imageUrl': 'https://cdn.invalid/p1.jpg',
    'money': {'currency': 'INR', 'unitMinor': 99900},
    'category': 'Womenswear',
    'categoryId': 'cat-womenswear',
    'subCategory': 'Kurtas',
    'store': {'id': 'store-a', 'name': 'Store A'},
    'ratingSummary': null,
    'availabilitySummary': {'status': 'AVAILABLE', 'canAdd': true},
  },
  'reviews': {'items': <Object>[], 'total': 0, 'nextOffset': null},
  'variants': <Object>[],
  'sizeGuide': null,
  'attributes': <Object>[],
  'offerCount': 1,
  'description': null,
};

void main() {
  group('SupabaseProductRepository.parse', () {
    test('maps the full contract without inventing anything', () {
      final d = SupabaseProductRepository.parse(_contract());

      expect(d.product.id, 'prod-pd-full');
      expect(d.product.categoryId, 'cat-womenswear');
      expect(d.isDemoData, isFalse);
      expect(d.listing.money?.unitMinor, 219900);
      expect(d.listing.money?.originalUnitMinor, 249900);
      expect(d.listing.availability, ProductCardAvailability.available);
      expect(d.store?.name, 'PD Boutique B');
      expect(d.store?.logoUrl, 'https://cdn.invalid/logo-b.png');

      expect(d.images, [
        'https://cdn.invalid/red-1.jpg',
        'https://cdn.invalid/blue-1.jpg',
        'https://cdn.invalid/detail.jpg',
      ]);
      expect(d.description, 'A breathable linen kurta.');
      expect(d.fabricCare, 'Fabric: Linen');
      expect(d.fit, 'Regular');

      expect(d.effectiveSizes, ['S', 'M', 'L']);
      expect(d.effectiveColors.map((c) => c.name), ['Red', 'Blue']);
      expect(d.effectiveColors.first.images, ['https://cdn.invalid/red-1.jpg']);
      expect(d.effectiveColors.first.resolvedArgb, 0xFFC62828);

      final byId = {for (final v in d.variants) v.id: v};
      expect(
        byId['var-pd-s-red']?.availability,
        ProductCardAvailability.available,
      );
      expect(byId['var-pd-s-red']?.stockQuantity, 4);
      expect(byId['var-pd-m-red']?.isOutOfStock, isTrue);
      expect(
        byId['var-pd-l-red']?.availability,
        ProductCardAvailability.unavailable,
      );
      expect(byId['var-pd-s-blue']?.money?.unitMinor, 229900);
      expect(byId['var-pd-s-blue']?.name, 'S / Blue');
      expect(d.isSizeAvailable('L', forColor: 'Red'), isFalse);
      expect(d.isColorAvailable('Blue', forSize: 'S'), isTrue);

      expect(d.sizeGuide?.hasChart, isTrue);
      expect(d.sizeGuide?.source, 'PD Brand size chart');
      expect(d.sizeGuide?.rows.length, 3);

      // Rating counts both published reviews; only the written one is shown,
      // and reviewer identity is never part of the payload.
      expect(d.product.ratingSummary?.ratingCount, 2);
      expect(d.product.ratingSummary?.averageRating, 4.5);
      expect(d.reviews, hasLength(1));
      expect(d.reviews.single.comment, 'Lovely fabric.');
      expect(d.reviews.single.author, SupabaseProductRepository.reviewAuthor);
      expect(d.reviews.single.verifiedPurchase, isFalse);
      expect(d.reviews.single.date, isNotEmpty);
      expect(d.sampleReviews, isEmpty);
    });

    test('an undetailed product keeps honest empty sections', () {
      final d = SupabaseProductRepository.parse(_bare());
      expect(d.images, ['https://cdn.invalid/p1.jpg']);
      expect(d.variants, isEmpty);
      expect(d.effectiveSizes, isEmpty);
      expect(d.effectiveColors, isEmpty);
      expect(d.description, isNull);
      expect(d.fabricCare, isNull);
      expect(d.features, isEmpty);
      expect(d.sizeGuide, isNull);
      expect(d.reviews, isEmpty);
      expect(d.product.ratingSummary, isNull);
      expect(d.listing.availability, ProductCardAvailability.available);
    });

    test('a size guide without a source or matching rows is dropped', () {
      final json = _bare()
        ..['sizeGuide'] = {
          'title': 'Sizes',
          'columns': ['Size', 'Chest'],
          'rows': [
            ['S', '36'],
          ],
          'source': null,
        };
      expect(SupabaseProductRepository.parse(json).sizeGuide, isNull);
      json['sizeGuide'] = {
        'title': 'Sizes',
        'columns': ['Size', 'Chest'],
        'rows': [
          ['S'],
        ],
        'source': 'Brand',
      };
      expect(SupabaseProductRepository.parse(json).sizeGuide, isNull);
    });

    test('malformed payloads are typed errors', () {
      expect(
        () => SupabaseProductRepository.parse({'product': 'x'}),
        throwsA(
          isA<AppError>().having(
            (e) => e.kind,
            'kind',
            AppErrorKind.malformedResponse,
          ),
        ),
      );
      expect(
        () => SupabaseProductRepository.parse(_bare()..['variants'] = 'x'),
        throwsA(isA<AppError>()),
      );
    });
  });

  group('SupabaseProductRepository.getById', () {
    test('calls get_product_details with the trimmed id', () async {
      final calls = <(String, Map<String, Object?>)>[];
      final repo = SupabaseProductRepository((f, p) async {
        calls.add((f, p));
        return _contract();
      });
      final d = await repo.getById(' prod-pd-full ');
      expect(d?.product.id, 'prod-pd-full');
      expect(calls.single.$1, 'get_product_details');
      expect(calls.single.$2, {'p_product_id': 'prod-pd-full'});
    });

    test('malformed ids never reach the backend', () async {
      var called = false;
      final repo = SupabaseProductRepository((f, p) async {
        called = true;
        return null;
      });
      for (final id in ['', 'Bad Id', 'a' * 65, "x'; drop", '../x']) {
        expect(await repo.getById(id), isNull);
      }
      expect(called, isFalse);
    });

    test('null means not found or not published', () async {
      final repo = SupabaseProductRepository((f, p) async => null);
      expect(await repo.getById('prod-hidden'), isNull);
    });

    test(
      'backend failures are typed errors, never a preview fallback',
      () async {
        Future<void> expectKind(ProductRpc rpc, AppErrorKind kind) async {
          final repo = SupabaseProductRepository(
            rpc,
            timeout: const Duration(milliseconds: 20),
          );
          await expectLater(
            repo.getById('prod-pd-full'),
            throwsA(isA<AppError>().having((e) => e.kind, 'kind', kind)),
          );
        }

        await expectKind(
          (f, p) async => throw const PostgrestException(
            message: 'invalid product id',
            code: '22023',
          ),
          AppErrorKind.serverFailure,
        );
        await expectKind(
          (f, p) => Completer<Object?>().future,
          AppErrorKind.timeout,
        );
        await expectKind((f, p) async => ['x'], AppErrorKind.malformedResponse);
      },
    );
  });

  test('preview stays the default; live needs the build flags', () {
    expect(ProductBackendConfig.enabled, isFalse);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(productDetailsUsesLiveBackendProvider), isFalse);
    expect(
      container.read(productRepositoryProvider),
      isA<PreviewProductRepository>(),
    );
  });

  group('Explore Similar Styles tags', () {
    final d = SupabaseProductRepository.parse(_contract());

    test('the category tag opens the structured category filter', () {
      final uri = Uri.parse(ProductDetailsScreen.tagLocation(d, 'Womenswear'));
      expect(uri.path, '/search');
      expect(uri.queryParameters, {
        'categoryId': 'cat-womenswear',
        'categoryName': 'Womenswear',
      });
    });

    test('other tags search their text', () {
      final uri = Uri.parse(ProductDetailsScreen.tagLocation(d, 'Kurtas'));
      expect(uri.queryParameters, {'q': 'Kurtas', 'from': 'product-tag'});
    });

    test('without a valid category id the tag falls back to text', () {
      final json = _contract();
      (json['product'] as Map)['categoryId'] = 'Not Valid';
      final bad = SupabaseProductRepository.parse(json);
      final uri = Uri.parse(
        ProductDetailsScreen.tagLocation(bad, 'Womenswear'),
      );
      expect(uri.queryParameters, {'q': 'Womenswear', 'from': 'product-tag'});
    });
  });
}
