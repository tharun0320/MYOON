import { useId, useState, type SyntheticEvent } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router';
import {
  ORDER_SORTS,
  ORDER_STATUSES,
  PAYMENT_STATUS_LABELS,
  formatPaise,
  type OrderPaymentFilter,
  type OrderSort,
  type OrderStatusFilter,
  type ProductId,
  type SellerAdvanceTarget,
  type SellerOrderDetail,
  type SellerOrderSummary,
} from '@myoon/contracts';
import { useRepositories } from '../../../app/repositories';
import { formatDateTime, formatRelativeTime, pluralise } from '../../../shared/lib/format';
import { useMediaQuery } from '../../../shared/lib/use-media-query';
import { Icon, type IconName } from '../../../shared/ui/Icon';
import { TextAreaField } from '../../../shared/ui/Field';
import { Button } from '../../../shared/ui/Button';
import { FilterDisclosure } from '../../../shared/ui/FilterDisclosure';
import { EmptyState, ErrorState, LoadingState, PermissionDeniedState } from '../../../shared/ui/States';
import { useDashboardQuery, useProductCovers } from '../../dashboard/dashboard-queries';
import { ProductThumb } from '../../products/presentation/ProductThumb';
import { useActiveStore } from '../../stores/active-store';
import { useAdvanceOrder, useOrderDetailsMap, useOrderList, type OrderListFilters } from '../order-queries';
import {
  ADVANCE_ACTIONS,
  DATE_RANGE_LABELS,
  ORDER_DATE_RANGES,
  ORDER_STATUS_DOT,
  ORDER_STATUS_TEXT_TONE,
  PAYMENT_METHOD_LABELS,
  PAYMENT_STATUS_TONE,
  advanceMessage,
  describeOrderError,
  isPlacedWithinRange,
  type OrderDateRange,
  ORDER_STATUS_LABELS,
} from './order-labels';
import { OrderActionDialog } from './OrderActionDialog';
import { OrdersFixtureNote } from './OrdersFixtureNote';

const TABS: readonly { value: OrderStatusFilter; label: string }[] = [
  { value: 'all', label: 'All' },
  ...ORDER_STATUSES.map((status) => ({ value: status, label: ORDER_STATUS_LABELS[status] })),
];

const SORT_LABELS: Readonly<Record<OrderSort, string>> = { newest: 'Newest first', oldest: 'Oldest first' };
const QUICK_ACTION_VERBS: Readonly<Record<SellerAdvanceTarget, string>> = {
  confirmed: 'Confirm',
  packing: 'Pack',
  ready_for_delivery: 'Mark ready',
};

interface OrdersUrlState extends OrderListFilters {
  range: OrderDateRange;
}

interface PendingAdvance {
  orderId: string;
  orderReference: string;
  target: SellerAdvanceTarget;
  label: string;
  help: string;
}

interface OrderFlash {
  tone: 'success' | 'warning';
  text: string;
}

function useFilters(): [OrdersUrlState, (patch: Partial<OrdersUrlState>) => void] {
  const [params, setParams] = useSearchParams();
  const rawStatus = params.get('status');
  const status: OrderStatusFilter = TABS.some((t) => t.value === rawStatus) ? (rawStatus as OrderStatusFilter) : 'all';
  const rawPayment = params.get('payment');
  const payment: OrderPaymentFilter = rawPayment === 'cash_on_delivery' || rawPayment === 'online' ? rawPayment : 'all';
  const rawSort = params.get('sort');
  const sort: OrderSort = (ORDER_SORTS as readonly string[]).includes(rawSort ?? '') ? (rawSort as OrderSort) : 'newest';
  const rawRange = params.get('range');
  const range: OrderDateRange = (ORDER_DATE_RANGES as readonly string[]).includes(rawRange ?? '') ? (rawRange as OrderDateRange) : 'all';
  const rawSearch = (params.get('q') ?? '').toUpperCase();
  const search = /^[A-Z0-9-]{0,24}$/.test(rawSearch) ? rawSearch : '';

  const update = (patch: Partial<OrdersUrlState>) => {
    const next = new URLSearchParams(params);
    const merged = { status, payment, sort, range, search, ...patch };
    const set = (key: string, value: string, fallback: string) => {
      if (value === fallback) next.delete(key);
      else next.set(key, value);
    };
    set('status', merged.status, 'all');
    set('payment', merged.payment, 'all');
    set('sort', merged.sort, 'newest');
    set('range', merged.range, 'all');
    set('q', merged.search, '');
    setParams(next);
  };
  return [{ status, payment, sort, range, search }, update];
}

