import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/widgets/app_search_bar.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/home/data/models/home_metadata.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/products/data/fixtures/catalog_product_details_fixtures.dart';
import 'package:wearnow_customer/features/search/presentation/widgets/search_filter_sheet.dart';
import 'package:wearnow_customer/features/stores/data/repositories/preview_store_repository.dart';
import 'package:wearnow_customer/features/stores/presentation/screens/store_details_screen.dart';
import 'package:wearnow_customer/features/stores/presentation/widgets/store_information.dart';

void main() {
  StoreModel record({
    double? distance,
    String address = '',
    String? description,
    HomeDataSource? source,
  }) => StoreModel(
    id: 'test-store',
    name: 'Test store',
    imageUrl: '',
    category: '',
    address: address,
    distanceKm: distance,
    description: description,
    descriptionSource: source,
  );

  Future<void> info(
    WidgetTester t,
    StoreModel store, {
    double scale = 1,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.development,
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: SingleChildScrollView(child: StoreInformation(store: store)),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  test('optional description provenance round-trips and preview copy comes from repository', () async {
    const repository = PreviewStoreRepository(PreviewHomeRepository());
    final first = (await repository.getById('store-tnagar-01'))!;
    final second = (await repository.getById('store-nungam-02'))!;
    expect(first.description, isNotEmpty);
    expect(second.description, isNot(first.description));
    expect(first.descriptionSource, HomeDataSource.demo);
    final decoded = StoreModel.fromJson(first.toJson());
    expect(decoded.description, first.description);
    expect(decoded.descriptionSource, HomeDataSource.demo);
    expect(record().toJson().containsKey('description'), isFalse);
  });

  testWidgets(
    'metric distance, dot and full address keep distinct inline styles',
    (t) async {
      await info(
        t,
        record(
          distance: .8,
          address: 'Panagal Park, T. Nagar, Chennai',
          description: 'Development catalog description.',
          source: HomeDataSource.demo,
        ),
      );
      final location = find.byKey(const ValueKey('store-profile-location'));
      final text = t.widget<Text>(location);
      expect(
        text.textSpan!.toPlainText(),
        '800 m away  •  Panagal Park, T. Nagar, Chennai',
      );
      final spans = (text.textSpan as TextSpan).children!
          .cast<TextSpan>()
          .toList();
      expect(spans.first.style!.fontWeight, FontWeight.w600);
      expect(spans.first.style!.color, AppColors.textPrimary);
      expect(text.style!.fontFamily, 'PlusJakartaSans');
      expect(text.style!.color, AppColors.textBody);
      expect(
        t.widget<Icon>(find.byIcon(Icons.location_on_outlined)).color,
        AppColors.secondary,
      );
      final paragraph = find.byKey(const ValueKey('store-profile-description'));
      expect(
        t.widget<Text>(paragraph).data,
        startsWith('Sample description · '),
      );
      expect(t.widget<Text>(paragraph).maxLines, isNull);
      expect(
        t.getRect(paragraph).top - t.getRect(location).bottom,
        closeTo(10, .1),
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'missing and whitespace metadata has no orphan dot or generic paragraph',
    (t) async {
      await info(t, record(description: '  ', address: '  '));
      expect(
        find.byKey(const ValueKey('store-profile-location')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('store-profile-description')),
        findsNothing,
      );
      await info(t, record(distance: 2.1));
      expect(
        t
            .widget<Text>(find.byKey(const ValueKey('store-profile-location')))
            .textSpan!
            .toPlainText(),
        '2.1 km away',
      );
      await info(t, record(distance: double.nan, address: 'Supplied address'));
      expect(
        t
            .widget<Text>(find.byKey(const ValueKey('store-profile-location')))
            .textSpan!
            .toPlainText(),
        'Supplied address',
      );
    },
  );

  testWidgets(
    'long supplied address and description wrap at 320px and 2x text',
    (t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await info(
        t,
        record(
          distance: 2.1,
          address: 'Khader Nawaz Khan Road, Nungambakkam, Chennai',
          description: 'A supplied paragraph for this test record that wraps naturally without clipping or a fixed line count.',
        ),
        scale: 2,
      );
      final location = t.widget<Text>(
        find.byKey(const ValueKey('store-profile-location')),
      );
      expect(location.maxLines, isNull);
      final paragraph = t.widget<Text>(
        find.byKey(const ValueKey('store-profile-description')),
      );
      expect(paragraph.data, isNot(startsWith('Sample description')));
      expect(paragraph.textAlign, TextAlign.left);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'approved lavender trigger aligns with search and counts only applied product filters',
    (t) async {
      t.view.physicalSize = const Size(412, 915);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.development,
            home: const StoreDetailsScreen(storeId: 'store-nungam-02'),
          ),
        ),
      );
      await t.runAsync(() async {
        await precacheImage(
          const AssetImage(CatalogProductDetailsFixtures.redPhoto),
          t.element(find.byType(Scaffold)),
        );
      });
      await t.pumpAndSettle();
      final button = find.byWidgetPredicate(
        (w) => w is IconButton && w.tooltip == 'Filter catalog',
      );
      await t.scrollUntilVisible(
        button,
        160,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await t.pumpAndSettle();
      final widget = t.widget<IconButton>(button);
      expect(t.getSize(button), const Size(48, 48));
      expect(
        widget.style!.backgroundColor!.resolve({}),
        AppColors.lavenderTint,
      );
      expect(
        (widget.style!.shape!.resolve(
          {},
        ) as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(16),
      );
      expect(
        t.getCenter(button).dy,
        closeTo(t.getCenter(find.byType(AppSearchBar)).dy, .1),
      );
      final badge = find.descendant(of: button, matching: find.byType(Badge));
      expect(t.widget<Badge>(badge).isLabelVisible, isFalse);
      final sliders = t.widget<Icon>(
        find.descendant(of: button, matching: find.byType(Icon)),
      );
      expect(sliders.size, 20);
      expect(sliders.color, AppColors.secondary);
      await t.tap(button);
      await t.pumpAndSettle();
      expect(find.byType(SearchFilterSheet), findsOneWidget);
      final minimum = find.byKey(const ValueKey('price-Minimum'));
      await t.ensureVisible(minimum);
      await t.pumpAndSettle();
      await t.enterText(minimum, '3000');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await t.tap(find.text('Show Results'));
      await t.pumpAndSettle();
      expect(t.widget<Badge>(badge).isLabelVisible, isTrue);
      expect((t.widget<Badge>(badge).label as Text).data, '1');
      final products = t.widgetList<ProductCard>(find.byType(ProductCard));
      expect(products, isNotEmpty);
      expect(
        products.every((p) => p.data.product.store.id == 'store-nungam-02'),
        isTrue,
      );
      expect(products.single.data.product.id, 'prod-chennai-01');
      expect(t.takeException(), isNull);
    },
  );
}
