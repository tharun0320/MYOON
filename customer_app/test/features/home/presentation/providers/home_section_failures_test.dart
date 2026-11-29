import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/errors/app_error.dart';
import 'package:wearnow_customer/features/home/data/fixtures/home_preview_fixtures.dart';
import 'package:wearnow_customer/features/home/data/models/home_data.dart';
import 'package:wearnow_customer/features/home/data/models/product_model.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/home/data/repositories/home_repository.dart';
import 'package:wearnow_customer/features/home/data/repositories/home_section_source.dart';
import 'package:wearnow_customer/features/home/presentation/providers/home_controller.dart';

/// Scriptable sections; a null failure succeeds with the preview fixtures.
class ScriptedHome implements HomeRepository, HomeSectionSource {
  Object? overviewFailure;
  Object? storesFailure;
  Object? productsFailure;
  int storeCalls = 0;
  Map<String?, Completer<List<StoreModel>>>? storeGates;

  @override
  Future<HomeData> getHomeData({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async => HomePreviewFixtures.initialHomeData;

  @override
  Future<HomeOverview> getOverview({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async {
    if (overviewFailure case final failure?) throw failure;
    return (
      banners: HomePreviewFixtures.banners,
      categories: HomePreviewFixtures.categories,
    );
  }

  @override
  Future<List<StoreModel>> getNearbyStores({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async {
    storeCalls++;
    final gate = storeGates?[fashionGroup];
    if (gate != null) return gate.future;
    if (storesFailure case final failure?) throw failure;
    return HomePreviewFixtures.stores;
  }

  @override
  Future<List<ProductModel>> getFeaturedProducts({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async {
    if (productsFailure case final failure?) throw failure;
    return HomePreviewFixtures.products;
  }
}

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 20));

ProviderContainer _container(ScriptedHome repository) {
  final container = ProviderContainer(
    overrides: [homeRepositoryProvider.overrideWithValue(repository)],
  );
  addTearDown(container.dispose);
  container.listen(homeControllerProvider, (_, _) {});
  return container;
}

void main() {
  test('one failing section leaves the others available', () async {
    final repository = ScriptedHome()..storesFailure = AppError.fromStatus(503);
    final container = _container(repository);
    await _settle();

    final state = container.read(homeControllerProvider);
    expect(state.storesStatus.error?.kind, AppErrorKind.serviceUnavailable);
    expect(state.nearbyStores, isEmpty);
    expect(state.trendingProducts, isNotEmpty);
    expect(state.banners, isNotEmpty);
    expect(state.blockingError, isNull);
  });

  test('every section failing with no content is a blocking error', () async {
    final repository = ScriptedHome()
      ..overviewFailure = TimeoutException('x')
      ..storesFailure = TimeoutException('x')
      ..productsFailure = TimeoutException('x');
    final container = _container(repository);
    await _settle();

    final state = container.read(homeControllerProvider);
    expect(state.blockingError?.kind, AppErrorKind.timeout);
  });

  test('retrySection re-runs that request and clears its error', () async {
    final repository = ScriptedHome()
      ..storesFailure = const AppError(AppErrorKind.offline);
    final container = _container(repository);
    await _settle();
    expect(container.read(homeControllerProvider).isOffline, isTrue);
    final callsBefore = repository.storeCalls;

    repository.storesFailure = null;
    await container
        .read(homeControllerProvider.notifier)
        .retrySection(HomeSection.stores);

    final state = container.read(homeControllerProvider);
    expect(repository.storeCalls, callsBefore + 1);
    expect(state.storesStatus.hasError, isFalse);
    expect(state.nearbyStores, isNotEmpty);
    expect(state.isOffline, isFalse);
  });

  test('a failed refresh keeps earlier content and marks it stale', () async {
    final repository = ScriptedHome();
    final container = _container(repository);
    await _settle();
    expect(container.read(homeControllerProvider).hasStaleContent, isFalse);

    repository.storesFailure = AppError.fromStatus(500);
    await container.read(homeControllerProvider.notifier).refresh();

    final state = container.read(homeControllerProvider);
    expect(state.nearbyStores, isNotEmpty);
    expect(state.storesStatus.error?.kind, AppErrorKind.serverFailure);
    expect(state.hasStaleContent, isTrue);
    expect(state.blockingError, isNull);
  });

  test('an empty result is not an error', () async {
    final repository = _EmptyStores();
    final container = _container(repository);
    await _settle();

    final state = container.read(homeControllerProvider);
    expect(state.nearbyStores, isEmpty);
    expect(state.storesStatus.hasError, isFalse);
    expect(state.storesStatus.isLoading, isFalse);
  });

  test('an older category response cannot overwrite a newer one', () async {
    final first = Completer<List<StoreModel>>();
    final second = Completer<List<StoreModel>>();
    final repository = ScriptedHome();
    final container = _container(repository);
    await _settle();
    repository.storeGates = {'menswear': first, 'womenswear': second};
    final controller = container.read(homeControllerProvider.notifier);

    controller.selectCategory('menswear');
    controller.selectCategory('womenswear');
    final newest = [HomePreviewFixtures.stores.first];
    second.complete(newest);
    await _settle();
    first.complete(HomePreviewFixtures.stores);
    await _settle();

    final state = container.read(homeControllerProvider);
    expect(state.selectedCategoryId, 'womenswear');
    expect(state.nearbyStores, newest);
    expect(state.storesStatus.isLoading, isFalse);
  });

  test('simultaneous retries share one request', () async {
    final repository = ScriptedHome();
    final container = _container(repository);
    await _settle();
    final gate = Completer<List<StoreModel>>();
    repository.storeGates = {null: gate};
    final callsBefore = repository.storeCalls;
    final controller = container.read(homeControllerProvider.notifier);

    final one = controller.retrySection(HomeSection.stores);
    final two = controller.retrySection(HomeSection.stores);
    await _settle();
    expect(repository.storeCalls, callsBefore + 1);

    gate.complete(HomePreviewFixtures.stores);
    await Future.wait([one, two]);
  });

  test('a late failure from an outdated request is ignored', () async {
    final first = Completer<List<StoreModel>>();
    final repository = ScriptedHome();
    final container = _container(repository);
    await _settle();
    repository.storeGates = {'menswear': first};
    final controller = container.read(homeControllerProvider.notifier);

    controller.selectCategory('menswear');
    repository.storeGates = null;
    controller.selectCategory('womenswear');
    await _settle();
    first.completeError(AppError.fromStatus(500));
    await _settle();

    final state = container.read(homeControllerProvider);
    expect(state.storesStatus.hasError, isFalse);
    expect(state.nearbyStores, isNotEmpty);
  });

  test('a whole-Home repository makes one request for all sections', () async {
    final repository = _CountingWhole();
    final source = WholeHomeSectionSource(repository);
    await Future.wait([
      source.getOverview(),
      source.getNearbyStores(),
      source.getFeaturedProducts(),
    ]);
    expect(repository.calls, 1);
  });
}

class _EmptyStores extends ScriptedHome {
  @override
  Future<List<StoreModel>> getNearbyStores({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async => const [];
}

class _CountingWhole implements HomeRepository {
  int calls = 0;

  @override
  Future<HomeData> getHomeData({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async {
    calls++;
    return HomePreviewFixtures.initialHomeData;
  }
}
