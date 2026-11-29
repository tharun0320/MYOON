import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/features/search/domain/models/search_page_model.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_price.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_state.dart';
import 'package:wearnow_customer/features/search/presentation/widgets/search_filter_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const facets = SearchFacetsModel(
  categories: [
    SearchFacetCategory(id: 'real-category', name: 'Actual Clothing'),
  ],
  brands: [
    SearchFacetOption(value: 'Brand A', label: 'Brand A'),
    SearchFacetOption(value: 'Brand B', label: 'Brand B'),
  ],
  sizes: [SearchFacetOption(value: 'M', label: 'M', group: 'CLOTHING SIZES')],
  stores: [SearchFacetOption(value: 'real-store', label: 'Actual Store')],
  verifiedRatings: true,
  verifiedStoreHours: true,
  priceRange: SearchFacetPriceRange(
    currency: 'INR',
    minUnitMinor: 10001,
    maxUnitMinor: 50075,
  ),
);

Future<void> openSheet(
  WidgetTester t, {
  SearchSpec spec = const SearchSpec(query: 'shirt'),
  SearchFacetsModel data = facets,
  ValueChanged<SearchSpec>? apply,
  double scale = 1,
  bool reduced = false,
  double width = 400,
}) async {
  t.view.physicalSize = Size(width, 850);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: reduced,
        ),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => SearchFilterSheet.show(
              context,
              initialSpec: spec,
              facets: data,
              onApply: apply ?? (_) {},
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('Open'));
  await t.pumpAndSettle();
}

