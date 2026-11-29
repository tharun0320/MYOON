import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/core/widgets/app_search_bar.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/features/home/data/models/home_data.dart';
import 'package:wearnow_customer/features/home/data/repositories/home_repository.dart';
import 'package:wearnow_customer/features/home/presentation/providers/home_category_tabs.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/features/home/presentation/widgets/home_categories.dart';
import 'package:wearnow_customer/features/home/presentation/widgets/home_header.dart';
import 'package:wearnow_customer/features/home/presentation/widgets/home_hero.dart';

class ErrorTestHomeRepository implements HomeRepository {
  @override
  Future<HomeData> getHomeData({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async {
    throw Exception('Failed to load home data');
  }
}

Widget createHomeScreenTestWrapper({
  HomeRepository? repository,
  ValueChanged<String>? onOpenFeature,
  VoidCallback? onOpenWishlist,
  ValueChanged<String>? onOpenStore,
  ValueChanged<String>? onOpenCategory,
}) {
  return ProviderScope(
    overrides: [
      if (repository != null)
        homeRepositoryProvider.overrideWithValue(repository),
    ],
    child: MaterialApp(
      home: HomeScreen(
        onOpenFeature: onOpenFeature,
        onOpenWishlist: onOpenWishlist,
        onOpenStore: onOpenStore,
        onOpenCategory: onOpenCategory,
      ),
    ),
  );
}

void main() {
  group('HomeScreen UI & Component Rendering', () {
    testWidgets('renders all major home sections and components cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(createHomeScreenTestWrapper());
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(HomeHeader), findsOneWidget);
      expect(find.text('Set shopping location'), findsOneWidget);
      expect(find.byType(AppSearchBar), findsOneWidget);
      expect(find.text('Search stores, brands & styles...'), findsOneWidget);
      expect(find.byType(HomeHero), findsOneWidget);
      expect(find.byType(HomeCategories), findsOneWidget);

      expect(find.text('Nearby Stores'), findsOneWidget);
      expect(find.byType(StoreCard), findsWidgets);

      expect(find.text('New Arrivals'), findsOneWidget);
      expect(find.byType(ProductCard), findsWidgets);

      expect(tester.takeException(), isNull);
    });

    testWidgets('displays all category tab labels', (tester) async {
      await tester.pumpWidget(createHomeScreenTestWrapper());
      await tester.pumpAndSettle();

      for (final tab in homeCategoryTabs) {
        expect(find.text(tab.label), findsOneWidget);
      }
    });

    testWidgets('switching category tabs updates selected tab', (tester) async {
      await tester.pumpWidget(createHomeScreenTestWrapper());
      await tester.pumpAndSettle();

      final womenswearTab = find.text('Womenswear');
      expect(womenswearTab, findsOneWidget);

      await tester.tap(womenswearTab);
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tapping search bar shows floating snackbar notice', (
      tester,
    ) async {
      await tester.pumpWidget(createHomeScreenTestWrapper());
      await tester.pumpAndSettle();

      await tester.tap(find.byType(AppSearchBar));
      await tester.pump();

      expect(find.text('Search is not available yet'), findsOneWidget);
    });

    testWidgets(
      'tapping store card displays default store unavailable snackbar',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(createHomeScreenTestWrapper());
        await tester.pumpAndSettle();

        final firstStoreCard = find.byType(StoreCard).first;
        await tester.tap(firstStoreCard);
        await tester.pump();

        expect(find.text('Store catalog is not available yet'), findsOneWidget);
      },
    );

    testWidgets(
      'tapping product card displays product details unavailable snackbar',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(createHomeScreenTestWrapper());
        await tester.pumpAndSettle();

        final firstProductCard = find.byType(ProductCard).first;
        await tester.tap(firstProductCard);
        await tester.pump();

        expect(
          find.text('Product details is not available yet'),
          findsOneWidget,
        );
      },
    );

    testWidgets('tapping See all on stores triggers unavailable notice', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(createHomeScreenTestWrapper());
      await tester.pumpAndSettle();

      final seeAllButtons = find.text('See all');
      expect(seeAllButtons, findsWidgets);

      await tester.tap(seeAllButtons.first);
      await tester.pump();

      expect(find.text('Nearby stores is not available yet'), findsOneWidget);
    });

    testWidgets('custom onOpenStore and onOpenWishlist callbacks are invoked', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? openedStoreId;
      var wishlistOpened = false;

      await tester.pumpWidget(
        createHomeScreenTestWrapper(
          onOpenStore: (id) => openedStoreId = id,
          onOpenWishlist: () => wishlistOpened = true,
        ),
      );
      await tester.pumpAndSettle();

      // Tap first store
      await tester.tap(find.byType(StoreCard).first);
      await tester.pumpAndSettle();
      expect(openedStoreId, isNotNull);

      // Heart opens the Wishlist; the bell is gone from the header.
      expect(find.byIcon(LucideIcons.bell), findsNothing);
      await tester.tap(find.byIcon(LucideIcons.heart).first);
      await tester.pumpAndSettle();
      expect(wishlistOpened, isTrue);
    });

    testWidgets('displays error state with retry when data loading fails', (
      tester,
    ) async {
      await tester.pumpWidget(
        createHomeScreenTestWrapper(repository: ErrorTestHomeRepository()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Something went wrong'), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);
    });
  });

  group('Debug Entrypoint to Home Screen', () {
    testWidgets('debug button on LoginScreen navigates to /home', (
      tester,
    ) async {
      await tester.pumpWidget(const ProviderScope(child: CustomerApp()));
      await tester.pumpAndSettle();

      final debugBtn = find.byKey(const Key('debug_explore_home_button'));
      expect(debugBtn, findsOneWidget);

      await tester.tap(debugBtn);
      // The original navigation ring repeats continuously. Advance the entry
      // transition instead of waiting for an intentionally endless animation.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('Set shopping location'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('HomeScreen Responsive Layout & Overflow Robustness', () {
    for (final size in [
      const Size(412, 915), // Pixel 8
      const Size(360, 640), // Standard Android
      const Size(320, 568), // Compact device
    ]) {
      for (final scale in [1.0, 1.5]) {
        testWidgets('renders cleanly at $size with text scale $scale', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = size;
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPhysicalSize);

          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(
                home: MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: const HomeScreen(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(HomeScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
