import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/orders/data/stage3_orders_repository.dart';
import 'package:wearnow_customer/features/orders/presentation/providers/orders_provider.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/order_details_screen.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_list_entry.dart';

void main() {
  for (final fail in [false, true]) {
    testWidgets(
      'preview cancellation confirmation and ${fail ? 'retry' : 'success'}',
      (t) async {
        final repo = Stage3OrdersRepository(failNextCancellation: fail);
        await t.pumpWidget(
          ProviderScope(
            overrides: [sampleOrdersRepositoryProvider.overrideWithValue(repo)],
            child: MaterialApp(
              theme: AppTheme.development,
              home: const MediaQuery(
                data: MediaQueryData(disableAnimations: true),
                child: OrderDetailsScreen(
                  orderId: 'MY-PREVIEW-001',
                  previewSamples: true,
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.scrollUntilVisible(find.text('Cancel Order'), 250);
        await t.tap(find.text('Cancel Order'));
        await t.pumpAndSettle();
        expect(
          t.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );
        await t.tap(find.text('Ordered by mistake'));
        await t.pumpAndSettle();
        await t.tap(find.text('Continue'));
        await t.pumpAndSettle();
        await t.tap(find.widgetWithText(FilledButton, 'Confirm cancellation'));
        await t.pumpAndSettle();
        if (fail) {
          expect(
            find.textContaining('Preview request failed.'),
            findsOneWidget,
          );
          expect((await repo.getOrders()).first.status, OrderListStatus.placed);
          await t.tap(
            find.widgetWithText(FilledButton, 'Confirm cancellation'),
          );
          await t.pumpAndSettle();
        }
        expect(find.text('Order cancelled · preview'), findsOneWidget);
        await t.tap(find.text('Done'));
        await t.pumpAndSettle();
        expect(
          (await repo.getOrders()).first.status,
          OrderListStatus.cancelled,
        );
        expect(t.takeException(), isNull);
      },
    );
  }
}
