import { useId, useState, type SyntheticEvent } from 'react';
import { Link, useSearchParams } from 'react-router';
import { formatPaise } from '@myoon/contracts';
import '../../../shared/styles/payments.css';
import { formatDate, formatDateTime, pluralise } from '../../../shared/lib/format';
import { useMediaQuery } from '../../../shared/lib/use-media-query';
import { Button } from '../../../shared/ui/Button';
import { FilterDisclosure } from '../../../shared/ui/FilterDisclosure';
import { Icon } from '../../../shared/ui/Icon';
import { PageHeader } from '../../../shared/ui/PageHeader';
import { Panel } from '../../../shared/ui/Panel';
import { EmptyState, ErrorState, LoadingState, PermissionDeniedState } from '../../../shared/ui/States';
import { useActiveStore } from '../../stores/active-store';
import { canViewPaymentsHint, paymentsDenialKind } from '../domain/payments-access';
import {
  PAYMENTS_PAGE_SIZE,
  PAYMENT_DATE_RANGES,
  PAYMENT_METHOD_FILTER_GROUPS,
  PAYMENT_TXN_STATUSES,
  PAYMENT_TXN_TYPES,
  TRANSACTION_SORTS,
  type PaymentDateRange,
  type PaymentMethodFilterGroup,
  type PaymentTransactionStatus,
  type PaymentTransactionType,
  type SellerPaymentTransaction,
  type SellerPaymentsSummary,
  type SellerSettlementStatement,
  type StorePayoutBankSummary,
  type TransactionListQuery,
  type TransactionSort,
} from '../domain/payments-types';
import { usePaymentSettlements, usePaymentTransactions, usePaymentsOverview } from '../payments-queries';
import {
  PAYMENT_DATE_RANGE_LABELS,
  PAYMENT_METHOD_FILTER_LABELS,
  PAYMENT_METHOD_SHORT,
  PAYMENT_STATUS_DISPLAY,
  PENDING_POLICY_LABEL,
  SETTLEMENT_STATUS_META,
  TXN_STATUS_META,
  TXN_TYPE_LABELS,
} from './payments-labels';
import { PaymentsFixtureNote } from './PaymentsFixtureNote';
import { FinanceStatusDot } from './FinanceStatusDot';
import { TransactionBreakdownDialog } from './TransactionBreakdownDialog';

const PAYMENTS_CARDS_MEDIA_QUERY = '(max-width: 1180px)';

type ActiveTab = 'transactions' | 'settlements';

const SORT_LABELS: Readonly<Record<TransactionSort, string>> = {
  newest: 'Newest first',
  oldest: 'Oldest first',
};

interface PaymentsUrlState extends TransactionListQuery {
  tab: ActiveTab;
}

