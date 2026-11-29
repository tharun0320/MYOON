/**
 * Fixture implementation of SellerOrderRepository (Stage S1B-3).
 *
 * Simulates the server so the UI is built against the real behaviour:
 * - transitions, refusals and JSON results copied from local proposals 013, 014/020, 018, 021;
 * - every result is built as the SQL's snake_case JSON, then parsed by the contract mappers;
 * - the S0 capability matrix and store status (design summary A3, A4);
 * - not-found for foreign or unknown orders (A5);
 * - no recipient contact data anywhere (A8).
 * All mutations run synchronously after the simulated latency, which models the SQL
 * row lock: two concurrent calls see each other's effects, never a half-applied state.
 */
import {
  ADVANCE_FROM,
  CANCELLATION_REASON_MAX,
  CANCELLATION_REASON_MIN,
  HANDOVER_VALIDITY_MINUTES,
  ORDER_NOTES_MAX,
  ORDER_STATUSES,
  ORDER_STATUS_FILTERS,
  RepositoryError,
  RequestIdSchema,
  SELLER_ADVANCE_TARGETS,
  SELLER_CANCELLABLE_STATUSES,
  SellerOrderDetailSchema,
  SellerOrderListQuerySchema,
  isOnlinePayment,
  roleHasCapabilityHint,
  toAdvanceResult,
  toCancelResult,
  toHandoverResult,
  toReviewResult,
  type AssignmentStatus,
  type CancellationRequestStatus,
  type HandoverStatus,
  type OrderActorType,
  type OrderEventStatus,
  type OrderStatus,
  type OrderStatusFilter,
  type PaymentMethod,
  type PaymentStatus,
  type SellerAdvanceTarget,
  type SellerCapability,
  type SellerOrderAction,
  type SellerOrderDetail,
  type SellerOrderListPage,
  type SellerOrderListQuery,
  type SellerOrderSummary,
} from '@myoon/contracts';
import { SELLER_CANCELLATION_DECISIONS, type SellerOrderRepository } from '../features/orders/domain/order-repository';
import { FIXTURE_RIDERS, ORDER_SEED, type OrderSeed } from './orders-seed';
import type { CatalogAccess, FixtureCatalog } from './products';

/* ------------------------------------------------------------------ */
/* Records                                                             */
/* ------------------------------------------------------------------ */

interface ItemRecord {
  id: string;
  productId: string;
  variantId: string | null;
  name: string;
  size: string | null;
  color: string | null;
  hsnCode: string;
  quantity: number;
  unitPricePaise: number;
  lineTotalPaise: number;
  taxPaise: number;
}

interface EventRecord {
  id: string;
  fromStatus: OrderStatus | null;
  toStatus: OrderEventStatus;
  actorType: OrderActorType;
  actorId: string | null;
  notes: string | null;
  createdAt: string;
}

interface RequestRecord {
  id: string;
  status: CancellationRequestStatus;
  reason: string;
  reviewNotes: string | null;
  createdAt: string;
  reviewedAt: string | null;
  reviewedBy: string | null;
}

interface HandoverRecord {
  id: string;
  requestId: string;
  sellerId: string;
  assignmentId: string;
  status: HandoverStatus;
  acknowledgedAt: string;
  expiresAt: string;
}

export interface OrderRecord {
  id: string;
  reference: string;
  storeId: string;
  status: OrderStatus;
  placedAt: string;
  updatedAt: string;
  items: ItemRecord[];
  totals: {
    subtotalPaise: number;
    deliveryFeePaise: number;
    taxPaise: number;
    cgstPaise: number;
    sgstPaise: number;
    igstPaise: number;
    isInterstate: boolean;
    totalPayablePaise: number;
  };
  payment: { method: PaymentMethod; status: PaymentStatus; amountPaise: number; collectedAt: string | null };
  events: EventRecord[];
  cancellation: { reason: string | null; actor: 'customer' | 'seller' | 'system' | 'admin' | null; cancelledAt: string } | null;
  requests: RequestRecord[];
  area: { city: string; postalCode: string };
  assignment: { id: string; status: AssignmentStatus; riderUserId: string | null; riderName: string | null } | null;
  handovers: HandoverRecord[];
  pickedUpAt: string | null;
  stockRestored: boolean;
}

export interface FixtureOrderStore {
  records: OrderRecord[];
  forStore(storeId: string): OrderRecord[];
}

/* ------------------------------------------------------------------ */
/* Seed → records                                                      */
/* ------------------------------------------------------------------ */

const uuid = (prefix: string, n: number) => `00000000-0000-4000-8000-${prefix}${String(n).padStart(12 - prefix.length, '0')}`;
const minutesBefore = (now: Date, minutes: number) => new Date(now.getTime() - minutes * 60_000).toISOString();

