import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/features/checkout/presentation/widgets/checkout_sections.dart';
import 'package:wearnow_customer/features/payments/payment_preview_panel.dart';
import 'package:wearnow_customer/features/payments/payment_provider.dart';
import 'package:wearnow_customer/features/payments/payment_repository.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_models.dart';
import 'package:wearnow_customer/features/checkout/presentation/providers/checkout_draft_provider.dart';
import 'package:wearnow_customer/features/auth/data/repositories/preview_auth_repository.dart';
import 'package:wearnow_customer/features/auth/domain/models/auth_user.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';

class _Auth extends PreviewAuthRepository {
  final events = StreamController<AuthUser?>.broadcast(sync: true);
  AuthUser? user;
  @override
  AuthUser? get currentUser => user;
  @override
  Stream<AuthUser?> get authStateChanges => events.stream;
  void change(String? id) {
    user = id == null ? null : AuthUser(id: id);
    events.add(user);
  }
}

void main() {
  test('actual Auth stream account switching clears attempts', () async {
    final auth = _Auth();
    addTearDown(auth.events.close);
    final c = ProviderContainer(
      overrides: [authRepositoryProvider.overrideWithValue(auth)],
    );
    addTearDown(c.dispose);
    final sub = c.listen(paymentPreviewProvider('s'), (_, _) {});
    addTearDown(sub.close);
    await c.read(paymentPreviewProvider('s').future);
    await c.read(paymentPreviewProvider('s').notifier).start(PaymentMethod.upi);
    auth.change('synthetic-A');
    await c.pump();
    expect(await c.read(paymentPreviewProvider('s').future), isNull);
    expect(c.read(paymentRepositoryProvider), isNull);
    auth.change('synthetic-B');
    await c.pump();
    expect(await c.read(paymentPreviewProvider('s').future), isNull);
    auth.change(null);
    await c.pump();
    expect(await c.read(paymentPreviewProvider('s').future), isNull);
  });
  for (final width in [320.0, 412.0]) {
    testWidgets('four methods and unverified callback at ${width}dp', (
      t,
    ) async {
      t.view.physicalSize = Size(width, 850);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final c = ProviderContainer();
      addTearDown(c.dispose);
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            theme: AppTheme.development,
            home: Scaffold(
              body: SingleChildScrollView(
                child: MediaQuery(
                  data: MediaQueryData(
                    textScaler: TextScaler.linear(width == 320 ? 2 : 1),
                  ),
                  child: PaymentPreviewPanel(
                    storeId: 's',
                    draft: const CheckoutDraft(),
                    capabilities: const CheckoutCapabilities(
                      deliveryPreview: true,
                      pickupPreview: false,
                      onlinePaymentPreview: true,
                      cashOnDeliveryPreview: true,
                    ),
                    onSelect: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('UPI'), findsOneWidget);
      expect(find.text('Debit / credit card'), findsOneWidget);
      expect(find.text('Net banking'), findsOneWidget);
      expect(find.text('Cash on Delivery'), findsOneWidget);
      final tiles = t
          .widgetList<CheckoutChoiceTile>(find.byType(CheckoutChoiceTile))
          .toList();
      expect(tiles.take(3).map((e) => e.icon).toSet().length, 3);
      await t.ensureVisible(find.text('UPI'));
      await t.tap(find.text('UPI'));
      await t.pumpAndSettle();
      final selected = t.widget<CheckoutChoiceTile>(
        find.byKey(const Key('checkout-payment-online')),
      );
      expect(selected.selected, true);
      expect(selected.selectionColor, AppColors.secondary);
      await c.read(paymentPreviewProvider('s').notifier).callback();
      await t.pumpAndSettle();
      expect(find.text('Pending backend verification'), findsOneWidget);
      expect(find.textContaining('Fixture amount'), findsNothing);
      expect(find.textContaining('Developer demo only'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
