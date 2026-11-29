import {
  ORDER_EVENT_LABELS as CONTRACT_EVENT_LABELS,
  ORDER_STATUS_LABELS as CONTRACT_STATUS_LABELS,
  isRepositoryError,
  type CancellationRequestStatus,
  type CancellationReviewResult,
  type HandoverCode,
  type HandoverResult,
  type OrderAdvanceResult,
  type OrderCancelResult,
  type OrderStatus,
  type PaymentMethod,
  type PaymentStatus,
  type SellerAdvanceTarget,
  type SellerOrderAction,
} from '@myoon/contracts';
import type { BadgeTone } from '../../../shared/ui/Badge';
import { formatDateTime } from '../../../shared/lib/format';

/**
 * Seller-facing status words. MYOON has no customer pickup: a packed order waits for the delivery
 * partner, so the portal says "Ready for dispatch". Contract values and enums are unchanged.
 */
export const ORDER_STATUS_LABELS: Readonly<Record<OrderStatus, string>> = {
  ...CONTRACT_STATUS_LABELS,
  ready_for_delivery: 'Ready for dispatch',
};

export const ORDER_EVENT_LABELS: Readonly<Record<keyof typeof CONTRACT_EVENT_LABELS, string>> = {
  ...CONTRACT_EVENT_LABELS,
  ready_for_delivery: 'Ready for dispatch',
};

export const PAYMENT_METHOD_LABELS: Readonly<Record<PaymentMethod, string>> = {
  cash_on_delivery: 'Cash on delivery',
  online_upi: 'Paid online (UPI)',
  online_card: 'Paid online (card)',
  online_netbanking: 'Paid online (net banking)',
  online_wallet: 'Paid online (wallet)',
  online_generic: 'Paid online',
};

export const REQUEST_STATUS_LABELS: Readonly<Record<CancellationRequestStatus, string>> = {
  pending: 'Waiting for your decision',
  escalated: 'With the MYOON team',
  approved: 'Approved',
  rejected: 'Rejected',
};

export const REQUEST_STATUS_TONE: Readonly<Record<CancellationRequestStatus, BadgeTone>> = {
  pending: 'danger',
  escalated: 'warn',
  approved: 'muted',
  rejected: 'muted',
};

/** The one forward step for the seller, by the action the server offered. */
export const ADVANCE_ACTIONS: readonly { action: SellerOrderAction; target: SellerAdvanceTarget; label: string; help: string }[] = [
  { action: 'confirm', target: 'confirmed', label: 'Confirm order', help: 'Tell the customer the store has accepted the order.' },
  { action: 'pack', target: 'packing', label: 'Start packing', help: 'Mark that the store has started packing the items.' },
  {
    action: 'mark_ready',
    target: 'ready_for_delivery',
    label: 'Mark ready for delivery',
    help: 'The parcel is packed. MYOON then looks for a delivery partner.',
  },
];

export function advanceMessage(result: OrderAdvanceResult): string {
  const label = ORDER_STATUS_LABELS[result.orderStatus];
  return result.outcome === 'SUCCESS'
    ? `${result.orderReference} is now “${label}”.`
    : `${result.orderReference} was already “${label}”. Nothing was changed and your note was not saved.`;
}

export function cancelMessage(result: OrderCancelResult): string {
  if (result.outcome === 'ALREADY_CANCELLED') {
    const reason = result.cancellationReason !== null ? ` (reason given: “${result.cancellationReason}”)` : '';
    return `${result.orderReference} was already cancelled${reason}. Nothing was changed.`;
  }
  const parts = [`${result.orderReference} is cancelled.`];
  parts.push(result.refundEnqueued ? 'A refund to the customer has been queued.' : 'No payment is due from the customer.');
  if (result.stockRestored) parts.push('The items were returned to your stock.');
  return parts.join(' ');
}

export function reviewMessage(result: CancellationReviewResult): string {
  switch (result.outcome) {
    case 'APPROVED_AND_CANCELLED':
      return `Request approved. ${result.orderReference} is cancelled${result.stockRestored ? ' and the items were returned to your stock' : ''}.`;
    case 'REJECTED':
      return `Request rejected. ${result.orderReference} stays in “${ORDER_STATUS_LABELS[result.orderStatus]}” and can go ahead.`;
    case 'ESCALATED':
      return `Sent to the MYOON team. ${result.orderReference} stays on hold until they decide.`;
  }
}

const HANDOVER_CODE_MESSAGES: Readonly<Record<HandoverCode, string>> = {
  ASSIGNMENT_INACTIVE: 'The rider assignment is no longer active. Wait for MYOON to assign a rider.',
  ORDER_NOT_READY: 'This order is not ready for dispatch.',
  CANCELLATION_PENDING: 'A cancellation request must be decided before the parcel can be handed over.',
  HANDOVER_ALREADY_PENDING: 'A handover is already waiting for the rider to confirm.',
  HANDOVER_EXPIRED: 'The earlier acknowledgement expired before the rider confirmed. Acknowledge again when the rider is with you.',
  pending: 'The handover is waiting for the rider to confirm.',
  consumed: 'The rider has already confirmed pickup.',
  expired: 'The earlier acknowledgement expired before the rider confirmed. Acknowledge again when the rider is with you.',
  revoked: 'That handover was withdrawn because the rider assignment changed.',
};

