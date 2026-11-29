import { describe, expect, it } from 'vitest';
import {
  ADVANCE_FROM,
  LocalOrderRpcParams,
  RepositoryError,
  SELLER_CANCELLABLE_STATUSES,
  SELLER_RPC_CATALOG,
  SellerOrderDetailSchema,
  SellerOrderListQuerySchema,
  businessCodeFromDetail,
  orderErrorFromPostgrest,
  toAdvanceResult,
  toCancelResult,
  toHandoverResult,
  toReviewResult,
} from '../src';

const ORDER = '00000000-0000-4000-8000-0000000a0001';
const USER = '00000000-0000-4000-8000-00000000f001';
const REQ = '00000000-0000-4000-8000-0000000c0001';
const T = '2026-11-12T10:00:00.000Z';

describe('seller order RPC parameters (local proposals 013, 014, 018)', () => {
  it('advance accepts only the three seller targets and notes up to 500 characters', () => {
    const p = LocalOrderRpcParams.order_seller_advance_status;
    for (const target of ['confirmed', 'packing', 'ready_for_delivery']) {
      expect(p.safeParse({ p_order_id: ORDER, p_target_status: target }).success).toBe(true);
    }
    for (const target of ['out_for_delivery', 'delivered', 'cancelled', 'placed']) {
      expect(p.safeParse({ p_order_id: ORDER, p_target_status: target }).success).toBe(false);
    }
    expect(LocalOrderRpcParams.order_confirm.safeParse({ p_order_id: ORDER, p_notes: 'x'.repeat(501) }).success).toBe(false);
  });

  it('seller cancellation needs a reason of 3 to 500 characters', () => {
    const p = LocalOrderRpcParams.order_cancel_by_seller;
    expect(p.safeParse({ p_order_id: ORDER, p_reason: 'ab' }).success).toBe(false);
    expect(p.safeParse({ p_order_id: ORDER, p_reason: '  ab  ' }).success).toBe(false);
    expect(p.safeParse({ p_order_id: ORDER, p_reason: 'Out of stock' }).success).toBe(true);
  });

  it('review decisions are approve, reject or escalate', () => {
    const p = LocalOrderRpcParams.order_cancellation_review;
    expect(p.safeParse({ p_request_id: REQ, p_decision: 'approve' }).success).toBe(true);
    expect(p.safeParse({ p_request_id: REQ, p_decision: 'cancel' }).success).toBe(false);
  });

  it('only the handover acknowledgement carries a request id, and it is required', () => {
    const p = LocalOrderRpcParams.order_acknowledge_handover;
    expect(p.safeParse({ p_order_id: ORDER, p_assignment_id: REQ }).success).toBe(false);
    expect(p.safeParse({ p_order_id: ORDER, p_assignment_id: REQ, p_request_id: REQ }).success).toBe(true);
    for (const name of ['order_confirm', 'order_pack', 'order_ready_for_delivery', 'order_cancel_by_seller'] as const) {
      expect(Object.keys(LocalOrderRpcParams[name].shape)).not.toContain('p_request_id');
    }
  });

  it('fulfilment never skips a stage and cancellation stops at packing', () => {
    expect(ADVANCE_FROM).toEqual({ confirmed: 'placed', packing: 'confirmed', ready_for_delivery: 'packing' });
    expect(SELLER_CANCELLABLE_STATUSES).toEqual(['placed', 'confirmed', 'packing']);
  });
});

describe('seller order RPC results map from the exact SQL JSON', () => {
  it('advance: SUCCESS and ALREADY_IN_TARGET_STATUS', () => {
    const success = toAdvanceResult({
      status: 'SUCCESS',
      order_id: ORDER,
      order_reference: 'MY-20261112-FX01',
      previous_status: 'placed',
      order_status: 'confirmed',
      notes: 'Order confirmed by boutique',
      updated_at: T,
    });
    expect(success).toMatchObject({ outcome: 'SUCCESS', previousStatus: 'placed', orderStatus: 'confirmed' });
    const again = toAdvanceResult({
      status: 'ALREADY_IN_TARGET_STATUS',
      order_id: ORDER,
      order_reference: 'MY-20261112-FX01',
      order_status: 'confirmed',
      previous_status: 'confirmed',
      message: 'Order is already in confirmed status',
      updated_at: T,
    });
    expect(again).toMatchObject({ outcome: 'ALREADY_IN_TARGET_STATUS', notes: null });
  });

  it('cancel: CANCELLED with refund flag and ALREADY_CANCELLED without it', () => {
    const base = { order_id: ORDER, order_reference: 'MY-20261112-FX01', order_status: 'cancelled', cancellation_actor: 'seller' };
    expect(
      toCancelResult({ ...base, status: 'CANCELLED', cancellation_reason: 'Out of stock', stock_restored: true, refund_enqueued: true, cancelled_at: T }),
    ).toMatchObject({ outcome: 'CANCELLED', refundEnqueued: true, stockRestored: true });
    expect(toCancelResult({ ...base, status: 'ALREADY_CANCELLED', cancellation_reason: 'Out of stock', stock_restored: false, cancelled_at: T })).toMatchObject({
      outcome: 'ALREADY_CANCELLED',
      refundEnqueued: false,
    });
  });

  it('review: all three result shapes', () => {
    const base = { request_id: REQ, order_id: ORDER, order_reference: 'MY-20261112-FX06', reviewer_role: 'seller' };
    expect(
      toReviewResult({ ...base, status: 'APPROVED_AND_CANCELLED', order_status: 'cancelled', stock_restored: true, reviewed_by: USER, reviewed_at: T }),
    ).toMatchObject({ outcome: 'APPROVED_AND_CANCELLED', requestStatus: 'approved', orderStatus: 'cancelled' });
    expect(
      toReviewResult({ ...base, status: 'REJECTED', order_status: 'packing', request_status: 'rejected', reviewed_by: USER, reviewed_at: T }),
    ).toMatchObject({ outcome: 'REJECTED', orderStatus: 'packing' });
    expect(
      toReviewResult({ ...base, status: 'ESCALATED', order_status: 'packing', request_status: 'escalated', escalated_by: USER, escalated_at: T }),
    ).toMatchObject({ outcome: 'ESCALATED', decidedAt: T });
  });

  it('handover: first acknowledgement, idempotent replay and rejection', () => {
    expect(toHandoverResult({ status: 'AWAITING_RIDER', handover_id: REQ, assignment_id: REQ, expires_at: T })).toMatchObject({
      outcome: 'AWAITING_RIDER',
      code: null,
    });
    expect(toHandoverResult({ status: 'ALREADY_PICKED_UP', code: 'consumed', handover_id: REQ, expires_at: T }).code).toBe('consumed');
    expect(toHandoverResult({ status: 'REJECTED', code: 'ORDER_NOT_READY' })).toMatchObject({ outcome: 'REJECTED', handoverId: null });
    expect(() => toHandoverResult({ status: 'REJECTED', code: 'SOMETHING_NEW' })).toThrow();
  });
});

