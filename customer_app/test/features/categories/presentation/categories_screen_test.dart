import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wearnow_customer/core/widgets/cart_button.dart';
import 'package:wearnow_customer/features/categories/data/repositories/preview_categories_repository.dart';
import 'package:wearnow_customer/features/categories/domain/models/category_card_model.dart';
import 'package:wearnow_customer/features/categories/domain/repositories/categories_repository.dart';
import 'package:wearnow_customer/features/categories/presentation/providers/categories_providers.dart';
import 'package:wearnow_customer/features/categories/presentation/screens/categories_screen.dart';
import 'package:wearnow_customer/features/categories/presentation/widgets/category_card.dart';

class EmptyCategoriesRepository implements CategoriesRepository {
  @override
  Future<List<CategoryCardModel>> getCategories() async => [];
}

class ThrowingCategoriesRepository implements CategoriesRepository {
  @override
  Future<List<CategoryCardModel>> getCategories() =>
      Future.error(Exception('Failed to load'));
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Widget createWidget({
    CategoriesRepository? repository,
    ValueChanged<CategoryCardModel>? onCategoryTap,
  }) {
    return ProviderScope(
      overrides: [
        if (repository != null)
          categoriesRepositoryProvider.overrideWithValue(repository)
        else
          categoriesRepositoryProvider.overrideWithValue(
            const PreviewCategoriesRepository(),
          ),
      ],
      child: MaterialApp(home: CategoriesScreen(onCategoryTap: onCategoryTap)),
    );
  }

  group('CategoriesScreen UI Rendering & Components', () {
    testWidgets(
      'renders header and the category grid without a store section',
      (tester) async {
        await tester.pumpWidget(createWidget());
        await tester.pumpAndSettle();

        // Header
        expect(find.text('Categories'), findsOneWidget);
        expect(find.byType(CartButton), findsOneWidget);

        // Section titles
        expect(find.text('Explore Categories'), findsOneWidget);
        expect(find.text('Nearby Boutiques'), findsNothing);

        // Category cards
        expect(find.byType(CategoryCard), findsNWidgets(6));
        // Featured + grid: short titles and subtitles, never item counts.
        for (final (title, subtitle) in [
          ('Women', 'Dresses, Tops, Ethnic & more'),
          ('Men', 'Shirts, T‑shirts, Jackets & more'),
          ('Streetwear', 'Urban styles & essentials'),
          ('Footwear', 'Sneakers, Casuals & more'),
          ('Luxury', 'Premium fashion & brands'),
          ('Accessories', 'Watches, Bags, Jewellery & more'),
        ]) {
          expect(find.text(title), findsOneWidget);
          expect(find.text(subtitle), findsOneWidget);
        }
        expect(find.textContaining('items'), findsNothing);
        final women = tester.getRect(
          find.byKey(const ValueKey('category-card-womenswear')),
        );
        final men = tester.getRect(
          find.byKey(const ValueKey('category-card-menswear')),
        );
        final street = tester.getRect(
          find.byKey(const ValueKey('category-card-streetwear')),
        );
        expect(men.top, women.top);
        expect(women.height, greaterThan(street.height));
        expect(street.top, greaterThan(women.bottom));
        expect(
          tester
              .getRect(find.byKey(const ValueKey('category-card-accessories')))
              .top,
          greaterThan(street.bottom),
        );

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('tapping category card triggers onCategoryTap callback', (
      tester,
    ) async {
      CategoryCardModel? tappedCategory;
      await tester.pumpWidget(
        createWidget(onCategoryTap: (cat) => tappedCategory = cat),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Women'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // The stable catalog id travels, not the display label.
      expect(tappedCategory?.id, 'cat-womenswear');
      expect(
        CategoriesScreen.searchLocation(tappedCategory!),
        '/search?categoryId=cat-womenswear&categoryName=Women',
      );
    });

    testWidgets('cart button tap displays shopping cart unavailable snackbar', (
      tester,
    ) async {
      await tester.pumpWidget(createWidget());
      await tester.pumpAndSettle();

      await tester.tap(find.byType(CartButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(
        find.text('Shopping cart: Screen not implemented yet'),
        findsOneWidget,
      );
    });

    testWidgets('renders empty state when categories list is empty', (
      tester,
    ) async {
      await tester.pumpWidget(
        createWidget(repository: EmptyCategoriesRepository()),
      );
      await tester.pumpAndSettle();

      expect(find.text('No categories found'), findsOneWidget);
      expect(find.byType(CategoryCard), findsNothing);
    });

    testWidgets('renders error view with retry button when repository fails', (
      tester,
    ) async {
      await tester.pumpWidget(
        createWidget(repository: ThrowingCategoriesRepository()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Something went wrong'), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);
    });

    testWidgets('pull-to-refresh executes without error', (tester) async {
      await tester.pumpWidget(createWidget());
      await tester.pumpAndSettle();

      await tester.fling(
        find.byType(SingleChildScrollView),
        const Offset(0, 300),
        1000,
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(find.byType(CategoryCard), findsNWidgets(6));
      expect(tester.takeException(), isNull);
    });
  });

  group('CategoriesScreen Responsive & Accessibility Layout', () {
    for (final scenario in [
      (size: const Size(412, 915), scale: 1.0, name: 'Pixel 8 (412x915, 1.0x)'),
      (size: const Size(320, 568), scale: 1.0, name: 'Compact (320x568, 1.0x)'),
      (size: const Size(320, 568), scale: 1.5, name: 'Compact (320x568, 1.5x)'),
      (
        size: const Size(412, 915),
        scale: 2.0,
        name: 'Large Text (412x915, 2.0x)',
      ),
    ]) {
      testWidgets('renders without overflow: ${scenario.name}', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = scenario.size;
        tester.platformDispatcher.textScaleFactorTestValue = scenario.scale;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await tester.pumpWidget(createWidget());
        await tester.pumpAndSettle();

        expect(find.text('Categories'), findsOneWidget);
        expect(find.byType(CategoryCard), findsNWidgets(6));
        expect(tester.takeException(), isNull);
      });
    }
  });
}
