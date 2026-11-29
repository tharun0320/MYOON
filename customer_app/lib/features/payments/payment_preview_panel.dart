import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../checkout/domain/checkout_models.dart';
import '../checkout/presentation/providers/checkout_draft_provider.dart';
import '../checkout/presentation/widgets/checkout_sections.dart';
import 'payment_repository.dart';
import 'payment_provider.dart';

class PaymentPreviewPanel extends ConsumerWidget {
  const PaymentPreviewPanel({
    super.key,
    required this.storeId,
    required this.draft,
    required this.capabilities,
    required this.onSelect,
  });
  final String storeId;
  final CheckoutDraft draft;
  final CheckoutCapabilities capabilities;
  final ValueChanged<CheckoutPaymentMethod> onSelect;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attempt = ref.watch(paymentPreviewProvider(storeId));
    final allowed = ref.watch(paymentPreviewAllowedProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Offline payment preview · no money, orders or refunds are processed',
          style: TextStyle(color: AppColors.textBody, fontSize: 12),
        ),
        for (final method in PaymentMethod.values) ...[
          const SizedBox(height: 8),
          CheckoutChoiceTile(
            key: Key(switch (method) {
              PaymentMethod.upi => 'checkout-payment-online',
              PaymentMethod.cod => 'checkout-payment-cashOnDelivery',
              _ => 'payment-method-${method.name}',
            }),
            title: switch (method) {
              PaymentMethod.upi => 'UPI',
              PaymentMethod.card => 'Debit / credit card',
              PaymentMethod.netBanking => 'Net banking',
              PaymentMethod.cod => 'Cash on Delivery',
            },
            subtitle: 'Preview only',
            icon: switch (method) {
              PaymentMethod.upi => Icons.qr_code_2,
              PaymentMethod.card => Icons.credit_card,
              PaymentMethod.netBanking => Icons.account_balance_outlined,
              PaymentMethod.cod => Icons.payments_outlined,
            },
            selectionColor: AppColors.secondary,
            selectionFill: AppColors.secondary.withValues(alpha: .07),
            enabled:
                allowed &&
                capabilities.allowsPayment(
                  draft.fulfillment ?? FulfillmentMethod.homeDelivery,
                  method == PaymentMethod.cod
                      ? CheckoutPaymentMethod.cashOnDelivery
                      : CheckoutPaymentMethod.online,
                ) &&
                draft.fulfillment == FulfillmentMethod.homeDelivery,
            selected: attempt.asData?.value?.method == method,
            onTap: () {
              if (ref.read(paymentPreviewProvider(storeId)).isLoading) return;
              onSelect(
                method == PaymentMethod.cod
                    ? CheckoutPaymentMethod.cashOnDelivery
                    : CheckoutPaymentMethod.online,
              );
              ref.read(paymentPreviewProvider(storeId).notifier).start(method);
            },
          ),
        ],
        if (attempt.isLoading)
          const Padding(
            padding: EdgeInsets.all(12),
            child: LinearProgressIndicator(
              semanticsLabel: 'Loading payment preview',
            ),
          ),
        if (attempt.hasError)
          TextButton(
            onPressed: () =>
                ref.read(paymentPreviewProvider(storeId).notifier).retry(),
            child: const Text('Retry preview · same request'),
          ),
        if (attempt.asData?.value case final a?)
          CheckoutCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  switch (a.stage) {
                    PaymentStage.initiated => 'Initiating payment',
                    PaymentStage.awaitingAction => 'Awaiting customer action',
                    PaymentStage.pendingVerification =>
                      'Pending backend verification',
                    PaymentStage.verifiedSuccess =>
                      'Verified success · fictional fixture',
                    PaymentStage.failed => 'Payment failed · preview',
                    PaymentStage.customerCancelled =>
                      'Customer cancelled · preview',
                    PaymentStage.timedOut =>
                      'Payment timed out · verification required',
                    PaymentStage.refundPending => 'Refund pending · preview',
                    PaymentStage.refundProcessing =>
                      'Refund processing · preview',
                    PaymentStage.refunded =>
                      'Refund completed · fictional fixture',
                    PaymentStage.codSelected => 'COD selected · no collection',
                  },
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
                const Text(
                  'Developer demo only · no payment is being processed. Checkout amounts remain unchanged.',
                ),
                const Text(
                  'Client callbacks are unverified. Only a trusted backend can confirm a real payment.',
                ),
                TextButton(
                  onPressed: () => ref
                      .read(paymentPreviewProvider(storeId).notifier)
                      .refresh(),
                  child: const Text('Simulate backend update'),
                ),
                if (a.stage == PaymentStage.awaitingAction)
                  TextButton(
                    onPressed: () => ref
                        .read(paymentPreviewProvider(storeId).notifier)
                        .callback(),
                    child: const Text('Simulate client callback · unverified'),
                  ),
                if (a.stage == PaymentStage.awaitingAction ||
                    a.stage == PaymentStage.initiated)
                  TextButton(
                    onPressed: () => ref
                        .read(paymentPreviewProvider(storeId).notifier)
                        .cancel(),
                    child: const Text('Cancel preview'),
                  ),
              ],
            ),
          ),
        ExpansionTile(
          title: const Text('Offline test scenarios'),
          children: [
            for (final s in PaymentScenario.values)
              TextButton(
                onPressed: () =>
                    ref.read(paymentScenarioProvider.notifier).select(s),
                child: Text(s.name),
              ),
          ],
        ),
      ],
    );
  }
}
