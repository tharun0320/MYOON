import type {
  OrderId,
  OrderReference,
  OrderStatus,
  Paise,
  PaymentMethod,
  PaymentStatus,
  StoreId,
  Timestamp,
} from '@myoon/contracts';

/**
 * Seller-portal-only finance contracts (Phase 9).
 *
 * No `@myoon/contracts` schemas or SQL tables exist yet for seller settlements
 * and financial ledgers, so these types live strictly inside `seller_portal`.
 *
 * Unknown policy values (commission, processing fees, statutory deductions,
 * delivery-fee allocations, net seller earnings when deductions are unapproved)
 * are ALWAYS `null` — never zero and never derived from an unapproved rate.
 */

export const PAYMENT_TXN_TYPES = ['order_payment', 'cod_pending', 'cancellation_refund', 'voided_order'] as const;
export type PaymentTransactionType = (typeof PAYMENT_TXN_TYPES)[number];

export const PAYMENT_TXN_STATUSES = [
  'unsettled',
  'captured_fulfilling',
  'awaiting_collection',
  'refund_pending',
  'refund_completed',
  'voided',
  'on_hold_suspended',
] as const;
export type PaymentTransactionStatus = (typeof PAYMENT_TXN_STATUSES)[number];

export const SETTLEMENT_BATCH_STATUSES = ['unsettled', 'pending_policy', 'on_hold_suspended'] as const;
export type SettlementBatchStatus = (typeof SETTLEMENT_BATCH_STATUSES)[number];

export const PAYMENT_METHOD_FILTER_GROUPS = ['all', 'cash_on_delivery', 'online'] as const;
export type PaymentMethodFilterGroup = (typeof PAYMENT_METHOD_FILTER_GROUPS)[number];

export const PAYMENT_DATE_RANGES = ['all', '7d', '30d'] as const;
export type PaymentDateRange = (typeof PAYMENT_DATE_RANGES)[number];

export const TRANSACTION_SORTS = ['newest', 'oldest'] as const;
export type TransactionSort = (typeof TRANSACTION_SORTS)[number];

export const PAYMENTS_PAGE_SIZE = 10;

/** Store-scoped masked payout account summary. Separate from onboarding user-scoped `BankDetailsRepository`. */
export interface StorePayoutBankSummary {
  readonly storeId: StoreId;
  readonly accountHolderLabel: string;
  /** Masked only, e.g. `•••• 3456`. Full account numbers never leave the server or enter state. */
  readonly maskedAccountNumber: string;
  /** Masked branch/IFSC label; no real bank branch or verification state is implied. */
  readonly maskedIfscLabel: string;
  readonly verificationNote: string;
}

/**
 * Policy-governed fee and tax slots (§8 Financial Breakdown).
 * Any field whose MYOON rate/allocation rule is unapproved MUST remain `null`.
 */
export interface FinancialPolicyBreakdown {
  readonly productSalesPaise: Paise;
  readonly includedTaxPaise: Paise;
  readonly cgstPaise: Paise;
  readonly sgstPaise: Paise;
  readonly igstPaise: Paise;
  readonly isInterstate: boolean;
  readonly customerDeliveryFeePaise: Paise;
  readonly grossCustomerOrderPaise: Paise;
  readonly cancellationRefundPaise: Paise | null;
  readonly platformCommissionPaise: Paise | null;
  readonly paymentProcessingFeePaise: Paise | null;
  readonly deliveryAllocationPaise: Paise | null;
  readonly statutoryDeductionsPaise: Paise | null;
  readonly otherAdjustmentsPaise: Paise | null;
  readonly recordedDeductionsPaise: Paise | null;
  /** Null whenever policy-governed deductions are unknown; `0` only on determinably voided uncollected orders. */
  readonly netAmountPaise: Paise | null;
}

/**
 * Explicitly separated financial metrics (§5 & Option A):
 * delivered value, customer collection, seller earnings, pending/completed settlement, and refunds never conflate.
 */
