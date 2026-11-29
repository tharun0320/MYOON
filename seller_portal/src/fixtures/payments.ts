import {
  RepositoryError,
  paise,
  type OrderId,
  type OrderReference,
  type Paise,
  type StoreId,
  type StoreStaffRole,
  type StoreStatus,
} from '@myoon/contracts';
import type { SellerPaymentsRepository } from '../features/payments/domain/payments-repository';
import type {
  FinancialPolicyBreakdown,
  PaymentDateRange,
  PaymentMethodFilterGroup,
  PaymentTransactionStatus,
  PaymentTransactionType,
  SellerPaymentTransaction,
  SellerPaymentsSummary,
  SellerSettlementDetail,
  SellerSettlementStatement,
  StorePayoutBankSummary,
  TransactionListQuery,
} from '../features/payments/domain/payments-types';
import { FIXTURE_STORES, type FixturePersona } from './data';
import type { FixtureOrderStore, OrderRecord } from './orders';

interface FixturePaymentsDeps {
  orderStore: FixtureOrderStore;
  getPersona: () => FixturePersona | null;
  getMemberships: (userId: string) => readonly { storeId: string; role: StoreStaffRole; isActive: boolean }[];
  getStoreStatus: (storeId: StoreId) => StoreStatus | undefined;
  simulate: () => Promise<'ready' | 'empty' | 'error' | 'slow'>;
  now: () => Date;
}

const STORE_MASKED_BANKS: Readonly<Record<string, Omit<StorePayoutBankSummary, 'storeId'>>> = {
  'devfx-indigo-loom': {
    accountHolderLabel: 'Indigo Loom Studio',
    maskedAccountNumber: '•••• 3456',
    maskedIfscLabel: 'XXXX0••••01 (Synthetic placeholder)',
    verificationNote: 'Payout bank verification is not available in this preview.',
  },
  'devfx-mira-handloom': {
    accountHolderLabel: 'Mira Handloom',
    maskedAccountNumber: '•••• 7821',
    maskedIfscLabel: 'XXXX0••••04 (Synthetic placeholder)',
    verificationNote: 'Store is suspended; payout transfers are paused.',
  },
};

function sumPaiseValues(values: readonly Paise[]): Paise {
  return paise(values.reduce<number>((sum, value) => sum + value, 0));
}

function emptyPolicyBreakdown(
  base: {
    productSalesPaise: Paise;
    includedTaxPaise: Paise;
    cgstPaise: Paise;
    sgstPaise: Paise;
    igstPaise: Paise;
    isInterstate: boolean;
    customerDeliveryFeePaise: Paise;
    grossCustomerOrderPaise: Paise;
    cancellationRefundPaise: Paise | null;
  },
  isDeterminablyVoided = false,
): FinancialPolicyBreakdown {
  return {
    productSalesPaise: base.productSalesPaise,
    includedTaxPaise: base.includedTaxPaise,
    cgstPaise: base.cgstPaise,
    sgstPaise: base.sgstPaise,
    igstPaise: base.igstPaise,
    isInterstate: base.isInterstate,
    customerDeliveryFeePaise: base.customerDeliveryFeePaise,
    grossCustomerOrderPaise: base.grossCustomerOrderPaise,
    cancellationRefundPaise: base.cancellationRefundPaise,
    platformCommissionPaise: null,
    paymentProcessingFeePaise: null,
    deliveryAllocationPaise: null,
    statutoryDeductionsPaise: null,
    otherAdjustmentsPaise: null,
    recordedDeductionsPaise: isDeterminablyVoided ? paise(0) : null,
    netAmountPaise: isDeterminablyVoided ? paise(0) : null,
  };
}

function transactionReferenceFor(order: OrderRecord, seqSuffix: number): string {
  const shortRef = order.reference.replace(/^MY-\d{8}-/, '');
  return `TXN-FX-${shortRef}-${String(seqSuffix).padStart(2, '0')}`;
}

function isOnlineMethod(method: OrderRecord['payment']['method']): boolean {
  return method !== 'cash_on_delivery';
}

function withinDateRange(recordedAtIso: string, range: PaymentDateRange, now: Date): boolean {
  if (range === 'all') return true;
  const days = range === '7d' ? 7 : 30;
  const cutoffMs = now.getTime() - days * 86_400_000;
  return new Date(recordedAtIso).getTime() >= cutoffMs;
}

function matchesMethodFilter(method: OrderRecord['payment']['method'], filter: PaymentMethodFilterGroup): boolean {
  if (filter === 'all') return true;
  if (filter === 'cash_on_delivery') return method === 'cash_on_delivery';
  return isOnlineMethod(method);
}