/** GST is included in MYOON prices (012 `tax_included`). Simplified fixture rates: 5% up to ₹1,000 a unit, else 12%. */
function includedTax(unitPricePaise: number, lineTotalPaise: number): number {
  const rate = unitPricePaise <= 100_000 ? 5 : 12;
  return Math.round((lineTotalPaise * rate) / (100 + rate));
}

const SELLER_STEP_NOTES: Record<SellerAdvanceTarget, string> = {
  confirmed: 'Order confirmed by boutique',
  packing: 'Order packing started',
  ready_for_delivery: 'Order packed and ready for delivery',
};

export function createFixtureOrderStore(catalog: FixtureCatalog, now: Date): FixtureOrderStore {
  let eventSeq = 0;
  const event = (e: Omit<EventRecord, 'id'>): EventRecord => ({ ...e, id: uuid('0000000e', ++eventSeq) });

  function itemsFor(seed: OrderSeed): ItemRecord[] {
    return seed.lines.map((line, index) => {
      const productId = `devfx-${line.slug}`;
      const product = catalog.records.find((r) => r.productId === productId && r.storeId === seed.storeId);
      if (product === undefined || product.offer.pricePaise === null || product.content.hsn.code === null) {
        throw new Error(`Order seed ${String(seed.seq)}: product ${productId} cannot be sold`);
      }
      const variant = line.variant === null ? null : (product.content.variants[line.variant] ?? null);
      if (line.variant !== null && (variant === null || variant.variantId === null)) {
        throw new Error(`Order seed ${String(seed.seq)}: ${productId} has no size ${String(line.variant)}`);
      }
      const unit = product.offer.pricePaise;
      const lineTotal = unit * line.quantity;
      return {
        id: uuid(`0000000b${String(seed.seq).padStart(2, '0')}`, index + 1),
        productId,
        variantId: variant?.variantId ?? null,
        name: product.content.name,
        size: variant?.sizeLabel ?? null,
        color: variant?.colorName ?? null,
        hsnCode: product.content.hsn.code,
        quantity: line.quantity,
        unitPricePaise: unit,
        lineTotalPaise: lineTotal,
        taxPaise: includedTax(unit, lineTotal),
      };
    });
  }

  function recordFromSeed(seed: OrderSeed): OrderRecord {
    const placedAt = minutesBefore(now, seed.minutesAgo);
    const at = (minutesAfterPlacing: number) => minutesBefore(now, Math.max(0, seed.minutesAgo - minutesAfterPlacing));
    const items = itemsFor(seed);
    const subtotal = items.reduce((sum, i) => sum + i.lineTotalPaise, 0);
    const tax = items.reduce((sum, i) => sum + i.taxPaise, 0);
    const interstate = seed.area.interstate === true;
    const total = subtotal + seed.deliveryFeePaise;
    const id = uuid('0000000a', seed.seq);

    const events: EventRecord[] = [event({ fromStatus: null, toStatus: 'placed', actorType: 'customer', actorId: null, notes: 'Order placed', createdAt: placedAt })];
    const reached = (status: OrderStatus) => ORDER_STATUSES.indexOf(seed.status) >= ORDER_STATUSES.indexOf(status) && seed.status !== 'cancelled';
    let previous: OrderStatus = 'placed';
    SELLER_ADVANCE_TARGETS.forEach((target, step) => {
      if (!reached(target)) return;
      events.push(event({ fromStatus: previous, toStatus: target, actorType: 'seller', actorId: null, notes: SELLER_STEP_NOTES[target], createdAt: at(10 * (step + 1)) }));
      previous = target;
    });

    const requests: RequestRecord[] = [];
    if (seed.request !== undefined) {
      const created = minutesBefore(now, seed.request.minutesAgo);
      requests.push({
        id: uuid('0000000c', seed.seq),
        status: seed.request.status,
        reason: seed.request.reason,
        reviewNotes: seed.request.status === 'escalated' ? 'Escalated to admin for dispute resolution' : seed.request.status === 'rejected' ? 'Parcel already packed; kept as ordered.' : null,
        createdAt: created,
        reviewedAt: seed.request.status === 'rejected' ? minutesBefore(now, seed.request.minutesAgo - 15) : null,
        reviewedBy: null,
      });
      events.push(event({ fromStatus: 'packing', toStatus: 'cancellation_requested', actorType: 'customer', actorId: null, notes: seed.request.reason, createdAt: created }));
      if (seed.request.status !== 'pending') {
        events.push(
          event({
            fromStatus: 'packing',
            toStatus: 'packing',
            actorType: 'seller',
            actorId: null,
            notes: seed.request.status === 'escalated' ? 'Cancellation request escalated to admin by seller' : 'Cancellation request rejected by seller',
            createdAt: minutesBefore(now, seed.request.minutesAgo - 15),
          }),
        );
      }
    }

    let pickedUpAt: string | null = null;
    if (reached('out_for_delivery')) {
      pickedUpAt = at(60);
      events.push(event({ fromStatus: 'ready_for_delivery', toStatus: 'out_for_delivery', actorType: 'delivery_partner', actorId: null, notes: 'Parcel handover acknowledged by boutique staff and assigned rider', createdAt: pickedUpAt }));
    }
    if (reached('delivered')) {
      events.push(event({ fromStatus: 'out_for_delivery', toStatus: 'delivered', actorType: 'delivery_partner', actorId: null, notes: 'Delivered', createdAt: at(120) }));
    }

    let cancellation: OrderRecord['cancellation'] = null;
    if (seed.cancellation !== undefined) {
      const cancelledAt = at(10);
      cancellation = { reason: seed.cancellation.reason, actor: seed.cancellation.actor, cancelledAt };
      events.push(event({ fromStatus: 'placed', toStatus: 'cancelled', actorType: seed.cancellation.actor, actorId: null, notes: `Order cancelled (${seed.cancellation.reason})`, createdAt: cancelledAt }));
    }

    const online = isOnlinePayment(seed.paymentMethod);
    const paymentStatus: PaymentStatus =
      seed.paymentStatus ?? (seed.status === 'cancelled' ? 'voided' : online || seed.status === 'delivered' ? 'collected' : 'pending_collection');
    const rider = seed.assignment?.rider === null || seed.assignment === undefined ? null : FIXTURE_RIDERS[seed.assignment.rider];

    return {
      id,
      reference: `MY-20261112-FX${String(seed.seq).padStart(2, '0')}`,
      storeId: seed.storeId,
      status: seed.status,
      placedAt,
      updatedAt: events[events.length - 1]?.createdAt ?? placedAt,
      items,
      totals: {
        subtotalPaise: subtotal,
        deliveryFeePaise: seed.deliveryFeePaise,
        taxPaise: tax,
        cgstPaise: interstate ? 0 : Math.floor(tax / 2),
        sgstPaise: interstate ? 0 : tax - Math.floor(tax / 2),
        igstPaise: interstate ? tax : 0,
        isInterstate: interstate,
        totalPayablePaise: total,
      },
      payment: {
        method: seed.paymentMethod,
        status: paymentStatus,
        amountPaise: total,
        collectedAt: paymentStatus === 'collected' ? (online ? placedAt : at(120)) : null,
      },
      events,
      cancellation,
      requests,
      area: { city: seed.area.city, postalCode: seed.area.postalCode },
      assignment:
        seed.assignment === undefined
          ? null
          : {
              id: uuid('0000000d', seed.seq),
              status: seed.status === 'delivered' ? 'completed' : seed.assignment.status,
              riderUserId: rider?.userId ?? null,
              riderName: rider?.displayName ?? null,
            },
      handovers: [],
      pickedUpAt,
      stockRestored: seed.status === 'cancelled',
    };
  }

  const records = ORDER_SEED.map(recordFromSeed);
  return { records, forStore: (storeId) => records.filter((r) => r.storeId === storeId) };
}

