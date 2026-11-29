import { useId, useRef } from 'react';
import { Link } from 'react-router';
import { formatPaise } from '@myoon/contracts';
import { formatDateTime } from '../../../shared/lib/format';
import { Button } from '../../../shared/ui/Button';
import { Icon } from '../../../shared/ui/Icon';
import { useDialogFocus } from '../../../shared/ui/use-dialog-focus';
import type { SellerPaymentTransaction } from '../domain/payments-types';
import {
  PAYMENT_METHOD_SHORT,
  PAYMENT_STATUS_DISPLAY,
  PENDING_POLICY_LABEL,
  TXN_STATUS_META,
  TXN_TYPE_LABELS,
  UNCALCULATED_NET_LABEL,
} from './payments-labels';

interface TransactionBreakdownDialogProps {
  transaction: SellerPaymentTransaction;
  basePath: string;
  onClose: () => void;
}

export function TransactionBreakdownDialog({ transaction, basePath, onClose }: TransactionBreakdownDialogProps) {
  const titleId = useId();
  const dialogRef = useRef<HTMLDivElement>(null);
  useDialogFocus(dialogRef, onClose);

  const statusMeta = TXN_STATUS_META[transaction.transactionStatus];
  const { breakdown } = transaction;
  const netLabel =
    breakdown.netAmountPaise === null ? UNCALCULATED_NET_LABEL : formatPaise(breakdown.netAmountPaise);

  return (
    <div
      className="modal-backdrop"
      role="presentation"
      onClick={(event) => {
        if (event.target === event.currentTarget) onClose();
      }}
    >
      <div
        ref={dialogRef}
        className="modal pay-modal"
        role="dialog"
        aria-modal="true"
        aria-labelledby={titleId}
        data-testid="transaction-breakdown-dialog"
      >
        <div className="modal__head">
          <div>
            <h2 id={titleId} className="modal__title">
              Financial breakdown · <span className="num">{transaction.transactionReference}</span>
            </h2>
            <p className="pay-modal__sub">
              Order{' '}
              <Link to={`${basePath}/orders/${transaction.orderId}`} className="pay-link">
                {transaction.orderReference}
              </Link>{' '}
              · Recorded {formatDateTime(transaction.recordedAt)}
            </p>
          </div>
          <Button variant="ghost" size="sm" onClick={onClose} aria-label="Close financial breakdown">
            <Icon name="close" size={18} />
          </Button>
        </div>

        <div className="modal__body pay-modal__body" tabIndex={0} role="region" aria-label="Transaction breakdown details">
          <div className="pay-modal__meta">
            <div>
              <span className="pay-meta-label">Transaction type</span>
              <span className="pay-meta-value">{TXN_TYPE_LABELS[transaction.type]}</span>
            </div>
            <div>
              <span className="pay-meta-label">Payment</span>
              <span className="pay-meta-value">
                {PAYMENT_METHOD_SHORT[transaction.paymentMethod]} · {PAYMENT_STATUS_DISPLAY[transaction.paymentStatus]}
              </span>
            </div>
            <div>
              <span className="pay-meta-label">Ledger status</span>
              <span className={`pay-status pay-status--${statusMeta.dot}`}>
                <span className={`pay-dot pay-dot--${statusMeta.dot}`} aria-hidden="true" />
                {statusMeta.label}
              </span>
            </div>
          </div>

          <section aria-label="Customer payment and tax snapshot" className="pay-breakdown-section">
            <h3 className="pay-breakdown-section__title">Customer order values</h3>
            <dl className="pay-breakdown">
              <div className="pay-breakdown__row">
                <dt>Product sales (subtotal, tax included)</dt>
                <dd className="num">{formatPaise(breakdown.productSalesPaise)}</dd>
              </div>
              <div className="pay-breakdown__row">
                <dt>
                  Included GST snapshot ({breakdown.isInterstate ? 'IGST' : 'CGST + SGST'})
                </dt>
                <dd className="num">
                  {formatPaise(breakdown.includedTaxPaise)}
                  <span className="pay-breakdown__detail">
                    {breakdown.isInterstate
                      ? ` (IGST ${formatPaise(breakdown.igstPaise)})`
                      : ` (CGST ${formatPaise(breakdown.cgstPaise)} + SGST ${formatPaise(breakdown.sgstPaise)})`}
                  </span>
                </dd>
              </div>
              <div className="pay-breakdown__row">
                <dt>Customer delivery fee</dt>
                <dd className="num">{formatPaise(breakdown.customerDeliveryFeePaise)}</dd>
              </div>
              <div className="pay-breakdown__row pay-breakdown__row--emphasis">
                <dt>Gross customer order total</dt>
                <dd className="num">{formatPaise(breakdown.grossCustomerOrderPaise)}</dd>
              </div>
              <div className="pay-breakdown__row">
                <dt>Collected from customer</dt>
                <dd className="num">{formatPaise(transaction.collectedAmountPaise)}</dd>
              </div>
            </dl>
          </section>

          <section aria-label="Deductions and settlement status" className="pay-breakdown-section">
            <h3 className="pay-breakdown-section__title">Deductions &amp; policy-pending adjustments</h3>
            <dl className="pay-breakdown">
              <div className="pay-breakdown__row">
                <dt>Platform commission</dt>
                <dd className={breakdown.platformCommissionPaise === null ? 'pay-pending-value' : 'num'}>
                  {breakdown.platformCommissionPaise === null
                    ? PENDING_POLICY_LABEL
                    : formatPaise(breakdown.platformCommissionPaise)}
                </dd>
              </div>
              <div className="pay-breakdown__row">
                <dt>Payment-processing fees</dt>
                <dd className={breakdown.paymentProcessingFeePaise === null ? 'pay-pending-value' : 'num'}>
                  {breakdown.paymentProcessingFeePaise === null
                    ? PENDING_POLICY_LABEL
                    : formatPaise(breakdown.paymentProcessingFeePaise)}
                </dd>
              </div>
              <div className="pay-breakdown__row">
                <dt>Delivery-fee allocation</dt>
                <dd className={breakdown.deliveryAllocationPaise === null ? 'pay-pending-value' : 'num'}>
                  {breakdown.deliveryAllocationPaise === null
                    ? PENDING_POLICY_LABEL
                    : formatPaise(breakdown.deliveryAllocationPaise)}
                </dd>
              </div>
              <div className="pay-breakdown__row">
                <dt>Statutory deductions (GST TCS / TDS)</dt>
                <dd className={breakdown.statutoryDeductionsPaise === null ? 'pay-pending-value' : 'num'}>
                  {breakdown.statutoryDeductionsPaise === null
                    ? PENDING_POLICY_LABEL
                    : formatPaise(breakdown.statutoryDeductionsPaise)}
                </dd>
              </div>
              {breakdown.cancellationRefundPaise !== null ? (
                <div className="pay-breakdown__row">
                  <dt>
                    Cancellation-related refund (
                    {transaction.refundState === 'completed' ? 'Completed' : 'Refund pending'})
                  </dt>
                  <dd className="num">{formatPaise(breakdown.cancellationRefundPaise)}</dd>
                </div>
              ) : null}
              <div className="pay-breakdown__row">
                <dt>Other recorded adjustments</dt>
                <dd className={breakdown.otherAdjustmentsPaise === null ? 'pay-pending-value' : 'num'}>
                  {breakdown.otherAdjustmentsPaise === null
                    ? PENDING_POLICY_LABEL
                    : formatPaise(breakdown.otherAdjustmentsPaise)}
                </dd>
              </div>
              <div className="pay-breakdown__row pay-breakdown__row--total">
                <dt>Net seller amount</dt>
                <dd className={breakdown.netAmountPaise === null ? 'pay-pending-value' : 'num'}>
                  {netLabel}
                </dd>
              </div>
            </dl>
          </section>

          {transaction.settlementId !== null && transaction.settlementReference !== null ? (
            <p className="pay-modal__statement-link">
              Included in preview statement:{' '}
              <Link
                to={`${basePath}/payments/settlements/${transaction.settlementId}`}
                className="pay-link"
                onClick={onClose}
              >
                {transaction.settlementReference}
              </Link>
            </p>
          ) : null}
        </div>

        <div className="modal__foot">
          <Button variant="secondary" onClick={onClose}>
            Close
          </Button>
        </div>
      </div>
    </div>
  );
}