export interface SellerPaymentsSummary {
  readonly deliveredOrderValuePaise: Paise;
  readonly deliveredOrderCount: number;
  readonly collectedPaymentsPaise: Paise;
  readonly collectedOrderCount: number;
  readonly awaitingCodCollectionPaise: Paise;
  readonly awaitingCodOrderCount: number;
  /** Always null until MYOON commission, processing-fee and statutory deduction rules are approved. */
  readonly sellerEarningsPaise: Paise | null;
  /** Always null until settlement eligibility and deduction policies are approved. */
  readonly pendingSettlementPaise: Paise | null;
  readonly pendingSettlementOrderCount: number;
  /** No completed bank payouts exist in fixture mode (`0` completed statements unless authoritative data exists). */
  readonly completedSettlementPaise: Paise;
  readonly completedSettlementCount: number;
  readonly refundsAndAdjustmentsPaise: Paise;
  readonly refundAdjustmentCount: number;
  readonly voidedOrderCount: number;
}

export interface SellerPaymentTransaction {
  readonly transactionId: string;
  readonly transactionReference: string;
  readonly storeId: StoreId;
  readonly orderId: OrderId;
  readonly orderReference: OrderReference;
  readonly orderStatus: OrderStatus;
  readonly recordedAt: Timestamp;
  readonly collectedAt: Timestamp | null;
  readonly type: PaymentTransactionType;
  readonly transactionStatus: PaymentTransactionStatus;
  readonly paymentMethod: PaymentMethod;
  readonly paymentStatus: PaymentStatus;
  readonly grossAmountPaise: Paise;
  readonly collectedAmountPaise: Paise;
  readonly refundAmountPaise: Paise | null;
  readonly refundState: 'none' | 'pending' | 'completed';
  readonly recordedDeductionsPaise: Paise | null;
  readonly netSellerAmountPaise: Paise | null;
  readonly settlementId: string | null;
  readonly settlementReference: string | null;
  readonly breakdown: FinancialPolicyBreakdown;
}

export interface SellerSettlementStatement {
  readonly settlementId: string;
  readonly settlementReference: string;
  readonly storeId: StoreId;
  readonly periodStart: Timestamp;
  readonly periodEnd: Timestamp;
  readonly periodLabel: string;
  readonly orderCount: number;
  readonly grossAmountPaise: Paise;
  readonly collectedAmountPaise: Paise;
  readonly recordedDeductionsPaise: Paise | null;
  readonly cancellationRefundsPaise: Paise;
  readonly netSettlementPaise: Paise | null;
  readonly status: SettlementBatchStatus;
  readonly settledAt: Timestamp | null;
  readonly bankTransferReference: string | null;
  readonly destinationBank: StorePayoutBankSummary | null;
  readonly statusExplanation: string;
  readonly isSyntheticDemonstration: boolean;
}

export interface SellerSettlementDetail {
  readonly statement: SellerSettlementStatement;
  readonly breakdown: FinancialPolicyBreakdown;
  readonly transactions: readonly SellerPaymentTransaction[];
}

export interface TransactionListQuery {
  readonly search: string;
  readonly type: 'all' | PaymentTransactionType;
  readonly status: 'all' | PaymentTransactionStatus;
  readonly paymentMethod: PaymentMethodFilterGroup;
  readonly dateRange: PaymentDateRange;
  readonly sort: TransactionSort;
  readonly page: number;
  readonly pageSize: number;
}

export interface TransactionListPage {
  readonly items: readonly SellerPaymentTransaction[];
  readonly totalMatching: number;
  readonly page: number;
  readonly pageSize: number;
  readonly totalPages: number;
}

export interface SellerPaymentsOverview {
  readonly storeId: StoreId;
  readonly summary: SellerPaymentsSummary;
  readonly bankAccount: StorePayoutBankSummary | null;
  readonly isEmptyScenario: boolean;
  readonly generatedAt: Timestamp;
}