describe('typed order errors', () => {
  it('reads MYOON_BUSINESS codes from the 55000 detail', () => {
    expect(businessCodeFromDetail('MYOON_BUSINESS:INVALID_TRANSITION')).toBe('INVALID_TRANSITION');
    expect(businessCodeFromDetail('MYOON_BUSINESS:UNKNOWN')).toBeNull();
    expect(businessCodeFromDetail(null)).toBeNull();
    const error = orderErrorFromPostgrest({ code: '55000', message: 'Cannot advance', details: 'MYOON_BUSINESS:CANCELLATION_PENDING' });
    expect(error).toBeInstanceOf(RepositoryError);
    expect(error).toMatchObject({ kind: 'business_rule', code: 'CANCELLATION_PENDING', retryable: false });
  });

  it('falls back to the shared SQLSTATE mapping', () => {
    expect(orderErrorFromPostgrest({ code: '42501', message: 'Unauthorized' }).kind).toBe('unauthorised');
    expect(orderErrorFromPostgrest({ code: '22023', message: 'Order not found' }).kind).toBe('invalid');
  });
});

describe('proposed seller order read models', () => {
  it('list queries are bounded and search only by reference', () => {
    expect(SellerOrderListQuerySchema.parse({})).toMatchObject({ status: 'all', payment: 'all', sort: 'newest', cursor: null, limit: 20 });
    expect(SellerOrderListQuerySchema.safeParse({ limit: 100 }).success).toBe(false);
    expect(SellerOrderListQuerySchema.safeParse({ search: 'name@example.com' }).success).toBe(false);
  });

  it('the detail model drops recipient contact data even if a server sends it', () => {
    const detail = SellerOrderDetailSchema.parse({
      orderId: ORDER,
      orderReference: 'MY-20261112-FX01',
      storeId: 'devfx-indigo-loom',
      status: 'placed',
      placedAt: T,
      updatedAt: T,
      items: [
        {
          id: REQ,
          productId: 'devfx-chanderi-dupatta',
          variantId: null,
          name: 'Chanderi dupatta',
          size: null,
          color: null,
          hsnCode: '6214',
          quantity: 1,
          unitPricePaise: 129900,
          lineTotalPaise: 129900,
          taxPaise: 6186,
        },
      ],
      totals: {
        subtotalPaise: 129900,
        deliveryFeePaise: 0,
        taxPaise: 6186,
        cgstPaise: 3093,
        sgstPaise: 3093,
        igstPaise: 0,
        isInterstate: false,
        totalPayablePaise: 129900,
      },
      payment: { method: 'cash_on_delivery', status: 'pending_collection', amountPaise: 129900, collectedAt: null },
      events: [],
      cancellation: null,
      cancellationRequest: null,
      delivery: {
        area: { city: 'Chennai', postalCode: '600017' },
        assignment: null,
        handover: null,
        pickedUpAt: null,
        recipient_name: 'Someone',
        contact_mobile: '9999999999',
      },
      availableActions: ['confirm'],
      recipient_name: 'Someone',
    });
    const json = JSON.stringify(detail);
    expect(json).not.toContain('recipient_name');
    expect(json).not.toContain('contact_mobile');
  });

  it('no seller order RPC is marked hosted; reads are proposed and actions are local proposals', () => {
    const byName = new Map(SELLER_RPC_CATALOG.map((entry) => [entry.name, entry.stage]));
    expect(byName.get('seller_orders_list')).toBe('proposed_s0');
    expect(byName.get('seller_order_details')).toBe('proposed_s0');
    for (const name of ['order_confirm', 'order_pack', 'order_ready_for_delivery', 'order_cancel_by_seller', 'order_cancellation_review', 'order_acknowledge_handover']) {
      expect(byName.get(name as never)).toBe('local_proposal_on_hold');
    }
    expect(SELLER_RPC_CATALOG.filter((entry) => entry.name.includes('order') && entry.stage === 'hosted_dev')).toEqual([]);
  });
});
