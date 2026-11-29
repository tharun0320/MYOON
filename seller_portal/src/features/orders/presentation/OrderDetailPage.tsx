import { useState } from 'react';
import { Link, useParams } from 'react-router';
import {
  ORDER_ACTOR_LABELS,
  ORDER_NOTES_MAX,
  PAYMENT_STATUS_LABELS,
  CANCELLATION_REASON_MAX,
  CANCELLATION_REASON_MIN,
  formatPaise,
  isOnlinePayment,
  isRepositoryError,
  type ProductId,
  type SellerAdvanceTarget,
  type SellerOrderDetail,
  type SellerOrderItem,
} from '@myoon/contracts';
import { useRepositories } from '../../../app/repositories';
import { SELLER_CANCELLATION_DECISIONS, type SellerCancellationDecision } from '../domain/order-repository';
import { formatDateTime, formatRelativeTime } from '../../../shared/lib/format';
import { Badge } from '../../../shared/ui/Badge';
import { Button } from '../../../shared/ui/Button';
import { DataTable, type Column } from '../../../shared/ui/DataTable';
import { TextAreaField } from '../../../shared/ui/Field';
import { PageHeader } from '../../../shared/ui/PageHeader';
import { Panel } from '../../../shared/ui/Panel';
import { EmptyState, ErrorState, LoadingState, PermissionDeniedState } from '../../../shared/ui/States';
import { useProductCovers } from '../../dashboard/dashboard-queries';
import { ProductThumb } from '../../products/presentation/ProductThumb';
import { useActiveStore } from '../../stores/active-store';
import { useAdvanceOrder, useCancelOrder, useOrder, useReviewCancellation } from '../order-queries';
import { HandoverPanel } from './HandoverPanel';
import { OrderActionDialog } from './OrderActionDialog';
import {
  ADVANCE_ACTIONS,
  ORDER_STATUS_DOT,
  ORDER_STATUS_TEXT_TONE,
  PAYMENT_METHOD_LABELS,
  REQUEST_STATUS_LABELS,
  REQUEST_STATUS_TONE,
  STATUS_EXPLANATIONS,
  advanceMessage,
  cancelMessage,
  describeOrderError,
  reviewMessage,
  ORDER_EVENT_LABELS,
  ORDER_STATUS_LABELS,
} from './order-labels';
import { OrdersFixtureNote } from './OrdersFixtureNote';

export interface Flash {
  tone: 'success' | 'warning';
  text: string;
}

type DialogState =
  | { kind: 'advance'; target: SellerAdvanceTarget; label: string; help: string }
  | { kind: 'cancel' }
  | null;

// Sellers accept or escalate; only MYOON can decide against the customer (owner decision, 2026-11-26).
const REVIEW_COPY: Readonly<
  Record<SellerCancellationDecision, { title: string; confirm: string; help: string; danger: boolean; noteLabel: string; noteHint?: string | undefined }>
> = {
  approve: {
    title: 'Approve the cancellation',
    confirm: 'Approve and cancel order',
    help: 'The order is cancelled and the items go back to your stock.',
    danger: true,
    noteLabel: 'Note',
  },
  escalate: {
    title: 'Send to the MYOON team',
    confirm: 'Send to MYOON',
    help: 'The MYOON team reviews the request and decides. The order stays on hold until then: it cannot move forward or be handed over.',
    danger: false,
    noteLabel: 'Why MYOON should review it',
    noteHint: 'For example: the order is already packed or ready for dispatch, or you are unsure the request can be cancelled.',
  },
};

export function OrderDetailPage() {
  const { can, basePath } = useActiveStore();
  const { orderId = '' } = useParams();
  if (!can('orders.view_and_advance')) {
    return (
      <div className="ord-detail-page">
        <PageHeader title="Order" />
        <Panel>
          <PermissionDeniedState what="orders for this store" storePath={basePath} />
        </Panel>
      </div>
    );
  }
  return <OrderDetail key={orderId} orderId={orderId} ordersPath={`${basePath}/orders`} />;
}