function usePaymentsUrlState(): [PaymentsUrlState, (patch: Partial<PaymentsUrlState>) => void] {
  const [params, setParams] = useSearchParams();
  const rawTab = params.get('tab');
  const tab: ActiveTab = rawTab === 'settlements' ? 'settlements' : 'transactions';

  const rawType = params.get('type');
  const type: PaymentsUrlState['type'] = (PAYMENT_TXN_TYPES as readonly string[]).includes(rawType ?? '')
    ? (rawType as PaymentTransactionType)
    : 'all';

  const rawStatus = params.get('status');
  const status: PaymentsUrlState['status'] = (PAYMENT_TXN_STATUSES as readonly string[]).includes(rawStatus ?? '')
    ? (rawStatus as PaymentTransactionStatus)
    : 'all';

  const rawMethod = params.get('method');
  const paymentMethod: PaymentMethodFilterGroup = (PAYMENT_METHOD_FILTER_GROUPS as readonly string[]).includes(
    rawMethod ?? '',
  )
    ? (rawMethod as PaymentMethodFilterGroup)
    : 'all';

  const rawRange = params.get('range');
  const dateRange: PaymentDateRange = (PAYMENT_DATE_RANGES as readonly string[]).includes(rawRange ?? '')
    ? (rawRange as PaymentDateRange)
    : 'all';

  const rawSort = params.get('sort');
  const sort: TransactionSort = (TRANSACTION_SORTS as readonly string[]).includes(rawSort ?? '')
    ? (rawSort as TransactionSort)
    : 'newest';

  const rawSearch = (params.get('q') ?? '').toUpperCase();
  const search = /^[A-Z0-9-]{0,32}$/.test(rawSearch) ? rawSearch : '';

  const parsedPage = Number.parseInt(params.get('page') ?? '1', 10);
  const page = Number.isFinite(parsedPage) && parsedPage >= 1 ? parsedPage : 1;

  const update = (patch: Partial<PaymentsUrlState>) => {
    const next = new URLSearchParams(params);
    const merged: PaymentsUrlState = {
      tab,
      search,
      type,
      status,
      paymentMethod,
      dateRange,
      sort,
      page: patch.page ?? (Object.keys(patch).some((k) => k !== 'page' && k !== 'tab') ? 1 : page),
      pageSize: PAYMENTS_PAGE_SIZE,
      ...patch,
    };
    const setParam = (key: string, value: string, fallback: string) => {
      if (value === fallback) next.delete(key);
      else next.set(key, value);
    };
    setParam('tab', merged.tab, 'transactions');
    setParam('type', merged.type, 'all');
    setParam('status', merged.status, 'all');
    setParam('method', merged.paymentMethod, 'all');
    setParam('range', merged.dateRange, 'all');
    setParam('sort', merged.sort, 'newest');
    setParam('q', merged.search, '');
    setParam('page', String(merged.page), '1');
    setParams(next);
  };

  return [
    { tab, search, type, status, paymentMethod, dateRange, sort, page, pageSize: PAYMENTS_PAGE_SIZE },
    update,
  ];
}

function StatusIndicator({ dot, label }: { dot: keyof typeof TXN_STATUS_META extends never ? never : 'amber' | 'purple' | 'turquoise' | 'teal' | 'red' | 'grey'; label: string }) {
  return <FinanceStatusDot tone={dot} label={label} />;
}

function SummaryGrid({ summary }: { summary: SellerPaymentsSummary }) {
  return (
    <section aria-label="Financial summary metrics" className="pay-kpis kpi-strip" data-testid="payments-summary-cards">
      <article className="pay-kpi kpi-strip__cell">
        <div className="pay-kpi__top">
          <span className="pay-kpi__label">Delivered order value</span>
          <span className="pay-kpi__icon pay-kpi__icon--purple" aria-hidden="true">
            <Icon name="orders" size={18} />
          </span>
        </div>
        <p className="pay-kpi__value num">{formatPaise(summary.deliveredOrderValuePaise)}</p>
        <p className="pay-kpi__note">
          Across {pluralise(summary.deliveredOrderCount, 'delivered order')}. Customer-facing total, not net earnings.
        </p>
      </article>

      <article className="pay-kpi kpi-strip__cell">
        <div className="pay-kpi__top">
          <span className="pay-kpi__label">Collected payments</span>
          <span className="pay-kpi__icon pay-kpi__icon--teal" aria-hidden="true">
            <Icon name="check" size={18} />
          </span>
        </div>
        <p className="pay-kpi__value num">{formatPaise(summary.collectedPaymentsPaise)}</p>
        <p className="pay-kpi__note">
          {pluralise(summary.collectedOrderCount, 'active or delivered order')} collected. Excludes{' '}
          {formatPaise(summary.awaitingCodCollectionPaise)} COD awaiting delivery ({summary.awaitingCodOrderCount}).
        </p>
      </article>

      <article className="pay-kpi kpi-strip__cell">
        <div className="pay-kpi__top">
          <span className="pay-kpi__label">Seller earnings &amp; settlement</span>
          <span className="pay-kpi__icon pay-kpi__icon--warn" aria-hidden="true">
            <Icon name="clock" size={18} />
          </span>
        </div>
        <p className="pay-kpi__value pay-kpi__value--pending">
          {summary.sellerEarningsPaise === null ? PENDING_POLICY_LABEL : formatPaise(summary.sellerEarningsPaise)}
        </p>
        <p className="pay-kpi__note">
          Pending settlement:{' '}
          {summary.pendingSettlementPaise === null ? PENDING_POLICY_LABEL : formatPaise(summary.pendingSettlementPaise)}{' '}
          ({summary.pendingSettlementOrderCount} delivered) · Completed: {formatPaise(summary.completedSettlementPaise)}.
        </p>
      </article>

      <article className="pay-kpi kpi-strip__cell">
        <div className="pay-kpi__top">
          <span className="pay-kpi__label">Refunds &amp; adjustments</span>
          <span className="pay-kpi__icon pay-kpi__icon--muted" aria-hidden="true">
            <Icon name="refresh" size={18} />
          </span>
        </div>
        <p className="pay-kpi__value num">{formatPaise(summary.refundsAndAdjustmentsPaise)}</p>
        <p className="pay-kpi__note">
          {pluralise(summary.refundAdjustmentCount, 'pre-delivery cancellation refund')} ·{' '}
          {pluralise(summary.voidedOrderCount, 'voided COD order')} (excluded from collected total).
        </p>
      </article>
    </section>
  );
}

