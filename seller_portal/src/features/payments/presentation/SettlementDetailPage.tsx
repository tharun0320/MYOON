import { useState } from 'react';
import { Link, useParams } from 'react-router';
import { formatPaise, isRepositoryError } from '@myoon/contracts';
import '../../../shared/styles/payments.css';
import { formatDate, formatDateTime, pluralise } from '../../../shared/lib/format';
import { useMediaQuery } from '../../../shared/lib/use-media-query';
import { Button } from '../../../shared/ui/Button';
import { Icon } from '../../../shared/ui/Icon';
import { PageHeader } from '../../../shared/ui/PageHeader';
import { Panel } from '../../../shared/ui/Panel';
import { EmptyState, ErrorState, LoadingState, PermissionDeniedState } from '../../../shared/ui/States';
import { useActiveStore } from '../../stores/active-store';
import { canViewPaymentsHint, paymentsDenialKind } from '../domain/payments-access';
import type { SellerPaymentTransaction } from '../domain/payments-types';
import { useSettlementDetail } from '../payments-queries';
import {
  PAYMENT_METHOD_SHORT,
  PAYMENT_STATUS_DISPLAY,
  PENDING_POLICY_LABEL,
  SETTLEMENT_STATUS_META,
  TXN_STATUS_META,
  TXN_TYPE_LABELS,
  UNCALCULATED_NET_LABEL,
} from './payments-labels';
import { PaymentsFixtureNote } from './PaymentsFixtureNote';
import { FinanceStatusDot } from './FinanceStatusDot';
import { TransactionBreakdownDialog } from './TransactionBreakdownDialog';

const DETAIL_CARDS_MEDIA_QUERY = '(max-width: 1180px)';

export function SettlementDetailPage() {
  const { session, membership } = useActiveStore();
  const { settlementId = '' } = useParams();
  return (
    <SettlementDetailView
      key={`${session.userId}:${membership.storeId}:${settlementId}`}
      settlementId={settlementId}
    />
  );
}