/**
 * Derives authoritative integer-paise financial transaction rows from existing
 * synthetic fixture orders. Zero commission rates, statutory deductions, or
 * net seller earnings are invented when MYOON policy inputs are unavailable.
 */
function buildTransactionsForOrderRecords(
  storeId: StoreId,
  storeStatus: StoreStatus,
  orders: readonly OrderRecord[],
  settlementMap: ReadonlyMap<string, { id: string; reference: string }>,
): SellerPaymentTransaction[] {
  const rows: SellerPaymentTransaction[] = [];

  for (let index = 0; index < orders.length; index += 1) {
    const order = orders[index];
    if (order === undefined) continue;
    const subtotal = paise(order.totals.subtotalPaise);
    const includedTax = paise(order.totals.taxPaise);
    const cgst = paise(order.totals.cgstPaise);
    const sgst = paise(order.totals.sgstPaise);
    const igst = paise(order.totals.igstPaise);
    const deliveryFee = paise(order.totals.deliveryFeePaise);
    const gross = paise(order.totals.totalPayablePaise);
    const paymentAmount = paise(order.payment.amountPaise);
    const settlement = settlementMap.get(order.id) ?? null;
    const base = {
      productSalesPaise: subtotal,
      includedTaxPaise: includedTax,
      cgstPaise: cgst,
      sgstPaise: sgst,
      igstPaise: igst,
      isInterstate: order.totals.isInterstate,
      customerDeliveryFeePaise: deliveryFee,
      grossCustomerOrderPaise: gross,
    };

    let type: PaymentTransactionType;
    let transactionStatus: PaymentTransactionStatus;
    let collectedAmountPaise: Paise;
    let refundAmountPaise: Paise | null = null;
    let refundState: 'none' | 'pending' | 'completed' = 'none';
    let isVoided = false;

    if (order.status === 'cancelled') {
      if (order.payment.status === 'refund_pending' || order.payment.status === 'refunded') {
        type = 'cancellation_refund';
        transactionStatus = order.payment.status === 'refunded' ? 'refund_completed' : 'refund_pending';
        // Cancelled refunded orders are excluded from collected sales to prevent double-counting.
        collectedAmountPaise = paise(0);
        refundAmountPaise = paymentAmount;
        refundState = order.payment.status === 'refunded' ? 'completed' : 'pending';
      } else {
        type = 'voided_order';
        transactionStatus = 'voided';
        collectedAmountPaise = paise(0);
        isVoided = true;
      }
    } else if (storeStatus === 'suspended') {
      type = order.payment.status === 'pending_collection' ? 'cod_pending' : 'order_payment';
      transactionStatus = 'on_hold_suspended';
      collectedAmountPaise =
        order.payment.status === 'collected' || order.payment.status === 'reconciled' ? paymentAmount : paise(0);
    } else if (order.status === 'delivered') {
      type = 'order_payment';
      transactionStatus = 'unsettled';
      collectedAmountPaise =
        order.payment.status === 'collected' || order.payment.status === 'reconciled' ? paymentAmount : paise(0);
    } else if (order.payment.status === 'collected' || order.payment.status === 'reconciled') {
      type = 'order_payment';
      transactionStatus = 'captured_fulfilling';
      collectedAmountPaise = paymentAmount;
    } else {
      type = 'cod_pending';
      transactionStatus = 'awaiting_collection';
      collectedAmountPaise = paise(0);
    }

    rows.push({
      transactionId: `txn-${order.id}`,
      transactionReference: transactionReferenceFor(order, index + 1),
      storeId,
      orderId: order.id as OrderId,
      orderReference: order.reference as OrderReference,
      orderStatus: order.status,
      recordedAt: order.placedAt,
      collectedAt: order.payment.collectedAt,
      type,
      transactionStatus,
      paymentMethod: order.payment.method,
      paymentStatus: order.payment.status,
      grossAmountPaise: gross,
      collectedAmountPaise,
      refundAmountPaise,
      refundState,
      recordedDeductionsPaise: isVoided ? paise(0) : null,
      netSellerAmountPaise: isVoided ? paise(0) : null,
      settlementId: settlement?.id ?? null,
      settlementReference: settlement?.reference ?? null,
      breakdown: emptyPolicyBreakdown({ ...base, cancellationRefundPaise: refundAmountPaise }, isVoided),
    });
  }

  return rows;
}

