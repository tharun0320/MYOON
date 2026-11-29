import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/widgets/store_logo.dart';
import 'package:wearnow_customer/core/models/product_card_data.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/cart/domain/cart_models.dart';
import 'package:wearnow_customer/features/cart/domain/cart_preview_policy.dart';
import 'package:wearnow_customer/features/cart/presentation/widgets/cart_boutique_switcher.dart';
import 'package:wearnow_customer/features/home/data/models/product_model.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';
import 'package:wearnow_customer/features/products/domain/models/product_details.dart';

void main() {
  late StoreCart moksha;
  late StoreCart longName;
  const longBoutique =
      'An exceptionally long boutique name for layout verification across a narrow display';

  setUpAll(() async {
    const repo = PreviewProductRepository(PreviewHomeRepository());
    final kurta = (await repo.getById('prod-chennai-01'))!;
    final jacket = (await repo.getById('prod-chennai-02'))!;
    moksha = StoreCart(
      storeId: kurta.product.store.id,
      lines: [
        CartPreviewPolicy.resolve(
          kurta.product.id,
          kurta,
          const CartOptions(color: 'Red', size: 'M'),
        ).copyWith(quantity: 2),
      ],
    );
    final jacketLine = CartPreviewPolicy.resolve(
      jacket.product.id,
      jacket,
      const CartOptions(size: 'M'),
    );
    longName = StoreCart(
      storeId: jacket.product.store.id,
      lines: [
        jacketLine.copyWith(
          details: ProductDetails(
            listing: jacket.listing,
            variants: jacket.variants,
            store: StoreModel(
              id: jacket.product.store.id,
              name: longBoutique,
              imageUrl: '',
              category: '',
              address: '',
            ),
          ),
        ),
      ],
    );
  });

  StoreCart createStoreCart(String id, String name, int items) {
    final originalDetails = moksha.lines.first.details;
    final updatedProduct = originalDetails.product.copyWith(
      store: StoreSnippet(id: id, name: name),
    );
    final updatedListing = ProductCardData.fromCatalog(updatedProduct);
    final updatedDetails = ProductDetails(
      listing: updatedListing,
      variants: originalDetails.variants,
      store: StoreModel(
        id: id,
        name: name,
        imageUrl: '',
        category: '',
        address: '',
      ),
    );
    return StoreCart(
      storeId: id,
      lines: [
        moksha.lines.first.copyWith(quantity: items, details: updatedDetails),
      ],
    );
  }

  Future<void> mount(
    WidgetTester t, {
    List<StoreCart>? stores,
    String? initialSelectedId,
    double scale = 1,
    bool busy = false,
  }) async {
    final list = stores ?? [moksha, longName];
    final selected = ValueNotifier<String>(
      initialSelectedId ?? list.first.storeId,
    );
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.development,
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: ValueListenableBuilder<String>(
                  valueListenable: selected,
                  builder: (context, selectedId, _) {
                    return CartBoutiqueSwitcher(
                      stores: list,
                      selectedStoreId: selectedId,
                      busy: busy,
                      onSelected: (id) => selected.value = id,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Color? pillColor(WidgetTester t, String storeId) {
    final pill = find.ancestor(
      of: find.byKey(ValueKey('cart-store-$storeId')),
      matching: find.byType(AnimatedContainer),
    );
    return (t.widget<AnimatedContainer>(pill.first).decoration
            as BoxDecoration?)
        ?.color;
  }

  testWidgets('compact Your Stores row: names, counts, logos, 48 dp targets', (
    t,
  ) async {
    await mount(t);
    expect(find.text('Your Stores'), findsOneWidget);
    expect(find.text('2 stores ·'), findsOneWidget);
    expect(find.text('3 items'), findsOneWidget);
    expect(find.text(longBoutique), findsOneWidget);
    final first = find.byKey(ValueKey('cart-store-${moksha.storeId}'));
    final second = find.byKey(ValueKey('cart-store-${longName.storeId}'));
    expect(t.getSize(first).height, greaterThanOrEqualTo(48));
    expect(t.getSize(second).height, greaterThanOrEqualTo(48));
    // One row: both pills share a top edge.
    expect(t.getRect(first).top, t.getRect(second).top);
    for (final pill in [first, second]) {
      expect(
        find.descendant(of: pill, matching: find.byType(StoreLogo)),
        findsOneWidget,
      );
    }
    // Per-store counts (2 and 1) roll inside the pill badges.
    expect(
      find.descendant(of: first, matching: find.text('2')),
      findsOneWidget,
    );
    expect(pillColor(t, moksha.storeId), AppColors.lavenderTint);
    expect(pillColor(t, longName.storeId), AppColors.surface);
    expect(find.bySemanticsLabel('${moksha.name}, 2 items'), findsOneWidget);
    await t.tap(second);
    await t.pumpAndSettle();
    expect(pillColor(t, longName.storeId), AppColors.lavenderTint);
    expect(pillColor(t, moksha.storeId), AppColors.surface);
    expect(t.takeException(), isNull);
  });

  testWidgets('the whole switcher stays compact (under 120 dp tall)', (
    t,
  ) async {
    await mount(t);
    final switcher = find.byKey(const Key('cart-store-switcher'));
    expect(t.getSize(switcher).height, lessThan(120));
  });

  testWidgets('three stores are all selectable in the row', (t) async {
    await mount(
      t,
      stores: [
        moksha,
        longName,
        createStoreCart('store-3', 'Aura Boutique', 3),
      ],
    );
    expect(find.text('3 stores ·'), findsOneWidget);
    expect(find.text('6 items'), findsOneWidget);
    final third = find.byKey(const ValueKey('cart-store-store-3'));
    await t.ensureVisible(third);
    await t.pumpAndSettle();
    await t.tap(third);
    await t.pumpAndSettle();
    expect(pillColor(t, 'store-3'), AppColors.lavenderTint);
  });

  testWidgets('ten stores scroll horizontally in one compact row', (t) async {
    final tenStores = List.generate(
      10,
      (i) => createStoreCart('store-${i + 1}', 'Boutique ${i + 1}', i + 1),
    );
    await mount(t, stores: tenStores, initialSelectedId: 'store-1');
    expect(find.text('10 stores ·'), findsOneWidget);
    expect(find.text('55 items'), findsOneWidget);
    final tenth = find.byKey(const ValueKey('cart-store-store-10'));
    await t.scrollUntilVisible(
      tenth,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('cart-store-switcher')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.tap(tenth);
    await t.pumpAndSettle();
    expect(pillColor(t, 'store-10'), AppColors.lavenderTint);
    expect(
      t.getSize(find.byKey(const Key('cart-store-switcher'))).height,
      lessThan(120),
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('single store has no boutique switcher content', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CartBoutiqueSwitcher(
            stores: [moksha],
            selectedStoreId: moksha.storeId,
            busy: false,
            onSelected: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('Your Stores'), findsNothing);
    expect(find.byKey(ValueKey('cart-store-${moksha.storeId}')), findsNothing);
  });

  for (final width in [280.0, 320.0, 412.0, 800.0]) {
    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets('long boutique fits $width dp at ${scale}x text', (t) async {
        t.view.physicalSize = Size(width, 1000);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        await mount(t, scale: scale);
        expect(find.text(longBoutique), findsOneWidget);
        expect(
          find.byKey(ValueKey('cart-store-${longName.storeId}')),
          findsOneWidget,
        );
        expect(t.takeException(), isNull);
      });
    }
  }
}