function OrderDetail({ orderId, ordersPath }: { orderId: string; ordersPath: string }) {
  const order = useOrder(orderId);
  const [flash, setFlash] = useState<Flash | null>(null);
  const back = (
    <Link to={ordersPath} className="back-link">
      ← All orders
    </Link>
  );

  if (order.isPending) {
    return (
      <div className="ord-detail-page">
        {back}
        <Panel>
          <LoadingState label="Loading order" lines={8} />
        </Panel>
      </div>
    );
  }
  if (order.isError) {
    const missing = isRepositoryError(order.error) && order.error.kind === 'not_found';
    return (
      <div className="ord-detail-page">
        {back}
        <PageHeader title="Order" />
        <Panel>
          {missing ? (
            <EmptyState icon="orders" title="This order is not available" detail="It may belong to another store, or the link may be wrong." />
          ) : (
            <ErrorState
              error={order.error}
              onRetry={() => {
                void order.refetch();
              }}
            />
          )}
        </Panel>
      </div>
    );
  }

  const detail = order.data;
  const statusTone = ORDER_STATUS_TEXT_TONE[detail.status];
  return (
    <div className="ord-detail-page">
      {back}
      <PageHeader
        title={detail.orderReference}
        lede={
          <span className="order-head">
            <span className={statusTone !== undefined ? `ord-status ord-status--${statusTone}` : 'ord-status'}>
              <span className={`ord-dot ord-dot--${ORDER_STATUS_DOT[detail.status]}`} aria-hidden="true" />
              {ORDER_STATUS_LABELS[detail.status]}
            </span>
            <span>
              Placed <time dateTime={detail.placedAt} title={formatDateTime(detail.placedAt)}>{formatRelativeTime(detail.placedAt)}</time>
            </span>
          </span>
        }
      />
      <div className="stack">
        <OrdersFixtureNote />
        <div aria-live="polite">
          {flash !== null && (
            <div className={`alert ${flash.tone === 'success' ? 'alert--success' : 'alert--warning'}`} role="status">
              <p>{flash.text}</p>
            </div>
          )}
        </div>
        <div className="order-detail">
          <div className="order-detail__main">
            <NextStep detail={detail} onFlash={setFlash} />
            <CancellationRequestPanel detail={detail} onFlash={setFlash} />
            <HandoverPanel detail={detail} onFlash={setFlash} />
            <ItemsPanel detail={detail} />
            <TimelinePanel detail={detail} />
          </div>
          <div className="order-detail__side">
            <PaymentPanel detail={detail} />
            <DeliveryPanel detail={detail} />
          </div>
        </div>
      </div>
    </div>
  );
}