function summarizeTransactions(transactions: readonly SellerPaymentTransaction[]): SellerPaymentsSummary {
  const delivered = transactions.filter((t) => t.orderStatus === 'delivered');
  const collectedActive = transactions.filter(
    (t) =>
      t.orderStatus !== 'cancelled' &&
      (t.paymentStatus === 'collected' || t.paymentStatus === 'reconciled'),
  );
  const awaitingCod = transactions.filter(
    (t) => t.orderStatus !== 'cancelled' && t.paymentStatus === 'pending_collection',
  );
  const refunds = transactions.filter((t) => t.type === 'cancellation_refund' && t.refundAmountPaise !== null);
  const voided = transactions.filter((t) => t.type === 'voided_order');

  return {
    deliveredOrderValuePaise: sumPaiseValues(delivered.map((t) => t.grossAmountPaise)),
    deliveredOrderCount: delivered.length,
    collectedPaymentsPaise: sumPaiseValues(collectedActive.map((t) => t.collectedAmountPaise)),
    collectedOrderCount: collectedActive.length,
    awaitingCodCollectionPaise: sumPaiseValues(awaitingCod.map((t) => t.grossAmountPaise)),
    awaitingCodOrderCount: awaitingCod.length,
    // Always null when commission/fee/statutory deduction rules are Pending MYOON policy.
    sellerEarningsPaise: null,
    pendingSettlementPaise: null,
    pendingSettlementOrderCount: delivered.length,
    completedSettlementPaise: paise(0),
    completedSettlementCount: 0,
    refundsAndAdjustmentsPaise: sumPaiseValues(
      refunds.map((t) => t.refundAmountPaise ?? paise(0)),
    ),
    refundAdjustmentCount: refunds.length,
    voidedOrderCount: voided.length,
  };
}