function StatusCell({ order }: { order: SellerOrderSummary }) {
  const textTone = ORDER_STATUS_TEXT_TONE[order.status];
  return (
    <span className="ord-status-stack">
      <span className={textTone !== undefined ? `ord-status ord-status--${textTone}` : 'ord-status'}>
        <span className={`ord-dot ord-dot--${ORDER_STATUS_DOT[order.status]}`} aria-hidden="true" />
        {ORDER_STATUS_LABELS[order.status]}
      </span>
      {order.hasOpenCancellationRequest ? (
        <span className="ord-flag">
          <Icon name="alert" size={12} />
          <span>Cancel requested</span>
        </span>
      ) : null}
    </span>
  );
}

function PaymentCell({ order }: { order: SellerOrderSummary }) {
  const tone = PAYMENT_STATUS_TONE[order.paymentStatus];
  return (
    <span className="ord-payment">
      <span className="ord-payment__method">{PAYMENT_METHOD_LABELS[order.paymentMethod]}</span>
      <span className={`ord-payment__status ord-payment__status--${tone}`}>{PAYMENT_STATUS_LABELS[order.paymentStatus]}</span>
    </span>
  );
}

function ProductCell({
  detail,
  covers,
}: {
  detail: SellerOrderDetail | undefined;
  covers: ReadonlyMap<ProductId, Parameters<typeof ProductThumb>[0]['image'] | undefined>;
}) {
  const { fixtureControls } = useRepositories();
  if (detail === undefined) {
    return (
      <span className="ord-prod">
        <span className="thumb thumb--loading" aria-hidden="true" />
        <span className="ord-prod__text">
          <span className="ord-prod__name ord-muted">Loading items…</span>
        </span>
      </span>
    );
  }
  const first = detail.items[0];
  if (first === undefined) {
    return <span className="ord-muted">—</span>;
  }
  const image = covers.get(first.productId);
  const previewSrc = fixtureControls?.getDemoThumbnail?.(first.productId) ?? null;
  const variantParts = [first.size, first.color].filter((v): v is string => v !== null && v.trim() !== '');
  const extraCount = detail.items.length - 1;
  const metaParts: string[] = [];
  if (variantParts.length > 0) metaParts.push(variantParts.join(' · '));
  if (extraCount > 0) metaParts.push(`+${String(extraCount)} more`);

  return (
    <span className="ord-prod">
      {image === undefined ? (
        <span className="thumb thumb--loading" aria-hidden="true" />
      ) : (
        <ProductThumb image={image} name={first.name} size="sm" previewSrc={previewSrc} />
      )}
      <span className="ord-prod__text">
        <span className="ord-prod__name" title={first.name}>
          {first.name}
        </span>
        {metaParts.length > 0 ? <span className="ord-sub">{metaParts.join(' · ')}</span> : null}
      </span>
    </span>
  );
}

