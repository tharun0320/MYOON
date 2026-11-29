import {
  formatPaise,
  type Paise,
  type PaymentMethod,
  type PaymentStatus,
} from '@myoon/contracts';
import type {
  PaymentDateRange,
  PaymentMethodFilterGroup,
  PaymentTransactionStatus,
  PaymentTransactionType,
  SettlementBatchStatus,
} from '../domain/payments-types';

export const PENDING_POLICY_LABEL = 'Pending MYOON policy';
export const UNCALCULATED_NET_LABEL = 'Uncalculated — Pending MYOON policy';

export type FinanceDotTone = 'amber' | 'purple' | 'turquoise' | 'teal' | 'red' | 'grey';

export const TXN_TYPE_LABELS: Readonly<Record<PaymentTransactionType, string>> = {
  order_payment: 'Order payment',
  cod_pending: 'COD awaiting collection',
  cancellation_refund: 'Cancellation refund',
  voided_order: 'Voided order',
};

export const TXN_STATUS_META: Readonly<Record<PaymentTransactionStatus, { label: string; dot: FinanceDotTone }>> = {
  unsettled: { label: 'Unsettled', dot: 'amber' },
  captured_fulfilling: { label: 'In fulfilment', dot: 'purple' },
  awaiting_collection: { label: 'Awaiting collection', dot: 'amber' },
  refund_pending: { label: 'Refund pending', dot: 'turquoise' },
  refund_completed: { label: 'Refunded', dot: 'teal' },
  voided: { label: 'Voided', dot: 'grey' },
  on_hold_suspended: { label: 'Historical hold', dot: 'red' },
};

export const SETTLEMENT_STATUS_META: Readonly<Record<SettlementBatchStatus, { label: string; dot: FinanceDotTone }>> = {
  unsettled: { label: 'Unsettled', dot: 'amber' },
  pending_policy: { label: 'Pending policy', dot: 'purple' },
  on_hold_suspended: { label: 'On hold', dot: 'red' },
};

export const PAYMENT_METHOD_SHORT: Readonly<Record<PaymentMethod, string>> = {
  cash_on_delivery: 'Cash on delivery',
  online_upi: 'UPI',
  online_card: 'Card',
  online_netbanking: 'Net banking',
  online_wallet: 'Wallet',
  online_generic: 'Online',
};

export const PAYMENT_STATUS_DISPLAY: Readonly<Record<PaymentStatus, string>> = {
  pending_collection: 'Pending collection',
  collected: 'Collected',
  voided: 'Voided before collection',
  reconciled: 'Reconciled',
  refund_pending: 'Refund pending',
  refunded: 'Refunded',
};

export const PAYMENT_METHOD_FILTER_LABELS: Readonly<Record<PaymentMethodFilterGroup, string>> = {
  all: 'All payment methods',
  cash_on_delivery: 'Cash on delivery',
  online: 'Online payments',
};

export const PAYMENT_DATE_RANGE_LABELS: Readonly<Record<PaymentDateRange, string>> = {
  all: 'All dates',
  '7d': 'Last 7 days',
  '30d': 'Last 30 days',
};

export function formatOptionalPaise(amount: Paise | null, unavailableText = PENDING_POLICY_LABEL): string {
  return amount === null ? unavailableText : formatPaise(amount);
}