function NextStep({ detail, onFlash }: { detail: SellerOrderDetail; onFlash: (flash: Flash) => void }) {
  const [dialog, setDialog] = useState<DialogState>(null);
  const [text, setText] = useState('');
  const [error, setError] = useState<string | null>(null);
  const advance = useAdvanceOrder(detail.orderId);
  const cancel = useCancelOrder(detail.orderId);

  const advanceStep = ADVANCE_ACTIONS.find((step) => detail.availableActions.includes(step.action));
  const canCancel = detail.availableActions.includes('cancel');
  const openRequest = detail.cancellationRequest !== null && (detail.cancellationRequest.status === 'pending' || detail.cancellationRequest.status === 'escalated');

  const open = (next: DialogState) => {
    setText('');
    setError(null);
    setDialog(next);
  };

  const fail = (err: unknown) => {
    const view = describeOrderError(err);
    if (view.final) {
      setDialog(null);
      onFlash({ tone: 'warning', text: view.message });
    } else {
      setError(view.message);
    }
  };

  const onConfirm = () => {
    if (dialog?.kind === 'advance') {
      if (text.trim().length > ORDER_NOTES_MAX) {
        setError(`Keep the note under ${String(ORDER_NOTES_MAX)} characters.`);
        return;
      }
      advance.mutate(
        { target: dialog.target, notes: text.trim() === '' ? null : text.trim() },
        {
          onSuccess: (result) => {
            setDialog(null);
            onFlash({ tone: result.outcome === 'SUCCESS' ? 'success' : 'warning', text: advanceMessage(result) });
          },
          onError: fail,
        },
      );
    } else if (dialog?.kind === 'cancel') {
      const reason = text.trim();
      if (reason.length < CANCELLATION_REASON_MIN) {
        setError(`Give the customer a reason of at least ${String(CANCELLATION_REASON_MIN)} characters.`);
        return;
      }
      cancel.mutate(
        { reason },
        {
          onSuccess: (result) => {
            setDialog(null);
            onFlash({ tone: result.outcome === 'CANCELLED' ? 'success' : 'warning', text: cancelMessage(result) });
          },
          onError: fail,
        },
      );
    }
  };

  const nothingToDo = advanceStep === undefined && !canCancel;
  return (
    <Panel title="Next step" className="order-next">
      <p>{STATUS_EXPLANATIONS[detail.status]}</p>
      {openRequest && detail.status === 'packing' ? (
        <p className="order-next__hold">The customer asked to cancel. Moving the order forward waits until that request is decided.</p>
      ) : null}
      {!nothingToDo ? (
        <div className="order-next__actions">
          {advanceStep !== undefined && (
            <Button
              onClick={() => {
                open({ kind: 'advance', target: advanceStep.target, label: advanceStep.label, help: advanceStep.help });
              }}
            >
              {advanceStep.label}
            </Button>
          )}
          {canCancel && (
            <Button
              variant="secondary"
              onClick={() => {
                open({ kind: 'cancel' });
              }}
            >
              Cancel order
            </Button>
          )}
        </div>
      ) : null}

      {dialog?.kind === 'advance' && (
        <OrderActionDialog
          title={dialog.label}
          orderReference={detail.orderReference}
          confirmLabel={dialog.label}
          pending={advance.isPending}
          error={error}
          onConfirm={onConfirm}
          onClose={() => {
            setDialog(null);
          }}
        >
          <p>{dialog.help}</p>
          <TextAreaField
            label="Note for the order history"
            labelNote="optional"
            rows={3}
            maxLength={ORDER_NOTES_MAX}
            value={text}
            onChange={(event) => {
              setText(event.target.value);
            }}
            hint="Customers do not see this note."
          />
        </OrderActionDialog>
      )}
      {dialog?.kind === 'cancel' && (
        <OrderActionDialog
          title="Cancel this order"
          orderReference={detail.orderReference}
          confirmLabel="Cancel order"
          confirmVariant="danger"
          pending={cancel.isPending}
          error={error}
          onConfirm={onConfirm}
          onClose={() => {
            setDialog(null);
          }}
        >
          <p>
            {isOnlinePayment(detail.payment.method) && detail.payment.status === 'collected'
              ? 'The customer paid online, so MYOON queues a refund.'
              : 'No payment will be collected.'}{' '}
            The items go back to your stock. This cannot be undone.
          </p>
          {detail.cancellationRequest?.status === 'pending' || detail.cancellationRequest?.status === 'escalated' ? (
            <p>The customer’s open cancellation request is marked approved.</p>
          ) : null}
          <TextAreaField
            label="Reason for the customer"
            rows={3}
            minLength={CANCELLATION_REASON_MIN}
            maxLength={CANCELLATION_REASON_MAX}
            required
            value={text}
            onChange={(event) => {
              setText(event.target.value);
            }}
            hint="At least 3 characters. The customer sees this reason."
          />
        </OrderActionDialog>
      )}
    </Panel>
  );
}

