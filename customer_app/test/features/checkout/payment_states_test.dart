import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wearnow_customer/features/payments/payment_repository.dart';
import 'package:wearnow_customer/features/payments/payment_provider.dart';
import 'package:wearnow_customer/features/orders/presentation/providers/orders_access_provider.dart';

void main() {
  for (final scenario in PaymentScenario.values) {
    test('deterministic ${scenario.name} lifecycle', () async {
      final repo = OfflinePaymentRepository(scenario: scenario);
      var a = await repo.initiate(
        quoteId: 'q',
        requestId: '00000000-0000-4000-8000-000000000001',
        method: PaymentMethod.upi,
      );
      final seen = <PaymentStage>{a.stage};
      for (var i = 0; i < 5; i++) {
        a = await repo.refresh(a.id);
        seen.add(a.stage);
      }
      expect(
        seen,
        contains(switch (scenario) {
          PaymentScenario.success => PaymentStage.verifiedSuccess,
          PaymentScenario.failure => PaymentStage.failed,
          PaymentScenario.cancellation => PaymentStage.customerCancelled,
          PaymentScenario.timeout => PaymentStage.timedOut,
          PaymentScenario.refund => PaymentStage.refunded,
        }),
      );
      expect(a.amount.unitMinor, 160000);
    });
  }
  test('COD never becomes paid or refunded', () async {
    final r = OfflinePaymentRepository(scenario: PaymentScenario.refund);
    final a = await r.initiate(
      quoteId: 'q',
      requestId: '00000000-0000-4000-8000-000000000001',
      method: PaymentMethod.cod,
    );
    expect((await r.refresh(a.id)).stage, PaymentStage.codSelected);
  });
  test('late callback cannot promote cancellation', () async {
    final r = OfflinePaymentRepository();
    final a = await r.initiate(
      quoteId: 'q',
      requestId: '00000000-0000-4000-8000-000000000001',
      method: PaymentMethod.card,
    );
    await r.cancel(a.id);
    expect(
      (await r.clientCallback(a.id)).stage,
      PaymentStage.customerCancelled,
    );
  });
  test('preview gate clears account state and disables repository', () async {
    final c = ProviderContainer(
      overrides: [paymentPreviewAllowedProvider.overrideWithValue(true)],
    );
    addTearDown(c.dispose);
    final sub = c.listen(paymentPreviewProvider('s'), (_, _) {});
    addTearDown(sub.close);
    await c.read(paymentPreviewProvider('s').future);
    await c
        .read(paymentPreviewProvider('s').notifier)
        .start(PaymentMethod.card);
    expect(c.read(paymentPreviewProvider('s')).value, isNotNull);
    c.updateOverrides([paymentPreviewAllowedProvider.overrideWithValue(false)]);
    await c.pump();
    expect(c.read(paymentRepositoryProvider), isNull);
    expect(await c.read(paymentPreviewProvider('s').future), isNull);
  });
  test('signed-in scope never receives a preview repository', () {
    final c = ProviderContainer(
      overrides: [ordersPreviewAllowedProvider.overrideWithValue(false)],
    );
    addTearDown(c.dispose);
    expect(c.read(paymentRepositoryProvider), isNull);
  });
}