function buildSettlements(
  storeId: StoreId,
  storeStatus: StoreStatus,
  orders: readonly OrderRecord[],
  bank: StorePayoutBankSummary | null,
  now: Date,
): {
  statements: SellerSettlementStatement[];
  detailsById: Map<string, SellerSettlementDetail>;
} {
  if (orders.length === 0) {
    return { statements: [], detailsById: new Map() };
  }

  const orderToSettlement = new Map<string, { id: string; reference: string }>();
  const delivered = [...orders]
    .filter((o) => o.status === 'delivered')
    .sort((a, b) => b.placedAt.localeCompare(a.placedAt));
  const refunds = orders.filter(
    (o) => o.status === 'cancelled' && (o.payment.status === 'refund_pending' || o.payment.status === 'refunded'),
  );

  interface DraftGroup {
    id: string;
    reference: string;
    periodStart: string;
    periodEnd: string;
    periodLabel: string;
    status: SellerSettlementStatement['status'];
    explanation: string;
    orderList: OrderRecord[];
  }

  const minPlacedAt = (list: readonly OrderRecord[]): string =>
    list.reduce((min, o) => (o.placedAt < min ? o.placedAt : min), list[0]?.placedAt ?? now.toISOString());
  const maxPlacedAt = (list: readonly OrderRecord[]): string =>
    list.reduce((max, o) => (o.placedAt > max ? o.placedAt : max), list[0]?.placedAt ?? now.toISOString());

  const groups: DraftGroup[] = [];
  if (storeStatus === 'suspended') {
    const recentOrderList = orders.slice(0, 2);
    groups.push({
      id: 'stl-fx-mira-hold',
      reference: 'STL-FX-MIRA-HOLD',
      periodStart: minPlacedAt(recentOrderList),
      periodEnd: maxPlacedAt(recentOrderList),
      periodLabel: 'Historical statement hold (fixture)',
      status: 'on_hold_suspended',
      explanation: 'Store is suspended; settlement activity is read-only and policy deductions remain pending.',
      orderList: recentOrderList,
    });
  } else {
    const recentDelivered = delivered.slice(0, 3);
    const openOrders = [...recentDelivered, ...refunds];
    if (openOrders.length > 0) {
      groups.push({
        id: 'stl-fx-indigo-open',
        reference: 'STL-FX-INDIGO-OPEN',
        periodStart: minPlacedAt(openOrders),
        periodEnd: maxPlacedAt(openOrders),
        periodLabel: 'Recent delivered & cancellation batch (fixture)',
        status: 'unsettled',
        explanation: 'Synthetic demonstration statement. Commission, fee and net payout remain Pending MYOON policy.',
        orderList: openOrders,
      });
    }
    const olderDelivered = delivered.slice(3);
    if (olderDelivered.length > 0) {
      groups.push({
        id: 'stl-fx-indigo-prior',
        reference: 'STL-FX-INDIGO-PRIOR',
        periodStart: minPlacedAt(olderDelivered),
        periodEnd: maxPlacedAt(olderDelivered),
        periodLabel: 'Earlier delivered batch (fixture)',
        status: 'pending_policy',
        explanation:
          'Delivered orders are not marked settled without an authoritative payout record and approved MYOON policies.',
        orderList: olderDelivered,
      });
    }
  }

  for (const g of groups) {
    for (const o of g.orderList) {
      orderToSettlement.set(o.id, { id: g.id, reference: g.reference });
    }
  }

  const allTransactions = buildTransactionsForOrderRecords(storeId, storeStatus, orders, orderToSettlement);
  const txnByOrderId = new Map(allTransactions.map((t) => [t.orderId as string, t]));

  const statements: SellerSettlementStatement[] = [];
  const detailsById = new Map<string, SellerSettlementDetail>();

  for (const g of groups) {
    const groupTxns = g.orderList.flatMap((o) => {
      const found = txnByOrderId.get(o.id);
      return found !== undefined ? [found] : [];
    });
    const nonCancelledTxns = groupTxns.filter((t) => t.orderStatus !== 'cancelled');
    const refundTxns = groupTxns.filter((t) => t.type === 'cancellation_refund');

    const productSales = sumPaiseValues(nonCancelledTxns.map((t) => t.breakdown.productSalesPaise));
    const includedTax = sumPaiseValues(nonCancelledTxns.map((t) => t.breakdown.includedTaxPaise));
    const cgst = sumPaiseValues(nonCancelledTxns.map((t) => t.breakdown.cgstPaise));
    const sgst = sumPaiseValues(nonCancelledTxns.map((t) => t.breakdown.sgstPaise));
    const igst = sumPaiseValues(nonCancelledTxns.map((t) => t.breakdown.igstPaise));
    const deliveryFee = sumPaiseValues(nonCancelledTxns.map((t) => t.breakdown.customerDeliveryFeePaise));
    const grossAmount = sumPaiseValues(nonCancelledTxns.map((t) => t.grossAmountPaise));
    const collectedAmount = sumPaiseValues(nonCancelledTxns.map((t) => t.collectedAmountPaise));
    const cancellationRefunds = sumPaiseValues(refundTxns.map((t) => t.refundAmountPaise ?? paise(0)));

    const statement: SellerSettlementStatement = {
      settlementId: g.id,
      settlementReference: g.reference,
      storeId,
      periodStart: g.periodStart,
      periodEnd: g.periodEnd,
      periodLabel: g.periodLabel,
      orderCount: groupTxns.length,
      grossAmountPaise: grossAmount,
      collectedAmountPaise: collectedAmount,
      recordedDeductionsPaise: null,
      cancellationRefundsPaise: cancellationRefunds,
      netSettlementPaise: null,
      status: g.status,
      settledAt: null,
      bankTransferReference: null,
      destinationBank: bank,
      statusExplanation: g.explanation,
      isSyntheticDemonstration: true,
    };

    const breakdown: FinancialPolicyBreakdown = {
      productSalesPaise: productSales,
      includedTaxPaise: includedTax,
      cgstPaise: cgst,
      sgstPaise: sgst,
      igstPaise: igst,
      isInterstate: nonCancelledTxns.some((t) => t.breakdown.isInterstate),
      customerDeliveryFeePaise: deliveryFee,
      grossCustomerOrderPaise: grossAmount,
      cancellationRefundPaise: cancellationRefunds > 0 ? cancellationRefunds : null,
      platformCommissionPaise: null,
      paymentProcessingFeePaise: null,
      deliveryAllocationPaise: null,
      statutoryDeductionsPaise: null,
      otherAdjustmentsPaise: null,
      recordedDeductionsPaise: null,
      netAmountPaise: null,
    };

    statements.push(statement);
    detailsById.set(g.id, { statement, breakdown, transactions: groupTxns });
  }

  return { statements, detailsById };
}

/** Exact reference check for an already-authorized store in the Support fixture. */
export function hasFixtureFinanceReference(
  storeId: StoreId,
  orders: readonly OrderRecord[],
  type: 'transaction' | 'settlement',
  value: string,
  now: Date,
): boolean {
  if (type === 'transaction') {
    return orders.some((order, index) => transactionReferenceFor(order, index + 1) === value);
  }
  const { statements } = buildSettlements(storeId, 'approved', orders, null, now);
  return statements.some((statement) => statement.settlementReference === value);
}

