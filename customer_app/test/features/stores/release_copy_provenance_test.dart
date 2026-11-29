import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/home/data/models/store_model.dart';
import 'package:wearnow_customer/features/home/presentation/widgets/home_header.dart';
import 'package:wearnow_customer/features/stores/presentation/widgets/store_information.dart';

// Stage 3 phone acceptance: release builds showed preview-only copy over live
// data. These tests pin the copy to the actual data source.
void main() {
  StoreModel store({bool demo = false}) => StoreModel(
    id: 'test-store',
    name: 'TEST ONLY Store',
    imageUrl: '',
    category: '',
    address: '1 Test Street, Chennai',
    isDemoData: demo,
  );

  Future<void> pump(WidgetTester t, StoreModel s, {bool? preview}) =>
      t.pumpWidget(
        MaterialApp(
          theme: AppTheme.development,
          home: Scaffold(
            body: SingleChildScrollView(
              child: preview == null
                  ? StoreInformation(store: s)
                  : StoreInformation(store: s, previewCatalog: preview),
            ),
          ),
        ),
      );

  const previewDemo =
      'Frontend preview · sample store information, distances and status · no live inventory';
  const previewPlain = 'Frontend preview · no live inventory';
  const liveDemo = 'Demonstration store · sample store information and status';

  testWidgets('live demo store is labelled demonstration, not preview', (
    t,
  ) async {
    await pump(t, store(demo: true), preview: false);
    expect(find.text(liveDemo), findsOneWidget);
    expect(find.textContaining('Frontend preview'), findsNothing);
    expect(find.textContaining('no live inventory'), findsNothing);
  });

  testWidgets('live non-demo store shows no provenance disclaimer', (t) async {
    await pump(t, store(), preview: false);
    expect(
      find.byKey(const ValueKey('store-profile-provenance')),
      findsNothing,
    );
    expect(find.textContaining('Frontend preview'), findsNothing);
  });

  testWidgets('preview catalog keeps the original preview copy', (t) async {
    await pump(t, store(demo: true), preview: true);
    expect(find.text(previewDemo), findsOneWidget);
    await pump(t, store(), preview: true);
    expect(find.text(previewPlain), findsOneWidget);
  });

  testWidgets('default constructor preserves previous behaviour', (t) async {
    await pump(t, store(demo: true));
    expect(find.text(previewDemo), findsOneWidget);
  });

  testWidgets('Home cart button label does not claim a local preview', (
    t,
  ) async {
    final semantics = t.ensureSemantics();
    await t.pumpWidget(
      const MaterialApp(
        home: ProviderScope(child: Scaffold(body: HomeHeader())),
      ),
    );
    await t.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp(r'^Shopping Cart, 0 items$')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp('local preview')), findsNothing);
    semantics.dispose();
  });
}