/* ------------------------------------------------------------------ */
/* Backend                                                             */
/* ------------------------------------------------------------------ */

/** Steps outside the seller's role, simulated for tests and demos only. Not reachable from the seller UI. */
export interface FixtureOrderActors {
  /** Customer `order_cancel_request` in packing (013). */
  customerRequestCancellation(orderId: string, reason: string): string;
  /** Rider `rider_confirm_handover` (018). Returns the SQL result status or rejection code. */
  riderConfirmHandover(orderId: string): string;
  /** Dispatch assigns a rider to a broadcast assignment (016, simplified). */
  assignRider(orderId: string, rider: 'A' | 'B'): void;
}

export interface FixtureOrderBackend {
  readonly repository: SellerOrderRepository;
  readonly actors: FixtureOrderActors;
}

const OPEN_REQUEST: readonly CancellationRequestStatus[] = ['pending', 'escalated'];

function invalid(message: string, code?: string): RepositoryError {
  return new RepositoryError('invalid', message, { sqlState: '22023', ...(code !== undefined ? { code } : {}) });
}

function business(message: string, code: string): RepositoryError {
  return new RepositoryError('business_rule', message, { sqlState: '55000', code });
}

function notFound(): RepositoryError {
  return new RepositoryError('not_found', 'Order not found.');
}

const encodeCursor = (sort: string, placedAt: string, id: string) => btoa(JSON.stringify([sort, placedAt, id]));

function decodeCursor(cursor: string, sort: string): { placedAt: string; id: string } {
  try {
    const parsed: unknown = JSON.parse(atob(cursor));
    if (Array.isArray(parsed) && parsed.length === 3 && parsed[0] === sort && typeof parsed[1] === 'string' && typeof parsed[2] === 'string') {
      return { placedAt: parsed[1], id: parsed[2] };
    }
  } catch {
    // fall through
  }
  throw invalid('The page cursor is not valid for this list.');
}

