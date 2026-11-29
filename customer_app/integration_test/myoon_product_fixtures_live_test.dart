import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wearnow_customer/core/config/supabase_config.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/home/data/repositories/supabase_home_repository.dart';
import 'package:wearnow_customer/features/search/data/repositories/supabase_search_repository.dart';
import 'package:wearnow_customer/features/categories/data/repositories/supabase_categories_repository.dart';
import 'package:wearnow_customer/features/products/data/repositories/supabase_product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_selection_controller.dart';
import 'package:wearnow_customer/features/products/presentation/screens/product_details_screen.dart';
import 'package:wearnow_customer/features/products/presentation/widgets/product_gallery.dart';
import 'package:wearnow_customer/features/products/presentation/widgets/product_shopping_actions.dart';

/// The labelled DEV FIXTURE products on hosted wearnow-customer-dev
/// (supabase/proposals/data_hosted_dev_product_fixtures.sql, owner-approved
/// 7 Nov 2026), read live with the publishable key and no session. Run on the
/// emulator with the private dev config plus MYOON_PRODUCT_BACKEND=true.
const _red =
    'https://lwjkngivfhgkliqiucwv.supabase.co/storage/v1/object/public/dev-fixture-images/product-details/devfx-midi-dress-red-edited-v1.png';
const _blue =
    'https://lwjkngivfhgkliqiucwv.supabase.co/storage/v1/object/public/dev-fixture-images/product-details/devfx-midi-dress-blue-edited-v1.png';
const _smokeOnly = bool.fromEnvironment('MYOON_FIXTURE_SMOKE_ONLY');
const _capture = bool.fromEnvironment('MYOON_FIXTURE_SCREENSHOTS');
const _deadline = Duration(seconds: 20);

