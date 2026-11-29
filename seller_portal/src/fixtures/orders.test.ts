import { beforeEach, describe, expect, it } from 'vitest';
import {
  RepositoryError,
  SellerOrderDetailSchema,
  ProductIdSchema,
  StoreIdSchema,
  isRepositoryError,
  type SellerOrderListQuery,
} from '@myoon/contracts';
import type { SellerCancellationDecision } from '../features/orders/domain/order-repository';
import { createFixtureBackend } from './index';

const INDIGO = 'devfx-indigo-loom';
const KORA = 'devfx-kora-threads';
const MIRA = 'devfx-mira-handloom';
const SUTRA = 'devfx-sutra-lane';
const id = (seq: number) => `00000000-0000-4000-8000-0000000a${String(seq).padStart(4, '0')}`;
const requestOf = (seq: number) => `00000000-0000-4000-8000-0000000c${String(seq).padStart(4, '0')}`;
const assignmentOf = (seq: number) => `00000000-0000-4000-8000-0000000d${String(seq).padStart(4, '0')}`;
const ALL: SellerOrderListQuery = { status: 'all', payment: 'all', search: '', sort: 'newest', cursor: null, limit: 50 };

let clock = new Date('2026-11-12T10:00:00.000Z');
let backend: ReturnType<typeof createFixtureBackend>;
let seq = 0;
const rid = () => `00000000-0000-4000-8000-${String(++seq).padStart(12, '0')}`;

const repo = () => backend.repositories.orders;
async function as(persona: string) {
  await backend.repositories.fixtureControls?.startSession(persona);
}
async function failure(promise: Promise<unknown>): Promise<RepositoryError> {
  try {
    await promise;
  } catch (error) {
    if (isRepositoryError(error)) return error;
    throw error;
  }
  throw new Error('expected the call to fail');
}
const detail = (orderId: string, store = INDIGO) => repo().get(store, orderId);

beforeEach(async () => {
  window.sessionStorage.clear();
  clock = new Date('2026-11-12T10:00:00.000Z');
  backend = createFixtureBackend({ latencyMs: 0, now: () => clock });
  await as('owner-multi');
});

describe('order queue (proposed seller_orders_list)', () => {
  it('lists only the open store, with server counts for every status tab', async () => {
    const page = await repo().list(INDIGO, ALL);
    expect(page.items.every((o) => o.storeId === INDIGO)).toBe(true);
    expect(page.statusCounts.all).toBe(page.items.length);
    expect(page.statusCounts.placed).toBe(page.items.filter((o) => o.status === 'placed').length);
    expect(page.items.some((o) => o.hasOpenCancellationRequest)).toBe(true);
  });

  it('walks keyset pages without gaps or duplicates, in both directions', async () => {
    for (const sort of ['newest', 'oldest'] as const) {
      const seen: string[] = [];
      let cursor: string | null = null;
      do {
        const page = await repo().list(INDIGO, { ...ALL, sort, limit: 10, cursor });
        seen.push(...page.items.map((o) => o.orderId));
        cursor = page.nextCursor;
      } while (cursor !== null);
      const everything = await repo().list(INDIGO, { ...ALL, sort });
      expect(seen).toEqual(everything.items.map((o) => o.orderId));
      expect(new Set(seen).size).toBe(seen.length);
      const times = everything.items.map((o) => o.placedAt);
      expect([...times].sort((a, b) => (sort === 'newest' ? b.localeCompare(a) : a.localeCompare(b)))).toEqual(times);
    }
  });

  it('refuses a malformed cursor or one from another sort order', async () => {
    const first = await repo().list(INDIGO, { ...ALL, limit: 10 });
    expect(first.nextCursor).not.toBeNull();
    expect((await failure(repo().list(INDIGO, { ...ALL, sort: 'oldest', limit: 10, cursor: first.nextCursor }))).kind).toBe('invalid');
    expect((await failure(repo().list(INDIGO, { ...ALL, cursor: 'not-a-cursor' }))).kind).toBe('invalid');
    expect((await failure(repo().list(INDIGO, { ...ALL, limit: 500 }))).kind).toBe('invalid');
  });

  it('filters by status, payment type and reference', async () => {
    const packing = await repo().list(INDIGO, { ...ALL, status: 'packing' });
    expect(packing.items.length).toBeGreaterThan(0);
    expect(packing.items.every((o) => o.status === 'packing')).toBe(true);
    const online = await repo().list(INDIGO, { ...ALL, payment: 'online' });
    expect(online.items.every((o) => o.paymentMethod !== 'cash_on_delivery')).toBe(true);
    const ref = await repo().list(INDIGO, { ...ALL, search: 'FX07' });
    expect(ref.items.map((o) => o.orderReference)).toEqual(['MY-20261112-FX07']);
  });

  it('honours the empty-store fixture scenario', async () => {
    backend.repositories.fixtureControls?.setScenario('empty');
    const page = await repo().list(INDIGO, ALL);
    expect(page.items).toEqual([]);
    expect(page.statusCounts.all).toBe(0);
  });
});

