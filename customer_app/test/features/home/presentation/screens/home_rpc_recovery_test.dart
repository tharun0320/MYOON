import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wearnow_customer/core/errors/app_error.dart';
import 'package:wearnow_customer/core/widgets/product_card.dart';
import 'package:wearnow_customer/core/widgets/store_card.dart';
import 'package:wearnow_customer/features/home/data/fixtures/home_preview_fixtures.dart';
import 'package:wearnow_customer/features/home/data/repositories/home_repository.dart';
import 'package:wearnow_customer/features/home/data/repositories/supabase_home_repository.dart';
import 'package:wearnow_customer/features/home/presentation/providers/home_controller.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';

// Deterministic RPC transport fixtures only; never installed in application code.
final payload = HomePreviewFixtures.initialHomeData.toJson();

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final (failure, kind) in <(HomeRpc, AppErrorKind)>[
    (
      (_, _) async => throw const SocketException('private host'),
      AppErrorKind.offline,
    ),
    ((_, _) => Completer<Object?>().future, AppErrorKind.timeout),
    (
      (_, _) async => throw const PostgrestException(
        message: 'private SQL',
        code: 'PGRST202',
      ),
      AppErrorKind.serviceUnavailable,
    ),
    (
      (_, _) async =>
          throw const PostgrestException(message: 'private SQL', code: '500'),
      AppErrorKind.serverFailure,
    ),
    ((_, _) async => {'error': 'private SQL'}, AppErrorKind.malformedResponse),
  ]) {
    testWidgets('RPC ${kind.name} shows safe error and button retries once', (
      t,
    ) async {
      var healthy = false;
      var calls = 0;
      final repo = SupabaseHomeRepository((fn, params) {
        calls++;
        return healthy ? Future.value(payload) : failure(fn, params);
      }, timeout: const Duration(milliseconds: 50));
      await t.pumpWidget(
        ProviderScope(
          overrides: [homeRepositoryProvider.overrideWithValue(repo)],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text(AppError(kind).title), findsOneWidget);
      expect(find.textContaining('private'), findsNothing);
      expect(calls, 1, reason: 'all sections share one RPC');
      healthy = true;
      await t.tap(find.text('Try Again'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Try Again'), findsNothing);
      expect(find.byType(StoreCard), findsWidgets);
      expect(find.byType(ProductCard), findsWidgets);
      expect(calls, 2);
      expect(t.takeException(), isNull);
    });
  }

  for (final section in ['categories', 'nearbyStores', 'featuredProducts']) {
    testWidgets('RPC empty $section keeps usable sections', (t) async {
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            homeRepositoryProvider.overrideWithValue(
              SupabaseHomeRepository((_, _) async => {...payload, section: []}),
            ),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Try Again'), findsNothing);
      expect(
        find.byType(StoreCard),
        section == 'nearbyStores' ? findsNothing : findsWidgets,
      );
      expect(
        find.byType(ProductCard),
        section == 'featuredProducts' ? findsNothing : findsWidgets,
      );
      expect(t.takeException(), isNull);
    });
  }

  test(
    'RPC rapid filters ignore stale responses and disposal ignores completion',
    () async {
      final pending = <String?, Completer<Object?>>{};
      var calls = 0;
      final container = ProviderContainer(
        overrides: [
          homeRepositoryProvider.overrideWithValue(
            SupabaseHomeRepository((_, params) {
              calls++;
              return (pending[params['p_fashion_group'] as String?] =
                      Completer<Object?>())
                  .future;
            }),
          ),
        ],
      );
      container.listen(homeControllerProvider, (_, _) {});
      await Future<void>.delayed(Duration.zero);
      final controller = container.read(homeControllerProvider.notifier);
      final duplicate = controller.refresh();
      expect(calls, 1);
      controller.selectCategory('womenswear');
      controller.selectCategory('menswear');
      expect(calls, 3);
      pending['menswear']!.complete({
        ...payload,
        'nearbyStores': [],
        'featuredProducts': [],
      });
      await Future<void>.delayed(Duration.zero);
      pending['womenswear']!.complete(payload);
      pending[null]!.complete(payload);
      await duplicate;
      expect(
        container.read(homeControllerProvider).selectedCategoryId,
        'menswear',
      );
      expect(container.read(homeControllerProvider).nearbyStores, isEmpty);
      expect(container.read(homeControllerProvider).trendingProducts, isEmpty);
      final late = controller.refresh();
      container.dispose();
      pending['menswear']!.complete(payload);
      await late;
    },
  );
}
