import type { ReactNode } from 'react';
import { Link } from 'react-router';
import {
  ORDER_STATUSES,
  classifyInventory,
  type SellerDashboardSummary,
} from '@myoon/contracts';
import { formatDateTime, pluralise } from '../../../shared/lib/format';
import { useRepositories } from '../../../app/repositories';
import { STORE_STATUS_EXPLANATION } from '../../../shared/lib/labels';
import { Icon, type IconName } from '../../../shared/ui/Icon';
import { EmptyState, ErrorState, LoadingState } from '../../../shared/ui/States';
import { ORDER_STATUS_DOT, ORDER_STATUS_LABELS, ORDER_STATUS_TEXT_TONE, PAYMENT_METHOD_LABELS } from '../../orders/presentation/order-labels';
import { ProductThumb } from '../../products/presentation/ProductThumb';
import { useActiveStore } from '../../stores/active-store';
import { useDashboardQuery, useFirstProducts, useProductCovers } from '../dashboard-queries';
import { rupees, shortAgo } from '../sales-chart';
import { SalesReport } from './SalesReport';

/** The portal's seller vocabulary (packed orders are "Ready for dispatch"), shared with Orders. */
const DASHBOARD_STATUS_LABELS = ORDER_STATUS_LABELS;
const RECENT_ROWS = 5;
const STOCK_ROWS = 5;

function Kpi({
  icon,
  label,
  value,
  tone,
  children,
}: {
  icon: IconName;
  label: string;
  value: ReactNode;
  tone?: 'warn';
  children: ReactNode;
}) {
  return (
    <section className="ov-kpi kpi-strip__cell" aria-label={label}>
      <span className={tone === undefined ? 'ov-kpi__icon kpi-strip__icon' : `ov-kpi__icon kpi-strip__icon kpi-strip__icon--${tone}`} aria-hidden="true">
        <Icon name={icon} size={16} />
      </span>
      <div className="ov-kpi__body kpi-strip__body">
        <p className="ov-kpi__label kpi-strip__label">{label}</p>
        <p className={`ov-kpi__value kpi-strip__value num${tone !== undefined && typeof value === 'number' && value > 0 ? ` kpi-strip__value--${tone}` : ''}`}>{value}</p>
        <p className="ov-kpi__note kpi-strip__note">{children}</p>
      </div>
    </section>
  );
}

function Kpis({ summary, canOrders }: { summary: SellerDashboardSummary; canOrders: boolean }) {
  const { orders, products } = summary;
  const received = ORDER_STATUSES.reduce((sum, status) => sum + orders.countsByStatus[status], 0);
  return (
    <div className="ov-kpis kpi-strip">
      {orders.deliveredRevenuePaise !== null ? (
        <Kpi icon="rupee" label="Delivered sales" value={rupees(orders.deliveredRevenuePaise)}>
          From {pluralise(orders.countsByStatus.delivered, 'delivered order')}
        </Kpi>
      ) : (
        <Kpi icon="check" label="Delivered orders" value={orders.countsByStatus.delivered}>
          Sales figures are visible to owners and managers
        </Kpi>
      )}
      {canOrders ? (
        <>
          <Kpi icon="bag" label="Orders received" value={received}>
            {orders.countsByStatus.cancelled} cancelled
          </Kpi>
          <Kpi icon="alert" label="Orders requiring action" value={orders.awaitingAction} tone="warn">
            {orders.openCancellationRequests > 0 ? (
              <span className="ov-alert">
                <Icon name="alert" size={14} />
                {pluralise(orders.openCancellationRequests, 'cancellation request')}
              </span>
            ) : (
              'No cancellation requests'
            )}
          </Kpi>
        </>
      ) : null}
      <Kpi
        icon="products"
        label="Listed products"
        value={
          <>
            {products.listed} <small>of {products.total}</small>
          </>
        }
      >
        {products.hiddenByModeration} awaiting MYOON review
      </Kpi>
    </div>
  );
}