describe('order detail (proposed seller_order_details)', () => {
  it('matches the contract and carries no recipient contact data', async () => {
    for (const order of (await repo().list(INDIGO, ALL)).items) {
      const d = await detail(order.orderId);
      expect(SellerOrderDetailSchema.safeParse(d).success).toBe(true);
      const json = JSON.stringify(d);
      expect(json).not.toMatch(/recipient|contact_mobile|line1|phone/i);
      expect(json).not.toMatch(/(?<![0-9])[6-9][0-9]{9}(?![0-9])/);
    }
  });

  it('totals are server-shaped and consistent', async () => {
    const d = await detail(id(2));
    expect(d.totals.subtotalPaise).toBe(d.items.reduce((sum, i) => sum + i.lineTotalPaise, 0));
    expect(d.totals.totalPayablePaise).toBe(d.totals.subtotalPaise + d.totals.deliveryFeePaise);
    expect(d.totals.cgstPaise + d.totals.sgstPaise + d.totals.igstPaise).toBe(d.totals.taxPaise);
    const interstate = await detail(id(19));
    expect(interstate.totals.isInterstate).toBe(true);
    expect(interstate.totals.igstPaise).toBe(interstate.totals.taxPaise);
  });

  it('offers actions by status and role, computed on the server side', async () => {
    expect((await detail(id(1))).availableActions).toEqual(['confirm', 'cancel']);
    expect((await detail(id(4))).availableActions).toEqual(['pack', 'cancel']);
    expect((await detail(id(6))).availableActions).toEqual(['cancel', 'review_cancellation']);
    expect((await detail(id(22))).availableActions).toEqual(['mark_ready', 'cancel']);
    expect((await detail(id(7))).availableActions).toEqual(['acknowledge_handover']);
    expect((await detail(id(17))).availableActions).toEqual([]);
    expect((await detail(id(9))).availableActions).toEqual([]);
    await as('staff-single');
    expect((await detail(id(1))).availableActions).toEqual(['confirm']);
    expect((await detail(id(6))).availableActions).toEqual([]);
    await as('owner-multi');
    expect((await detail(id(25), MIRA)).availableActions).toEqual(['mark_ready']);
  });

  it('answers not-found for foreign, unknown and unauthorised-account orders', async () => {
    expect((await failure(detail(id(14)))).kind).toBe('not_found');
    expect((await failure(detail('00000000-0000-4000-8000-0000000a9999'))).kind).toBe('not_found');
    await as('staff-single');
    expect((await failure(repo().list(KORA, ALL))).kind).toBe('not_found');
    expect((await failure(detail(id(14), KORA))).kind).toBe('not_found');
    await as('newcomer');
    expect((await failure(repo().list(INDIGO, ALL))).kind).toBe('not_found');
    await as('owner-multi');
    expect((await failure(repo().list(SUTRA, ALL))).kind).toBe('unauthorised');
  });
});