function SettlementDetailView({ settlementId }: { settlementId: string }) {
  const { membership, basePath } = useActiveStore();
  const useCards = useMediaQuery(DETAIL_CARDS_MEDIA_QUERY);
  const [selectedTxn, setSelectedTxn] = useState<SellerPaymentTransaction | null>(null);

  const allowed = canViewPaymentsHint(membership.role, membership.storeStatus);
  const denial = paymentsDenialKind(membership.role, membership.storeStatus);
  const detailQuery = useSettlementDetail(settlementId);
  const backLink = (
    <Link to={`${basePath}/payments?tab=settlements`} className="back-link">
      ← All settlements
    </Link>
  );

  if (!allowed) {
    return (
      <div className="pay-detail-page">
        <PageHeader title="Settlement statement" />
        <Panel>
          {denial === 'store_not_approved' ? (
            <div data-testid="settlement-preapproval-state">
              <EmptyState
                icon="clock"
                title="Settlement statements start after approval"
                detail="This store is still awaiting approval. Financial statements become available to the store owner once approved."
              />
            </div>
          ) : (
            <div data-testid="settlement-role-denied">
              <PermissionDeniedState what="settlement statements for this store" storePath={basePath} />
            </div>
          )}
        </Panel>
      </div>
    );
  }

  if (detailQuery.isPending) {
    return (
      <div className="pay-detail-page">
        {backLink}
        <Panel>
          <LoadingState label="Loading settlement statement" lines={8} />
        </Panel>
      </div>
    );
  }

  if (detailQuery.isError) {
    const missing = isRepositoryError(detailQuery.error) && detailQuery.error.kind === 'not_found';
    return (
      <div className="pay-detail-page">
        {backLink}
        <PageHeader title="Settlement statement" />
        <Panel>
          {missing ? (
            <EmptyState
              icon="rupee"
              title="This settlement statement is not available"
              detail="It may belong to another store or the reference may be incorrect."
            />
          ) : (
            <ErrorState
              error={detailQuery.error}
              onRetry={() => {
                void detailQuery.refetch();
              }}
            />
          )}
        </Panel>
      </div>
    );
  }

  const { statement, breakdown, transactions } = detailQuery.data;
  const statusMeta = SETTLEMENT_STATUS_META[statement.status];

  return (
    <div className="pay-detail-page">
      {backLink}

      <PageHeader
        title={statement.settlementReference}
        lede={
          <span className="pay-detail-head">
            <span className={`pay-status pay-status--${statusMeta.dot}`}>
              <span className={`pay-dot pay-dot--${statusMeta.dot}`} aria-hidden="true" />
              {statusMeta.label}
            </span>
            <span className="num">
              {formatDate(statement.periodStart)} – {formatDate(statement.periodEnd)}
            </span>
            <span>{pluralise(statement.orderCount, 'associated order')}</span>
          </span>
        }
      />

      <div className="pay-detail-stack">
        <PaymentsFixtureNote />

        <div className="pay-settlement-note">
          <Icon name="info" size={16} />
          <p>{statement.statusExplanation}</p>
        </div>

        <div className="pay-detail-grid">
          <Panel title="Financial breakdown" bodyClassName="pay-breakdown-panel">
            <dl className="pay-breakdown">
              <div className="pay-breakdown__row">
                <dt>Product sales (subtotal, tax included)</dt>
                <dd className="num">{formatPaise(breakdown.productSalesPaise)}</dd>
              </div>
              <div className="pay-breakdown__row">
                <dt>Applicable taxes (included GST snapshot)</dt>
                <dd className="num">
                  {formatPaise(breakdown.includedTaxPaise)}
                  <span className="pay-breakdown__detail">
                    {breakdown.isInterstate
                      ? ` (CGST ${formatPaise(breakdown.cgstPaise)}, SGST ${formatPaise(breakdown.sgstPaise)}, IGST ${formatPaise(breakdown.igstPaise)})`
                      : ` (CGST ${formatPaise(breakdown.cgstPaise)} + SGST ${formatPaise(breakdown.sgstPaise)})`}
                  </span>
                </dd>
              </div>
              <div className="pay-breakdown__row">
                <dt>Customer delivery fees billed</dt>
                <dd className="num">{formatPaise(breakdown.customerDeliveryFeePaise)}</dd>
              </div>
              <div className="pay-breakdown__row pay-breakdown__row--emphasis">
                <dt>Gross customer order total</dt>
                <dd className="num">{formatPaise(breakdown.grossCustomerOrderPaise)}</dd>
              </div>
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
                <dt>Delivery-related adjustments</dt>
                <dd className={breakdown.deliveryAllocationPaise === null ? 'pay-pending-value' : 'num'}>
                  {breakdown.deliveryAllocationPaise === null
                    ? PENDING_POLICY_LABEL
                    : formatPaise(breakdown.deliveryAllocationPaise)}
                </dd>
              </div>
              <div className="pay-breakdown__row">
                <dt>Cancellation-related refunds</dt>
                <dd className="num">{formatPaise(statement.cancellationRefundsPaise)}</dd>
              </div>
              <div className="pay-breakdown__row">
                <dt>Statutory deductions (GST TCS / TDS)</dt>
                <dd className={breakdown.statutoryDeductionsPaise === null ? 'pay-pending-value' : 'num'}>
                  {breakdown.statutoryDeductionsPaise === null
                    ? PENDING_POLICY_LABEL
                    : formatPaise(breakdown.statutoryDeductionsPaise)}
                </dd>
              </div>
              <div className="pay-breakdown__row">
                <dt>Other recorded adjustments</dt>
                <dd className={breakdown.otherAdjustmentsPaise === null ? 'pay-pending-value' : 'num'}>
                  {breakdown.otherAdjustmentsPaise === null
                    ? PENDING_POLICY_LABEL
                    : formatPaise(breakdown.otherAdjustmentsPaise)}
                </dd>
              </div>
              <div className="pay-breakdown__row pay-breakdown__row--total">
                <dt>Net settlement amount</dt>
                <dd className={statement.netSettlementPaise === null ? 'pay-pending-value' : 'num'}>
                  {statement.netSettlementPaise === null
                    ? UNCALCULATED_NET_LABEL
                    : formatPaise(statement.netSettlementPaise)}
                </dd>
              </div>
            </dl>
          </Panel>

          <Panel title="Destination & status">
            <dl className="pay-meta-list">
              <div>
                <dt>Settlement status</dt>
                <dd>
                  <FinanceStatusDot tone={statusMeta.dot} label={statusMeta.label} />
                </dd>
              </div>
              <div>
                <dt>Settlement period</dt>
                <dd>{statement.periodLabel}</dd>
              </div>
              <div>
                <dt>Disbursement date</dt>
                <dd className="pay-muted">
                  {statement.settledAt === null ? 'Not scheduled or disbursed' : formatDateTime(statement.settledAt)}
                </dd>
              </div>
              <div>
                <dt>Bank transfer reference</dt>
                <dd className="pay-muted">
                  {statement.bankTransferReference === null ? 'Not initiated' : statement.bankTransferReference}
                </dd>
              </div>
              <div>
                <dt>Destination bank account</dt>
                <dd className="num">
                  {statement.destinationBank === null
                    ? 'No masked bank record'
                    : `${statement.destinationBank.accountHolderLabel} · ${statement.destinationBank.maskedAccountNumber}`}
                </dd>
              </div>
              {statement.destinationBank !== null ? (
                <div>
                  <dt>IFSC reference</dt>
                  <dd className="pay-muted">{statement.destinationBank.maskedIfscLabel}</dd>
                </div>
              ) : null}
            </dl>
          </Panel>
        </div>

        <Panel title="Associated transactions">
          {transactions.length === 0 ? (
            <EmptyState
              icon="orders"
              title="No associated transactions"
              detail="No orders were attached to this statement window."
            />
          ) : useCards ? (
            <div className="pay-cards-grid">
              {transactions.map((txn) => {
                const txnMeta = TXN_STATUS_META[txn.transactionStatus];
                return (
                  <article key={txn.transactionId} className="pay-row-card">
                    <div className="pay-row-card__head">
                      <div>
                        <p className="pay-row-card__ref num">{txn.transactionReference}</p>
                        <p className="pay-row-card__sub">
                          <Link to={`${basePath}/orders/${txn.orderId}`} className="pay-link num">
                            {txn.orderReference}
                          </Link>
                        </p>
                      </div>
                      <FinanceStatusDot tone={txnMeta.dot} label={txnMeta.label} />
                    </div>
                    <dl className="pay-row-card__metrics">
                      <div>
                        <dt>Type</dt>
                        <dd>{TXN_TYPE_LABELS[txn.type]}</dd>
                      </div>
                      <div>
                        <dt>Payment</dt>
                        <dd>
                          {PAYMENT_METHOD_SHORT[txn.paymentMethod]} · {PAYMENT_STATUS_DISPLAY[txn.paymentStatus]}
                        </dd>
                      </div>
                      <div>
                        <dt>Gross order</dt>
                        <dd className="num">{formatPaise(txn.grossAmountPaise)}</dd>
                      </div>
                      <div>
                        <dt>Net seller amount</dt>
                        <dd className="pay-pending-inline">
                          {txn.netSellerAmountPaise === null
                            ? PENDING_POLICY_LABEL
                            : formatPaise(txn.netSellerAmountPaise)}
                        </dd>
                      </div>
                    </dl>
                    <div className="pay-row-card__foot">
                      <Button
                        variant="secondary"
                        size="sm"
                        onClick={() => {
                          setSelectedTxn(txn);
                        }}
                      >
                        View breakdown
                      </Button>
                    </div>
                  </article>
                );
              })}
            </div>
          ) : (
            <div className="pay-table-wrap">
              <table className="pay-table">
                <caption className="visually-hidden">Transactions included in {statement.settlementReference}</caption>
                <thead>
                  <tr>
                    <th scope="col">Transaction</th>
                    <th scope="col">Date</th>
                    <th scope="col">Type and payment</th>
                    <th scope="col" className="is-numeric">
                      Gross amount
                    </th>
                    <th scope="col" className="is-numeric">
                      Deductions
                    </th>
                    <th scope="col" className="is-numeric">
                      Net amount
                    </th>
                    <th scope="col">Status</th>
                    <th scope="col">Action</th>
                  </tr>
                </thead>
                <tbody>
                  {transactions.map((txn) => {
                    const txnMeta = TXN_STATUS_META[txn.transactionStatus];
                    return (
                      <tr key={txn.transactionId}>
                        {/* Same pairing as the Payments ledger: every value kept, two columns fewer. */}
                        <td>
                          <span className="num pay-cell-strong pay-nowrap">{txn.transactionReference}</span>
                          <Link to={`${basePath}/orders/${txn.orderId}`} className="pay-link num pay-sub-link">
                            {txn.orderReference}
                          </Link>
                        </td>
                        <td className="num pay-muted pay-nowrap">{formatDateTime(txn.recordedAt)}</td>
                        <td>
                          <span className="pay-stack-main">{TXN_TYPE_LABELS[txn.type]}</span>
                          <span className="pay-sub">{PAYMENT_METHOD_SHORT[txn.paymentMethod]}</span>
                        </td>
                        <td className="is-numeric num">{formatPaise(txn.grossAmountPaise)}</td>
                        <td className="is-numeric">
                          {txn.recordedDeductionsPaise === null ? (
                            <span className="pay-pending-inline">{PENDING_POLICY_LABEL}</span>
                          ) : (
                            <span className="num">{formatPaise(txn.recordedDeductionsPaise)}</span>
                          )}
                        </td>
                        <td className="is-numeric">
                          {txn.netSellerAmountPaise === null ? (
                            <span className="pay-pending-inline">{PENDING_POLICY_LABEL}</span>
                          ) : (
                            <span className="num">{formatPaise(txn.netSellerAmountPaise)}</span>
                          )}
                        </td>
                        <td>
                          <FinanceStatusDot tone={txnMeta.dot} label={txnMeta.label} />
                        </td>
                        <td>
                          <Button
                            variant="secondary"
                            size="sm"
                            onClick={() => {
                              setSelectedTxn(txn);
                            }}
                          >
                            View breakdown
                          </Button>
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          )}
        </Panel>
      </div>

      {selectedTxn !== null ? (
        <TransactionBreakdownDialog
          transaction={selectedTxn}
          basePath={basePath}
          onClose={() => {
            setSelectedTxn(null);
          }}
        />
      ) : null}
    </div>
  );
}
