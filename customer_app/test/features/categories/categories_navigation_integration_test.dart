import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/app/navigation/original_bottom_navigation_bar.dart';
import 'package:wearnow_customer/features/categories/presentation/screens/categories_screen.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/search/presentation/screens/search_screen.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> openHome(WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: CustomerApp()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('debug_explore_home_button')),
    );
    await tester.tap(find.byKey(const Key('debug_explore_home_button')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  group('Categories Navigation & Integration Flow', () {
    testWidgets('Home to Categories tab switching and back retains state', (
      tester,
    ) async {
      await openHome(tester);
      expect(find.byType(HomeScreen), findsOneWidget);

      // Verify bottom nav is at index 0 (Home)
      var bar = tester.widget<OriginalBottomNavigationBar>(
        find.byType(OriginalBottomNavigationBar),
      );
      expect(bar.currentIndex, 0);

      // Tap Categories tab
      await tester.tap(find.byKey(const ValueKey('nav-tab-categories')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // CategoriesScreen is now visible
      expect(find.byType(CategoriesScreen), findsOneWidget);
      bar = tester.widget<OriginalBottomNavigationBar>(
        find.byType(OriginalBottomNavigationBar),
      );
      expect(bar.currentIndex, 1);

      // Tap Home tab
      await tester.tap(find.byKey(const ValueKey('nav-tab-home')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // HomeScreen is visible again
      expect(find.byType(HomeScreen), findsOneWidget);
      bar = tester.widget<OriginalBottomNavigationBar>(
        find.byType(OriginalBottomNavigationBar),
      );
      expect(bar.currentIndex, 0);
    });

    testWidgets('Tapping a category opens Search filtered by its catalog id', (
      tester,
    ) async {
      await openHome(tester);

      // Navigate to Categories
      await tester.tap(find.byKey(const ValueKey('nav-tab-categories')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(CategoriesScreen), findsOneWidget);

      // Tap the Women card; Search receives the stable category id
      await tester.tap(find.byKey(const ValueKey('category-card-womenswear')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // SearchScreen should now be open
      expect(find.byType(SearchScreen), findsOneWidget);

      final search = tester.widget<SearchScreen>(find.byType(SearchScreen));
      expect(search.initialCategoryId, 'cat-womenswear');
      await tester.pump(const Duration(milliseconds: 500));
      // Structured filter: removable chip, no free-text query.
      expect(find.text('Category: Women'), findsOneWidget);
      expect(find.text('Womenswear'), findsNothing);
      expect(find.byType(ProductCard), findsWidgets);

      // Press back
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Back on Categories
      expect(find.byType(CategoriesScreen), findsOneWidget);
    });
  });
}