function PayoutBankCard({ bank }: { bank: StorePayoutBankSummary | null }) {
  return (
    <section
      className="pay-card pay-bank"
      aria-label="Store payout bank account"
      data-testid="payout-bank-card"
    >
      <div className="pay-bank__head">
        <div>
          <h2 className="pay-bank__title">Payout bank account</h2>
          <p className="pay-bank__sub">Store-scoped masked reference (read-only). No transfers or edits are enabled.</p>
        </div>
        <span className="pay-bank__scope">Owner only</span>
      </div>
      {bank === null ? (
        <p className="pay-muted">No masked payout account record is configured for this store.</p>
      ) : (
        <dl className="pay-bank__details">
          <div>
            <dt>Account holder</dt>
            <dd>{bank.accountHolderLabel}</dd>
          </div>
          <div>
            <dt>Masked account</dt>
            <dd className="num">{bank.maskedAccountNumber}</dd>
          </div>
          <div>
            <dt>IFSC reference</dt>
            <dd>{bank.maskedIfscLabel}</dd>
          </div>
          <div>
            <dt>Verification status</dt>
            <dd>{bank.verificationNote}</dd>
          </div>
        </dl>
      )}
    </section>
  );
}

function TransactionNetCell({ txn }: { txn: SellerPaymentTransaction }) {
  if (txn.netSellerAmountPaise === null) {
    return <span className="pay-pending-inline">{PENDING_POLICY_LABEL}</span>;
  }
  return <span className="num">{formatPaise(txn.netSellerAmountPaise)}</span>;
}

