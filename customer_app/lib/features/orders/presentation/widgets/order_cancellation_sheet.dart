import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/models/order_list_entry.dart';
import '../providers/orders_provider.dart';

Future<void> showOrderCancellation(
  BuildContext context,
  OrderListEntry order,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: AppColors.surface,
  builder: (_) => _CancellationSheet(order: order),
);

class _CancellationSheet extends ConsumerStatefulWidget {
  const _CancellationSheet({required this.order});
  final OrderListEntry order;
  @override
  ConsumerState<_CancellationSheet> createState() => _CancellationState();
}

class _CancellationState extends ConsumerState<_CancellationSheet> {
  String? reason, error;
  bool confirming = false, busy = false, complete = false;
  @override
  Widget build(BuildContext context) {
    ref.watch(ordersCancellationProvider(widget.order.id));
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        8,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            complete
                ? (widget.order.cancellationNeedsReview
                      ? 'Request sent · preview'
                      : 'Order cancelled · preview')
                : confirming
                ? 'Confirm cancellation'
                : 'Cancel Order',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Fictional order only. Changes reset on app restart. No purchase or payment is processed.',
          ),
          if (widget.order.cancellationNeedsReview)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                'Packing has started. This request needs review; the order stays active.',
              ),
            ),
          if (!complete && !confirming) ...[
            for (final label in [
              'Ordered by mistake',
              'Changed my mind',
              'Need to change my selection',
              'Other',
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                minVerticalPadding: 12,
                title: Text(label),
                leading: Icon(
                  reason == label
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: AppColors.secondary,
                ),
                selected: reason == label,
                onTap: () => setState(() => reason = label),
              ),
          ],
          if (confirming && !complete)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text('Reason: $reason'),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                error!,
                style: const TextStyle(color: AppColors.error),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy || (!complete && reason == null)
                ? null
                : () async {
                    if (complete) {
                      Navigator.pop(context);
                      return;
                    }
                    if (!confirming) {
                      setState(() => confirming = true);
                      return;
                    }
                    setState(() {
                      busy = true;
                      error = null;
                    });
                    try {
                      await ref
                          .read(
                            ordersCancellationProvider(widget.order.id)
                                .notifier,
                          )
                          .submit(reason!);
                      if (mounted) setState(() => complete = true);
                    } catch (_) {
                      if (mounted) {
                        setState(
                          () => error = 'Preview request failed. No order changed. Please retry.',
                        );
                      }
                    } finally {
                      if (mounted) setState(() => busy = false);
                    }
                  },
            child: Text(
              complete
                  ? 'Done'
                  : busy
                  ? 'Submitting…'
                  : confirming
                  ? (widget.order.cancellationNeedsReview
                        ? 'Send request'
                        : 'Confirm cancellation')
                  : 'Continue',
            ),
          ),
          if (!complete)
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(context),
              child: const Text('Keep order'),
            ),
        ],
      ),
    );
  }
}