export function handoverMessage(result: HandoverResult, riderName: string | null): { tone: 'success' | 'warning'; text: string } {
  if (result.outcome === 'AWAITING_RIDER') {
    const until = result.expiresAt !== null ? ` before ${formatDateTime(result.expiresAt)}` : '';
    return { tone: 'success', text: `Handover recorded. Waiting for ${riderName ?? 'the rider'} to confirm pickup${until}.` };
  }
  if (result.outcome === 'ALREADY_PICKED_UP') return { tone: 'success', text: 'The rider has already confirmed pickup.' };
  return { tone: 'warning', text: result.code !== null ? HANDOVER_CODE_MESSAGES[result.code] : 'The handover could not be recorded.' };
}

const ERROR_CODE_MESSAGES: Readonly<Record<string, string>> = {
  INVALID_TRANSITION: 'This order moved on since you opened it. The latest status is now shown.',
  ORDER_CANCELLED: 'This order has been cancelled, so it cannot move forward. The latest status is now shown.',
  ORDER_DELIVERED: 'This order has been delivered. Nothing more can change.',
  CANCELLATION_PENDING: 'The customer asked to cancel. Decide on the request before moving the order forward.',
  REQUEST_ALREADY_DECIDED: 'This request was already decided, possibly by a colleague. The latest state is now shown.',
  REQUEST_ALREADY_ESCALATED: 'This request is already with the MYOON team.',
  CANCELLATION_NOT_ALLOWED: 'This order is past packing, so the store can no longer cancel it.',
  PAYMENT_ALREADY_COLLECTED: 'Payment was already collected, so the store cannot cancel this order. Contact MYOON support.',
  REASON_TOO_SHORT: 'Give a reason of at least 3 characters.',
  HANDOVER_REQUEST_REUSED: 'That acknowledgement could not be matched to this order. Try again.',
};

export interface OrderErrorView {
  message: string;
  /** false for network failures: the same request may be retried safely. */
  final: boolean;
}

export function describeOrderError(error: unknown): OrderErrorView {
  if (!isRepositoryError(error)) return { message: 'Something went wrong and nothing was changed. Try again.', final: false };
  if (error.code !== undefined && error.code in ERROR_CODE_MESSAGES) return { message: ERROR_CODE_MESSAGES[error.code] ?? error.message, final: true };
  switch (error.kind) {
    case 'not_found':
      return { message: 'This order is not available to your account.', final: true };
    case 'unauthorised':
      return { message: error.message, final: true };
    case 'unreachable':
    case 'unknown':
      return { message: 'MYOON could not be reached, so nothing was confirmed. Try again; repeating the same step is safe.', final: false };
    default:
      return { message: error.message, final: true };
  }
}

export const STATUS_EXPLANATIONS: Readonly<Record<OrderStatus, string>> = {
  placed: 'New order. Confirm it when the store accepts it.',
  confirmed: 'Confirmed. Start packing when you begin preparing the parcel.',
  packing: 'Being packed. Mark it ready when the parcel is sealed.',
  ready_for_delivery: 'Ready for dispatch. Acknowledge the handover when the assigned rider is with you.',
  out_for_delivery: 'With the delivery partner.',
  delivered: 'Delivered to the customer.',
  cancelled: 'Cancelled. Nothing more can change.',
};

export type OrderDotTone = 'purple' | 'teal' | 'turquoise' | 'grey' | 'red';

export const ORDER_STATUS_DOT: Readonly<Record<OrderStatus, OrderDotTone>> = {
  placed: 'purple',
  confirmed: 'teal',
  packing: 'grey',
  ready_for_delivery: 'purple',
  out_for_delivery: 'turquoise',
  delivered: 'teal',
  cancelled: 'red',
};

export const ORDER_STATUS_TEXT_TONE: Readonly<Partial<Record<OrderStatus, 'teal' | 'out'>>> = {
  confirmed: 'teal',
  out_for_delivery: 'teal',
  delivered: 'teal',
  cancelled: 'out',
};

export const PAYMENT_STATUS_TONE: Readonly<Record<PaymentStatus, 'teal' | 'warn' | 'muted'>> = {
  collected: 'teal',
  reconciled: 'teal',
  refund_pending: 'warn',
  pending_collection: 'muted',
  voided: 'muted',
  refunded: 'muted',
};

export const ORDER_DATE_RANGES = ['all', '24h', '7d', '30d'] as const;
export type OrderDateRange = (typeof ORDER_DATE_RANGES)[number];

export const DATE_RANGE_LABELS: Readonly<Record<OrderDateRange, string>> = {
  all: 'All dates',
  '24h': 'Last 24 hours',
  '7d': 'Last 7 days',
  '30d': 'Last 30 days',
};

const DATE_RANGE_MS: Readonly<Record<Exclude<OrderDateRange, 'all'>, number>> = {
  '24h': 86_400_000,
  '7d': 7 * 86_400_000,
  '30d': 30 * 86_400_000,
};

export function isPlacedWithinRange(placedAtIso: string, range: OrderDateRange, nowMs: number = Date.now()): boolean {
  if (range === 'all') return true;
  const placedMs = Date.parse(placedAtIso);
  if (Number.isNaN(placedMs)) return true;
  return nowMs - placedMs <= DATE_RANGE_MS[range];
}