function RowActions({
  order,
  detail,
  ordersPath,
  onQuickAdvance,
}: {
  order: SellerOrderSummary;
  detail: SellerOrderDetail | undefined;
  ordersPath: string;
  onQuickAdvance: (pending: PendingAdvance) => void;
}) {
  const navigate = useNavigate();
  const advanceStep = detail !== undefined ? ADVANCE_ACTIONS.find((step) => detail.availableActions.includes(step.action)) : undefined;
  const canHandover = detail !== undefined && detail.availableActions.includes('acknowledge_handover');
  const openDetail = () => {
    void navigate(`${ordersPath}/${order.orderId}`);
  };

  if (advanceStep !== undefined) {
    const verb = QUICK_ACTION_VERBS[advanceStep.target];
    return (
      <div className="ord-actions">
        <Button
          size="sm"
          variant={advanceStep.target === 'confirmed' ? 'primary' : 'secondary'}
          className={advanceStep.target === 'ready_for_delivery' ? 'ord-btn-teal' : undefined}
          aria-label={`${verb} ${order.orderReference}`}
          onClick={() => {
            onQuickAdvance({
              orderId: order.orderId,
              orderReference: order.orderReference,
              target: advanceStep.target,
              label: advanceStep.label,
              help: advanceStep.help,
            });
          }}
        >
          {verb}
        </Button>
        <button
          type="button"
          className="ord-icon-btn"
          aria-label={`Open order ${order.orderReference}`}
          title="View order details"
          onClick={openDetail}
        >
          {/* A chevron: this opens the order; "more" dots suggested a menu that does not exist. */}
          <Icon name="chevronRight" size={18} />
        </button>
      </div>
    );
  }

  if (order.hasOpenCancellationRequest) {
    return (
      <div className="ord-actions">
        <Button size="sm" variant="secondary" aria-label={`Review ${order.orderReference}`} onClick={openDetail}>
          Review
        </Button>
      </div>
    );
  }

  if (canHandover) {
    return (
      <div className="ord-actions">
        <Button size="sm" variant="secondary" aria-label={`Handover ${order.orderReference}`} onClick={openDetail}>
          Handover
        </Button>
      </div>
    );
  }

  return (
    <div className="ord-actions">
      <button type="button" className="ord-view-btn" aria-label={`View ${order.orderReference}`} onClick={openDetail}>
        View
      </button>
    </div>
  );
}

function InlineAdvanceDialog({
  pending,
  onFlash,
  onClose,
}: {
  pending: PendingAdvance;
  onFlash: (flash: OrderFlash) => void;
  onClose: () => void;
}) {
  const [notes, setNotes] = useState('');
  const [error, setError] = useState<string | null>(null);
  const advance = useAdvanceOrder(pending.orderId);

  const onConfirm = () => {
    const trimmed = notes.trim();
    if (trimmed.length > 500) {
      setError('Keep the note under 500 characters.');
      return;
    }
    advance.mutate(
      { target: pending.target, notes: trimmed === '' ? null : trimmed },
      {
        onSuccess: (result) => {
          onClose();
          onFlash({ tone: result.outcome === 'SUCCESS' ? 'success' : 'warning', text: advanceMessage(result) });
        },
        onError: (err) => {
          const view = describeOrderError(err);
          if (view.final) {
            onClose();
            onFlash({ tone: 'warning', text: view.message });
          } else {
            setError(view.message);
          }
        },
      },
    );
  };

  return (
    <OrderActionDialog
      title={pending.label}
      orderReference={pending.orderReference}
      confirmLabel={pending.label}
      pending={advance.isPending}
      error={error}
      onConfirm={onConfirm}
      onClose={onClose}
    >
      <p>{pending.help}</p>
      <TextAreaField
        label="Note for the order history"
        labelNote="optional"
        rows={3}
        maxLength={500}
        value={notes}
        onChange={(event) => {
          setNotes(event.target.value);
        }}
        hint="Customers do not see this note."
      />
    </OrderActionDialog>
  );
}

