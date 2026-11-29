import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/payments/payment_repository.dart';

void main() {
  test('callback is never proof; deterministic verification is explicitly fictional', () async {
    final repo = OfflinePaymentRepository();
    final a = await repo.initiate(
      quoteId: 'fixture-quote',
      requestId: '00000000-0000-4000-8000-000000000001',
      method: PaymentMethod.upi,
    );
    expect(a.stage, PaymentStage.initiated);
    expect(
      (await repo.clientCallback(a.id)).stage,
      PaymentStage.pendingVerification,
    );
    expect((await repo.refresh(a.id)).isPreview, true);
  });
  test('same UUID retries never start another attempt', () async {
    final r = OfflinePaymentRepository();
    const id = '00000000-0000-4000-8000-000000000001';
    final a = await r.initiate(
      quoteId: 'q',
      requestId: id,
      method: PaymentMethod.card,
    );
    expect(
      (await r.initiate(
        quoteId: 'q',
        requestId: id,
        method: PaymentMethod.card,
      )).id,
      a.id,
    );
    await expectLater(
      r.initiate(quoteId: 'other', requestId: id, method: PaymentMethod.card),
      throwsA(isA<PaymentFailure>()),
    );
  });
}