void _step(String message) =>
    debugPrintSynchronously('MYOON_FIXTURE: $message');

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  _step('test entry registered (smoke=$_smokeOnly, screenshots=$_capture)');
  testWidgets('hosted fixtures drive variants, photos, stock and chart', (
    tester,
  ) async {
    _step('runner entered; validating development configuration');
    const config = SupabaseDevelopmentConfig.environment();
    config.validate();
    expect(config.projectRef, 'lwjkngivfhgkliqiucwv');
    expect(ProductBackendConfig.enabled, isTrue);
    _step('initializing Supabase');
    await tester.runAsync(() async {
      await Supabase.initialize(
        url: config.url,
        publishableKey: config.publishableKey,
        debug: false,
      ).timeout(
        _deadline,
        onTimeout: () {
          throw TimeoutException('Supabase initialization did not complete');
        },
      );
    });
    _step(
      'Supabase ready; session present='
      '${Supabase.instance.client.auth.currentSession != null}',
    );
    final repository = SupabaseProductRepository.client(
      Supabase.instance.client,
    );

    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    Future<void> waitFor(Finder target, String description) async {
      final timer = Stopwatch()..start();
      while (target.evaluate().isEmpty && timer.elapsed < _deadline) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 250)),
        );
        await tester.pump(const Duration(milliseconds: 125));
      }
      expect(target, findsWidgets, reason: '$description within $_deadline');
    }

    Future<void> open(String id) async {
      _step('mount Product Details for $id');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [productRepositoryProvider.overrideWithValue(repository)],
          child: MaterialApp(
            theme: AppTheme.light,
            home: ProductDetailsScreen(productId: id),
          ),
        ),
      );
      await waitFor(find.byType(ProductGallery), 'details loaded for $id');
      // Default selection is posted after the first data frame. Render the
      // provider update before asserting the color-specific gallery.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      _step('PASS Product Details rendered for $id');
    }

    ProductSelectionState selection(String id) => ProviderScope.containerOf(
      tester.element(find.byType(ProductDetailsScreen)),
    ).read(productSelectionProvider(id));
    List<String> gallery() =>
        tester.widget<ProductGallery>(find.byType(ProductGallery)).images;
    int? price() => tester
        .widget<ProductShoppingActions>(find.byType(ProductShoppingActions))
        .money
        ?.unitMinor;
    Future<void> tap(String key) async {
      final target = find.byKey(ValueKey(key));
      await tester.ensureVisible(target);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(target);
      await settle();
    }

    var converted = false;
    Future<void> shot(String name) async {
      if (!_capture) return;
      _step('capture $name');
      if (!converted) {
        await tester.runAsync(
          () => binding.convertFlutterSurfaceToImage().timeout(_deadline),
        );
        converted = true;
      }
      await tester.pump(const Duration(milliseconds: 300));
      final frames = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => binding.scheduleFrame(),
      );
      try {
        await tester.runAsync(
          () => binding.takeScreenshot(name).timeout(_deadline),
        );
      } finally {
        frames.cancel();
      }
      expect(tester.takeException(), isNull, reason: name);
    }

    Future<void> photo(String color, String url) async {
      expect(gallery(), [url]);
      await waitFor(
        find.descendant(
          of: find.byType(ProductGallery),
          matching: find.byWidgetPredicate(
            (widget) => widget is RawImage && widget.image != null,
          ),
        ),
        '$color approved fixture image decoded on screen',
      );
      expect(find.text('Image unavailable'), findsNothing);
      expect(find.text('1/1'), findsOneWidget);
      _step('PASS $color approved image decoded; gallery at first page');
      final vertical = find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first;
      tester.state<ScrollableState>(vertical).position.jumpTo(0);
      await tester.pump(const Duration(milliseconds: 250));
    }

    const dress = 'devfx-dress-red-blue';
    _step('requesting live dress by ID');
    final liveDress = await tester.runAsync(
      () => repository.getById(dress).timeout(_deadline),
    );
    expect(liveDress?.product.id, dress);
    expect(liveDress?.store?.name, 'MYOON Dev Fixture Store');
    _step('PASS live dress RPC returned approved development fixture');
    await open(dress);
    expect((selection(dress).size, selection(dress).color), ('S', 'Red'));
    expect(gallery(), [_red]);
    expect(price(), 249900);
    _step('PASS default S/Red, ₹2,499');
    if (_smokeOnly) return;
    await photo('Red', _red);
    await shot('01_dress_default_s_red');

    await tap('color-Blue');
    expect(selection(dress).color, 'Blue');
    await photo('Blue', _blue);
    expect(price(), 259900);
    _step('PASS switching color updates gallery and variant price to ₹2,599');
    await shot('02_dress_s_blue_price');

    await tap('color-Red');
    await photo('Red restored', _red);
    expect(price(), 249900);
    await shot('02b_dress_red_restored');

    // Critical acceptance (color-first): Red + L is sold out; tapping it
    // keeps Red, S, the Red photo and the price.
    InkWell sizeTile(String size) =>
        tester.widget<InkWell>(find.byKey(ValueKey('size-$size')));
    expect(sizeTile('S').onTap, isNotNull);
    expect(sizeTile('M').onTap, isNotNull);
    expect(sizeTile('L').onTap, isNull);
    expect(
      find.bySemanticsLabel(RegExp(r'^Size L, sold out in Red')),
      findsOneWidget,
    );
    await tap('size-L');
    expect((selection(dress).size, selection(dress).color), ('S', 'Red'));
    expect(gallery(), [_red]);
    expect(price(), 249900);
    _step('PASS Red stays selected; sold-out L ignored');
    await shot('03_red_sizes_l_sold_out');

    // Blue + M is sold out; tapping it keeps Blue, S and the Blue photo.
    await tap('color-Blue');
    expect((selection(dress).size, selection(dress).color), ('S', 'Blue'));
    expect(sizeTile('M').onTap, isNull);
    expect(sizeTile('L').onTap, isNotNull);
    expect(
      find.bySemanticsLabel(RegExp(r'^Size M, sold out in Blue')),
      findsOneWidget,
    );
    await tap('size-M');
    expect((selection(dress).size, selection(dress).color), ('S', 'Blue'));
    expect(gallery(), [_blue]);
    expect(price(), 259900);
    _step('PASS Blue stays selected; sold-out M ignored');
    await shot('03a_blue_sizes_m_sold_out');

    // L/Blue is valid; Red cannot keep L, so S is chosen; then Red M.
    await tap('size-L');
    expect((selection(dress).size, selection(dress).color), ('L', 'Blue'));
    await tap('color-Red');
    expect((selection(dress).size, selection(dress).color), ('S', 'Red'));
    await tap('size-M');
    expect((selection(dress).size, selection(dress).color), ('M', 'Red'));
    expect(gallery(), [_red]);
    _step('PASS color changes keep or reselect a valid size');

    final actions = tester.widget<ProductShoppingActions>(
      find.byType(ProductShoppingActions),
    );
    expect(actions.checkoutAvailable, isFalse);
    expect(actions.onBuyPreview, isNull);
    expect(liveDress!.reviews, isEmpty);
    expect(liveDress.sampleReviews, isEmpty);
    _step('PASS checkout unavailable and no fabricated reviews');

    await tester.ensureVisible(
      find.byKey(const ValueKey('product-store-card')),
    );
    await settle();
    expect(find.text('MYOON Dev Fixture Store'), findsWidgets);
    await shot('03b_dress_store_and_selection');
    final dressScroll = find
        .descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Description & Fabric Care'),
      180,
      maxScrolls: 15,
      scrollable: dressScroll,
    );
    await settle();
    await shot('03c_dress_description');
    if (find.text('Read More').evaluate().isNotEmpty) {
      await tester.ensureVisible(find.text('Read More'));
      await tester.tap(find.text('Read More'));
      await settle();
    }
    await shot('03d_dress_expanded_attributes');
    await tester.scrollUntilVisible(
      find.text('Explore Similar Styles'),
      180,
      maxScrolls: 15,
      scrollable: dressScroll,
    );
    await settle();
    await shot('03e_dress_tags');
    tester
        .state<ScrollableState>(dressScroll)
        .position
        .jumpTo(
          tester.state<ScrollableState>(dressScroll).position.maxScrollExtent,
        );
    await settle();
    expect(find.text('No reviews yet'), findsWidgets);
    expect(find.text('Helpful'), findsNothing);
    await shot('03f_dress_reviews_purchase_actions');

    const tote = 'devfx-tote-plain';
    await open(tote);
    expect(find.byKey(const ValueKey('product-no-options')), findsOneWidget);
    _step('PASS tote has no configurable options');
    await shot('04_tote_no_options');

    const kurta = 'devfx-kurta-sized';
    await open(kurta);
    expect(selection(kurta).size, 'S');
    final description = liveDress.description;
    expect(description, isNotEmpty);
    final kurtaDetails = await tester.runAsync(
      () => repository.getById(kurta).timeout(_deadline),
    );
    expect(kurtaDetails?.description, isNotEmpty);
    expect(kurtaDetails?.fabricCare, isNotEmpty);
    expect(
      find.bySemanticsLabel(RegExp(r'^Size XL, sold out')),
      findsOneWidget,
    );
    await tap('product-size-guide-link');
    expect(
      find.byKey(const ValueKey('product-size-guide-chart')),
      findsOneWidget,
    );
    expect(find.textContaining('MYOON development fixture'), findsOneWidget);
    _step('PASS sourced Size Guide opens');
    await shot('05_kurta_size_guide_source');
    await tester.tap(find.byTooltip('Close size guide'));
    await tester.pump(const Duration(milliseconds: 300));
    final descriptionText = find.textContaining(kurtaDetails!.description!);
    await tester.scrollUntilVisible(
      descriptionText,
      180,
      maxScrolls: 15,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(descriptionText, findsOneWidget);
    expect(find.textContaining(kurtaDetails.fabricCare!), findsOneWidget);
    _step('PASS live description and fabric/care attributes rendered');
    await shot('06_kurta_description_attributes');
    _step('checking live Home, Search and Categories repositories');
    await tester.runAsync(() async {
      final client = Supabase.instance.client;
      final home = await SupabaseHomeRepository.client(client)
          .getHomeData()
          .timeout(_deadline);
      expect(home.featuredProducts, isNotEmpty);
      expect(
        home.featuredProducts.any((p) => p.id.startsWith('devfx-')),
        isFalse,
      );
      final search = await SupabaseSearchRepository.client(client)
          .searchProducts(search: 'DEV FIXTURE')
          .timeout(_deadline);
      expect(search.products.any((p) => p.id == dress), isTrue);
      final categories = await SupabaseCategoriesRepository.client(client)
          .getCategories()
          .timeout(_deadline);
      expect(categories, hasLength(6));
    });
    _step('PASS live Home, Search and Categories remain available');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
