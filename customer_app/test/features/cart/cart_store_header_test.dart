import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/core/widgets/store_logo.dart';
import 'package:wearnow_customer/features/cart/domain/cart_models.dart';
import 'package:wearnow_customer/features/cart/domain/cart_preview_policy.dart';
import 'package:wearnow_customer/features/cart/presentation/widgets/cart_store_header.dart';
import 'package:wearnow_customer/features/home/data/models/home_metadata.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';
import 'package:wearnow_customer/features/products/domain/models/product_details.dart';

void main() {
  late CartLine original;
  setUpAll(() async {
    const repo = PreviewProductRepository(PreviewHomeRepository());
    final details = (await repo.getById('prod-chennai-01'))!;
    original = CartPreviewPolicy.resolve(
      details.product.id,
      details,
      const CartOptions(size: 'M', color: 'Red'),
    );
  });

  StoreCart cart({
    StoreOpenStatus? status,
    double? distance,
    bool? legacyOpen,
    String? logoUrl,
  }) {
    final details = original.details;
    return StoreCart(
      storeId: original.selection.storeId,
      lines: [
        original.copyWith(
          details: ProductDetails(
            listing: details.listing,
            variants: details.variants,
            store: StoreModel(
              id: original.selection.storeId,
              name: 'Test boutique',
              imageUrl: '',
              category: '',
              address: '',
              distanceKm: distance,
              isOpen: legacyOpen,
              openStatus: status,
              logoUrl: logoUrl,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> mount(
    WidgetTester t,
    StoreCart value, {
    VoidCallback? onClear,
  }) => t.pumpWidget(
    MaterialApp(
      theme: AppTheme.development,
      home: Scaffold(
        body: CartStoreHeader(
          cart: value,
          busy: false,
          onClear: onClear ?? () {},
        ),
      ),
    ),
  );

  StoreOpenState? badge(WidgetTester t) {
    final found = find.byType(StoreOpenStatusBadge);
    return found.evaluate().isEmpty
        ? null
        : t.widget<StoreOpenStatusBadge>(found).openState;
  }

  testWidgets('shows the store logo (or the storefront fallback)', (t) async {
    await mount(t, cart(logoUrl: 'https://cdn.invalid/logo.png'));
    expect(
      t.widget<StoreLogo>(find.byType(StoreLogo)).logoUrl,
      'https://cdn.invalid/logo.png',
    );
    await mount(t, cart());
    expect(t.widget<StoreLogo>(find.byType(StoreLogo)).logoUrl, isNull);
    expect(find.byType(StoreLogo), findsOneWidget);
  });

  testWidgets('only supplied supported status shows the approved pill', (
    t,
  ) async {
    for (final source in [HomeDataSource.demo, HomeDataSource.verified]) {
      await mount(
        t,
        cart(
          status: StoreOpenStatus(status: StoreOpenState.open, source: source),
          distance: .8,
        ),
      );
      expect(badge(t), StoreOpenState.open);
      expect(find.text('800 m'), findsOneWidget);
    }
  });

  testWidgets(
    'unknown, missing and unsourced status never fabricate opening hours',
    (t) async {
      for (final status in [
        null,
        const StoreOpenStatus(status: StoreOpenState.open),
        const StoreOpenStatus(
          status: StoreOpenState.unknown,
          source: HomeDataSource.demo,
        ),
      ]) {
        await mount(t, cart(status: status, legacyOpen: true));
        expect(badge(t), isNull);
      }
    },
  );

  testWidgets('closed status; clearing lives in a distinct options menu', (
    t,
  ) async {
    var cleared = 0;
    await mount(
      t,
      cart(
        status: const StoreOpenStatus(
          status: StoreOpenState.closed,
          source: HomeDataSource.demo,
        ),
      ),
      onClear: () => cleared++,
    );
    expect(badge(t), StoreOpenState.closed);
    // No trash icon in the header: the per-item remove stays the only one.
    expect(find.byTooltip('Empty store cart'), findsNothing);
    final menu = find.byTooltip('Store cart options');
    final target = find.descendant(
      of: find.byKey(const Key('cart-store-menu')),
      matching: find.byType(IconButton),
    );
    expect(t.getSize(target).shortestSide, greaterThanOrEqualTo(48));
    await t.tap(menu);
    await t.pumpAndSettle();
    await t.tap(find.text('Clear store cart'));
    await t.pumpAndSettle();
    expect(cleared, 1);
  });
}
