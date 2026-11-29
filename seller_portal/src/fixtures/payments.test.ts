import { describe, expect, it } from 'vitest';
import { StoreIdSchema, paise } from '@myoon/contracts';
import { createNotConfiguredRepositories } from '../app/not-configured-repositories';
import { canViewPaymentsHint, paymentsDenialKind } from '../features/payments/domain/payments-access';
import { PAYMENTS_PAGE_SIZE, type TransactionListQuery } from '../features/payments/domain/payments-types';
import { createFixtureBackend } from './index';

const INDIGO = StoreIdSchema.parse('devfx-indigo-loom');
const KORA = StoreIdSchema.parse('devfx-kora-threads');
const SUTRA = StoreIdSchema.parse('devfx-sutra-lane');
const MIRA = StoreIdSchema.parse('devfx-mira-handloom');

const BASE_QUERY: TransactionListQuery = {
  search: '',
  type: 'all',
  status: 'all',
  paymentMethod: 'all',
  dateRange: 'all',
  sort: 'newest',
  page: 1,
  pageSize: PAYMENTS_PAGE_SIZE,
};

const NOW = () => new Date('2026-11-20T10:00:00Z');

describe('Phase 9 Payments & Settlements fixture repository', () => {
  it('derives exact integer-paise totals from ORDER_SEED without double-counting cancellations or inventing commission', async () => {
    const backend = createFixtureBackend({ latencyMs: 0, now: NOW });
    await backend.repositories.fixtureControls?.startSession('owner-multi');

    const overview = await backend.repositories.payments.getOverview(INDIGO);
    const ordersPage = await backend.repositories.orders.list(INDIGO, {
      status: 'all',
      payment: 'all',
      search: '',
      sort: 'newest',
      cursor: null,
      limit: 50,
    });
    const orderDetails = await Promise.all(
      ordersPage.items.map((summary) => backend.repositories.orders.get(INDIGO, summary.orderId)),
    );

    const expectedDeliveredPaise = orderDetails
      .filter((o) => o.status === 'delivered')
      .reduce((sum, o) => sum + o.totals.totalPayablePaise, 0);
    const expectedCollectedActivePaise = orderDetails
      .filter(
        (o) =>
          o.status !== 'cancelled' &&
          (o.payment.status === 'collected' || o.payment.status === 'reconciled'),
      )
      .reduce((sum, o) => sum + o.payment.amountPaise, 0);
    const expectedRefundsPaise = orderDetails
      .filter(
        (o) =>
          o.status === 'cancelled' &&
          (o.payment.status === 'refund_pending' || o.payment.status === 'refunded'),
      )
      .reduce((sum, o) => sum + o.payment.amountPaise, 0);

    expect(overview.summary.deliveredOrderValuePaise).toBe(expectedDeliveredPaise);
    expect(overview.summary.collectedPaymentsPaise).toBe(expectedCollectedActivePaise);
    expect(overview.summary.refundsAndAdjustmentsPaise).toBe(expectedRefundsPaise);
    // Option A invariants: unknown commission/fees remain null, never 0 or 10%
    expect(overview.summary.sellerEarningsPaise).toBeNull();
    expect(overview.summary.pendingSettlementPaise).toBeNull();
    expect(overview.summary.completedSettlementPaise).toBe(0);
    expect(overview.summary.completedSettlementCount).toBe(0);

    // Mask-only payout bank summary (separate from onboarding BankDetailsRepository)
    expect(overview.bankAccount?.maskedAccountNumber).toBe('•••• 3456');
    expect(overview.bankAccount?.maskedIfscLabel).not.toContain('ZZZZ0000001');
  });

  it('keeps unapproved deductions null on transactions and only marks voided uncollected COD determinably ₹0.00', async () => {
    const backend = createFixtureBackend({ latencyMs: 0, now: NOW });
    await backend.repositories.fixtureControls?.startSession('owner-multi');

    const page = await backend.repositories.payments.listTransactions(INDIGO, {
      ...BASE_QUERY,
      pageSize: 50,
    });
    expect(page.totalMatching).toBe(22);

    const deliveredTxn = page.items.find((t) => t.orderStatus === 'delivered');
    expect(deliveredTxn).toBeDefined();
    expect(deliveredTxn?.breakdown.platformCommissionPaise).toBeNull();
    expect(deliveredTxn?.breakdown.paymentProcessingFeePaise).toBeNull();
    expect(deliveredTxn?.breakdown.statutoryDeductionsPaise).toBeNull();
    expect(deliveredTxn?.breakdown.deliveryAllocationPaise).toBeNull();
    expect(deliveredTxn?.recordedDeductionsPaise).toBeNull();
    expect(deliveredTxn?.netSellerAmountPaise).toBeNull();

    const voidedTxn = page.items.find((t) => t.type === 'voided_order');
    expect(voidedTxn).toBeDefined();
    expect(voidedTxn?.collectedAmountPaise).toBe(paise(0));
    expect(voidedTxn?.recordedDeductionsPaise).toBe(paise(0));
    expect(voidedTxn?.netSellerAmountPaise).toBe(paise(0));

    const cancelRefund = page.items.find((t) => t.type === 'cancellation_refund');
    expect(cancelRefund).toBeDefined();
    expect(cancelRefund?.refundState).toBe('pending');
    expect(cancelRefund?.collectedAmountPaise).toBe(paise(0));
    expect(cancelRefund?.netSellerAmountPaise).toBeNull();
  });

  it('updates live when an online order is cancelled without double-counting collected payments', async () => {
    const backend = createFixtureBackend({ latencyMs: 0, now: NOW });
    await backend.repositories.fixtureControls?.startSession('owner-multi');

    const before = await backend.repositories.payments.getOverview(INDIGO);
    const orders = await backend.repositories.orders.list(INDIGO, {
      status: 'placed',
      payment: 'online',
      search: '',
      sort: 'newest',
      cursor: null,
      limit: 10,
    });
    const onlinePlaced = orders.items[0];
    expect(onlinePlaced).toBeDefined();
    if (onlinePlaced === undefined) return;

    await backend.repositories.orders.cancel(
      INDIGO,
      onlinePlaced.orderId,
      'Out of stock during packing check',
    );

    const after = await backend.repositories.payments.getOverview(INDIGO);
    expect(after.summary.collectedPaymentsPaise).toBe(
      before.summary.collectedPaymentsPaise - onlinePlaced.totalPayablePaise,
    );
    expect(after.summary.refundsAndAdjustmentsPaise).toBe(
      before.summary.refundsAndAdjustmentsPaise + onlinePlaced.totalPayablePaise,
    );
  });

  it('enforces Model B strict Owner-only permissions, store status gates, and cross-store isolation', async () => {
    const backend = createFixtureBackend({ latencyMs: 0, now: NOW });

    // Signed out
    await expect(backend.repositories.payments.getOverview(INDIGO)).rejects.toMatchObject({
      kind: 'unauthenticated',
    });

    // Manager on devfx-kora-threads is denied
    await backend.repositories.fixtureControls?.startSession('owner-multi');
    await expect(backend.repositories.payments.getOverview(KORA)).rejects.toMatchObject({
      kind: 'unauthorised',
    });
    await expect(backend.repositories.payments.listSettlements(KORA)).rejects.toMatchObject({
      kind: 'unauthorised',
    });

    // Pending store owner on devfx-sutra-lane is denied with STORE_NOT_APPROVED
    await expect(backend.repositories.payments.getOverview(SUTRA)).rejects.toMatchObject({
      kind: 'unauthorised',
      code: 'STORE_NOT_APPROVED',
    });

    // Suspended store owner on devfx-mira-handloom keeps read-only historical visibility
    const suspendedOverview = await backend.repositories.payments.getOverview(MIRA);
    expect(suspendedOverview.bankAccount?.maskedAccountNumber).toBe('•••• 7821');
    const suspendedStatements = await backend.repositories.payments.listSettlements(MIRA);
    expect(suspendedStatements[0]?.status).toBe('on_hold_suspended');

    // Cross-store settlementId lookup fails closed with not_found
    await expect(
      backend.repositories.payments.getSettlementDetail(INDIGO, 'stl-fx-mira-hold'),
    ).rejects.toMatchObject({ kind: 'not_found' });
    await expect(
      backend.repositories.payments.getSettlementDetail(MIRA, 'stl-fx-indigo-open'),
    ).rejects.toMatchObject({ kind: 'not_found' });

    // Staff on devfx-indigo-loom is denied
    await backend.repositories.fixtureControls?.startSession('staff-single');
    await expect(backend.repositories.payments.getOverview(INDIGO)).rejects.toMatchObject({
      kind: 'unauthorised',
    });
    await expect(backend.repositories.payments.getOverview(MIRA)).rejects.toMatchObject({
      kind: 'not_found',
    });
  });

  it('matches access hint rules and fails closed in non-fixture repositories', async () => {
    expect(canViewPaymentsHint('owner', 'approved')).toBe(true);
    expect(canViewPaymentsHint('owner', 'suspended')).toBe(true);
    expect(canViewPaymentsHint('owner', 'pending')).toBe(false);
    expect(canViewPaymentsHint('owner', 'draft')).toBe(false);
    expect(canViewPaymentsHint('manager', 'approved')).toBe(false);
    expect(canViewPaymentsHint('staff', 'approved')).toBe(false);
    expect(paymentsDenialKind('owner', 'pending')).toBe('store_not_approved');
    expect(paymentsDenialKind('manager', 'approved')).toBe('role_denied');

    const prodRepos = createNotConfiguredRepositories();
    await expect(prodRepos.payments.getOverview(INDIGO)).rejects.toMatchObject({
      kind: 'not_configured',
    });
    await expect(prodRepos.payments.listTransactions(INDIGO, BASE_QUERY)).rejects.toMatchObject({
      kind: 'not_configured',
    });
    await expect(prodRepos.payments.listSettlements(INDIGO)).rejects.toMatchObject({
      kind: 'not_configured',
    });
    await expect(
      prodRepos.payments.getSettlementDetail(INDIGO, 'stl-fx-indigo-open'),
    ).rejects.toMatchObject({ kind: 'not_configured' });
  });
});