export function createFixturePaymentsRepository(deps: FixturePaymentsDeps): SellerPaymentsRepository {
  async function authorizeStore(storeId: StoreId): Promise<{
    storeStatus: StoreStatus;
    empty: boolean;
  }> {
    const scenario = await deps.simulate();
    const persona = deps.getPersona();
    if (persona === null) throw new RepositoryError('unauthenticated', 'No fixture session.');

    const membership = deps.getMemberships(persona.userId).find((m) => m.storeId === storeId && m.isActive);
    const fixtureStore = FIXTURE_STORES.find((s) => s.id === storeId);
    if (membership === undefined || fixtureStore === undefined) {
      throw new RepositoryError('not_found', 'Store not found.');
    }

    const storeStatus = deps.getStoreStatus(storeId) ?? fixtureStore.status;
    if (membership.role !== 'owner') {
      throw new RepositoryError('unauthorised', 'Payments and settlements are available only to store owners.', {
        code: 'OWNER_ONLY',
      });
    }
    if (storeStatus === 'draft' || storeStatus === 'pending') {
      throw new RepositoryError('unauthorised', 'Payments and settlements start once your store is approved.', {
        code: 'STORE_NOT_APPROVED',
      });
    }

    return { storeStatus, empty: scenario === 'empty' };
  }

  function bankSummaryFor(storeId: StoreId): StorePayoutBankSummary | null {
    const meta = STORE_MASKED_BANKS[storeId];
    if (meta === undefined) return null;
    return { storeId, ...meta };
  }

  function loadStoreData(storeId: StoreId, storeStatus: StoreStatus, empty: boolean) {
    const orders = empty ? [] : deps.orderStore.forStore(storeId);
    const bank = bankSummaryFor(storeId);
    const { statements, detailsById } = buildSettlements(storeId, storeStatus, orders, bank, deps.now());
    const orderToSettlement = new Map<string, { id: string; reference: string }>();
    for (const detail of detailsById.values()) {
      for (const txn of detail.transactions) {
        orderToSettlement.set(txn.orderId, {
          id: detail.statement.settlementId,
          reference: detail.statement.settlementReference,
        });
      }
    }
    const transactions = buildTransactionsForOrderRecords(storeId, storeStatus, orders, orderToSettlement);
    return { transactions, statements, detailsById, bank };
  }

  return {
    async getOverview(storeId) {
      const { storeStatus, empty } = await authorizeStore(storeId);
      const { transactions, bank } = loadStoreData(storeId, storeStatus, empty);
      return {
        storeId,
        summary: summarizeTransactions(transactions),
        bankAccount: bank,
        isEmptyScenario: empty,
        generatedAt: deps.now().toISOString(),
      };
    },

    async listTransactions(storeId, query: TransactionListQuery) {
      const { storeStatus, empty } = await authorizeStore(storeId);
      const { transactions } = loadStoreData(storeId, storeStatus, empty);
      const search = query.search.trim().toUpperCase();
      const currentNow = deps.now();

      const filtered = transactions.filter((txn) => {
        if (query.type !== 'all' && txn.type !== query.type) return false;
        if (query.status !== 'all' && txn.transactionStatus !== query.status) return false;
        if (!matchesMethodFilter(txn.paymentMethod, query.paymentMethod)) return false;
        if (!withinDateRange(txn.recordedAt, query.dateRange, currentNow)) return false;
        if (
          search !== '' &&
          !txn.transactionReference.toUpperCase().includes(search) &&
          !txn.orderReference.toUpperCase().includes(search)
        ) {
          return false;
        }
        return true;
      });

      const sorted = [...filtered].sort((a, b) =>
        query.sort === 'oldest' ? a.recordedAt.localeCompare(b.recordedAt) : b.recordedAt.localeCompare(a.recordedAt),
      );

      const pageSize = Math.max(1, Math.min(50, query.pageSize));
      const totalMatching = sorted.length;
      const totalPages = totalMatching === 0 ? 0 : Math.ceil(totalMatching / pageSize);
      const page = totalPages === 0 ? 1 : Math.min(Math.max(1, query.page), totalPages);
      const offset = (page - 1) * pageSize;

      return {
        items: sorted.slice(offset, offset + pageSize),
        totalMatching,
        page,
        pageSize,
        totalPages,
      };
    },

    async listSettlements(storeId) {
      const { storeStatus, empty } = await authorizeStore(storeId);
      const { statements } = loadStoreData(storeId, storeStatus, empty);
      return statements;
    },

    async getSettlementDetail(storeId, settlementId) {
      const { storeStatus, empty } = await authorizeStore(storeId);
      const { detailsById } = loadStoreData(storeId, storeStatus, empty);
      const found = detailsById.get(settlementId);
      if (found === undefined) {
        throw new RepositoryError('not_found', 'This settlement statement is not available to your store.');
      }
      return found;
    },
  };
}
