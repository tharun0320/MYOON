import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/widgets/centered_page_header.dart';
import 'package:wearnow_customer/core/widgets/cart_button.dart';
import 'package:wearnow_customer/features/categories/presentation/widgets/categories_header.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';

void main() {
  testWidgets(
    'Orders matches Categories normal header height and title style/center',
    (t) async {
      await t.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Column(
                children: [
                  const CategoriesHeader(),
                  const CenteredPageHeader(title: 'My Orders', showCart: true),
                  CenteredPageHeader(title: 'Order Details', onBack: () {}),
                ],
              ),
            ),
          ),
        ),
      );
      final reference = t.getSize(find.byType(CategoriesHeader));
      expect(t.getSize(find.byType(CartButton).last), const Size(42, 42));
      expect(
        t.getCenter(find.byType(CartButton).last).dx,
        t.view.physicalSize.width / t.view.devicePixelRatio - 37,
      );
      final categoriesText = t.widget<Text>(find.text('Categories'));
      for (final title in ['My Orders', 'Order Details']) {
        final header = find.ancestor(
          of: find.text(title),
          matching: find.byType(CenteredPageHeader),
        );
        expect(t.getSize(header).height, reference.height);
        expect(t.getCenter(find.text(title)).dx, t.getCenter(header).dx);
        expect(t.widget<Text>(find.text(title)).style, categoriesText.style);
      }
      expect(
        t.getCenter(find.text('Categories')).dy -
            t.getTopLeft(find.byType(CategoriesHeader)).dy,
        t.getCenter(find.text('My Orders')).dy -
            t.getTopLeft(find.byType(CenteredPageHeader).first).dy,
      );
      expect(
        t.getSize(find.byTooltip('Back to Orders')).width,
        greaterThanOrEqualTo(48),
      );
    },
  );
  for (final scale in [1.0, 1.5, 2.0, 3.0]) {
    testWidgets('balanced 320dp headers at $scale text', (t) async {
      t.view.physicalSize = const Size(320, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        ProviderScope(
          overrides: [cartTotalQuantityProvider.overrideWithValue(12)],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Column(
                  children: [
                    const CenteredPageHeader(
                      title: 'My Orders',
                      showCart: true,
                    ),
                    CenteredPageHeader(title: 'Order Details', onBack: () {}),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(t.takeException(), isNull);
      for (final title in ['My Orders', 'Order Details']) {
        expect(t.getCenter(find.text(title)).dx, 160);
      }
      final title = t.getRect(find.text('My Orders'));
      final cart = t.getRect(find.byType(CartButton));
      expect(title.right, lessThanOrEqualTo(cart.left));
      expect(find.text('9+'), findsOneWidget);
      expect(MediaQuery.textScalerOf(t.element(find.text('9+'))).scale(10), 10);
      expect(
        t.getRect(find.text('9+')).left,
        greaterThanOrEqualTo(title.right),
      );
    });
  }
  testWidgets('live shared badge changes and default cart action navigates', (
    t,
  ) async {
    final container = ProviderContainer(
      overrides: [cartTotalQuantityProvider.overrideWithValue(3)],
    );
    addTearDown(container.dispose);
    final router = GoRouter(
      initialLocation: '/orders',
      routes: [
        GoRoute(
          path: '/orders',
          builder: (_, _) => const Scaffold(
            body: CenteredPageHeader(title: 'My Orders', showCart: true),
          ),
        ),
        GoRoute(
          path: '/cart',
          builder: (_, _) => const Scaffold(body: Text('Cart destination')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    expect(find.text('3'), findsOneWidget);
    container.updateOverrides([cartTotalQuantityProvider.overrideWithValue(7)]);
    await t.pump();
    expect(find.text('7'), findsOneWidget);
    expect(find.text('3'), findsNothing);
    await t.tap(find.byType(CartButton));
    await t.pumpAndSettle();
    expect(find.text('Cart destination'), findsOneWidget);
  });
}