function OrderSummaryKpis({
  fallbackCounts,
}: {
  fallbackCounts: Record<OrderStatusFilter, number> | undefined;
}) {
  const dashboard = useDashboardQuery();
  const counts = dashboard.data?.orders.countsByStatus;

  const totalOrders =
    counts !== undefined
      ? ORDER_STATUSES.reduce((sum, s) => sum + counts[s], 0)
      : (fallbackCounts?.all ?? null);
  const newOrders = counts !== undefined ? counts.placed : (fallbackCounts?.placed ?? null);
  const awaitingAction =
    dashboard.data !== undefined
      ? dashboard.data.orders.awaitingAction
      : fallbackCounts !== undefined
        ? fallbackCounts.placed + fallbackCounts.confirmed + fallbackCounts.packing
        : null;
  const openRequests = dashboard.data?.orders.openCancellationRequests ?? 0;
  const deliveredOrders = counts !== undefined ? counts.delivered : (fallbackCounts?.delivered ?? null);
  const cancelledOrders = counts !== undefined ? counts.cancelled : (fallbackCounts?.cancelled ?? null);

  const activePipeline =
    counts !== undefined
      ? counts.placed + counts.confirmed + counts.packing + counts.ready_for_delivery + counts.out_for_delivery
      : null;

  const items: readonly {
    label: string;
    value: string | number;
    note: React.ReactNode;
    icon: IconName;
    tone?: 'warn';
  }[] = [
    {
      label: 'Total orders',
      value: totalOrders ?? '—',
      note: activePipeline !== null ? `${String(activePipeline)} active in fulfilment` : 'All store orders',
      icon: 'bag',
    },
    {
      label: 'New orders',
      value: newOrders ?? '—',
      note: 'Waiting for confirmation',
      icon: 'inbox',
    },
    {
      label: 'Orders requiring action',
      value: awaitingAction ?? '—',
      note:
        openRequests > 0 ? (
          <span className="ord-alert">
            <Icon name="alert" size={14} />
            <span>{pluralise(openRequests, 'cancellation request')}</span>
          </span>
        ) : (
          'New, confirmed & packing'
        ),
      icon: 'alert',
      tone: 'warn',
    },
    {
      label: 'Delivered orders',
      value: deliveredOrders ?? '—',
      note: 'Completed deliveries',
      icon: 'check',
    },
    {
      label: 'Cancelled orders',
      value: cancelledOrders ?? '—',
      note: 'Voided or refunded',
      icon: 'close',
    },
  ];

  return (
    <div className="ord-kpis kpi-strip">
      {items.map((kpi) => (
        <section key={kpi.label} className="ord-kpi kpi-strip__cell" aria-label={kpi.label}>
          <span
            className={kpi.tone === undefined ? 'ord-kpi__icon kpi-strip__icon' : `ord-kpi__icon kpi-strip__icon kpi-strip__icon--${kpi.tone}`}
            aria-hidden="true"
          >
            <Icon name={kpi.icon} size={16} />
          </span>
          <div className="ord-kpi__body kpi-strip__body">
            <p className="ord-kpi__label kpi-strip__label">{kpi.label}</p>
            <p className={`ord-kpi__value kpi-strip__value num${kpi.tone !== undefined && typeof kpi.value === 'number' && kpi.value > 0 ? ` kpi-strip__value--${kpi.tone}` : ''}`}>{kpi.value}</p>
            <p className="ord-kpi__note kpi-strip__note">{kpi.note}</p>
          </div>
        </section>
      ))}
    </div>
  );
}

export function OrderListPage() {
  const { can, basePath, membership } = useActiveStore();
  if (!can('orders.view_and_advance')) {
    return (
      <div className="ord">
        <section className="ord-card ord-empty-card">
          <PermissionDeniedState what="orders for this store" storePath={basePath} />
        </section>
      </div>
    );
  }
  return <OrderQueue basePath={basePath} suspended={membership.storeStatus === 'suspended'} />;
}