function Pipeline({ summary, canOrders }: { summary: SellerDashboardSummary; canOrders: boolean }) {
  const { basePath } = useActiveStore();
  const { orders } = summary;
  if (!canOrders) {
    return (
      <section className="ov-card ov-pipe" aria-labelledby="ov-pipe-title">
        <div className="ov-card__head">
          <h2 className="ov-card__title" id="ov-pipe-title">
            Order pipeline
          </h2>
        </div>
        <EmptyState
          icon="orders"
          title={summary.store.status === 'approved' ? 'Your role does not include orders' : 'Orders start after approval'}
          detail={
            <p>
              {summary.store.status === 'approved' ? 'Ask the store owner if you need to work on orders.' : 'Customers can order once MYOON approves this store.'}
            </p>
          }
        />
      </section>
    );
  }
  const max = Math.max(1, ...ORDER_STATUSES.map((status) => orders.countsByStatus[status]));
  return (
    <section className="ov-card ov-pipe" aria-labelledby="ov-pipe-title">
      <div className="ov-card__head">
        <div>
          <h2 className="ov-card__title" id="ov-pipe-title">
            Order pipeline
          </h2>
          <p className="ov-card__sub">Last 7 days, by status</p>
        </div>
      </div>
      <ul className="ov-pipe__list" aria-label="Orders by fulfilment step">
        {ORDER_STATUSES.map((status) => {
          const count = orders.countsByStatus[status];
          return (
            <li key={status} className="ov-pipe__row">
              <span className="ov-pipe__label">{DASHBOARD_STATUS_LABELS[status]}</span>
              <span className="ov-pipe__count num">{count}</span>
              <span className="ov-pipe__track" aria-hidden="true">
                {/* Same colour as the order's status dot (ORDER_STATUS_DOT is the single status-colour map). */}
                <span className={`ov-pipe__fill ord-dot--${ORDER_STATUS_DOT[status]}`} style={{ width: `${String((count / max) * 100)}%` }} />
              </span>
            </li>
          );
        })}
      </ul>
      <div className="ov-card__foot">
        {orders.openCancellationRequests > 0 ? (
          <span className="ov-alert">
            <Icon name="alert" size={16} />
            {pluralise(orders.openCancellationRequests, 'cancellation request')}
          </span>
        ) : (
          <span className="ov-muted">No cancellation requests</span>
        )}
        <Link className="ov-link" to={`${basePath}/orders`}>
          Open orders
          <Icon name="arrowRight" size={15} />
        </Link>
      </div>
    </section>
  );
}

/** A thumbnail while its photo loads, then the product's cover (or the no-photo tile). */
function Thumb({
  image,
  name,
  productId,
}: {
  image: Parameters<typeof ProductThumb>[0]['image'] | undefined;
  name: string;
  productId?: string | undefined;
}) {
  const { fixtureControls } = useRepositories();
  if (image === undefined) return <span className="thumb thumb--loading" aria-hidden="true" />;
  const previewSrc = productId !== undefined ? (fixtureControls?.getDemoThumbnail?.(productId) ?? null) : null;
  return <ProductThumb image={image} name={name} size="sm" previewSrc={previewSrc} />;
}