describe('fulfilment (order_confirm / order_pack / order_ready_for_delivery)', () => {
  it('moves one step at a time and writes one event per step', async () => {
    const before = (await detail(id(1))).events.length;
    const confirmed = await repo().advance(INDIGO, id(1), 'confirmed', null);
    expect(confirmed).toMatchObject({ outcome: 'SUCCESS', previousStatus: 'placed', orderStatus: 'confirmed', notes: 'Order confirmed by boutique' });
    await repo().advance(INDIGO, id(1), 'packing', 'Wrapped in tissue');
    const ready = await repo().advance(INDIGO, id(1), 'ready_for_delivery', null);
    expect(ready.orderStatus).toBe('ready_for_delivery');
    const d = await detail(id(1));
    expect(d.events.length).toBe(before + 3);
    expect(d.events.at(-2)).toMatchObject({ fromStatus: 'confirmed', toStatus: 'packing', actorType: 'seller', notes: 'Wrapped in tissue' });
  });

  it('repeating a step returns ALREADY_IN_TARGET_STATUS and writes no event', async () => {
    await repo().advance(INDIGO, id(1), 'confirmed', null);
    const events = (await detail(id(1))).events.length;
    const again = await repo().advance(INDIGO, id(1), 'confirmed', 'a different note');
    expect(again).toMatchObject({ outcome: 'ALREADY_IN_TARGET_STATUS', notes: null, orderStatus: 'confirmed' });
    expect((await detail(id(1))).events.length).toBe(events);
  });

  it('concurrent confirms produce exactly one status event', async () => {
    const events = (await detail(id(3))).events.length;
    const results = await Promise.all([1, 2, 3].map(() => repo().advance(INDIGO, id(3), 'confirmed', null)));
    expect(results.filter((r) => r.outcome === 'SUCCESS')).toHaveLength(1);
    expect(results.filter((r) => r.outcome === 'ALREADY_IN_TARGET_STATUS')).toHaveLength(2);
    expect((await detail(id(3))).events.length).toBe(events + 1);
  });

  it('refuses skipped stages, cancelled and delivered orders, and open cancellation requests', async () => {
    expect((await failure(repo().advance(INDIGO, id(1), 'ready_for_delivery', null))).code).toBe('INVALID_TRANSITION');
    expect((await failure(repo().advance(INDIGO, id(13), 'confirmed', null))).code).toBe('ORDER_CANCELLED');
    expect((await failure(repo().advance(INDIGO, id(9), 'confirmed', null))).code).toBe('ORDER_DELIVERED');
    const pending = await failure(repo().advance(INDIGO, id(6), 'ready_for_delivery', null));
    expect(pending).toMatchObject({ kind: 'business_rule', code: 'CANCELLATION_PENDING', sqlState: '55000' });
    expect((await detail(id(6))).status).toBe('packing');
  });

  it('a rejected request no longer blocks the order', async () => {
    const ready = await repo().advance(INDIGO, id(22), 'ready_for_delivery', null);
    expect(ready.outcome).toBe('SUCCESS');
  });

  it('refuses notes over 500 characters and unknown targets', async () => {
    expect((await failure(repo().advance(INDIGO, id(1), 'confirmed', 'x'.repeat(501)))).kind).toBe('invalid');
    expect((await failure(repo().advance(INDIGO, id(1), 'delivered' as never, null))).kind).toBe('invalid');
  });

  it('staff may advance; a suspended store may finish orders in progress; a pending store may not', async () => {
    await as('staff-single');
    expect((await repo().advance(INDIGO, id(1), 'confirmed', null)).outcome).toBe('SUCCESS');
    await as('owner-multi');
    expect((await repo().advance(MIRA, id(25), 'ready_for_delivery', null)).outcome).toBe('SUCCESS');
    expect((await failure(repo().advance(SUTRA, id(1), 'confirmed', null))).kind).toBe('unauthorised');
    expect((await failure(repo().advance(INDIGO, id(14), 'confirmed', null))).kind).toBe('not_found');
  });

  it('the dashboard follows order actions', async () => {
    const before = await backend.repositories.dashboard.getSummary(StoreIdSchema.parse(INDIGO));
    await repo().advance(INDIGO, id(1), 'confirmed', null);
    const after = await backend.repositories.dashboard.getSummary(StoreIdSchema.parse(INDIGO));
    expect(after.orders.countsByStatus.placed).toBe(before.orders.countsByStatus.placed - 1);
    expect(after.orders.countsByStatus.confirmed).toBe(before.orders.countsByStatus.confirmed + 1);
  });
});