Future<void> tapSection(WidgetTester t, String id) async {
  final target = find.byKey(ValueKey('accordion-$id'));
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  test('obsolete rating sort normalizes without losing applied filters', () {
    const spec = SearchSpec(
      query: 'shirt',
      sort: 'rating_desc',
      categoryIds: ['real-category'],
      fashionGroups: ['menswear'],
      brands: ['Brand A'],
      sizes: ['M'],
      minPrice: '100.25',
      maxPrice: '500.75',
      minRating: 4,
      inStockOnly: true,
      openStoresOnly: true,
      storeId: 'real-store',
      lat: 13,
      lng: 80,
      radiusKm: 10,
    );
    expect(spec.forCustomerSearch(), spec.copyWith(sort: 'recommended'));
  });

  testWidgets(
    'five sort options, centered header without X, and separate ratings',
    (t) async {
      SearchSpec? applied;
      await openSheet(
        t,
        spec: const SearchSpec(
          query: 'shirt',
          sort: 'rating_desc',
          brands: ['Brand A'],
          lat: 13,
          lng: 80,
        ),
        apply: (v) => applied = v,
      );
      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.byTooltip('Close filters'), findsNothing);
      expect(t.getCenter(find.text('Filters')).dx, closeTo(200, .01));
      expect(find.bySemanticsLabel('Dismiss filters'), findsOneWidget);
      for (final id in ['sort', 'category', 'brand', 'size']) {
        final chevron = find.descendant(
          of: find.byKey(ValueKey('accordion-$id')),
          matching: find.byIcon(Icons.chevron_right_rounded),
        );
        expect(t.getCenter(chevron).dx, greaterThan(340));
      }
      await tapSection(t, 'sort');
      expect(find.textContaining('Highest Rated'), findsNothing);
      final options = find.descendant(
        of: find.byKey(const ValueKey('content-sort')),
        matching: find.byType(Text),
      );
      expect(options.evaluate().map((e) => (e.widget as Text).data).toList(), [
        'Recommended',
        'Price: Low to High',
        'Price: High to Low',
        'Newest',
        'Nearest',
      ]);
      final recommended = find.descendant(
        of: find.byKey(const ValueKey('content-sort')),
        matching: find.text('Recommended'),
      );
      expect(
        find.ancestor(
          of: recommended,
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.selected == true,
          ),
        ),
        findsOneWidget,
      );
      await tapSection(t, 'rating');
      for (final label in [
        'Any rating',
        '3.0 & above',
        '4.0 & above',
        '4.5 & above',
      ]) {
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('content-rating')),
            matching: find.text(label),
          ),
          findsOneWidget,
        );
      }
      await t.ensureVisible(find.text('4.5 & above'));
      await t.tap(find.text('4.5 & above'));
      await t.pumpAndSettle();
      await t.tap(find.text('Show Results'));
      await t.pumpAndSettle();
      expect(applied?.sort, 'recommended');
      expect(applied?.brands, ['Brand A']);
      expect(applied?.minRating, 4.5);
    },
  );

  for (final dismiss in ['back', 'backdrop', 'drag']) {
    testWidgets('$dismiss dismisses and discards unapplied draft filters', (
      t,
    ) async {
      SearchSpec? applied;
      await openSheet(
        t,
        spec: const SearchSpec(brands: ['Brand A']),
        apply: (v) => applied = v,
      );
      await tapSection(t, 'brand');
      await t.ensureVisible(find.text('Brand B'));
      await t.tap(find.text('Brand B'));
      await t.pumpAndSettle();
      if (dismiss == 'back') {
        await t.binding.handlePopRoute();
      } else if (dismiss == 'backdrop') {
        await t.tapAt(const Offset(10, 10));
      } else {
        await t.timedDrag(
          find.byKey(const ValueKey('filter-drag-handle')),
          const Offset(0, 700),
          const Duration(milliseconds: 500),
        );
      }
      await t.pumpAndSettle();
      expect(find.byType(SearchFilterSheet), findsNothing);
      expect(applied, isNull);
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      await tapSection(t, 'brand');
      for (final entry in [('Brand A', true), ('Brand B', false)]) {
        final semantics = find.ancestor(
          of: find.text(entry.$1),
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.selected == entry.$2,
          ),
        );
        expect(semantics, findsOneWidget);
      }
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    });
  }

  for (final scale in [1.0, 2.0]) {
    testWidgets('shared chips center and wrap at 320px and ${scale}x text', (
      t,
    ) async {
      const longCategory = 'Streetwear & Urban Contemporary Clothing';
      const longBrand = 'A Very Long Dynamically Loaded Fashion Brand';
      const longSize = 'European Footwear Size 42 Wide Fit';
      await openSheet(
        t,
        width: 320,
        scale: scale,
        data: const SearchFacetsModel(
          categories: [SearchFacetCategory(id: 'cat', name: longCategory)],
          brands: [SearchFacetOption(value: 'brand', label: longBrand)],
          sizes: [
            SearchFacetOption(value: 'M', label: 'M', group: 'CLOTHING SIZES'),
            SearchFacetOption(
              value: '42',
              label: longSize,
              group: 'SHOE SIZES',
            ),
          ],
        ),
      );
      for (final section in [
        ('category', 'All Categories', longCategory),
        ('brand', 'All Brands', longBrand),
        ('size', 'All Sizes', longSize),
      ]) {
        await tapSection(t, section.$1);
        for (final label in [
          section.$2,
          section.$3,
          if (section.$1 == 'size') 'M',
        ]) {
          final target = find.descendant(
            of: find.byKey(ValueKey('content-${section.$1}')),
            matching: find.text(label),
          );
          await t.ensureVisible(target);
          await t.pumpAndSettle();
          void checkCentered() {
            final pill = find
                .ancestor(
                  of: target,
                  matching: find.byWidgetPredicate(
                    (w) => w is Container && w.decoration is BoxDecoration,
                  ),
                )
                .first;
            final rect = t.getRect(pill);
            final labelRect = t.getRect(target);
            expect(labelRect.center.dx, closeTo(rect.center.dx, .01));
            expect(labelRect.center.dy, closeTo(rect.center.dy, .01));
            expect(t.widget<Text>(target).textAlign, TextAlign.center);
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(320));
            expect(rect.height, greaterThanOrEqualTo(48));
            expect(t.takeException(), isNull);
          }

          checkCentered();
          await t.tap(target);
          await t.pumpAndSettle();
          checkCentered();
          expect(find.byKey(ValueKey('content-${section.$1}')), findsOneWidget);
        }
      }
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    });
  }

  test('exact INR parser rejects invalid money without floating rounding', () {
    expect(SearchPrice.parse('815.75'), 81575);
    expect(SearchPrice.parse('0.01'), 1);
    expect(SearchPrice.parse('99999999.99'), 9999999999);
    expect(SearchPrice.parse(''), null);
    for (final invalid in ['-1', '1.001', 'NaN', '100000000', '1e3', '.5']) {
      expect(() => SearchPrice.parse(invalid), throwsFormatException);
    }
    expect(SearchPrice.validate('500', '100'), isNotNull);
  });
  test('active count is per group, excludes sort and Color normalization removes legacy restriction', () {
    const spec = SearchSpec(
      sort: 'price_asc',
      brands: ['A', 'B'],
      sizes: ['M', 'L'],
      minPrice: '1',
      maxPrice: '2',
      colors: ['Black'],
    );
    expect(spec.activeFilterCount, 3);
    expect(spec.forCustomerSearch().colors, isEmpty);
    expect(spec.copyWith(clearPrice: true, maxPrice: '3').minPrice, isNull);
  });
  testWidgets(
    'four cards, always-visible price, collapsed accordions and no Color',
    (t) async {
      await openSheet(t);
      for (final id in ['main', 'price', 'quality', 'availability']) {
        expect(find.byKey(ValueKey('filter-card-$id')), findsOneWidget);
      }
      expect(find.byType(RangeSlider), findsOneWidget);
      // Turquoise active range on a Silver track.
      final slider = SliderTheme.of(t.element(find.byType(RangeSlider)));
      expect(slider.activeTrackColor, AppColors.secondary);
      expect(slider.inactiveTrackColor, AppColors.border);
      expect(find.byKey(const ValueKey('content-sort')), findsNothing);
      expect(find.text('Color'), findsNothing);
      expect(find.text('Colors'), findsNothing);
      expect(find.text('Clear All (0)'), findsOneWidget);
      expect(find.text('Show Results'), findsOneWidget);
    },
  );
  testWidgets(
    'single-open accordion; sort auto-collapses; chip multi-select stays open',
    (t) async {
      await openSheet(t);
      await tapSection(t, 'sort');
      expect(find.byKey(const ValueKey('content-sort')), findsOneWidget);
      await tapSection(t, 'brand');
      expect(find.byKey(const ValueKey('content-sort')), findsNothing);
      await t.ensureVisible(find.text('Brand A'));
      await t.tap(find.text('Brand A'));
      await t.pumpAndSettle();
      await t.tap(find.text('Brand B'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('content-brand')), findsOneWidget);
      expect(find.text('Clear All (1)'), findsOneWidget);
      await tapSection(t, 'sort');
      await t.ensureVisible(find.text('Price: Low to High'));
      await t.tap(find.text('Price: Low to High'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('content-sort')), findsNothing);
    },
  );
  testWidgets('draft discard, Clear All and atomic apply never leak Color', (
    t,
  ) async {
    SearchSpec? applied;
    await openSheet(
      t,
      spec: const SearchSpec(
        query: 'shirt',
        sort: 'price_desc',
        brands: ['Brand A'],
        colors: ['Black'],
      ),
      apply: (v) => applied = v,
    );
    await t.tap(find.text('Clear All (1)'));
    await t.pumpAndSettle();
    expect(applied, isNull);
    expect(find.text('Clear All (0)'), findsOneWidget);
    await t.tap(find.text('Show Results'));
    await t.pumpAndSettle();
    expect(applied?.query, 'shirt');
    expect(applied?.sort, 'recommended');
    expect(applied?.colors, isEmpty);
    applied = null;
    await openSheet(t, apply: (v) => applied = v);
    await tapSection(t, 'brand');
    await t.ensureVisible(find.text('Brand A'));
    await t.tap(find.text('Brand A'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(applied, isNull);
  });
  testWidgets(
    'price slider and exact fields synchronize; invalid input blocks apply',
    (t) async {
      await openSheet(t);
      final min = find.byKey(const ValueKey('price-Minimum')),
          max = find.byKey(const ValueKey('price-Maximum'));
      await t.ensureVisible(min);
      await t.enterText(min, '200.25');
      await t.pump();
      expect(
        t.widget<RangeSlider>(find.byType(RangeSlider)).values.start,
        20025,
      );
      t.widget<RangeSlider>(find.byType(RangeSlider)).onChanged!(
        const RangeValues(25001, 40075),
      );
      await t.pump();
      expect(t.widget<TextField>(min).controller!.text, '250.01');
      expect(t.widget<TextField>(max).controller!.text, '400.75');
      await t.enterText(min, '500.99');
      await t.pump();
      expect(
        find.text('Minimum price cannot exceed maximum price.'),
        findsOneWidget,
      );
      expect(
        t
            .widget<ElevatedButton>(
              find.widgetWithText(ElevatedButton, 'Show Results'),
            )
            .onPressed,
        isNull,
      );
      await t.enterText(min, '-1');
      await t.pump();
      expect(
        t
            .widget<ElevatedButton>(
              find.widgetWithText(ElevatedButton, 'Show Results'),
            )
            .onPressed,
        isNull,
      );
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(milliseconds: 400));
    },
  );
  testWidgets(
    'rating and store auto-collapse; All reset controls remain available',
    (t) async {
      await openSheet(t);
      await tapSection(t, 'rating');
      await t.ensureVisible(find.text('4.0 & above'));
      await t.tap(find.text('4.0 & above'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('content-rating')), findsNothing);
      await tapSection(t, 'store');
      await t.ensureVisible(find.text('Actual Store'));
      await t.tap(find.text('Actual Store'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('content-store')), findsNothing);
      expect(find.text('Clear All (2)'), findsOneWidget);
      await tapSection(t, 'size');
      expect(find.text('CLOTHING SIZES'), findsOneWidget);
      expect(find.text('SHOE SIZES'), findsNothing);
      await t.ensureVisible(find.text('M'));
      await t.tap(find.text('M'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('All Sizes'));
      await t.pumpAndSettle();
      await t.tap(find.text('All Sizes'));
      await t.pumpAndSettle();
      expect(find.text('Clear All (2)'), findsOneWidget);
    },
  );
  testWidgets(
    'missing capabilities and empty/zero-width prices are honest and safe at 200% reduced motion',
    (t) async {
      await openSheet(
        t,
        data: const SearchFacetsModel(
          priceRange: SearchFacetPriceRange(
            currency: 'INR',
            minUnitMinor: 100,
            maxUnitMinor: 100,
          ),
        ),
        scale: 2,
        reduced: true,
      );
      expect(t.widget<RangeSlider>(find.byType(RangeSlider)).onChanged, isNull);
      await tapSection(t, 'rating');
      await t.ensureVisible(find.text('4.5 & above'));
      await t.tap(find.text('4.5 & above'));
      await t.pumpAndSettle();
      expect(find.text('Clear All (0)'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await openSheet(t, data: const SearchFacetsModel());
      expect(find.byType(RangeSlider), findsNothing);
    },
  );
}
