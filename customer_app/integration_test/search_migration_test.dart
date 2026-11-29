import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/app/navigation/original_bottom_navigation_bar.dart';
import 'package:wearnow_customer/core/widgets/app_search_bar.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/search/presentation/screens/search_screen.dart';
import 'package:wearnow_customer/features/search/presentation/providers/search_controller.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Pixel 8 Home Search filters clear and back preserve navigation', (
    t,
  ) async {
    entry.main();
    await t.pumpAndSettle();
    Future<void> frames() async {
      await t.pump();
      await t.pump(const Duration(milliseconds: 800));
    }

    Future<void> tap(Finder finder) async {
      await t.ensureVisible(finder);
      await frames();
      await t.tap(finder);
      await frames();
    }

    await tap(find.byKey(const Key('debug_explore_home_button')));
    expect(find.byType(OriginalBottomNavigationBar), findsOneWidget);
    final home = t.state(find.byType(HomeScreen));
    final homeScroll = find
        .descendant(
          of: find.byType(HomeScreen),
          matching: find.byType(SingleChildScrollView),
        )
        .first;
    final position = t
        .state<ScrollableState>(
          find
              .descendant(of: homeScroll, matching: find.byType(Scrollable))
              .first,
        )
        .position;
    await t.drag(homeScroll, const Offset(0, -40));
    await frames();
    await t.ensureVisible(find.byType(AppSearchBar));
    await frames();
    final offset = position.pixels;
    await t.tap(find.byType(AppSearchBar));
    await frames();
    expect(find.byType(SearchScreen), findsOneWidget);
    expect(find.byType(OriginalBottomNavigationBar), findsNothing);
    final field = find.descendant(
      of: find.byType(AppSearchBar),
      matching: find.byType(TextField),
    );
    expect(t.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    await t.enterText(field, 'silk');
    await frames();
    expect(find.text('SUGGESTIONS'), findsOneWidget);
    await t.testTextInput.receiveAction(TextInputAction.search);
    await frames();
    expect(find.byType(ProductCard), findsWidgets);
    await tap(find.text('Filters'));
    await tap(find.byKey(const ValueKey('accordion-sort')));
    await tap(find.text('Price: Low to High'));
    await tap(find.text('Show Results'));
    final container = ProviderScope.containerOf(
      t.element(find.byType(SearchScreen)),
    );
    final sorted = container
        .read(searchControllerProvider)
        .products
        .map((p) => p.money!.unitMinor)
        .toList();
    expect(sorted, [...sorted]..sort());
    // Android's real IME needs the field reactivated after dismissing a sheet.
    await tap(field);
    await t.enterText(field, 'no-such-garment-xyz');
    await frames();
    expect(
      container.read(searchControllerProvider).queryText,
      'no-such-garment-xyz',
    );
    await t.testTextInput.receiveAction(TextInputAction.search);
    for (var attempt = 0; attempt < 25; attempt++) {
      await t.pump(const Duration(milliseconds: 200));
      final state = container.read(searchControllerProvider);
      if (!state.isProductsLoading &&
          state.queryText == 'no-such-garment-xyz' &&
          find.text('No products match your search').evaluate().isNotEmpty) {
        break;
      }
    }
    final searchState = container.read(searchControllerProvider);
    debugPrint(
      'ANDROID EMPTY CHECK: query=${searchState.queryText}; phase=${searchState.phase}; loading=${searchState.isProductsLoading}; products=${searchState.products.length}; error=${searchState.productsError}',
    );
    expect(find.text('No products match your search'), findsOneWidget);
    await tap(find.byKey(const ValueKey('clear_btn')));
    expect(find.text('RECENT SEARCHES'), findsOneWidget);
    FocusManager.instance.primaryFocus?.unfocus();
    await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    await frames();
    await tap(find.bySemanticsLabel('Go back'));
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(t.state(find.byType(HomeScreen)), same(home));
    expect(position.pixels, closeTo(offset, .1));
    expect(find.byType(OriginalBottomNavigationBar), findsOneWidget);
    expect(container.read(authRepositoryProvider).currentUser, isNull);
    expect(t.takeException(), isNull);
  });
}