function CancellationRequestPanel({ detail, onFlash }: { detail: SellerOrderDetail; onFlash: (flash: Flash) => void }) {
  const request = detail.cancellationRequest;
  const [decision, setDecision] = useState<SellerCancellationDecision | null>(null);
  const [notes, setNotes] = useState('');
  const [error, setError] = useState<string | null>(null);
  const review = useReviewCancellation();
  if (request === null) return null;

  const canReview = detail.availableActions.includes('review_cancellation');
  // Once escalated, MYOON decides; the seller may still accept the customer's request.
  const decisions: readonly SellerCancellationDecision[] = request.status === 'pending' ? SELLER_CANCELLATION_DECISIONS : ['approve'];
  const copy = decision !== null ? REVIEW_COPY[decision] : null;

  const confirm = () => {
    if (decision === null) return;
    if (notes.trim().length > ORDER_NOTES_MAX) {
      setError(`Keep the note under ${String(ORDER_NOTES_MAX)} characters.`);
      return;
    }
    review.mutate(
      { requestId: request.requestId, decision, notes: notes.trim() === '' ? null : notes.trim() },
      {
        onSuccess: (result) => {
          setDecision(null);
          onFlash({ tone: 'success', text: reviewMessage(result) });
        },
        onError: (err) => {
          const view = describeOrderError(err);
          if (view.final) {
            setDecision(null);
            onFlash({ tone: 'warning', text: view.message });
          } else {
            setError(view.message);
          }
        },
      },
    );
  };

  return (
    <Panel
      title="Cancellation request"
      className="order-request"
      aside={<Badge tone={REQUEST_STATUS_TONE[request.status]}>{REQUEST_STATUS_LABELS[request.status]}</Badge>}
    >
      <dl className="order-facts">
        <div>
          <dt>Customer’s reason</dt>
          <dd>{request.reason}</dd>
        </div>
        <div>
          <dt>Asked</dt>
          <dd>
            <time dateTime={request.createdAt}>{formatDateTime(request.createdAt)}</time>
          </dd>
        </div>
        {request.reviewNotes !== null && (
          <div>
            <dt>Notes</dt>
            <dd>{request.reviewNotes}</dd>
          </div>
        )}
      </dl>
      {request.status === 'pending' && canReview ? (
        <p className="muted">Approve the cancellation, or send it to the MYOON team if it needs review. Only MYOON can decline a customer’s request.</p>
      ) : null}
      {request.status === 'escalated' ? (
        <p className="muted">The MYOON team is reviewing this request and will decide. You can still approve the cancellation.</p>
      ) : null}
      {canReview ? (
        <div className="order-next__actions">
          {decisions.map((d) => (
            <Button
              key={d}
              variant={d === 'approve' ? 'danger' : 'secondary'}
              onClick={() => {
                setNotes('');
                setError(null);
                setDecision(d);
              }}
            >
              {REVIEW_COPY[d].confirm}
            </Button>
          ))}
        </div>
      ) : request.status === 'pending' || request.status === 'escalated' ? (
        <p className="muted">An owner or manager decides cancellation requests.</p>
      ) : null}

      {decision !== null && copy !== null && (
        <OrderActionDialog
          title={copy.title}
          orderReference={detail.orderReference}
          confirmLabel={copy.confirm}
          confirmVariant={copy.danger ? 'danger' : 'primary'}
          pending={review.isPending}
          error={error}
          onConfirm={confirm}
          onClose={() => {
            setDecision(null);
          }}
        >
          <p>{copy.help}</p>
          <TextAreaField
            label={copy.noteLabel}
            labelNote="optional"
            rows={3}
            maxLength={ORDER_NOTES_MAX}
            hint={copy.noteHint}
            value={notes}
            onChange={(event) => {
              setNotes(event.target.value);
            }}
          />
        </OrderActionDialog>
      )}
    </Panel>
  );
}

function ItemCover({
  productId,
  name,
  covers,
}: {
  productId: ProductId;
  name: string;
  covers: ReadonlyMap<ProductId, Parameters<typeof ProductThumb>[0]['image'] | undefined>;
}) {
  const { fixtureControls } = useRepositories();
  const image = covers.get(productId);
  if (image === undefined) return <span className="thumb thumb--loading" aria-hidden="true" />;
  const previewSrc = fixtureControls?.getDemoThumbnail?.(productId) ?? null;
  return <ProductThumb image={image} name={name} size="sm" previewSrc={previewSrc} />;
}

