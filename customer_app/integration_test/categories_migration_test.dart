import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wearnow_customer/main.dart' as entry;
import 'package:wearnow_customer/app/navigation/original_bottom_navigation_bar.dart';
import 'package:wearnow_customer/features/categories/presentation/screens/categories_screen.dart';
import 'package:wearnow_customer/features/categories/presentation/widgets/category_card.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/search/presentation/screens/search_screen.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Pixel 8 Categories Screen WN_UI Migration & Navigation Verification',
    (t) async {
      entry.main();
      await t.pumpAndSettle();

      Future<void> frames() async {
        await t.pump();
        await t.pump(const Duration(milliseconds: 600));
      }

      Future<void> tap(Finder finder) async {
        await t.ensureVisible(finder);
        await frames();
        await t.tap(finder);
        await frames();
      }

      // 1. Enter Home via debug button
      await tap(find.byKey(const Key('debug_explore_home_button')));
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(OriginalBottomNavigationBar), findsOneWidget);

      // Verify bottom nav index is 0
      var bar = t.widget<OriginalBottomNavigationBar>(
        find.byType(OriginalBottomNavigationBar),
      );
      expect(bar.currentIndex, 0);

      // 2. Tap Categories Tab in Bottom Navigation
      await tap(find.byKey(const ValueKey('nav-tab-categories')));
      await frames();

      // 3. Verify CategoriesScreen is visible
      expect(find.byType(CategoriesScreen), findsOneWidget);
      bar = t.widget<OriginalBottomNavigationBar>(
        find.byType(OriginalBottomNavigationBar),
      );
      expect(bar.currentIndex, 1);

      // Verify the six-card featured grid and no store section
      expect(find.byType(CategoryCard), findsNWidgets(6));
      expect(find.text('Women'), findsOneWidget);
      expect(find.textContaining('items'), findsNothing);
      expect(find.text('Explore Categories'), findsOneWidget);
      expect(find.text('Nearby Boutiques'), findsNothing);

      // 4. Tap the Women card -> Search for the Womenswear category
      await tap(find.byKey(const ValueKey('category-card-womenswear')));
      await frames();

      expect(find.byType(SearchScreen), findsOneWidget);
      expect(find.text('Womenswear'), findsWidgets);

      // 5. Back from Search to Categories
      await tap(find.byIcon(Icons.arrow_back_rounded));
      await frames();

      expect(find.byType(CategoriesScreen), findsOneWidget);

      // 6. Switch back to Home
      await tap(find.byKey(const ValueKey('nav-tab-home')));
      await frames();

      expect(find.byType(HomeScreen), findsOneWidget);
      bar = t.widget<OriginalBottomNavigationBar>(
        find.byType(OriginalBottomNavigationBar),
      );
      expect(bar.currentIndex, 0);

      // 7. Switch back to Categories and leave open for review
      await tap(find.byKey(const ValueKey('nav-tab-categories')));
      await frames();

      expect(find.byType(CategoriesScreen), findsOneWidget);
      bar = t.widget<OriginalBottomNavigationBar>(
        find.byType(OriginalBottomNavigationBar),
      );
      expect(bar.currentIndex, 1);
    },
  );
}
