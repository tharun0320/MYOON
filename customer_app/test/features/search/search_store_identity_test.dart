import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/widgets/store_logo.dart';
import 'package:wearnow_customer/features/home/data/models/home_metadata.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/search/domain/models/search_suggestion_model.dart';
import 'package:wearnow_customer/features/search/presentation/widgets/search_suggestions_view.dart';

void main() {
  const store = StoreModel(
    id: 'store-x',
    name: 'Sample Brand Store',
    imageUrl: '',
    category: 'Sportswear',
    address: 'Anna Nagar, Chennai',
    distanceKm: 1.2,
    openStatus: StoreOpenStatus(
      status: StoreOpenState.closed,
      source: HomeDataSource.demo,
    ),
    ratingSummary: RatingSummary(
      averageRating: 4.6,
      ratingCount: 31,
      source: HomeDataSource.demo,
    ),
  );
  const item = SearchSuggestionItem(
    kind: SuggestionKind.store,
    label: 'Sample Brand Store',
    store: store,
    action: SuggestionAction(
      type: SuggestionActionType.store,
      storeId: 'store-x',
    ),
  );

  Widget view({
    ValueChanged<String>? onOpenStore,
    required void Function(SearchSuggestionItem) onSelect,
  }) => MaterialApp(
    home: Scaffold(
      body: SearchSuggestionsView(
        query: 'sample',
        suggestions: const [item],
        isLoading: false,
        onSelect: onSelect,
        onSubmitDirect: (_) {},
        onOpenStore: onOpenStore,
      ),
    ),
  );

  testWidgets('store suggestion shows logo, location, rating and status', (
    t,
  ) async {
    String? opened;
    await t.pumpWidget(
      view(onOpenStore: (id) => opened = id, onSelect: (_) {}),
    );
    expect(find.byKey(const ValueKey('store-logo-store-x')), findsOneWidget);
    expect(find.byType(StoreLogo), findsOneWidget);
    expect(find.text('Anna Nagar, Chennai · 1.2 km away'), findsOneWidget);
    expect(find.text('Closed'), findsOneWidget);
    expect(find.textContaining('4.6'), findsOneWidget);
    expect(find.byType(StoreVerifiedBadge), findsNothing);
    await t.tap(find.byKey(const ValueKey('search-store-store-x')));
    expect(opened, 'store-x');
  });

  testWidgets('without a Store Details callback the row keeps store search', (
    t,
  ) async {
    SearchSuggestionItem? selected;
    await t.pumpWidget(view(onSelect: (s) => selected = s));
    await t.tap(find.byKey(const ValueKey('search-store-store-x')));
    expect(selected, same(item));
  });
}