function RecentOrders({ summary }: { summary: SellerDashboardSummary }) {
  const { basePath } = useActiveStore();
  const rows = summary.recentOrders.slice(0, RECENT_ROWS);
  const firstProducts = useFirstProducts(rows.map((order) => order.orderId));
  const covers = useProductCovers([...firstProducts.values()].map((first) => first.productId));
  return (
    <section className="ov-card ov-orders" aria-labelledby="ov-orders-title">
      <div className="ov-card__head">
        <div>
          <h2 className="ov-card__title" id="ov-orders-title">
            Recent orders
          </h2>
          <p className="ov-card__sub">Latest customer orders from your store</p>
        </div>
        <Link className="ov-link ov-link--teal" to={`${basePath}/orders`}>
          View all orders
          <Icon name="arrowRight" size={15} />
        </Link>
      </div>
      {rows.length === 0 ? (
        <EmptyState title="No orders in the last 7 days" detail={<p>New orders appear here as soon as customers place them.</p>} />
      ) : (
        <div className="ov-table-wrap">
          <table className="ov-table">
            <caption className="visually-hidden">Most recent orders. Customer contact details are not shown to sellers.</caption>
            <thead>
              <tr>
                <th scope="col">Order</th>
                <th scope="col">Placed</th>
                <th scope="col" className="ov-num">
                  Total
                </th>
                <th scope="col" className="ov-col-pay">
                  Payment
                </th>
                <th scope="col">Status</th>
                <th scope="col" className="ov-col-act">
                  <span className="visually-hidden">Action</span>
                </th>
              </tr>
            </thead>
            <tbody>
              {rows.map((order) => {
                const first = firstProducts.get(order.orderId);
                const statusTone = ORDER_STATUS_TEXT_TONE[order.status];
                return (
                  <tr key={order.orderId}>
                    <td>
                      <span className="ov-order">
                        <Thumb
                          image={first === undefined ? undefined : covers.get(first.productId)}
                          name={first?.name ?? order.orderReference}
                          productId={first?.productId}
                        />
                        <span>
                          <Link className="ov-order__ref num" to={`orders/${order.orderId}`}>
                            {order.orderReference}
                          </Link>
                          <span className="ov-order__items">{pluralise(order.itemCount, 'item')}</span>
                        </span>
                      </span>
                    </td>
                    <td className="ov-muted">
                      <time dateTime={order.placedAt} title={formatDateTime(order.placedAt)}>
                        {shortAgo(order.placedAt)}
                      </time>
                    </td>
                    <td className="ov-num ov-strong">{rupees(order.totalPayablePaise)}</td>
                    <td className="ov-col-pay ov-muted">{PAYMENT_METHOD_LABELS[order.paymentMethod]}</td>
                    <td>
                      <span className={statusTone !== undefined ? `ov-status ov-status--${statusTone}` : 'ov-status'}>
                        <span className={`ov-dot ov-dot--${ORDER_STATUS_DOT[order.status]}`} aria-hidden="true" />
                        {DASHBOARD_STATUS_LABELS[order.status]}
                      </span>
                      {order.hasOpenCancellationRequest ? <span className="ov-flag">Cancel requested</span> : null}
                    </td>
                    <td className="ov-col-act">
                      <Link
                        className="ov-row-action"
                        to={`orders/${order.orderId}`}
                        aria-label={`View order details (${order.orderReference.slice(-4)})`}
                        title="Open order"
                      >
                        <Icon name="chevronRight" size={18} />
                      </Link>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      )}
    </section>
  );
}

function StockToCheck({ summary }: { summary: SellerDashboardSummary }) {
  const { basePath, can } = useActiveStore();
  const rows = summary.inventoryWarnings.slice(0, STOCK_ROWS);
  const covers = useProductCovers(rows.map((warning) => warning.productId));
  const more = summary.inventoryWarnings.length - rows.length;
  return (
    <section className="ov-card ov-stock" aria-labelledby="ov-stock-title">
      <div className="ov-card__head">
        <div>
          <h2 className="ov-card__title" id="ov-stock-title">
            Stock to check
          </h2>
          <p className="ov-card__sub">Sold out or nearly out</p>
        </div>
      </div>
      {rows.length === 0 ? (
        <EmptyState icon="check" title="Stock looks fine" detail={<p>Products running low or sold out will show here.</p>} />
      ) : (
        <ul className="ov-stock__list">
          {rows.map((warning) => {
            const soldOut = classifyInventory(warning.inventory) === 'out_of_stock';
            return (
              <li key={`${warning.offerId}:${warning.variantId ?? 'base'}`} className="ov-stock__row">
                <Thumb image={covers.get(warning.productId)} name={warning.productName} productId={warning.productId} />
                <span className="ov-stock__text">
                  <span className="ov-stock__name">{warning.productName}</span>
                  {warning.variantLabel !== null ? <span className="ov-stock__variant">{warning.variantLabel}</span> : null}
                </span>
                <span className={soldOut ? 'ov-status ov-status--out' : 'ov-status ov-status--low'}>
                  <span className={`ov-dot ov-dot--${soldOut ? 'red' : 'amber'}`} aria-hidden="true" />
                  {soldOut ? 'Sold out' : `Only ${String(warning.inventory.stockQuantity ?? 0)} left`}
                </span>
              </li>
            );
          })}
        </ul>
      )}
      {can('stock.adjust') || more > 0 ? (
        <div className="ov-card__foot">
          {can('stock.adjust') ? (
            <Link className="ov-link" to={`${basePath}/inventory`}>
              View inventory
              <Icon name="arrowRight" size={15} />
            </Link>
          ) : (
            <span />
          )}
          {more > 0 ? <span className="ov-muted">{pluralise(more, 'more item')} to check</span> : null}
        </div>
      ) : null}
    </section>
  );
}

/** `/s/:storeId` — the store overview. Its title sits in the shell header (route handle). */
export function DashboardPage() {
  const query = useDashboardQuery();
  const { can } = useActiveStore();

  if (query.isPending) {
    return (
      <div className="ov" aria-busy="true">
        <div className="ov-card ov-loading">
          <LoadingState label="Loading store overview" lines={4} />
        </div>
      </div>
    );
  }

  if (query.isError) {
    return (
      <div className="ov">
        <div className="ov-card ov-loading">
          <ErrorState error={query.error} onRetry={() => void query.refetch()} />
        </div>
      </div>
    );
  }

  const summary = query.data;
  const canOrders = can('orders.view_and_advance');
  return (
    <div className="ov">
      {summary.store.status !== 'approved' ? (
        <p className="ov-note" role="note">
          <Icon name="info" size={18} />
          {STORE_STATUS_EXPLANATION[summary.store.status]}
        </p>
      ) : null}
      <Kpis summary={summary} canOrders={canOrders} />
      <div className="ov-row">
        {summary.orders.deliveredRevenuePaise !== null ? <SalesReport /> : null}
        <Pipeline summary={summary} canOrders={canOrders} />
      </div>
      <div className="ov-row ov-row--bottom">
        {canOrders ? <RecentOrders summary={summary} /> : null}
        <StockToCheck summary={summary} />
      </div>
      <p className="ov-updated">
        Figures calculated by the server at <time dateTime={summary.generatedAt}>{formatDateTime(summary.generatedAt)}</time>.
      </p>
    </div>
  );
}