function OrderQueue({ basePath, suspended }: { basePath: string; suspended: boolean }) {
  const [filters, update] = useFilters();
  const list = useOrderList({
    status: filters.status,
    payment: filters.payment,
    sort: filters.sort,
    search: filters.search,
  });
  const compact = useMediaQuery('(max-width: 1023px)');
  const [searchText, setSearchText] = useState(filters.search);
  const [syncedSearch, setSyncedSearch] = useState(filters.search);
  const [searchError, setSearchError] = useState<string | null>(null);
  const [pendingAdvance, setPendingAdvance] = useState<PendingAdvance | null>(null);
  const [flash, setFlash] = useState<OrderFlash | null>(null);
  const ids = { search: useId(), range: useId(), payment: useId(), sort: useId() };
  const ordersPath = `${basePath}/orders`;

  if (syncedSearch !== filters.search) {
    setSyncedSearch(filters.search);
    setSearchText(filters.search);
    setSearchError(null);
  }

  const pages = list.data?.pages ?? [];
  const firstPage = pages[0];
  const orders = pages.flatMap((page) => page.items);
  const counts = firstPage?.statusCounts;
  const total = counts?.[filters.status] ?? 0;
  const visibleOrders = filters.range === 'all' ? orders : orders.filter((o) => isPlacedWithinRange(o.placedAt, filters.range));

  const unnarrowedCounts = filters.search === '' && filters.payment === 'all' ? counts : undefined;
  const narrowed = filters.search !== '' || filters.payment !== 'all' || filters.range !== 'all';
  const hasAnyFilter = narrowed || filters.status !== 'all';

  const detailsMap = useOrderDetailsMap(visibleOrders.map((o) => o.orderId));
  const productIds = visibleOrders
    .map((o) => detailsMap.get(o.orderId)?.items[0]?.productId)
    .filter((id): id is ProductId => id !== undefined);
  const covers = useProductCovers(productIds);

  const onSearch = (event: SyntheticEvent<HTMLFormElement>) => {
    event.preventDefault();
    const value = searchText.trim().toUpperCase();
    if (!/^[A-Z0-9-]{0,24}$/.test(value)) {
      setSearchError('Use letters, numbers, and hyphens only (up to 24 characters).');
      return;
    }
    setSearchError(null);
    update({ search: value });
  };

  const resetAll = () => {
    setSearchText('');
    setSearchError(null);
    update({ status: 'all', payment: 'all', range: 'all', search: '' });
    // The reset control unmounts once nothing is filtered; keep focus on the always-visible search box.
    document.getElementById(ids.search)?.focus();
  };

  return (
    <div className="ord">
      {suspended ? (
        <div className="alert alert--critical" role="status">
          <p>
            <strong>Store suspended:</strong> you can finish orders already in progress. Cancelling orders and reviewing
            cancellation requests are paused.
          </p>
        </div>
      ) : null}

      <OrdersFixtureNote />

      <OrderSummaryKpis fallbackCounts={unnarrowedCounts} />

      <div aria-live="polite">
        {flash !== null ? (
          <div className={`alert ${flash.tone === 'success' ? 'alert--success' : 'alert--warning'}`} role="status">
            <p>{flash.text}</p>
          </div>
        ) : null}
      </div>

      <section className="ord-card ord-panel" aria-label="Orders">
        <nav className="ord-tabs" aria-label="Order status">
          {TABS.map((tab) => {
            const active = filters.status === tab.value;
            const count = counts?.[tab.value];
            return (
              <button
                key={tab.value}
                type="button"
                className={`ord-tab${active ? ' ord-tab--active' : ''}`}
                aria-pressed={active}
                onClick={() => {
                  update({ status: tab.value });
                }}
              >
                <span>{tab.label}</span>
                {count !== undefined ? <span className="ord-tab__count num">{count}</span> : null}
              </button>
            );
          })}
        </nav>

        <div className="ord-toolbar" aria-label="Find orders">
          <form className="ord-search" role="search" onSubmit={onSearch}>
            <div className="ord-search__box">
              <span className="ord-search__icon" aria-hidden="true">
                <Icon name="search" size={16} />
              </span>
              <label htmlFor={ids.search} className="visually-hidden">
                Search by order reference
              </label>
              <input
                id={ids.search}
                className="ord-search__input"
                type="search"
                placeholder="Order reference, such as FX07"
                maxLength={24}
                value={searchText}
                aria-invalid={searchError !== null ? true : undefined}
                onChange={(event) => {
                  setSearchText(event.target.value);
                  if (searchError !== null) setSearchError(null);
                }}
              />
              {searchText !== '' ? (
                <button
                  type="button"
                  className="ord-search__clear"
                  aria-label="Clear search"
                  onClick={() => {
                    setSearchText('');
                    setSearchError(null);
                    if (filters.search !== '') update({ search: '' });
                  }}
                >
                  <Icon name="close" size={14} />
                </button>
              ) : null}
            </div>
            <Button type="submit" variant="secondary" size="sm">
              Search
            </Button>
          </form>

          <FilterDisclosure
            className="ord-filters"
            activeCount={[filters.range !== 'all', filters.payment !== 'all', filters.sort !== 'newest'].filter(Boolean).length}
          >
            <label className="ord-filter" htmlFor={ids.range}>
              <span>Date</span>
              <select
                id={ids.range}
                className="ord-select"
                value={filters.range}
                onChange={(event) => {
                  update({ range: event.target.value as OrderDateRange });
                }}
              >
                {ORDER_DATE_RANGES.map((range) => (
                  <option key={range} value={range}>
                    {DATE_RANGE_LABELS[range]}
                  </option>
                ))}
              </select>
            </label>

            <label className="ord-filter" htmlFor={ids.payment}>
              <span>Payment</span>
              <select
                id={ids.payment}
                className="ord-select"
                value={filters.payment}
                onChange={(event) => {
                  update({ payment: event.target.value as OrderPaymentFilter });
                }}
              >
                <option value="all">All payments</option>
                <option value="cash_on_delivery">Cash on delivery</option>
                <option value="online">Paid online</option>
              </select>
            </label>

            <label className="ord-filter" htmlFor={ids.sort}>
              <span>Sort</span>
              <select
                id={ids.sort}
                className="ord-select"
                value={filters.sort}
                onChange={(event) => {
                  update({ sort: event.target.value as OrderSort });
                }}
              >
                {ORDER_SORTS.map((sort) => (
                  <option key={sort} value={sort}>
                    {SORT_LABELS[sort]}
                  </option>
                ))}
              </select>
            </label>

            <button
              type="button"
              className="ord-refresh-btn"
              aria-label="Refresh orders"
              title="Refresh orders"
              disabled={list.isFetching}
              onClick={() => {
                void list.refetch();
              }}
            >
              <Icon name="refresh" size={16} />
            </button>
          </FilterDisclosure>
        </div>

        {searchError !== null ? (
          <p className="ord-search-error" role="alert">
            {searchError}
          </p>
        ) : null}

        {hasAnyFilter ? (
          <div className="ord-chips" aria-label="Active filters">
            {filters.status !== 'all' ? (
              <button
                type="button"
                className="ord-chip"
                onClick={() => {
                  update({ status: 'all' });
                }}
              >
                Status: {ORDER_STATUS_LABELS[filters.status]} <span aria-hidden="true">×</span>
              </button>
            ) : null}
            {filters.range !== 'all' ? (
              <button
                type="button"
                className="ord-chip"
                onClick={() => {
                  update({ range: 'all' });
                }}
              >
                Date: {DATE_RANGE_LABELS[filters.range]} <span aria-hidden="true">×</span>
              </button>
            ) : null}
            {filters.payment !== 'all' ? (
              <button
                type="button"
                className="ord-chip"
                onClick={() => {
                  update({ payment: 'all' });
                }}
              >
                Payment: {filters.payment === 'cash_on_delivery' ? 'Cash on delivery' : 'Paid online'} <span aria-hidden="true">×</span>
              </button>
            ) : null}
            {filters.search !== '' ? (
              <button
                type="button"
                className="ord-chip"
                onClick={() => {
                  setSearchText('');
                  update({ search: '' });
                }}
              >
                Search: {filters.search} <span aria-hidden="true">×</span>
              </button>
            ) : null}
            <button type="button" className="ord-chip ord-chip--reset" onClick={resetAll}>
              Clear all
            </button>
          </div>
        ) : null}

        {list.isPending ? (
          <div className="ord-state">
            <LoadingState label="Loading orders" lines={6} />
          </div>
        ) : list.isError && orders.length === 0 ? (
          <div className="ord-state">
            <ErrorState
              error={list.error}
              onRetry={() => {
                void list.refetch();
              }}
            />
          </div>
        ) : visibleOrders.length === 0 ? (
          <div className="ord-state">
            <EmptyState
              icon="orders"
              title={hasAnyFilter ? 'No orders match' : 'No orders yet'}
              detail={
                hasAnyFilter
                  ? 'Try another status, date range, payment type or reference.'
                  : 'New orders appear here as soon as customers place them.'
              }
              actions={
                hasAnyFilter ? (
                  <Button variant="secondary" onClick={resetAll}>
                    Show all orders
                  </Button>
                ) : undefined
              }
            />
          </div>
        ) : (
          <>
            {compact ? (
              <ul className="ord-cards" aria-label="Order list">
                {visibleOrders.map((o) => {
                  const detail = detailsMap.get(o.orderId);
                  return (
                    <li key={o.orderId} className="ord-mobile-card">
                      <div className="ord-mobile-card__head">
                        <div className="ord-mobile-card__ref-group">
                          <Link className="ord-ref num" to={`${ordersPath}/${o.orderId}`}>
                            {o.orderReference}
                          </Link>
                          <span className="ord-sub">{pluralise(o.itemCount, 'item')}</span>
                        </div>
                        <StatusCell order={o} />
                      </div>

                      <div className="ord-mobile-card__product">
                        <ProductCell detail={detail} covers={covers} />
                        <span className="ord-mobile-card__total num">{formatPaise(o.totalPayablePaise)}</span>
                      </div>

                      <dl className="ord-mobile-card__facts">
                        <div>
                          <dt>Placed</dt>
                          <dd>
                            <time dateTime={o.placedAt} title={formatDateTime(o.placedAt)}>
                              {formatRelativeTime(o.placedAt)}
                            </time>
                          </dd>
                        </div>
                        <div>
                          <dt>Payment</dt>
                          <dd>
                            <PaymentCell order={o} />
                          </dd>
                        </div>
                      </dl>

                      <div className="ord-mobile-card__foot">
                        <RowActions order={o} detail={detail} ordersPath={ordersPath} onQuickAdvance={setPendingAdvance} />
                      </div>
                    </li>
                  );
                })}
              </ul>
            ) : (
              <div className="ord-table-wrap">
                <table className="ord-table">
                  <caption className="visually-hidden">Orders</caption>
                  <thead>
                    <tr>
                      <th scope="col">Order</th>
                      <th scope="col">Product</th>
                      <th scope="col">Placed</th>
                      <th scope="col" className="ord-num">
                        Total
                      </th>
                      <th scope="col">Payment</th>
                      <th scope="col">Status</th>
                      <th scope="col" className="ord-col-act">
                        Action
                      </th>
                    </tr>
                  </thead>
                  <tbody>
                    {visibleOrders.map((o) => {
                      const detail = detailsMap.get(o.orderId);
                      return (
                        <tr key={o.orderId}>
                          <td>
                            <div className="ord-cell-order">
                              <Link className="ord-ref num" to={`${ordersPath}/${o.orderId}`}>
                                {o.orderReference}
                              </Link>
                              <span className="ord-sub">{pluralise(o.itemCount, 'item')}</span>
                            </div>
                          </td>
                          <td>
                            <ProductCell detail={detail} covers={covers} />
                          </td>
                          <td>
                            <div className="ord-cell-placed">
                              <time dateTime={o.placedAt} title={formatDateTime(o.placedAt)}>
                                {formatRelativeTime(o.placedAt)}
                              </time>
                              <span className="ord-sub">{formatDateTime(o.placedAt)}</span>
                            </div>
                          </td>
                          <td className="ord-num ord-total">{formatPaise(o.totalPayablePaise)}</td>
                          <td>
                            <PaymentCell order={o} />
                          </td>
                          <td>
                            <StatusCell order={o} />
                          </td>
                          <td className="ord-col-act">
                            <RowActions order={o} detail={detail} ordersPath={ordersPath} onQuickAdvance={setPendingAdvance} />
                          </td>
                        </tr>
                      );
                    })}
                  </tbody>
                </table>
              </div>
            )}

            <div className="ord-footer">
              <p className="ord-muted" aria-live="polite">
                {filters.range === 'all'
                  ? `Showing ${String(orders.length)} of ${String(total)} ${total === 1 ? 'order' : 'orders'}`
                  : `Showing ${String(visibleOrders.length)} ${visibleOrders.length === 1 ? 'order' : 'orders'} in ${DATE_RANGE_LABELS[filters.range].toLowerCase()}${list.hasNextPage ? ' (on loaded pages)' : ''}`}
              </p>
              {list.hasNextPage ? (
                <Button
                  variant="secondary"
                  size="sm"
                  disabled={list.isFetchingNextPage}
                  onClick={() => {
                    void list.fetchNextPage();
                  }}
                >
                  {list.isFetchingNextPage ? 'Loading…' : 'Show more orders'}
                </Button>
              ) : null}
            </div>

            {list.isFetchNextPageError ? (
              <div className="alert alert--critical" role="alert">
                <p>More orders could not be loaded. Try “Show more orders” again.</p>
              </div>
            ) : null}
          </>
        )}
      </section>

      {pendingAdvance !== null ? (
        <InlineAdvanceDialog
          key={pendingAdvance.orderId}
          pending={pendingAdvance}
          onFlash={setFlash}
          onClose={() => {
            setPendingAdvance(null);
          }}
        />
      ) : null}
    </div>
  );
}