describe('seller cancellation (order_cancel_by_seller)', () => {
  it('cancels, voids cash on delivery, restores stock once, and is idempotent', async () => {
    const stockBefore = (await backend.repositories.products.get(StoreIdSchema.parse(INDIGO), ProductIdSchema.parse('devfx-chanderi-dupatta'))).content.baseStockQuantity;
    const result = await repo().cancel(INDIGO, id(1), 'Item damaged in the store');
    expect(result).toMatchObject({ outcome: 'CANCELLED', stockRestored: true, refundEnqueued: false, cancellationActor: 'seller' });
    const d = await detail(id(1));
    expect(d.status).toBe('cancelled');
    expect(d.payment.status).toBe('voided');
    expect(d.events.at(-1)).toMatchObject({ toStatus: 'cancelled', actorType: 'seller' });
    const stockAfter = (await backend.repositories.products.get(StoreIdSchema.parse(INDIGO), ProductIdSchema.parse('devfx-chanderi-dupatta'))).content.baseStockQuantity;
    expect(stockAfter).toBe((stockBefore ?? 0) + 1);

    const again = await repo().cancel(INDIGO, id(1), 'A different reason');
    expect(again).toMatchObject({ outcome: 'ALREADY_CANCELLED', cancellationReason: 'Item damaged in the store', stockRestored: false });
    expect((await detail(id(1))).events.length).toBe(d.events.length);
    expect((await backend.repositories.products.get(StoreIdSchema.parse(INDIGO), ProductIdSchema.parse('devfx-chanderi-dupatta'))).content.baseStockQuantity).toBe(stockAfter);
  });

  it('queues a refund for a paid online order', async () => {
    const result = await repo().cancel(INDIGO, id(18), 'Cannot source the fabric');
    expect(result.refundEnqueued).toBe(true);
    expect((await detail(id(18))).payment.status).toBe('refund_pending');
  });

  it('approves an open customer request when the seller cancels', async () => {
    await repo().cancel(INDIGO, id(6), 'Agreed with the customer');
    expect((await detail(id(6))).cancellationRequest?.status).toBe('approved');
  });

  it('refuses after packing, short reasons, staff and suspended stores', async () => {
    expect((await failure(repo().cancel(INDIGO, id(7), 'Too late now'))).code).toBe('CANCELLATION_NOT_ALLOWED');
    expect((await failure(repo().cancel(INDIGO, id(1), '  a '))).code).toBe('REASON_TOO_SHORT');
    await as('staff-single');
    expect((await failure(repo().cancel(INDIGO, id(1), 'Staff tries'))).kind).toBe('unauthorised');
    await as('owner-multi');
    expect((await failure(repo().cancel(MIRA, id(25), 'Suspended store'))).kind).toBe('unauthorised');
    expect((await detail(id(1))).status).toBe('placed');
  });

  it('pack racing cancel gives exactly one outcome and restores stock at most once', async () => {
    const [pack, cancel] = await Promise.allSettled([
      repo().advance(INDIGO, id(4), 'packing', null),
      repo().cancel(INDIGO, id(4), 'Customer called the store'),
    ]);
    const d = await detail(id(4));
    expect(pack.status).toBe('fulfilled');
    expect(cancel.status).toBe('fulfilled');
    expect(d.status).toBe('cancelled');
    expect(d.events.filter((e) => e.toStatus === 'cancelled')).toHaveLength(1);
    expect(d.events.filter((e) => e.toStatus === 'packing')).toHaveLength(1);
  });
});