export function createFixtureOrderBackend(store: FixtureOrderStore, catalog: FixtureCatalog, access: CatalogAccess): FixtureOrderBackend {
  let eventSeq = 9_000;
  let handoverSeq = 0;
  const nowIso = () => access.now().toISOString();

  function capabilities(storeId: string) {
    const { role, storeStatus } = access.membership(storeId);
    const can = (capability: SellerCapability) => roleHasCapabilityHint(role, capability, storeStatus);
    return { canView: can('orders.view_and_advance'), canCancel: can('orders.cancel_and_review') };
  }

  /** Membership first (not-found for strangers), then the capability. */
  function authorize(storeId: string, capability: SellerCapability, action: string) {
    const { role, storeStatus } = access.membership(storeId);
    if (!roleHasCapabilityHint(role, capability, storeStatus)) {
      const why = storeStatus === 'suspended' ? ' while this store is suspended' : storeStatus !== 'approved' ? ' before MYOON approves this store' : '';
      throw new RepositoryError('unauthorised', `Your role cannot ${action}${why}.`, { sqlState: '42501' });
    }
    return access.actor();
  }

  function findOrder(storeId: string, orderId: string) {
    const record = store.records.find((r) => r.id === orderId);
    if (record === undefined || record.storeId !== storeId) throw notFound();
    return record;
  }

  const openRequest = (record: OrderRecord) => record.requests.find((r) => OPEN_REQUEST.includes(r.status)) ?? null;

  function pushEvent(record: OrderRecord, e: Omit<EventRecord, 'id'>) {
    eventSeq += 1;
    record.events.push({ ...e, id: uuid('0000000e', eventSeq) });
  }

  /** Expire stale pending handovers, as 018 does lazily when it next looks. */
  function expireHandovers(record: OrderRecord) {
    const t = nowIso();
    for (const h of record.handovers) if (h.status === 'pending' && h.expiresAt <= t) h.status = 'expired';
  }

  /** Stock goes back to the catalog once. An unknown count stays unknown (design summary A9). */
  function restoreStock(record: OrderRecord): boolean {
    if (record.stockRestored) return false;
    for (const item of record.items) {
      const product = catalog.records.find((p) => p.productId === item.productId && p.storeId === record.storeId);
      if (product === undefined) continue;
      if (item.variantId === null) {
        if (product.content.baseStockQuantity !== null) product.content.baseStockQuantity += item.quantity;
      } else {
        const variant = product.content.variants.find((v) => v.variantId === item.variantId);
        if (variant !== undefined && variant.stockQuantity !== null) variant.stockQuantity += item.quantity;
      }
    }
    record.stockRestored = true;
    return true;
  }

  /** `apply_order_cancellation` (021). Returns the SQL JSON. Throws before changing anything. */
  function applyCancellation(record: OrderRecord, actorType: 'seller' | 'customer', actorId: string | null, reason: string) {
    if (record.status === 'cancelled') {
      return {
        status: 'ALREADY_CANCELLED',
        order_id: record.id,
        order_reference: record.reference,
        order_status: 'cancelled',
        cancellation_reason: record.cancellation?.reason ?? null,
        cancellation_actor: record.cancellation?.actor ?? null,
        stock_restored: false,
        cancelled_at: record.cancellation?.cancelledAt ?? null,
      };
    }
    const payment = record.payment;
    let refundEnqueued = false;
    if (payment.method === 'cash_on_delivery') {
      if (payment.status === 'collected' || payment.status === 'reconciled') {
        throw invalid(`Cannot cancel order with collected payment (${payment.status})`, 'PAYMENT_ALREADY_COLLECTED');
      }
      if (payment.status === 'pending_collection') payment.status = 'voided';
    } else if (payment.status === 'collected' || payment.status === 'reconciled') {
      payment.status = 'refund_pending';
      refundEnqueued = true;
    } else if (payment.status === 'refund_pending') {
      refundEnqueued = true;
    } else {
      payment.status = 'voided';
    }

    const stockRestored = restoreStock(record);
    const t = nowIso();
    if (record.assignment !== null && (record.assignment.status === 'broadcast' || record.assignment.status === 'assigned')) {
      record.assignment.status = 'revoked';
      for (const h of record.handovers) if (h.status === 'pending') h.status = 'revoked';
    }
    const from = record.status;
    record.status = 'cancelled';
    record.cancellation = { reason, actor: actorType, cancelledAt: t };
    record.updatedAt = t;
    pushEvent(record, { fromStatus: from, toStatus: 'cancelled', actorType, actorId, notes: `Order cancelled (${reason})`, createdAt: t });
    return {
      status: 'CANCELLED',
      order_id: record.id,
      order_reference: record.reference,
      order_status: 'cancelled',
      cancellation_reason: reason,
      cancellation_actor: actorType,
      stock_restored: stockRestored,
      refund_enqueued: refundEnqueued,
      cancelled_at: t,
    };
  }

  function summaryOf(record: OrderRecord): SellerOrderSummary {
    return {
      orderId: record.id as SellerOrderSummary['orderId'],
      orderReference: record.reference as SellerOrderSummary['orderReference'],
      storeId: record.storeId as SellerOrderSummary['storeId'],
      status: record.status,
      paymentMethod: record.payment.method,
      paymentStatus: record.payment.status,
      itemCount: record.items.reduce((sum, i) => sum + i.quantity, 0),
      totalPayablePaise: record.totals.totalPayablePaise as SellerOrderSummary['totalPayablePaise'],
      placedAt: record.placedAt,
      hasOpenCancellationRequest: openRequest(record) !== null,
    };
  }

  /** Server-computed actions for the caller (design summary A10). */
  function availableActions(record: OrderRecord, caps: { canView: boolean; canCancel: boolean }): SellerOrderAction[] {
    const actions: SellerOrderAction[] = [];
    const request = openRequest(record);
    if (caps.canView && request === null) {
      if (record.status === 'placed') actions.push('confirm');
      if (record.status === 'confirmed') actions.push('pack');
      if (record.status === 'packing') actions.push('mark_ready');
      const pendingHandover = record.handovers.some((h) => h.status === 'pending' && h.expiresAt > nowIso());
      if (record.status === 'ready_for_delivery' && record.assignment?.status === 'assigned' && !pendingHandover) {
        actions.push('acknowledge_handover');
      }
    }
    if (caps.canCancel && (SELLER_CANCELLABLE_STATUSES as readonly OrderStatus[]).includes(record.status)) actions.push('cancel');
    if (caps.canCancel && request !== null && record.status === 'packing') actions.push('review_cancellation');
    return actions;
  }

  function detailOf(record: OrderRecord, caps: { canView: boolean; canCancel: boolean }): SellerOrderDetail {
    expireHandovers(record);
    const latestRequest = [...record.requests].sort((a, b) => b.createdAt.localeCompare(a.createdAt))[0] ?? null;
    const activeHandover =
      record.assignment === null
        ? null
        : ([...record.handovers].filter((h) => h.assignmentId === record.assignment?.id).sort((a, b) => b.acknowledgedAt.localeCompare(a.acknowledgedAt))[0] ?? null);
    return SellerOrderDetailSchema.parse({
      orderId: record.id,
      orderReference: record.reference,
      storeId: record.storeId,
      status: record.status,
      placedAt: record.placedAt,
      updatedAt: record.updatedAt,
      items: record.items,
      totals: record.totals,
      payment: record.payment,
      // The actor's user id stays on the server; only the actor type is shown.
      events: record.events.map((e) => ({ id: e.id, fromStatus: e.fromStatus, toStatus: e.toStatus, actorType: e.actorType, notes: e.notes, createdAt: e.createdAt })),
      cancellation: record.cancellation,
      cancellationRequest:
        latestRequest === null
          ? null
          : {
              requestId: latestRequest.id,
              status: latestRequest.status,
              reason: latestRequest.reason,
              reviewNotes: latestRequest.reviewNotes,
              createdAt: latestRequest.createdAt,
              reviewedAt: latestRequest.reviewedAt,
            },
      delivery: {
        area: record.area,
        assignment:
          record.assignment === null
            ? null
            : {
                assignmentId: record.assignment.id,
                status: record.assignment.status,
                riderDisplayName: record.assignment.status === 'assigned' || record.assignment.status === 'completed' ? record.assignment.riderName : null,
              },
        handover:
          activeHandover === null
            ? null
            : {
                handoverId: activeHandover.id,
                status: activeHandover.status,
                acknowledgedAt: activeHandover.acknowledgedAt,
                expiresAt: activeHandover.expiresAt,
              },
        pickedUpAt: record.pickedUpAt,
      },
      availableActions: availableActions(record, caps),
    });
  }

  const repository: SellerOrderRepository = {
    async list(storeId: string, query: SellerOrderListQuery): Promise<SellerOrderListPage> {
      const scenario = await access.simulate();
      authorize(storeId, 'orders.view_and_advance', 'see orders');
      const parsed = SellerOrderListQuerySchema.safeParse(query);
      if (!parsed.success) throw invalid('The order list request is out of range.');
      const q = parsed.data;

      const needle = q.search.toUpperCase();
      const base = (scenario === 'empty' ? [] : store.forStore(storeId))
        .filter((r) => q.payment === 'all' || (q.payment === 'online' ? isOnlinePayment(r.payment.method) : r.payment.method === 'cash_on_delivery'))
        .filter((r) => needle === '' || r.reference.includes(needle));

      const statusCounts = Object.fromEntries(ORDER_STATUS_FILTERS.map((s) => [s, 0])) as Record<OrderStatusFilter, number>;
      for (const r of base) {
        statusCounts.all += 1;
        statusCounts[r.status] += 1;
      }

      const direction = q.sort === 'newest' ? -1 : 1;
      const compare = (a: { placedAt: string; id: string }, b: { placedAt: string; id: string }) =>
        (a.placedAt.localeCompare(b.placedAt) || a.id.localeCompare(b.id)) * direction;
      let rows = base.filter((r) => q.status === 'all' || r.status === q.status).sort(compare);
      if (q.cursor !== null) {
        const after = decodeCursor(q.cursor, q.sort);
        rows = rows.filter((r) => compare(r, after) > 0);
      }
      const page = rows.slice(0, q.limit);
      const last = page[page.length - 1];
      return {
        items: page.map(summaryOf),
        nextCursor: rows.length > q.limit && last !== undefined ? encodeCursor(q.sort, last.placedAt, last.id) : null,
        statusCounts,
      };
    },

    async get(storeId: string, orderId: string): Promise<SellerOrderDetail> {
      await access.simulate();
      authorize(storeId, 'orders.view_and_advance', 'see orders');
      return detailOf(findOrder(storeId, orderId), capabilities(storeId));
    },

    async advance(storeId, orderId, target, notes) {
      await access.simulate();
      const actor = authorize(storeId, 'orders.view_and_advance', 'update orders');
      if (!(SELLER_ADVANCE_TARGETS as readonly string[]).includes(target)) {
        throw invalid(`Invalid target status "${target}" for seller fulfillment. Allowed: confirmed, packing, ready_for_delivery`);
      }
      const trimmed = notes === null ? null : notes.trim() === '' ? null : notes.trim();
      if (trimmed !== null && trimmed.length > ORDER_NOTES_MAX) throw invalid('Notes cannot exceed 500 characters');

      const record = findOrder(storeId, orderId);
      if (record.status === 'cancelled') throw business(`Cannot advance cancelled order ${record.reference}`, 'ORDER_CANCELLED');
      if (record.status === 'delivered') throw business(`Cannot advance delivered order ${record.reference}`, 'ORDER_DELIVERED');
      if (record.status === target) {
        return toAdvanceResult({
          status: 'ALREADY_IN_TARGET_STATUS',
          order_id: record.id,
          order_reference: record.reference,
          order_status: record.status,
          previous_status: record.status,
          message: `Order is already in ${target} status`,
          updated_at: record.updatedAt,
        });
      }
      if (record.status !== ADVANCE_FROM[target]) {
        throw business(
          `Invalid status transition: cannot advance to ${target} from ${record.status} (expected ${ADVANCE_FROM[target]})`,
          'INVALID_TRANSITION',
        );
      }
      const request = openRequest(record);
      if (request !== null) {
        throw business(`Cannot advance order ${record.reference}: cancellation request is ${request.status}`, 'CANCELLATION_PENDING');
      }

      const t = nowIso();
      const previous = record.status;
      const recorded = trimmed ?? SELLER_STEP_NOTES[target];
      record.status = target;
      record.updatedAt = t;
      pushEvent(record, { fromStatus: previous, toStatus: target, actorType: 'seller', actorId: actor.userId, notes: recorded, createdAt: t });
      return toAdvanceResult({
        status: 'SUCCESS',
        order_id: record.id,
        order_reference: record.reference,
        previous_status: previous,
        order_status: target,
        notes: recorded,
        updated_at: t,
      });
    },

    async cancel(storeId, orderId, reason) {
      await access.simulate();
      const actor = authorize(storeId, 'orders.cancel_and_review', 'cancel orders');
      const trimmed = reason.trim();
      if (trimmed.length < CANCELLATION_REASON_MIN) throw invalid('Cancellation reason must be at least 3 characters', 'REASON_TOO_SHORT');
      if (trimmed.length > CANCELLATION_REASON_MAX) throw invalid('Cancellation reason cannot exceed 500 characters');

      const record = findOrder(storeId, orderId);
      if (record.status === 'ready_for_delivery' || record.status === 'out_for_delivery' || record.status === 'delivered') {
        throw invalid(`Order in ${record.status} stage cannot be cancelled directly by seller`, 'CANCELLATION_NOT_ALLOWED');
      }
      // Validate the payment rule before touching the requests: in SQL the whole call is one transaction.
      if (record.status !== 'cancelled' && record.payment.method === 'cash_on_delivery' && (record.payment.status === 'collected' || record.payment.status === 'reconciled')) {
        throw invalid(`Cannot cancel order with collected payment (${record.payment.status})`, 'PAYMENT_ALREADY_COLLECTED');
      }
      const t = nowIso();
      for (const request of record.requests) {
        if (OPEN_REQUEST.includes(request.status)) {
          request.status = 'approved';
          request.reviewNotes = trimmed;
          request.reviewedAt = t;
          request.reviewedBy = actor.userId;
        }
      }
      return toCancelResult(applyCancellation(record, 'seller', actor.userId, trimmed));
    },

    async reviewCancellation(storeId, requestId, decision, reviewNotes) {
      await access.simulate();
      const actor = authorize(storeId, 'orders.cancel_and_review', 'review cancellation requests');
      // Typed out of the portal, but a caller can still send any string: refuse before reading anything.
      const requested: string = decision;
      if (requested === 'reject' || requested === 'rejected') {
        throw new RepositoryError('unauthorised', 'Sellers cannot reject a cancellation request. Approve it or send it to the MYOON team.', {
          sqlState: '42501',
        });
      }
      if (!(SELLER_CANCELLATION_DECISIONS as readonly string[]).includes(requested)) {
        throw invalid('Invalid review decision. Must be approve or escalate');
      }
      const notes = reviewNotes === null || reviewNotes.trim() === '' ? null : reviewNotes.trim();
      if (notes !== null && notes.length > ORDER_NOTES_MAX) throw invalid('Review notes cannot exceed 500 characters');

      const record = store.records.find((r) => r.requests.some((q) => q.id === requestId));
      if (record === undefined || record.storeId !== storeId) {
        throw new RepositoryError('not_found', 'Cancellation request not found.');
      }
      const request = record.requests.find((q) => q.id === requestId);
      if (request === undefined) throw new RepositoryError('not_found', 'Cancellation request not found.');
      if (request.status === 'approved' || request.status === 'rejected') {
        throw invalid(`Cancellation request has already been decided (${request.status})`, 'REQUEST_ALREADY_DECIDED');
      }
      const t = nowIso();
      const base = { request_id: request.id, order_id: record.id, order_reference: record.reference, reviewer_role: 'seller' };

      if (decision === 'approve') {
        if (record.status === 'ready_for_delivery' || record.status === 'out_for_delivery' || record.status === 'delivered') {
          throw invalid(`Cannot approve cancellation for order in ${record.status} stage`, 'CANCELLATION_NOT_ALLOWED');
        }
        if (record.payment.method === 'cash_on_delivery' && (record.payment.status === 'collected' || record.payment.status === 'reconciled')) {
          throw invalid(`Cannot cancel order with collected payment (${record.payment.status})`, 'PAYMENT_ALREADY_COLLECTED');
        }
        request.status = 'approved';
        request.reviewNotes = notes;
        request.reviewedAt = t;
        request.reviewedBy = actor.userId;
        const result = applyCancellation(record, 'seller', actor.userId, notes ?? request.reason);
        return toReviewResult({
          ...base,
          status: 'APPROVED_AND_CANCELLED',
          order_status: 'cancelled',
          stock_restored: result.stock_restored,
          reviewed_by: actor.userId,
          reviewed_at: t,
        });
      }

      // escalate. SQL would accept a second escalation and write another event; the fixture refuses (A7).
      if (request.status === 'escalated') {
        throw invalid('This cancellation request is already with the MYOON team.', 'REQUEST_ALREADY_ESCALATED');
      }
      request.status = 'escalated';
      request.reviewNotes = notes ?? 'Escalated to admin for dispute resolution';
      pushEvent(record, {
        fromStatus: record.status,
        toStatus: record.status,
        actorType: 'seller',
        actorId: actor.userId,
        notes: notes ?? 'Cancellation request escalated to admin by seller',
        createdAt: t,
      });
      return toReviewResult({ ...base, status: 'ESCALATED', order_status: record.status, request_status: 'escalated', escalated_by: actor.userId, escalated_at: t });
    },

    async acknowledgeHandover(storeId, orderId, assignmentId, requestId) {
      await access.simulate();
      const actor = authorize(storeId, 'orders.view_and_advance', 'acknowledge handovers');
      if (!RequestIdSchema.safeParse(requestId).success) throw invalid('Order, assignment and request UUID required');

      const record = findOrder(storeId, orderId);
      const assignment = record.assignment;
      if (assignment === null || assignment.id !== assignmentId) return toHandoverResult({ status: 'REJECTED', code: 'ASSIGNMENT_INACTIVE' });
      if (assignment.status !== 'assigned') return toHandoverResult({ status: 'REJECTED', code: 'ASSIGNMENT_INACTIVE' });
      if (assignment.riderUserId === actor.userId) {
        throw new RepositoryError('unauthorised', 'Distinct seller and rider acknowledgments required', { sqlState: '42501' });
      }

      // Request ids are unique per seller across every handover (018: unique(seller_id, request_id)).
      for (const other of store.records) {
        const previous = other.handovers.find((h) => h.sellerId === actor.userId && h.requestId === requestId);
        if (previous === undefined) continue;
        if (other.id !== orderId || previous.assignmentId !== assignmentId) {
          throw invalid('Request UUID already bound to another handover', 'HANDOVER_REQUEST_REUSED');
        }
        const t = nowIso();
        const live = previous.status === 'pending' && previous.expiresAt > t;
        return toHandoverResult({
          status: previous.status === 'consumed' ? 'ALREADY_PICKED_UP' : live ? 'AWAITING_RIDER' : 'REJECTED',
          code: previous.status === 'pending' && previous.expiresAt <= t ? 'HANDOVER_EXPIRED' : previous.status,
          handover_id: previous.id,
          expires_at: previous.expiresAt,
        });
      }

      if (record.status !== 'ready_for_delivery') return toHandoverResult({ status: 'REJECTED', code: 'ORDER_NOT_READY' });
      if (openRequest(record) !== null) return toHandoverResult({ status: 'REJECTED', code: 'CANCELLATION_PENDING' });
      expireHandovers(record);
      if (record.handovers.some((h) => h.assignmentId === assignment.id && h.status === 'pending')) {
        return toHandoverResult({ status: 'REJECTED', code: 'HANDOVER_ALREADY_PENDING' });
      }
      const acknowledgedAt = access.now();
      handoverSeq += 1;
      const handover: HandoverRecord = {
        id: uuid('0000000f', handoverSeq),
        requestId,
        sellerId: actor.userId,
        assignmentId: assignment.id,
        status: 'pending',
        acknowledgedAt: acknowledgedAt.toISOString(),
        expiresAt: new Date(acknowledgedAt.getTime() + HANDOVER_VALIDITY_MINUTES * 60_000).toISOString(),
      };
      record.handovers.push(handover);
      return toHandoverResult({ status: 'AWAITING_RIDER', handover_id: handover.id, assignment_id: assignment.id, expires_at: handover.expiresAt });
    },
  };

  const actors: FixtureOrderActors = {
    customerRequestCancellation(orderId, reason) {
      const record = store.records.find((r) => r.id === orderId);
      if (record === undefined) throw notFound();
      if (record.status !== 'packing') return 'NOT_PACKING';
      if (openRequest(record) !== null) return 'CANCELLATION_REQUEST_ALREADY_PENDING';
      const t = nowIso();
      record.requests.push({ id: uuid('0000000c', 900 + record.requests.length + store.records.indexOf(record) * 10), status: 'pending', reason, reviewNotes: null, createdAt: t, reviewedAt: null, reviewedBy: null });
      pushEvent(record, { fromStatus: 'packing', toStatus: 'cancellation_requested', actorType: 'customer', actorId: null, notes: reason, createdAt: t });
      return 'CANCELLATION_REQUESTED';
    },
    riderConfirmHandover(orderId) {
      const record = store.records.find((r) => r.id === orderId);
      if (record === undefined || record.assignment === null) return 'ASSIGNMENT_INACTIVE';
      expireHandovers(record);
      const handover = [...record.handovers].reverse().find((h) => h.assignmentId === record.assignment?.id);
      if (handover === undefined) return 'HANDOVER_INACTIVE';
      if (handover.status === 'consumed') return 'ALREADY_PICKED_UP';
      if (record.status !== 'ready_for_delivery') return 'ORDER_NOT_READY';
      // 018 accepts only a pending cash-on-delivery payment (backend requirement: online orders).
      if (record.payment.method !== 'cash_on_delivery' || record.payment.status !== 'pending_collection') return 'PAYMENT_STATE_INVALID';
      if (openRequest(record) !== null) return 'CANCELLATION_PENDING';
      if (handover.status === 'expired') return 'HANDOVER_EXPIRED';
      if (handover.status !== 'pending') return 'HANDOVER_INACTIVE';
      const t = nowIso();
      handover.status = 'consumed';
      record.pickedUpAt = t;
      record.status = 'out_for_delivery';
      record.updatedAt = t;
      pushEvent(record, {
        fromStatus: 'ready_for_delivery',
        toStatus: 'out_for_delivery',
        actorType: 'delivery_partner',
        actorId: record.assignment.riderUserId,
        notes: 'Parcel handover acknowledged by boutique staff and assigned rider',
        createdAt: t,
      });
      return 'PICKED_UP';
    },
    assignRider(orderId, rider) {
      const record = store.records.find((r) => r.id === orderId);
      if (record?.assignment === null || record === undefined) throw notFound();
      record.assignment.status = 'assigned';
      record.assignment.riderUserId = FIXTURE_RIDERS[rider].userId;
      record.assignment.riderName = FIXTURE_RIDERS[rider].displayName;
    },
  };

  return { repository, actors };
}

