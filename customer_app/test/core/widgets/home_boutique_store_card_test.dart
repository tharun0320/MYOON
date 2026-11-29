import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/widgets/home_network_media.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/features/home/data/fixtures/home_preview_fixtures.dart';
import 'package:wearnow_customer/features/home/data/models/home_metadata.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';

void main() {
  final store = HomePreviewFixtures.stores.first;

  Future<void> card(
    WidgetTester t,
    StoreModel data, {
    double width = 280,
    double scale = 1,
    VoidCallback? onTap,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: SingleChildScrollView(
              child: StoreCard(
                store: data,
                width: width,
                onTap: onTap ?? () {},
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    'rectangular store card preserves image, badges, hierarchy and tap',
    (t) async {
      var tapped = false;
      // 337 dp: the Home carousel width on the owner's 393 dp phone.
      await card(t, store, width: 337, onTap: () => tapped = true);

      // Verify StoreCard width and image height
      final cardSize = t.getSize(find.byType(StoreCard));
      expect(cardSize.width, 337);

      final coverSize = t.getSize(find.byType(StoreCardCover));
      // Landscape photo inset 6 dp inside the card's 1 dp border.
      expect(coverSize, const Size(337 - 14, 140));

      expect(
        t.widget<HomeNetworkMedia>(find.byType(HomeNetworkMedia)).url,
        store.imageUrl,
      );

      // Verify badges inside image section
      expect(find.text('Open now'), findsOneWidget);
      expect(find.text('800 m away'), findsOneWidget);

      final status = t.getRect(
        find.byKey(ValueKey('store-status-${store.id}')),
      );
      final distance = t.getRect(
        find.byKey(ValueKey('store-distance-${store.id}')),
      );
      // Status top-right, distance bottom-right.
      expect(status.top, lessThan(distance.top));
      expect(status.right, closeTo(distance.right, .5));

      // Verify white information section below image
      final infoSize = t.getSize(find.byType(StoreCardContent));
      expect(infoSize.height, greaterThan(0));

      expect(find.text(store.category.toUpperCase()), findsOneWidget);
      expect(find.text('4.9'), findsOneWidget);
      expect(find.text('(128)'), findsOneWidget);
      expect(find.text(store.name), findsOneWidget);
      expect(find.text(store.address), findsOneWidget);

      final category = t.getRect(
        find.byKey(ValueKey('store-category-${store.id}')),
      );
      final rating = t.getRect(
        find.byKey(ValueKey('store-rating-${store.id}')),
      );
      final address = t.getRect(
        find.byKey(ValueKey('store-address-${store.id}')),
      );
      final name = t.getRect(find.byKey(ValueKey('store-name-${store.id}')));
      // Category and rating share the row above the name and address.
      expect(rating.left, greaterThan(category.right));
      expect(rating.bottom, lessThanOrEqualTo(name.top));
      expect(name.bottom, lessThanOrEqualTo(address.top));

      // The full name can wrap. The address retains its original treatment.
      expect(
        t
            .renderObject<RenderParagraph>(find.text(store.name))
            .didExceedMaxLines,
        isFalse,
      );
      expect(t.widget<Text>(find.text(store.address)).maxLines, 2);
      expect(
        t.widget<Text>(find.text(store.address)).overflow,
        TextOverflow.ellipsis,
      );

      // Tap triggers callback
      await t.tap(find.byType(StoreCard));
      await t.pumpAndSettle();
      expect(tapped, isTrue);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'missing or untrusted status/rating never invents an open or rating claim',
    (t) async {
      for (final source in [null, HomeDataSource.unknown]) {
        await card(
          t,
          StoreModel(
            id: 'unknown',
            name: 'Unknown boutique',
            imageUrl: '',
            category: 'Boutique',
            address: 'Chennai',
            isOpen: true,
            rating: 4.9,
            reviewCount: 100,
            ratingSummary: RatingSummary(
              averageRating: 4.9,
              ratingCount: 100,
              source: source,
            ),
            openStatus: StoreOpenStatus(
              status: StoreOpenState.open,
              source: source,
            ),
          ),
        );
        expect(find.text('Open now'), findsNothing);
        expect(find.text('4.9'), findsNothing);
        expect(
          find.byKey(const ValueKey('store-distance-unknown')),
          findsNothing,
        );
        expect(find.text('Photo unavailable'), findsOneWidget);
      }
    },
  );

  testWidgets(
    'supplied verified closed state is shown without preview labeling',
    (t) async {
      await card(
        t,
        const StoreModel(
          id: 'closed',
          name: 'Closed boutique',
          imageUrl: '',
          category: 'Boutique',
          address: 'Chennai',
          openStatus: StoreOpenStatus(
            status: StoreOpenState.closed,
            source: HomeDataSource.verified,
          ),
        ),
      );
      expect(find.text('Closed'), findsOneWidget);
      expect(find.byKey(const ValueKey('store-rating-closed')), findsNothing);
    },
  );

  testWidgets(
    'Home carousel displays a near full-width card with the next card peeking (26dp on 412dp screen)',
    (t) async {
      t.view.physicalSize = const Size(412, 915);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);

      String? opened;
      await t.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: HomeScreen(onOpenStore: (id) => opened = id),
          ),
        ),
      );
      await t.pumpAndSettle();

      final carousel = find.byKey(const ValueKey('home-stores-carousel'));
      await t.ensureVisible(carousel);
      await t.pumpAndSettle();

      final firstCard = find.byKey(ValueKey('store-card-${store.id}'));
      // First card starts at 16 (padding) and is 412 - 56 = 356 wide.
      final firstRect = t.getRect(firstCard);
      expect(firstRect.left, 16);
      expect(firstRect.width, 356);

      // Second card starts at 16 + 356 + 14 = 386
      final secondCard = find.byKey(
        ValueKey('store-card-${HomePreviewFixtures.stores[1].id}'),
      );
      final secondRect = t.getRect(secondCard);
      expect(secondRect.left, 386);
      // Visible width on 412 screen = 412 - 386 = 26dp
      expect(412 - secondRect.left, 26);

      // Tapping forwards store id
      await t.tap(firstCard);
      await t.pumpAndSettle();
      expect(opened, store.id);

      // Drag carousel scrolls
      await t.drag(carousel, const Offset(-370, 0));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
  );
}