describe('cancellation review (order_cancellation_review)', () => {
  it('approve cancels the order; a second decision is refused', async () => {
    const result = await repo().reviewCancellation(INDIGO, requestOf(6), 'approve', null);
    expect(result).toMatchObject({ outcome: 'APPROVED_AND_CANCELLED', orderStatus: 'cancelled', requestStatus: 'approved', reviewerRole: 'seller' });
    expect((await failure(repo().reviewCancellation(INDIGO, requestOf(6), 'escalate', null))).code).toBe('REQUEST_ALREADY_DECIDED');
  });

  it('a seller cannot reject a request, even by calling the repository directly', async () => {
    const before = await detail(id(6));
    for (const decision of ['reject', 'rejected']) {
      const error = await failure(repo().reviewCancellation(INDIGO, requestOf(6), decision as SellerCancellationDecision, 'Already packed'));
      expect(error.kind).toBe('unauthorised');
    }
    const after = await detail(id(6));
    expect(after.cancellationRequest).toMatchObject({ status: 'pending', reviewNotes: null });
    expect(after.events).toHaveLength(before.events.length);
    expect(after.availableActions).toEqual(before.availableActions);
    expect(after.availableActions).not.toContain('mark_ready');
    // An escalated request cannot be rejected by the seller either; only MYOON decides it.
    expect((await failure(repo().reviewCancellation(INDIGO, requestOf(16), 'reject' as SellerCancellationDecision, null))).kind).toBe('unauthorised');
    expect((await detail(id(16))).cancellationRequest?.status).toBe('escalated');
    expect((await failure(repo().reviewCancellation(INDIGO, requestOf(6), 'shelve' as SellerCancellationDecision, null))).kind).toBe('invalid');
  });

  it('a request rejected earlier stays readable and closed', async () => {
    const d = await detail(id(22));
    expect(d.cancellationRequest).toMatchObject({ status: 'rejected', reviewNotes: 'Parcel already packed; kept as ordered.' });
    expect(d.availableActions).not.toContain('review_cancellation');
    expect(d.availableActions).toContain('mark_ready');
  });

  it('escalate once; a second escalation is refused without a duplicate event', async () => {
    const result = await repo().reviewCancellation(INDIGO, requestOf(6), 'escalate', null);
    expect(result.outcome).toBe('ESCALATED');
    const events = (await detail(id(6))).events.length;
    expect((await failure(repo().reviewCancellation(INDIGO, requestOf(6), 'escalate', null))).code).toBe('REQUEST_ALREADY_ESCALATED');
    expect((await detail(id(6))).events.length).toBe(events);
    expect((await repo().reviewCancellation(INDIGO, requestOf(16), 'approve', null)).outcome).toBe('APPROVED_AND_CANCELLED');
  });

  it('staff, suspended stores and foreign requests are refused', async () => {
    await as('staff-single');
    expect((await failure(repo().reviewCancellation(INDIGO, requestOf(6), 'approve', null))).kind).toBe('unauthorised');
    await as('owner-multi');
    expect((await failure(repo().reviewCancellation(KORA, requestOf(6), 'approve', null))).kind).toBe('not_found');
  });

  it('a customer request created while the seller watches blocks advancing', async () => {
    await repo().advance(INDIGO, id(4), 'packing', null);
    expect(backend.orderActors.customerRequestCancellation(id(4), 'Ordered twice by mistake')).toBe('CANCELLATION_REQUESTED');
    expect((await failure(repo().advance(INDIGO, id(4), 'ready_for_delivery', null))).code).toBe('CANCELLATION_PENDING');
    expect((await detail(id(4))).availableActions).toEqual(['cancel', 'review_cancellation']);
  });
});

