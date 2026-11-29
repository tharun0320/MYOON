import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wearnow_customer/core/errors/app_error.dart';
import 'package:wearnow_customer/features/categories/presentation/widgets/category_card.dart';
import 'package:wearnow_customer/features/categories/data/fixtures/categories_preview_fixtures.dart';
import 'package:wearnow_customer/features/categories/domain/models/category_card_model.dart';
import 'package:wearnow_customer/features/categories/domain/repositories/categories_repository.dart';
import 'package:wearnow_customer/features/categories/presentation/providers/categories_controller.dart';
import 'package:wearnow_customer/features/categories/presentation/providers/categories_providers.dart';
import 'package:wearnow_customer/features/categories/presentation/screens/categories_screen.dart';

class ScriptedCategories implements CategoriesRepository {
  Object? categoriesFailure;
  List<CategoryCardModel> categories = CategoriesPreviewFixtures.categories;
  int categoryCalls = 0;
  Completer<List<CategoryCardModel>>? gate;

  @override
  Future<List<CategoryCardModel>> getCategories() async {
    categoryCalls++;
    if (gate case final pending?) return pending.future;
    if (categoriesFailure case final failure?) throw failure;
    return categories;
  }
}

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 20));

ProviderContainer _container(ScriptedCategories repository) {
  final container = ProviderContainer(
    overrides: [categoriesRepositoryProvider.overrideWithValue(repository)],
  );
  addTearDown(container.dispose);
  container.listen(categoriesControllerProvider, (_, _) {});
  return container;
}

Future<void> _pump(WidgetTester tester, ScriptedCategories repository) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(412, 915);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [categoriesRepositoryProvider.overrideWithValue(repository)],
      child: const MaterialApp(home: CategoriesScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('controller', () {
    test('retrySection re-runs the request', () async {
      final repository = ScriptedCategories()
        ..categoriesFailure = const AppError(AppErrorKind.offline);
      final container = _container(repository);
      await _settle();
      expect(container.read(categoriesControllerProvider).isOffline, isTrue);

      repository.categoriesFailure = null;
      final calls = repository.categoryCalls;
      await container
          .read(categoriesControllerProvider.notifier)
          .retrySection(CategoriesSection.categories);

      expect(repository.categoryCalls, calls + 1);
      final state = container.read(categoriesControllerProvider);
      expect(state.categories, isNotEmpty);
      expect(state.categoriesStatus.hasError, isFalse);
    });

    test('simultaneous reloads share one request', () async {
      final repository = ScriptedCategories();
      final container = _container(repository);
      await _settle();
      final gate = Completer<List<CategoryCardModel>>();
      repository.gate = gate;
      final calls = repository.categoryCalls;
      final controller = container.read(categoriesControllerProvider.notifier);

      final one = controller.refresh();
      final two = controller.refresh();
      await _settle();
      expect(repository.categoryCalls, calls + 1);

      gate.complete(CategoriesPreviewFixtures.categories);
      await Future.wait([one, two]);
    });

    test('a failed refresh keeps earlier categories', () async {
      final repository = ScriptedCategories();
      final container = _container(repository);
      await _settle();

      repository.categoriesFailure = AppError.fromStatus(500);
      await container.read(categoriesControllerProvider.notifier).refresh();

      final state = container.read(categoriesControllerProvider);
      expect(state.categories, isNotEmpty);
      expect(state.hasStaleContent, isTrue);
    });

    test('a category removed by a reload stops being selected', () async {
      final repository = ScriptedCategories();
      final container = _container(repository);
      await _settle();
      final controller = container.read(categoriesControllerProvider.notifier);
      final name = CategoriesPreviewFixtures.categories.first.name;
      controller.selectCategory(name);

      repository.categories = CategoriesPreviewFixtures.categories
          .where((category) => category.name != name)
          .toList();
      await controller.refresh();

      expect(
        container.read(categoriesControllerProvider).selectedCategoryName,
        isNull,
      );
    });

    test('openCategory reports a missing category', () async {
      final repository = ScriptedCategories();
      final container = _container(repository);
      await _settle();

      final result = container
          .read(categoriesControllerProvider.notifier)
          .openCategory('Removed category');

      expect(result, CategoryOpenResult.removed);
    });

    test('a rapid second tap is ignored', () async {
      final repository = ScriptedCategories();
      final container = _container(repository);
      await _settle();
      final controller = container.read(categoriesControllerProvider.notifier);
      final names = CategoriesPreviewFixtures.categories.map((c) => c.name);

      expect(controller.openCategory(names.first), CategoryOpenResult.opened);
      expect(controller.openCategory(names.last), CategoryOpenResult.ignored);
      expect(
        container.read(categoriesControllerProvider).selectedCategoryName,
        names.first,
      );
    });
  });

  group('screen', () {
    testWidgets('a failed load offers retry and recovers', (tester) async {
      final repository = ScriptedCategories()
        ..categoriesFailure = AppError.fromStatus(503);
      await _pump(tester, repository);

      expect(find.text('Try Again'), findsOneWidget);
      expect(find.text('Explore Categories'), findsNothing);
      expect(find.text('Nearby Boutiques'), findsNothing);

      repository.categoriesFailure = null;
      await tester.tap(find.text('Try Again'));
      await tester.pumpAndSettle();

      expect(find.text('Try Again'), findsNothing);
      expect(find.text('Explore Categories'), findsOneWidget);
      expect(
        find.text(
          CategoryCardCopy.of(CategoriesPreviewFixtures.categories.first).$1,
        ),
        findsOneWidget,
      );
    });

    testWidgets('404 has no retry and is not worded as an outage', (
      tester,
    ) async {
      final repository = ScriptedCategories()
        ..categoriesFailure = AppError.fromStatus(404);
      await _pump(tester, repository);

      expect(find.text('This is no longer available.'), findsOneWidget);
      expect(find.text('Try Again'), findsNothing);
    });

    testWidgets('an expired session prompts once', (tester) async {
      final repository = ScriptedCategories()
        ..categoriesFailure = AppError.fromStatus(401);
      await _pump(tester, repository);

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Session expired'), findsWidgets);
    });

    testWidgets('a failed load with nothing to show fills the screen', (
      tester,
    ) async {
      final repository = ScriptedCategories()
        ..categoriesFailure = const AppError(AppErrorKind.offline);
      await _pump(tester, repository);

      expect(find.text('You’re offline'), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);
      expect(find.text('Explore Categories'), findsNothing);
    });

    testWidgets('errors announce to screen readers', (tester) async {
      final handle = tester.ensureSemantics();
      final repository = ScriptedCategories()
        ..categoriesFailure = AppError.fromStatus(503);
      await _pump(tester, repository);

      expect(
        find.bySemanticsLabel(RegExp(AppError.fromStatus(503).title)),
        findsOneWidget,
      );
      handle.dispose();
    });
  });
}
