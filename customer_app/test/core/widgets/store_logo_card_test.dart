import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/core/widgets/store_logo.dart';
import 'package:wearnow_customer/features/home/data/models/home_metadata.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';

StoreModel store({
  String id = 's1',
  String name = 'Test Boutique',
  String? logoUrl,
  bool? isVerified,
  double? distanceKm,
  StoreOpenState? open,
  RatingSummary? rating,
}) => StoreModel(
  id: id,
  name: name,
  imageUrl: '',
  category: 'Boutique',
  address: 'Panagal Park, T. Nagar, Chennai',
  distanceKm: distanceKm,
  logoUrl: logoUrl,
  isVerified: isVerified,
  openStatus: open == null
      ? null
      : StoreOpenStatus(status: open, source: HomeDataSource.demo),
  ratingSummary: rating,
);

Widget host(Widget child, {double width = 280}) => MaterialApp(
  theme: AppTheme.light,
  home: Scaffold(
    body: Center(
      child: SizedBox(width: width, child: child),
    ),
  ),
);

Finder semanticsLabel(String label) => find.byWidgetPredicate(
  (w) => w is Semantics && w.properties.label == label,
);

void main() {
  group('StoreLogo', () {
    testWidgets('missing logo shows the Myoon storefront mark', (t) async {
      await t.pumpWidget(
        const MaterialApp(
          home: Center(child: StoreLogo(logoUrl: null, size: 34)),
        ),
      );
      expect(find.byKey(const ValueKey('store-logo-fallback')), findsOneWidget);
      expect(t.getSize(find.byType(StoreLogo)), const Size.square(34));
    });

    testWidgets('supplied asset logo renders contained, not the mark', (
      t,
    ) async {
      await t.pumpWidget(
        host(
          const StoreLogo(
            logoUrl: 'assets/images/products/kurta_red.jpg',
            size: 52,
          ),
        ),
      );
      final image = t.widget<Image>(find.byType(Image));
      expect(image.fit, BoxFit.contain);
      expect(find.byKey(const ValueKey('store-logo-fallback')), findsNothing);
    });

    testWidgets('failed network logo falls back without an error', (t) async {
      await t.runAsync(() async {
        await t.pumpWidget(
          host(const StoreLogo(logoUrl: 'https://example.invalid/logo.png')),
        );
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await t.pump();
      expect(find.byKey(const ValueKey('store-logo-fallback')), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('StoreCard identity', () {
    testWidgets('logo overlaps the photo lower-left; verified only when true', (
      t,
    ) async {
      await t.pumpWidget(host(StoreCard(store: store(), onTap: () {})));
      expect(find.byKey(const ValueKey('store-logo-s1')), findsOneWidget);
      expect(find.byType(StoreVerifiedBadge), findsNothing);
      final card = t.getRect(find.byKey(const ValueKey('store-card-s1')));
      final cover = t.getRect(find.byType(StoreCardCover));
      final ring = t.getRect(find.byKey(const ValueKey('store-logo-ring-s1')));
      final category = t.getRect(
        find.byKey(const ValueKey('store-category-s1')),
      );
      final name = t.getRect(find.byKey(const ValueKey('store-name-s1')));
      expect(t.getSize(find.byKey(const ValueKey('store-logo-s1'))).width, 52);
      expect(ring.size, const Size.square(60));
      // 14 dp from the card edge inside its 1 dp border.
      expect(ring.left - card.left, 15);
      // Mostly on the photo, hanging 16 dp below it, clear of the category.
      expect(ring.top, greaterThan(cover.top));
      expect(ring.bottom - cover.bottom, 16);
      expect(ring.bottom, lessThanOrEqualTo(category.top));
      // The name starts at the content edge, below, not beside, the logo.
      expect(name.left, closeTo(card.left + 15, .5));
      expect(name.top, greaterThan(ring.bottom));

      await t.pumpWidget(
        host(StoreCard(store: store(isVerified: true), onTap: () {})),
      );
      expect(find.byKey(const ValueKey('store-verified-s1')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Verified store')), findsOneWidget);
    });

    testWidgets('distance badge formats metres/km and hides when missing', (
      t,
    ) async {
      await t.pumpWidget(
        host(StoreCard(store: store(distanceKm: .8), onTap: () {})),
      );
      expect(find.text('800 m away'), findsOneWidget);
      final card = t.getRect(find.byKey(const ValueKey('store-card-s1')));
      final badge = t.getRect(find.byKey(const ValueKey('store-distance-s1')));
      // Bottom-right: 10 dp badge inset inside the 6 dp photo inset and 1 dp
      // card border, clear of the logo on the left.
      expect(card.right - badge.right, 17);
      final cover = t.getRect(find.byType(StoreCardCover));
      expect(cover.bottom - badge.bottom, 10);
      final ring = t.getRect(find.byKey(const ValueKey('store-logo-ring-s1')));
      expect(badge.overlaps(ring), isFalse);
      await t.pumpWidget(
        host(StoreCard(store: store(distanceKm: 2.1), onTap: () {})),
      );
      expect(find.text('2.1 km away'), findsOneWidget);
      await t.pumpWidget(host(StoreCard(store: store(), onTap: () {})));
      expect(find.byKey(const ValueKey('store-distance-s1')), findsNothing);
    });

    testWidgets('open, closed and unknown status', (t) async {
      await t.pumpWidget(
        host(
          StoreCard(
            store: store(open: StoreOpenState.open),
            onTap: () {},
          ),
        ),
      );
      expect(find.text('Open now'), findsOneWidget);
      final card = t.getRect(find.byKey(const ValueKey('store-card-s1')));
      final status = t.getRect(find.byKey(const ValueKey('store-status-s1')));
      expect(card.right - status.right, 17);
      expect(status.top - card.top, 17);
      await t.pumpWidget(
        host(
          StoreCard(
            store: store(open: StoreOpenState.closed),
            onTap: () {},
          ),
        ),
      );
      expect(find.text('Closed'), findsOneWidget);
      await t.pumpWidget(
        host(
          StoreCard(
            store: store(open: StoreOpenState.unknown),
            onTap: () {},
          ),
        ),
      );
      expect(find.byKey(const ValueKey('store-status-s1')), findsNothing);
    });

    testWidgets('rating shows only with reviews; no fabricated 5.0', (t) async {
      await t.pumpWidget(
        host(
          StoreCard(
            store: store(
              rating: const RatingSummary(
                averageRating: 4.9,
                ratingCount: 128,
                source: HomeDataSource.demo,
              ),
            ),
            onTap: () {},
          ),
        ),
      );
      expect(find.byKey(const ValueKey('store-rating-s1')), findsOneWidget);
      await t.pumpWidget(
        host(
          StoreCard(
            store: store(
              rating: const RatingSummary(
                averageRating: 5,
                ratingCount: 0,
                source: HomeDataSource.demo,
              ),
            ),
            onTap: () {},
          ),
        ),
      );
      expect(find.byKey(const ValueKey('store-rating-s1')), findsNothing);
      expect(find.textContaining('5.0'), findsNothing);
      expect(find.text('No reviews yet'), findsOneWidget);
    });

    testWidgets('long names grow the information area at larger text sizes', (
      t,
    ) async {
      final plain = store();
      await t.pumpWidget(host(StoreCard(store: plain, onTap: () {})));
      final normal = t.getSize(find.byType(StoreCard)).height;
      final cover = t.getSize(find.byType(StoreCardCover));
      t.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpWidget(
        host(
          StoreCard(
            store: store(
              name: 'An Exceptionally Long Independent Boutique Name Chennai',
              isVerified: true,
            ),
            onTap: () {},
          ),
        ),
      );
      final name = find.byKey(const ValueKey('store-name-s1'));
      expect(t.renderObject<RenderParagraph>(name).didExceedMaxLines, isFalse);
      expect(t.getSize(find.byType(StoreCard)).height, greaterThan(normal));
      expect(t.getSize(find.byType(StoreCardCover)), cover);
      expect(t.takeException(), isNull);
    });

    testWidgets(
      'rating sits in the category row; the name takes the full width',
      (t) async {
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        // Nearby's 16 dp gutters: 288, 328 and 358 dp cards on 320, 360 and
        // 390 dp phones; 560 dp is the tablet cap.
        for (final width in [288.0, 328.0, 358.0, 560.0]) {
          for (final scale in [1.0, 1.3, 1.5]) {
            final reason = '$width dp at ${scale}x';
            t.platformDispatcher.textScaleFactorTestValue = scale;
            await t.pumpWidget(
              host(
                StoreCard(
                  store: store(
                    name: 'Amethyst Design House',
                    rating: const RatingSummary(
                      averageRating: 4.7,
                      ratingCount: 110,
                      source: HomeDataSource.demo,
                    ),
                  ),
                  onTap: () {},
                  width: double.infinity,
                ),
                width: width,
              ),
            );
            final category = t.getRect(
              find.byKey(const ValueKey('store-category-s1')),
            );
            final rating = t.getRect(
              find.byKey(const ValueKey('store-rating-s1')),
            );
            final nameFinder = find.byKey(const ValueKey('store-name-s1'));
            final name = t.getRect(nameFinder);
            final address = t.getRect(
              find.byKey(const ValueKey('store-address-s1')),
            );
            expect(rating.overlaps(category), isFalse, reason: reason);
            expect(rating.bottom, lessThanOrEqualTo(name.top), reason: reason);
            expect(name.bottom, lessThanOrEqualTo(address.top));
            // No rating column beside the name: card less border and padding.
            expect(
              t.renderObject<RenderParagraph>(nameFinder).constraints.maxWidth,
              width - 2 - 28,
              reason: reason,
            );
            expect(t.getSize(find.byType(StoreCard)).width, width);
            expect(t.takeException(), isNull, reason: reason);
          }
        }
        for (final width in [320.0 - 32, 360.0 - 32]) {
          await t.pumpWidget(
            host(
              StoreCard(store: store(), onTap: () {}),
              width: width,
            ),
          );
          expect(t.takeException(), isNull, reason: '$width');
        }
      },
    );

    testWidgets('sparse and long data lays out without overflow', (t) async {
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      const sparse = StoreModel(
        id: 's1',
        name: 'An Exceptionally Long Independent Boutique Name Chennai',
        imageUrl: '',
        category: 'Contemporary Ethnic, Handloom & Sustainable Couture',
        address:
            'Shop 14, Second Floor, Khader Nawaz Khan Road, Nungambakkam, '
            'Chennai 600006',
        openStatus: StoreOpenStatus(
          status: StoreOpenState.unknown,
          source: HomeDataSource.demo,
        ),
      );
      for (final width in [288.0, 328.0, 358.0]) {
        for (final scale in [1.0, 1.3, 1.5]) {
          final reason = '$width dp at ${scale}x';
          t.platformDispatcher.textScaleFactorTestValue = scale;
          await t.pumpWidget(
            host(
              StoreCard(store: sparse, onTap: () {}, width: width),
              width: width,
            ),
          );
          expect(t.takeException(), isNull, reason: reason);
          expect(find.text('Photo unavailable'), findsOneWidget);
          expect(
            find.byKey(const ValueKey('store-logo-fallback')),
            findsOneWidget,
          );
          expect(find.byKey(const ValueKey('store-status-s1')), findsNothing);
          expect(find.byKey(const ValueKey('store-distance-s1')), findsNothing);
          final category = t.getRect(
            find.byKey(const ValueKey('store-category-s1')),
          );
          final rating = t.getRect(
            find.byKey(const ValueKey('store-no-reviews-s1')),
          );
          expect(rating.overlaps(category), isFalse, reason: reason);
          final card = t.getRect(find.byType(StoreCard));
          final address = t.getRect(
            find.byKey(const ValueKey('store-address-s1')),
          );
          expect(address.bottom, lessThan(card.bottom), reason: reason);
        }
      }
    });

    testWidgets('Home carousel widths show the whole name at larger text', (
      t,
    ) async {
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      // Home cards are (screen - 56) clamped to 260–560 dp: 264, 304 and 337
      // dp on 320, 360 and the owner's 393 dp phone (font scale 1.15).
      for (final width in [264.0, 304.0, 337.0]) {
        for (final scale in [1.0, 1.15, 1.3, 1.5, 2.0]) {
          final reason = '$width dp at ${scale}x';
          t.platformDispatcher.textScaleFactorTestValue = scale;
          await t.pumpWidget(
            host(
              StoreCard(
                store: store(name: 'Amethyst Design House'),
                onTap: () {},
                width: width,
              ),
              width: width,
            ),
          );
          final nameFinder = find.byKey(const ValueKey('store-name-s1'));
          final nameText = t.widget<Text>(nameFinder);
          expect(nameText.maxLines, isNull, reason: reason);
          expect(nameText.overflow, isNot(TextOverflow.ellipsis));
          final paragraph = t.renderObject<RenderParagraph>(nameFinder);
          expect(paragraph.text.toPlainText(), 'Amethyst Design House');
          expect(paragraph.didExceedMaxLines, isFalse, reason: reason);
          final card = t.getRect(find.byType(StoreCard));
          final name = t.getRect(nameFinder);
          expect(card.contains(name.topLeft), isTrue, reason: reason);
          expect(card.contains(name.bottomRight), isTrue, reason: reason);
          // The empty-rating label sits above, never beside, the name.
          final rating = t.getRect(
            find.byKey(const ValueKey('store-no-reviews-s1')),
          );
          expect(rating.bottom, lessThanOrEqualTo(name.top), reason: reason);
          expect(t.getSize(find.byType(StoreCard)).width, width);
          expect(t.takeException(), isNull, reason: reason);
        }
      }
    });

    testWidgets('Home card names wrap only between words', (t) async {
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      const names = [
        'Kalanikethan Studio',
        'Amethyst Design House',
        'Nalli Silks & Contemporary',
        'Moksha Atelier',
      ];
      for (final width in [264.0, 304.0, 337.0]) {
        for (final scale in [1.0, 1.15, 1.3, 2.0]) {
          for (final storeName in names) {
            final reason = '$storeName, $width dp at ${scale}x';
            t.platformDispatcher.textScaleFactorTestValue = scale;
            await t.pumpWidget(
              host(
                StoreCard(
                  store: store(name: storeName),
                  onTap: () {},
                  width: width,
                ),
                width: width,
              ),
            );
            final paragraph = t.renderObject<RenderParagraph>(
              find.byKey(const ValueKey('store-name-s1')),
            );
            final painter = TextPainter(
              text: paragraph.text,
              textDirection: TextDirection.ltr,
              textScaler: paragraph.textScaler,
            )..layout(maxWidth: paragraph.constraints.maxWidth);
            addTearDown(painter.dispose);
            // A single word wider than the whole name column (2x text) cannot
            // wrap cleanly; it must still show in full.
            final fitsWhole = storeName.split(' ').every((word) {
              final w = TextPainter(
                text: TextSpan(text: word, style: paragraph.text.style),
                textDirection: TextDirection.ltr,
                textScaler: paragraph.textScaler,
              )..layout();
              final fits = w.width <= paragraph.constraints.maxWidth;
              w.dispose();
              return fits;
            });
            if (!fitsWhole) {
              expect(scale, 2.0, reason: reason);
              continue;
            }
            for (var i = 0; i < storeName.length; i++) {
              final end = painter.getLineBoundary(TextPosition(offset: i)).end;
              expect(
                end == storeName.length ||
                    storeName[end] == ' ' ||
                    storeName[end - 1] == ' ',
                isTrue,
                reason: '$reason breaks at $end',
              );
            }
            expect(t.takeException(), isNull, reason: reason);
          }
        }
      }
    });
  });

  group('Store badges', () {
    testWidgets('open, closed and distance styles, heights and labels', (
      t,
    ) async {
      await t.pumpWidget(
        host(
          StoreCard(
            store: store(open: StoreOpenState.open, distanceKm: .8),
            onTap: () {},
          ),
        ),
      );
      // Shared semantic status pill: green text on light green.
      final open = t.widget<Text>(find.text('Open now'));
      expect(open.style!.color, AppColors.statusOpen);
      expect(open.style!.fontWeight, FontWeight.w600);
      // Purple distance capsule: Pearl White text, turquoise pin.
      final distance = t.widget<Text>(find.text('800 m away'));
      expect(distance.style!.color, AppColors.surface);
      expect(distance.style!.fontWeight, FontWeight.w600);
      final distanceBox = t.widget<Container>(
        find
            .descendant(
              of: find.byKey(const ValueKey('store-distance-s1')),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(
        (distanceBox.decoration! as BoxDecoration).color,
        AppColors.primary,
      );
      expect(
        t
            .widget<Icon>(
              find.descendant(
                of: find.byKey(const ValueKey('store-distance-s1')),
                matching: find.byType(Icon),
              ),
            )
            .color,
        AppColors.secondary,
      );
      // Turquoise address pin and logo ring.
      expect(
        t
            .widget<Icon>(
              find.descendant(
                of: find
                    .ancestor(
                      of: find.byKey(const ValueKey('store-address-s1')),
                      matching: find.byType(Row),
                    )
                    .first,
                matching: find.byType(Icon),
              ),
            )
            .color,
        AppColors.secondary,
      );
      final ring = t.widget<Container>(
        find.byKey(const ValueKey('store-logo-ring-s1')),
      );
      expect(
        ((ring.decoration! as BoxDecoration).border! as Border).top.color,
        AppColors.secondary,
      );
      for (final key in ['store-status-s1', 'store-distance-s1']) {
        final h = t.getSize(find.byKey(ValueKey(key))).height;
        expect(h, inInclusiveRange(20, 24), reason: key);
      }
      expect(semanticsLabel('Store status: Open now'), findsOneWidget);
      expect(semanticsLabel('Distance: 800 m away'), findsOneWidget);

      await t.pumpWidget(
        host(
          StoreCard(
            store: store(open: StoreOpenState.closed),
            onTap: () {},
          ),
        ),
      );
      expect(
        t.widget<Text>(find.text('Closed')).style!.color,
        AppColors.statusClosed,
      );
      expect(semanticsLabel('Store status: Closed'), findsOneWidget);
    });

    testWidgets('rating is unboxed with gold star and slate count', (t) async {
      await t.pumpWidget(
        host(
          StoreCard(
            store: store(
              rating: const RatingSummary(
                averageRating: 4.7,
                ratingCount: 110,
                source: HomeDataSource.demo,
              ),
            ),
            onTap: () {},
            width: 300,
          ),
          width: 300,
        ),
      );
      expect(find.text('4.7'), findsOneWidget);
      expect(find.text('(110)'), findsOneWidget);
      expect(
        t.widget<Icon>(find.byIcon(Icons.star_rounded)).color,
        AppColors.ratingStar,
      );
      expect(
        t.widget<Text>(find.text('4.7')).style!.color,
        AppColors.textPrimary,
      );
      expect(t.widget<Text>(find.text('(110)')).style!.color, AppColors.slate);
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('store-rating-s1')),
          matching: find.descendant(
            of: find.byType(StoreCardContent),
            matching: find.byType(DecoratedBox),
          ),
        ),
        findsNothing,
      );
    });

    testWidgets('one status pill: semantic text, dot and tint per state', (
      t,
    ) async {
      for (final (state, label, fg, bg) in [
        (
          StoreOpenState.open,
          'Open now',
          AppColors.statusOpen,
          AppColors.statusOpenBg,
        ),
        (
          StoreOpenState.closed,
          'Closed',
          AppColors.statusClosed,
          AppColors.statusClosedBg,
        ),
        (
          StoreOpenState.unknown,
          'Hours unavailable',
          AppColors.statusUnknown,
          AppColors.statusUnknownBg,
        ),
      ]) {
        await t.pumpWidget(host(StoreOpenStatusBadge(openState: state)));
        expect(t.widget<Text>(find.text(label)).style!.color, fg);
        final boxes = t
            .widgetList<Container>(
              find.descendant(
                of: find.byType(StoreOpenStatusBadge),
                matching: find.byType(Container),
              ),
            )
            .map((c) => c.decoration)
            .whereType<BoxDecoration>()
            .toList();
        expect(boxes.first.color, bg, reason: label);
        expect(boxes.first.border, isNull, reason: label);
        expect(boxes.last.shape, BoxShape.circle);
        expect(boxes.last.color, fg, reason: label);
      }
    });
  });
}
