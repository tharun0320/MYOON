import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:wearnow_customer/core/services/share_service.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/widgets/cart_button.dart';
import 'package:wearnow_customer/core/widgets/floating_back_button.dart';
import 'package:wearnow_customer/core/widgets/share_button.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/stores/presentation/providers/store_providers.dart';
import 'package:wearnow_customer/features/stores/presentation/screens/store_details_screen.dart';

class FakeShareService implements ShareService {
  StoreModel? sharedStore;
  String? sharedText;
  String? sharedSubject;
  int callCount = 0;

  @override
  Future<void> shareStore(StoreModel store) async {
    callCount++;
    sharedStore = store;
    final text = formatStoreShareText(store);
    final subject = store.name.trim().isNotEmpty ? store.name.trim() : null;
    await shareText(text, subject: subject);
  }

  @override
  Future<void> shareText(String text, {String? subject}) async {
    sharedText = text;
    sharedSubject = subject;
  }
}

void main() {
  const sampleStore = StoreModel(
    id: 'store-tnagar-01',
    name: 'Nalli Silks Heritage',
    imageUrl: 'https://images.unsplash.com/sample',
    category: 'Silk & Traditional Sarees',
    address: '9 Nageswaran Road, Parthasarathi Puram, T. Nagar, Chennai 600017',
    description: 'Iconic heritage silk emporium in T. Nagar.',
  );

  group('formatStoreShareText', () {
    test('formats store name and address with newline', () {
      final text = formatStoreShareText(sampleStore);
      expect(
        text,
        'Nalli Silks Heritage\n9 Nageswaran Road, Parthasarathi Puram, T. Nagar, Chennai 600017',
      );
      expect(text.contains('http'), isFalse);
    });

    test('handles empty address gracefully without trailing newline', () {
      const storeWithoutAddress = StoreModel(
        id: 'store-no-addr',
        name: 'Boutique Store',
        imageUrl: '',
        category: 'Fashion',
        address: '  ',
      );
      final text = formatStoreShareText(storeWithoutAddress);
      expect(text, 'Boutique Store');
    });

    test('trims whitespace and appends no artificial URLs', () {
      const store = StoreModel(
        id: 'store-whitespace',
        name: '  Kalyan Sarees  ',
        imageUrl: '',
        category: 'Silk',
        address: '  12 Usman Road, Chennai  ',
      );
      final text = formatStoreShareText(store);
      expect(text, 'Kalyan Sarees\n12 Usman Road, Chennai');
      expect(text.contains('http://'), isFalse);
      expect(text.contains('https://'), isFalse);
    });
  });

  group('StoreDetailsScreen Share Button UI and Header', () {
    Widget buildScreen({
      required FakeShareService shareService,
      StoreModel store = sampleStore,
      double textScale = 1.0,
      Size size = const Size(393, 852),
    }) {
      return ProviderScope(
        overrides: [
          shareServiceProvider.overrideWithValue(shareService),
          storeDetailsProvider(store.id).overrideWith((ref) => store),
        ],
        child: MaterialApp(
          theme: AppTheme.development,
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
            ),
            child: StoreDetailsScreen(storeId: store.id),
          ),
        ),
      );
    }

    testWidgets('renders Share button immediately to the left of Cart button', (
      tester,
    ) async {
      final fakeShare = FakeShareService();
      await tester.pumpWidget(buildScreen(shareService: fakeShare));
      await tester.pumpAndSettle();

      final shareFinder = find.byType(ShareButton);
      final cartFinder = find.byType(CartButton);

      expect(shareFinder, findsOneWidget);
      expect(cartFinder, findsOneWidget);

      // Verify Share button is to the left of Cart button
      final shareTopRight = tester.getTopRight(shareFinder);
      final cartTopLeft = tester.getTopLeft(cartFinder);
      expect(shareTopRight.dx, lessThan(cartTopLeft.dx));
      // 8 dp spacing between Share and Cart
      expect(cartTopLeft.dx - shareTopRight.dx, closeTo(8.0, 0.5));

      // Verify FloatingBackButton exists on the left
      final backFinder = find.byType(FloatingBackButton);
      expect(backFinder, findsOneWidget);
      expect(
        tester.getTopLeft(backFinder).dx,
        lessThan(tester.getTopLeft(shareFinder).dx),
      );

      // Verify no white AppBar exists in StoreDetailsScreen
      expect(find.byType(AppBar), findsNothing);

      // Verify Store title is displayed in store information section and not duplicated in header
      expect(find.byKey(const ValueKey('store-profile-name')), findsOneWidget);
      expect(find.text('Nalli Silks Heritage'), findsOneWidget);
    });

    testWidgets('FloatingBackButton matches visual specifications', (
      tester,
    ) async {
      final fakeShare = FakeShareService();
      await tester.pumpWidget(buildScreen(shareService: fakeShare));
      await tester.pumpAndSettle();

      final backButton = tester.widget<FloatingBackButton>(
        find.byType(FloatingBackButton),
      );
      expect(backButton.size, 42.0);
      expect(backButton.iconSize, 20.0);
      expect(backButton.color, AppColors.secondary);

      final containerFinder = find.descendant(
        of: find.byType(FloatingBackButton),
        matching: find.byType(Container),
      );
      expect(containerFinder, findsOneWidget);

      final container = tester.widget<Container>(containerFinder);
      final decoration = container.decoration as BoxDecoration;
      expect(decoration.shape, BoxShape.circle);
      expect(decoration.color, AppColors.surface);
      expect(decoration.border, Border.all(color: AppColors.border));

      final iconFinder = find.descendant(
        of: find.byType(FloatingBackButton),
        matching: find.byIcon(LucideIcons.arrowLeft),
      );
      expect(iconFinder, findsOneWidget);
    });

    testWidgets('Share button matches Cart button visual specifications', (
      tester,
    ) async {
      final fakeShare = FakeShareService();
      await tester.pumpWidget(buildScreen(shareService: fakeShare));
      await tester.pumpAndSettle();

      final shareButton = tester.widget<ShareButton>(find.byType(ShareButton));
      expect(shareButton.size, 42.0);
      expect(shareButton.iconSize, 20.0);
      expect(shareButton.color, AppColors.secondary);

      // Find circular container inside ShareButton
      final containerFinder = find.descendant(
        of: find.byType(ShareButton),
        matching: find.byType(Container),
      );
      expect(containerFinder, findsOneWidget);

      final container = tester.widget<Container>(containerFinder);
      final decoration = container.decoration as BoxDecoration;
      expect(decoration.shape, BoxShape.circle);
      expect(decoration.color, AppColors.surface);
      expect(decoration.border, Border.all(color: AppColors.border));

      // Verify share icon
      final iconFinder = find.descendant(
        of: find.byType(ShareButton),
        matching: find.byIcon(LucideIcons.share2),
      );
      expect(iconFinder, findsOneWidget);
    });

    testWidgets('tapping Share button calls ShareService with store metadata', (
      tester,
    ) async {
      final fakeShare = FakeShareService();
      await tester.pumpWidget(buildScreen(shareService: fakeShare));
      await tester.pumpAndSettle();

      expect(fakeShare.callCount, 0);

      await tester.tap(find.byType(ShareButton));
      await tester.pumpAndSettle();

      expect(fakeShare.callCount, 1);
      expect(fakeShare.sharedStore?.id, 'store-tnagar-01');
      expect(fakeShare.sharedStore?.name, 'Nalli Silks Heritage');
      expect(
        fakeShare.sharedText,
        'Nalli Silks Heritage\n9 Nageswaran Road, Parthasarathi Puram, T. Nagar, Chennai 600017',
      );
      expect(fakeShare.sharedSubject, 'Nalli Silks Heritage');
    });

    testWidgets('tapping Cart button preserves preview notification behavior', (
      tester,
    ) async {
      final fakeShare = FakeShareService();
      await tester.pumpWidget(buildScreen(shareService: fakeShare));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(CartButton));
      await tester.pumpAndSettle();

      expect(
        find.text('Shopping cart is unavailable in this frontend preview.'),
        findsOneWidget,
      );
      expect(fakeShare.callCount, 0);
    });

    testWidgets(
      'handles very long store names and text scale 2.0x without overflow',
      (tester) async {
        const longNameStore = StoreModel(
          id: 'store-long-01',
          name: 'A Very Long Store Name For A Royal Heritage Boutique In Chennai With Many Words',
          imageUrl: '',
          category: 'Silk',
          address: 'Chennai',
        );
        final fakeShare = FakeShareService();

        // Test on narrow screen with 2.0x text scale
        await tester.pumpWidget(
          buildScreen(
            shareService: fakeShare,
            store: longNameStore,
            textScale: 2.0,
            size: const Size(320, 600),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(ShareButton), findsOneWidget);
        expect(find.byType(CartButton), findsOneWidget);
      },
    );
  });
}