function ItemsPanel({ detail }: { detail: SellerOrderDetail }) {
  const t = detail.totals;
  const covers = useProductCovers(detail.items.map((i) => i.productId));
  const columns: readonly Column<SellerOrderItem>[] = [
    {
      key: 'item',
      header: 'Item',
      primary: true,
      render: (i) => (
        <span className="order-item-row">
          <ItemCover productId={i.productId} name={i.name} covers={covers} />
          <span className="order-item">
            <span>{i.name}</span>
            {i.size !== null || i.color !== null ? <span className="muted">{[i.size, i.color].filter(Boolean).join(' · ')}</span> : null}
          </span>
        </span>
      ),
    },
    { key: 'hsn', header: 'HSN', render: (i) => <span className="num">{i.hsnCode}</span> },
    { key: 'qty', header: 'Qty', numeric: true, render: (i) => i.quantity },
    { key: 'unit', header: 'Unit price', numeric: true, render: (i) => formatPaise(i.unitPricePaise) },
    { key: 'line', header: 'Line total', numeric: true, render: (i) => formatPaise(i.lineTotalPaise) },
  ];
  return (
    <Panel title="Items">
      <DataTable caption="Items in this order" columns={columns} rows={detail.items} rowKey={(i) => i.id} />
      <dl className="order-totals">
        <div>
          <dt>Subtotal</dt>
          <dd className="num">{formatPaise(t.subtotalPaise)}</dd>
        </div>
        <div>
          <dt>Delivery fee</dt>
          <dd className="num">{t.deliveryFeePaise === 0 ? 'Free' : formatPaise(t.deliveryFeePaise)}</dd>
        </div>
        <div className="order-totals__total">
          <dt>Total payable</dt>
          <dd className="num">{formatPaise(t.totalPayablePaise)}</dd>
        </div>
      </dl>
      <p className="muted order-totals__tax">
        Prices include GST of {formatPaise(t.taxPaise)}
        {t.isInterstate ? ` (IGST ${formatPaise(t.igstPaise)})` : ` (CGST ${formatPaise(t.cgstPaise)}, SGST ${formatPaise(t.sgstPaise)})`}. Totals are
        calculated by MYOON.
      </p>
    </Panel>
  );
}

function PaymentPanel({ detail }: { detail: SellerOrderDetail }) {
  const p = detail.payment;
  return (
    <Panel title="Payment">
      <dl className="order-facts">
        <div>
          <dt>Method</dt>
          <dd>{PAYMENT_METHOD_LABELS[p.method]}</dd>
        </div>
        <div>
          <dt>Status</dt>
          <dd>{PAYMENT_STATUS_LABELS[p.status]}</dd>
        </div>
        <div>
          <dt>Amount</dt>
          <dd className="num">{formatPaise(p.amountPaise)}</dd>
        </div>
        {p.collectedAt !== null && (
          <div>
            <dt>Collected</dt>
            <dd>
              <time dateTime={p.collectedAt}>{formatDateTime(p.collectedAt)}</time>
            </dd>
          </div>
        )}
      </dl>
    </Panel>
  );
}

function DeliveryPanel({ detail }: { detail: SellerOrderDetail }) {
  const c = detail.cancellation;
  return (
    <>
      <Panel title="Delivery area">
        <p>
          {detail.delivery.area.city} {detail.delivery.area.postalCode}
        </p>
        <p className="muted">The customer’s name, phone and address are not shown in the seller portal. The delivery partner receives them.</p>
      </Panel>
      {c !== null && (
        <Panel title="Cancellation">
          <dl className="order-facts">
            <div>
              <dt>Cancelled by</dt>
              <dd>{c.actor !== null ? ORDER_ACTOR_LABELS[c.actor] : 'Not recorded'}</dd>
            </div>
            <div>
              <dt>When</dt>
              <dd>
                <time dateTime={c.cancelledAt}>{formatDateTime(c.cancelledAt)}</time>
              </dd>
            </div>
            {c.reason !== null && (
              <div>
                <dt>Reason</dt>
                <dd>{c.reason}</dd>
              </div>
            )}
          </dl>
        </Panel>
      )}
    </>
  );
}

function TimelinePanel({ detail }: { detail: SellerOrderDetail }) {
  return (
    <Panel title="History">
      <ol className="order-timeline">
        {detail.events.map((event) => (
          <li key={event.id} className="order-timeline__item">
            <span className="order-timeline__title">
              {event.fromStatus !== null && event.fromStatus === event.toStatus ? 'Cancellation request update' : ORDER_EVENT_LABELS[event.toStatus]}
            </span>
            <span className="order-timeline__meta">
              {ORDER_ACTOR_LABELS[event.actorType]} · <time dateTime={event.createdAt}>{formatDateTime(event.createdAt)}</time>
            </span>
            {event.notes !== null && <span className="order-timeline__notes">{event.notes}</span>}
          </li>
        ))}
      </ol>
    </Panel>
  );
}