function TransactionsSection({
  urlState,
  onPatchUrl,
  basePath,
  onSelectTransaction,
  useCards,
}: {
  urlState: PaymentsUrlState;
  onPatchUrl: (patch: Partial<PaymentsUrlState>) => void;
  basePath: string;
  onSelectTransaction: (txn: SellerPaymentTransaction) => void;
  useCards: boolean;
}) {
  const query: TransactionListQuery = {
    search: urlState.search,
    type: urlState.type,
    status: urlState.status,
    paymentMethod: urlState.paymentMethod,
    dateRange: urlState.dateRange,
    sort: urlState.sort,
    page: urlState.page,
    pageSize: urlState.pageSize,
  };
  const txnQuery = usePaymentTransactions(query, urlState.tab === 'transactions');
  const [searchInput, setSearchInput] = useState(urlState.search);
  const [lastSyncedSearch, setLastSyncedSearch] = useState(urlState.search);
  if (urlState.search !== lastSyncedSearch) {
    setLastSyncedSearch(urlState.search);
    setSearchInput(urlState.search);
  }

  const searchId = useId();
  const typeId = useId();
  const statusId = useId();
  const methodId = useId();
  const rangeId = useId();
  const sortId = useId();

  const submitSearch = (event: SyntheticEvent) => {
    event.preventDefault();
    const cleaned = searchInput.trim().toUpperCase();
    onPatchUrl({ search: /^[A-Z0-9-]{0,32}$/.test(cleaned) ? cleaned : '', page: 1 });
  };

  const hasFilters =
    urlState.search !== '' ||
    urlState.type !== 'all' ||
    urlState.status !== 'all' ||
    urlState.paymentMethod !== 'all' ||
    urlState.dateRange !== 'all' ||
    urlState.sort !== 'newest';

  const resetFilters = () => {
    setSearchInput('');
    onPatchUrl({
      search: '',
      type: 'all',
      status: 'all',
      paymentMethod: 'all',
      dateRange: 'all',
      sort: 'newest',
      page: 1,
    });
    // The reset control unmounts once nothing is filtered; keep focus on the always-visible search box.
    document.getElementById(searchId)?.focus();
  };

  return (
    <div id="payments-panel-transactions" role="tabpanel" aria-labelledby="payments-tab-transactions">
      <div className="pay-toolbar">
        <form className="pay-search" onSubmit={submitSearch} role="search" aria-label="Search financial transactions">
          <label htmlFor={searchId} className="visually-hidden">
            Search by transaction or order reference
          </label>
          <div className="pay-search__box">
            <span className="pay-search__icon" aria-hidden="true">
              <Icon name="search" size={16} />
            </span>
            <input
              id={searchId}
              type="search"
              className="pay-search__input"
              placeholder="Search TXN- or MY- ref…"
              value={searchInput}
              onChange={(event) => {
                setSearchInput(event.target.value);
              }}
              maxLength={32}
            />
          </div>
          <Button type="submit" variant="secondary" size="sm">
            Search
          </Button>
        </form>

        <FilterDisclosure
          className="pay-filters"
          activeCount={[
            urlState.type !== 'all',
            urlState.status !== 'all',
            urlState.paymentMethod !== 'all',
            urlState.dateRange !== 'all',
            urlState.sort !== 'newest',
          ].filter(Boolean).length}
        >
          <div className="pay-filter">
            <label htmlFor={typeId} className="pay-filter__label">
              Type
            </label>
            <select
              id={typeId}
              className="pay-filter__select"
              value={urlState.type}
              onChange={(event) => {
                onPatchUrl({ type: event.target.value as PaymentsUrlState['type'], page: 1 });
              }}
            >
              <option value="all">All types</option>
              {PAYMENT_TXN_TYPES.map((t) => (
                <option key={t} value={t}>
                  {TXN_TYPE_LABELS[t]}
                </option>
              ))}
            </select>
          </div>

          <div className="pay-filter">
            <label htmlFor={statusId} className="pay-filter__label">
              Status
            </label>
            <select
              id={statusId}
              className="pay-filter__select"
              value={urlState.status}
              onChange={(event) => {
                onPatchUrl({ status: event.target.value as PaymentsUrlState['status'], page: 1 });
              }}
            >
              <option value="all">All statuses</option>
              {PAYMENT_TXN_STATUSES.map((s) => (
                <option key={s} value={s}>
                  {TXN_STATUS_META[s].label}
                </option>
              ))}
            </select>
          </div>

          <div className="pay-filter">
            <label htmlFor={methodId} className="pay-filter__label">
              Method
            </label>
            <select
              id={methodId}
              className="pay-filter__select"
              value={urlState.paymentMethod}
              onChange={(event) => {
                onPatchUrl({ paymentMethod: event.target.value as PaymentMethodFilterGroup, page: 1 });
              }}
            >
              {PAYMENT_METHOD_FILTER_GROUPS.map((m) => (
                <option key={m} value={m}>
                  {PAYMENT_METHOD_FILTER_LABELS[m]}
                </option>
              ))}
            </select>
          </div>

          <div className="pay-filter">
            <label htmlFor={rangeId} className="pay-filter__label">
              Period
            </label>
            <select
              id={rangeId}
              className="pay-filter__select"
              value={urlState.dateRange}
              onChange={(event) => {
                onPatchUrl({ dateRange: event.target.value as PaymentDateRange, page: 1 });
              }}
            >
              {PAYMENT_DATE_RANGES.map((r) => (
                <option key={r} value={r}>
                  {PAYMENT_DATE_RANGE_LABELS[r]}
                </option>
              ))}
            </select>
          </div>

          <div className="pay-filter">
            <label htmlFor={sortId} className="pay-filter__label">
              Sort
            </label>
            <select
              id={sortId}
              className="pay-filter__select"
              value={urlState.sort}
              onChange={(event) => {
                onPatchUrl({ sort: event.target.value as TransactionSort, page: 1 });
              }}
            >
              {TRANSACTION_SORTS.map((s) => (
                <option key={s} value={s}>
                  {SORT_LABELS[s]}
                </option>
              ))}
            </select>
          </div>

          {hasFilters ? (
            <Button variant="ghost" size="sm" onClick={resetFilters}>
              Reset filters
            </Button>
          ) : null}
        </FilterDisclosure>
      </div>

      {txnQuery.isPending ? (
        <div className="pay-panel-state">
          <LoadingState label="Loading payment transactions" lines={6} />
        </div>
      ) : txnQuery.isError ? (
        <div className="pay-panel-state">
          <ErrorState
            error={txnQuery.error}
            onRetry={() => {
              void txnQuery.refetch();
            }}
          />
        </div>
      ) : txnQuery.data.items.length === 0 ? (
        <div className="pay-panel-state">
          <EmptyState
            icon="rupee"
            title={hasFilters ? 'No matching transactions' : 'No financial transactions yet'}
            detail={
              hasFilters
                ? 'Try clearing or widening your search and filters.'
                : 'Transactions will appear here once customer orders are placed for this store.'
            }
            actions={
              hasFilters ? (
                <Button variant="secondary" size="sm" onClick={resetFilters}>
                  Reset filters
                </Button>
              ) : undefined
            }
          />
        </div>
      ) : (
        <>
          <div className="pay-result-bar" aria-live="polite">
            <span>
              Showing {txnQuery.data.items.length} of {pluralise(txnQuery.data.totalMatching, 'transaction')}
            </span>
            <span className="pay-result-bar__hint">
              Unknown policy deductions remain marked “{PENDING_POLICY_LABEL}”
            </span>
          </div>

          {useCards ? (
            <div className="pay-cards-grid" data-testid="transactions-card-list">
              {txnQuery.data.items.map((txn) => {
                const statusMeta = TXN_STATUS_META[txn.transactionStatus];
                return (
                  <article key={txn.transactionId} className="pay-row-card">
                    <div className="pay-row-card__head">
                      <div>
                        <p className="pay-row-card__ref num">{txn.transactionReference}</p>
                        <p className="pay-row-card__sub">
                          <Link to={`${basePath}/orders/${txn.orderId}`} className="pay-link num">
                            {txn.orderReference}
                          </Link>{' '}
                          · {formatDateTime(txn.recordedAt)}
                        </p>
                      </div>
                      <StatusIndicator dot={statusMeta.dot} label={statusMeta.label} />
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
                        <dt>Recorded deductions</dt>
                        <dd>
                          {txn.recordedDeductionsPaise === null ? (
                            <span className="pay-pending-inline">{PENDING_POLICY_LABEL}</span>
                          ) : (
                            <span className="num">{formatPaise(txn.recordedDeductionsPaise)}</span>
                          )}
                        </dd>
                      </div>
                      <div>
                        <dt>Net seller amount</dt>
                        <dd>
                          <TransactionNetCell txn={txn} />
                        </dd>
                      </div>
                    </dl>
                    <div className="pay-row-card__foot">
                      <Button
                        variant="secondary"
                        size="sm"
                        onClick={() => {
                          onSelectTransaction(txn);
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
            <div className="pay-table-wrap" data-testid="transactions-desktop-table">
              <table className="pay-table">
                <caption className="visually-hidden">Store payment and refund transactions</caption>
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
                      Net seller amount
                    </th>
                    <th scope="col">Status</th>
                    <th scope="col">Action</th>
                  </tr>
                </thead>
                <tbody>
                  {txnQuery.data.items.map((txn) => {
                    const statusMeta = TXN_STATUS_META[txn.transactionStatus];
                    return (
                      <tr key={txn.transactionId}>
                        {/* Phase 12B: the transaction and its order share a cell, as do type and payment, so
                            the ledger fits at 1280px. Every value is still shown. */}
                        <td>
                          <span className="num pay-cell-strong pay-nowrap">{txn.transactionReference}</span>
                          <Link to={`${basePath}/orders/${txn.orderId}`} className="pay-link num pay-sub-link">
                            {txn.orderReference}
                          </Link>
                        </td>
                        <td className="num pay-muted pay-nowrap">{formatDateTime(txn.recordedAt)}</td>
                        <td>
                          <span className="pay-stack-main">{TXN_TYPE_LABELS[txn.type]}</span>
                          <span className="pay-sub">
                            {PAYMENT_METHOD_SHORT[txn.paymentMethod]} · {PAYMENT_STATUS_DISPLAY[txn.paymentStatus]}
                          </span>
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
                          <TransactionNetCell txn={txn} />
                        </td>
                        <td>
                          <StatusIndicator dot={statusMeta.dot} label={statusMeta.label} />
                        </td>
                        <td>
                          <Button
                            variant="secondary"
                            size="sm"
                            onClick={() => {
                              onSelectTransaction(txn);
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

          {txnQuery.data.totalPages > 1 ? (
            <div className="pay-pagination" role="navigation" aria-label="Transactions pagination">
              <span className="pay-muted">
                Page {txnQuery.data.page} of {txnQuery.data.totalPages}
              </span>
              <div className="pay-pagination__btns">
                <Button
                  variant="secondary"
                  size="sm"
                  disabled={txnQuery.data.page <= 1}
                  onClick={() => {
                    onPatchUrl({ page: txnQuery.data.page - 1 });
                  }}
                >
                  Previous
                </Button>
                <Button
                  variant="secondary"
                  size="sm"
                  disabled={txnQuery.data.page >= txnQuery.data.totalPages}
                  onClick={() => {
                    onPatchUrl({ page: txnQuery.data.page + 1 });
                  }}
                >
                  Next
                </Button>
              </div>
            </div>
          ) : null}
        </>
      )}
    </div>
  );
}

function SettlementsSection({
  basePath,
  useCards,
  enabled,
}: {
  basePath: string;
  useCards: boolean;
  enabled: boolean;
}) {
  const stlQuery = usePaymentSettlements(enabled);

  return (
    <div id="payments-panel-settlements" role="tabpanel" aria-labelledby="payments-tab-settlements">
      <div className="pay-settlement-note">
        <Icon name="info" size={16} />
        <p>
          <strong>Preview statement groupings:</strong> delivered orders are not marked settled automatically. No live
          bank transfer references, payout dates or MYOON commission rates are applied below.
        </p>
      </div>

      {stlQuery.isPending ? (
        <div className="pay-panel-state">
          <LoadingState label="Loading settlement statements" lines={4} />
        </div>
      ) : stlQuery.isError ? (
        <div className="pay-panel-state">
          <ErrorState
            error={stlQuery.error}
            onRetry={() => {
              void stlQuery.refetch();
            }}
          />
        </div>
      ) : stlQuery.data.length === 0 ? (
        <div className="pay-panel-state">
          <EmptyState
            icon="rupee"
            title="No settlement statements yet"
            detail="Settlement statements appear here once eligible order batches are recorded."
          />
        </div>
      ) : useCards ? (
        <div className="pay-cards-grid" data-testid="settlements-card-list">
          {stlQuery.data.map((stl: SellerSettlementStatement) => {
            const statusMeta = SETTLEMENT_STATUS_META[stl.status];
            return (
              <article key={stl.settlementId} className="pay-row-card">
                <div className="pay-row-card__head">
                  <div>
                    <p className="pay-row-card__ref num">{stl.settlementReference}</p>
                    <p className="pay-row-card__sub">
                      {formatDate(stl.periodStart)} – {formatDate(stl.periodEnd)} ·{' '}
                      {pluralise(stl.orderCount, 'order')}
                    </p>
                  </div>
                  <StatusIndicator dot={statusMeta.dot} label={statusMeta.label} />
                </div>
                <dl className="pay-row-card__metrics">
                  <div>
                    <dt>Gross order amount</dt>
                    <dd className="num">{formatPaise(stl.grossAmountPaise)}</dd>
                  </div>
                  <div>
                    <dt>Deductions</dt>
                    <dd className="pay-pending-inline">
                      {stl.recordedDeductionsPaise === null
                        ? PENDING_POLICY_LABEL
                        : formatPaise(stl.recordedDeductionsPaise)}
                    </dd>
                  </div>
                  <div>
                    <dt>Net settlement</dt>
                    <dd className="pay-pending-inline">
                      {stl.netSettlementPaise === null ? PENDING_POLICY_LABEL : formatPaise(stl.netSettlementPaise)}
                    </dd>
                  </div>
                  <div>
                    <dt>Destination account</dt>
                    <dd className="num">{stl.destinationBank?.maskedAccountNumber ?? 'Not available'}</dd>
                  </div>
                </dl>
                <div className="pay-row-card__foot">
                  <Link
                    to={`${basePath}/payments/settlements/${stl.settlementId}`}
                    className="btn btn--secondary btn--sm"
                  >
                    View statement
                  </Link>
                </div>
              </article>
            );
          })}
        </div>
      ) : (
        <div className="pay-table-wrap" data-testid="settlements-desktop-table">
          <table className="pay-table">
            <caption className="visually-hidden">Store settlement statements</caption>
            <thead>
              <tr>
                <th scope="col">Settlement and period</th>
                <th scope="col" className="is-numeric">
                  Orders
                </th>
                <th scope="col" className="is-numeric">
                  Gross amount
                </th>
                <th scope="col" className="is-numeric">
                  Deductions
                </th>
                <th scope="col" className="is-numeric">
                  Net settlement
                </th>
                <th scope="col">Bank account</th>
                <th scope="col">Status</th>
                <th scope="col">Action</th>
              </tr>
            </thead>
            <tbody>
              {stlQuery.data.map((stl) => {
                const statusMeta = SETTLEMENT_STATUS_META[stl.status];
                return (
                  <tr key={stl.settlementId}>
                    <td>
                      <span className="num pay-cell-strong pay-nowrap">{stl.settlementReference}</span>
                      <span className="pay-sub num">
                        {formatDate(stl.periodStart)} – {formatDate(stl.periodEnd)} · {stl.periodLabel}
                      </span>
                    </td>
                    <td className="is-numeric num">{stl.orderCount}</td>
                    <td className="is-numeric num">{formatPaise(stl.grossAmountPaise)}</td>
                    <td className="is-numeric">
                      {stl.recordedDeductionsPaise === null ? (
                        <span className="pay-pending-inline">{PENDING_POLICY_LABEL}</span>
                      ) : (
                        <span className="num">{formatPaise(stl.recordedDeductionsPaise)}</span>
                      )}
                    </td>
                    <td className="is-numeric">
                      {stl.netSettlementPaise === null ? (
                        <span className="pay-pending-inline">{PENDING_POLICY_LABEL}</span>
                      ) : (
                        <span className="num">{formatPaise(stl.netSettlementPaise)}</span>
                      )}
                    </td>
                    <td className="num">{stl.destinationBank?.maskedAccountNumber ?? 'Not available'}</td>
                    <td>
                      <StatusIndicator dot={statusMeta.dot} label={statusMeta.label} />
                      <span className="pay-sub">{stl.settledAt === null ? 'Not disbursed' : `Settled ${formatDate(stl.settledAt)}`}</span>
                    </td>
                    <td>
                      <Link
                        to={`${basePath}/payments/settlements/${stl.settlementId}`}
                        className="btn btn--secondary btn--sm"
                      >
                        View statement
                      </Link>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}

export function PaymentsPage() {
  const { session, membership } = useActiveStore();
  // Reset transient filters, modal selections and cache scope immediately on account/store switch.
  return <PaymentsStoreView key={`${session.userId}:${membership.storeId}`} />;
}

function PaymentsStoreView() {
  const { membership, basePath } = useActiveStore();
  const useCards = useMediaQuery(PAYMENTS_CARDS_MEDIA_QUERY);
  const [urlState, patchUrl] = usePaymentsUrlState();
  const [selectedTxn, setSelectedTxn] = useState<SellerPaymentTransaction | null>(null);

  const allowed = canViewPaymentsHint(membership.role, membership.storeStatus);
  const denial = paymentsDenialKind(membership.role, membership.storeStatus);
  const overviewQuery = usePaymentsOverview();

  if (!allowed) {
    return (
      <div className="pay-page">
        <PageHeader
          title="Payments & settlements"
          lede="Track your earnings, transactions and settlement history."
        />
        <Panel>
          {denial === 'store_not_approved' ? (
            <div data-testid="payments-preapproval-state">
              <EmptyState
                icon="clock"
                title="Payments and settlements start after approval"
                detail="This store is still in pre-approval review. Financial transactions and settlement statements become available to the store owner once approved."
              />
            </div>
          ) : (
            <div data-testid="payments-role-denied">
              <PermissionDeniedState what="payments and settlements for this store" storePath={basePath} />
            </div>
          )}
        </Panel>
      </div>
    );
  }

  return (
    <div className="pay-page">
      <PageHeader
        title="Payments & settlements"
        lede="Track your earnings, transactions and settlement history."
      />

      <PaymentsFixtureNote />

      {membership.storeStatus === 'suspended' ? (
        <div className="alert alert--warning pay-suspended-alert" role="status" data-testid="payments-suspended-alert">
          <Icon name="alert" size={18} />
          <div>
            <strong>Store suspended — read-only historical view.</strong> New orders are paused and payout transfers
            remain on hold while historical ledger records stay visible to the store owner.
          </div>
        </div>
      ) : null}

      {overviewQuery.isPending ? (
        <Panel>
          <LoadingState label="Loading payments and settlements" lines={6} />
        </Panel>
      ) : overviewQuery.isError ? (
        <Panel>
          <ErrorState
            error={overviewQuery.error}
            onRetry={() => {
              void overviewQuery.refetch();
            }}
          />
        </Panel>
      ) : (
        <>
          <SummaryGrid summary={overviewQuery.data.summary} />

          <PayoutBankCard bank={overviewQuery.data.bankAccount} />

          <section className="pay-card pay-workspace" aria-label="Financial ledger and statements">
            <div className="pay-tabs" role="tablist" aria-label="Payments and settlements views">
              <button
                id="payments-tab-transactions"
                type="button"
                role="tab"
                aria-selected={urlState.tab === 'transactions'}
                aria-controls="payments-panel-transactions"
                className={urlState.tab === 'transactions' ? 'pay-tab pay-tab--active' : 'pay-tab'}
                onClick={() => {
                  patchUrl({ tab: 'transactions' });
                }}
              >
                Transactions
              </button>
              <button
                id="payments-tab-settlements"
                type="button"
                role="tab"
                aria-selected={urlState.tab === 'settlements'}
                aria-controls="payments-panel-settlements"
                className={urlState.tab === 'settlements' ? 'pay-tab pay-tab--active' : 'pay-tab'}
                onClick={() => {
                  patchUrl({ tab: 'settlements' });
                }}
              >
                Settlements
              </button>
            </div>

            {urlState.tab === 'transactions' ? (
              <TransactionsSection
                urlState={urlState}
                onPatchUrl={patchUrl}
                basePath={basePath}
                onSelectTransaction={setSelectedTxn}
                useCards={useCards}
              />
            ) : (
              <SettlementsSection basePath={basePath} useCards={useCards} enabled />
            )}
          </section>
        </>
      )}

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