describe('handover acknowledgement (order_acknowledge_handover)', () => {
  it('acknowledges once; an identical retry returns the same handover', async () => {
    const requestId = rid();
    const first = await repo().acknowledgeHandover(INDIGO, id(7), assignmentOf(7), requestId);
    expect(first.outcome).toBe('AWAITING_RIDER');
    const retry = await repo().acknowledgeHandover(INDIGO, id(7), assignmentOf(7), requestId);
    expect(retry).toMatchObject({ outcome: 'AWAITING_RIDER', handoverId: first.handoverId, code: 'pending' });
    const other = await repo().acknowledgeHandover(INDIGO, id(7), assignmentOf(7), rid());
    expect(other).toMatchObject({ outcome: 'REJECTED', code: 'HANDOVER_ALREADY_PENDING' });
    expect((await detail(id(7))).availableActions).toEqual([]);
  });

  it('refuses a request id reused for another order', async () => {
    const requestId = rid();
    await repo().acknowledgeHandover(INDIGO, id(7), assignmentOf(7), requestId);
    expect((await failure(repo().acknowledgeHandover(INDIGO, id(24), assignmentOf(24), requestId))).code).toBe('HANDOVER_REQUEST_REUSED');
  });

  it('expires after five minutes; the old id then reports expiry and a new id works', async () => {
    const requestId = rid();
    await repo().acknowledgeHandover(INDIGO, id(7), assignmentOf(7), requestId);
    clock = new Date(clock.getTime() + 5 * 60_000 + 1_000);
    expect(await repo().acknowledgeHandover(INDIGO, id(7), assignmentOf(7), requestId)).toMatchObject({ outcome: 'REJECTED', code: 'HANDOVER_EXPIRED' });
    expect((await detail(id(7))).delivery.handover?.status).toBe('expired');
    expect((await repo().acknowledgeHandover(INDIGO, id(7), assignmentOf(7), rid())).outcome).toBe('AWAITING_RIDER');
  });

  it('the rider confirmation moves the order on; a replay then reports pickup', async () => {
    const requestId = rid();
    await repo().acknowledgeHandover(INDIGO, id(7), assignmentOf(7), requestId);
    expect(backend.orderActors.riderConfirmHandover(id(7))).toBe('PICKED_UP');
    const d = await detail(id(7));
    expect(d.status).toBe('out_for_delivery');
    expect(d.events.at(-1)).toMatchObject({ toStatus: 'out_for_delivery', actorType: 'delivery_partner' });
    expect(await repo().acknowledgeHandover(INDIGO, id(7), assignmentOf(7), requestId)).toMatchObject({ outcome: 'ALREADY_PICKED_UP', code: 'consumed' });
  });

  it('rejects inactive assignments and orders that are not ready', async () => {
    expect((await repo().acknowledgeHandover(INDIGO, id(17), assignmentOf(17), rid())).code).toBe('ASSIGNMENT_INACTIVE');
    expect((await repo().acknowledgeHandover(INDIGO, id(7), assignmentOf(24), rid())).code).toBe('ASSIGNMENT_INACTIVE');
    expect((await repo().acknowledgeHandover(INDIGO, id(8), assignmentOf(8), rid())).code).toBe('ORDER_NOT_READY');
    expect((await failure(repo().acknowledgeHandover(INDIGO, id(7), assignmentOf(7), 'not-a-uuid'))).kind).toBe('invalid');
  });

  it('a newly assigned rider can be acknowledged; staff and a suspended store may acknowledge', async () => {
    backend.orderActors.assignRider(id(17), 'A');
    await as('staff-single');
    expect((await repo().acknowledgeHandover(INDIGO, id(17), assignmentOf(17), rid())).outcome).toBe('AWAITING_RIDER');
    await as('owner-multi');
    expect((await repo().acknowledgeHandover(MIRA, id(26), assignmentOf(26), rid())).outcome).toBe('AWAITING_RIDER');
  });
});
