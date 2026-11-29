import type { SellerMembership, StoreId } from '@myoon/contracts';

export const SUPPORT_CATEGORIES = ['orders', 'products', 'exceptional', 'payments', 'account', 'team', 'technical'] as const;
export type SupportCategory = (typeof SUPPORT_CATEGORIES)[number];
export const SUPPORT_CATEGORY_LABELS: Record<SupportCategory, string> = {
  orders: 'Orders and fulfilment',
  products: 'Products and inventory',
  exceptional: 'Exceptional order complaint',
  payments: 'Payments and settlements',
  account: 'Account and store',
  team: 'Team and permissions',
  technical: 'Technical assistance',
};

export const SUPPORT_STATUSES = ['open', 'under_review', 'awaiting_seller', 'resolved', 'closed'] as const;
export type SupportStatus = (typeof SUPPORT_STATUSES)[number];
export const SUPPORT_STATUS_LABELS: Record<SupportStatus, string> = {
  open: 'Open',
  under_review: 'Under review',
  awaiting_seller: 'Awaiting seller response',
  resolved: 'Resolved',
  closed: 'Closed',
};

export const SUPPORT_ACCOUNT_REASONS = ['lifecycle', 'ownership'] as const;
export type SupportAccountReason = (typeof SUPPORT_ACCOUNT_REASONS)[number];
export const SUPPORT_ACCOUNT_REASON_LABELS: Record<SupportAccountReason, string> = {
  lifecycle: 'Account or store lifecycle assistance',
  ownership: 'Ownership issue',
};

export const SUPPORT_COMPLAINT_REASONS = ['damaged', 'defective', 'incorrect', 'missing', 'counterfeit', 'misrepresented'] as const;
export type SupportComplaintReason = (typeof SUPPORT_COMPLAINT_REASONS)[number];
export const SUPPORT_COMPLAINT_REASON_LABELS: Record<SupportComplaintReason, string> = {
  damaged: 'Damaged product',
  defective: 'Defective product',
  incorrect: 'Incorrect item',
  missing: 'Missing item',
  counterfeit: 'Counterfeit product',
  misrepresented: 'Product not as described',
};

export type SupportReferenceType = 'order' | 'transaction' | 'settlement';
export const SUPPORT_REFERENCE_LABELS: Record<SupportReferenceType, string> = {
  order: 'Order reference',
  transaction: 'Transaction reference',
  settlement: 'Settlement reference',
};

export const SUPPORT_LIMITS = {
  subject: 120,
  description: 2000,
  message: 2000,
  relatedReference: 100,
  itemDescription: 160,
  quantity: 1000,
  requestId: 100,
  search: 100,
} as const;

export interface SupportReference {
  readonly type: SupportReferenceType;
  readonly value: string;
}

export interface SupportTicketSummary {
  readonly id: string;
  readonly reference: string;
  readonly storeId: StoreId;
  readonly category: SupportCategory;
  readonly subject: string;
  readonly status: SupportStatus;
  readonly createdAt: string;
  readonly updatedAt: string;
  readonly relatedReference?: SupportReference;
}

export interface SupportComplaintInput {
  readonly reason: SupportComplaintReason;
  readonly itemDescription?: string;
  readonly quantity?: number;
}

export interface SupportComplaint extends SupportComplaintInput {
  readonly origin: 'seller' | 'consumer';
}

export interface SupportTimelineEntry {
  readonly id: string;
  readonly actor: 'seller' | 'support' | 'system';
  readonly message: string;
  readonly createdAt: string;
}

export interface SupportOutcome {
  readonly message: string;
  readonly createdAt: string;
}

export interface SupportTicket extends SupportTicketSummary {
  readonly description: string;
  readonly accountReason?: SupportAccountReason;
  readonly complaint?: SupportComplaint;
  readonly timeline: readonly SupportTimelineEntry[];
  readonly outcome?: SupportOutcome;
}

export interface SupportListRequest {
  readonly search?: string;
  readonly category?: SupportCategory;
  readonly status?: SupportStatus;
  readonly page?: number;
  readonly pageSize?: number;
}

export interface SupportListResult {
  readonly items: readonly SupportTicketSummary[];
  readonly total: number;
  readonly page: number;
  readonly pageSize: number;
}

export interface SupportCreateRequest {
  readonly requestId: string;
  readonly category: SupportCategory;
  readonly subject: string;
  readonly description: string;
  readonly relatedReference?: SupportReference;
  readonly accountReason?: SupportAccountReason;
  readonly complaint?: SupportComplaintInput;
}

export interface SupportReplyRequest {
  readonly requestId: string;
  readonly message: string;
}

export interface SupportExpectedScope {
  readonly userId: string;
  readonly role: SellerMembership['role'];
  readonly storeStatus: SellerMembership['storeStatus'];
  readonly isActive: boolean;
  readonly joinedAt?: string;
}

export interface SupportRepository {
  list(storeId: StoreId, request: SupportListRequest, signal?: AbortSignal, expectedScope?: SupportExpectedScope): Promise<SupportListResult>;
  get(storeId: StoreId, ticketId: string, signal?: AbortSignal, expectedScope?: SupportExpectedScope): Promise<SupportTicket>;
  create(storeId: StoreId, request: SupportCreateRequest, signal?: AbortSignal, expectedScope?: SupportExpectedScope): Promise<SupportTicket>;
  reply(storeId: StoreId, ticketId: string, request: SupportReplyRequest, signal?: AbortSignal, expectedScope?: SupportExpectedScope): Promise<SupportTicket>;
}
