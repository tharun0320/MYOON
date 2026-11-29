import { RepositoryError } from '@myoon/contracts';
import {
  SUPPORT_ACCOUNT_REASONS,
  SUPPORT_CATEGORIES,
  SUPPORT_COMPLAINT_REASONS,
  SUPPORT_LIMITS,
  SUPPORT_STATUSES,
  type SupportComplaintInput,
  type SupportCreateRequest,
  type SupportListRequest,
  type SupportReference,
  type SupportReplyRequest,
} from './support-types';

export type SupportField =
  | 'category' | 'subject' | 'description' | 'relatedReference' | 'accountReason'
  | 'complaintReason' | 'itemDescription' | 'quantity' | 'message' | 'requestId';
type FieldErrors = Partial<Record<SupportField, string>>;

export class SupportValidationError extends RepositoryError {
  constructor(readonly fieldErrors: FieldErrors) {
    super('invalid', 'Check the marked fields and try again.');
  }
}

function trim(value: unknown): string {
  return typeof value === 'string' ? value.trim() : '';
}

function requiredText(raw: unknown, field: keyof typeof TEXT_LABELS, errors: FieldErrors): string {
  const value = trim(raw);
  const label = TEXT_LABELS[field];
  const limit = SUPPORT_LIMITS[field];
  if (!value) errors[field] = `Enter ${label}.`;
  else if (value.length > limit) errors[field] = `Use ${limit} characters or fewer for ${label}.`;
  return value;
}

const TEXT_LABELS = {
  requestId: 'a request ID',
  subject: 'a subject',
  description: 'a description',
  message: 'a reply',
} as const;

function normalizeReference(request: SupportCreateRequest, errors: FieldErrors): SupportReference | undefined {
  const { category, relatedReference } = request;
  if (!relatedReference) {
    if (category === 'exceptional') errors.relatedReference = 'Enter the order reference.';
    return;
  }
  const { type } = relatedReference;
  const value = trim(relatedReference.value);
  if (category === 'orders' || category === 'exceptional') {
    if (type !== 'order') errors.relatedReference = 'Choose an order reference.';
  } else if (category === 'payments') {
    if (type !== 'transaction' && type !== 'settlement') {
      errors.relatedReference = 'Choose a transaction or settlement reference.';
    }
  } else {
    errors.relatedReference = 'This category does not use a related reference.';
  }
  if (!errors.relatedReference && (!value || value.length > SUPPORT_LIMITS.relatedReference)) {
    errors.relatedReference = `Enter a reference using ${SUPPORT_LIMITS.relatedReference} characters or fewer.`;
  }
  return errors.relatedReference ? undefined : { type, value };
}

function normalizeComplaint(request: SupportCreateRequest, errors: FieldErrors): SupportComplaintInput | undefined {
  const { category, complaint } = request;
  if (category !== 'exceptional') {
    if (complaint !== undefined) errors.complaintReason = 'Complaint details are only used for exceptional order complaints.';
    return;
  }
  if (!complaint || !SUPPORT_COMPLAINT_REASONS.includes(complaint.reason)) {
    errors.complaintReason = 'Choose a complaint reason.';
    return;
  }
  const itemDescription = trim(complaint.itemDescription);
  if (itemDescription.length > SUPPORT_LIMITS.itemDescription) {
    errors.itemDescription = `Describe the item in ${SUPPORT_LIMITS.itemDescription} characters or fewer.`;
  }
  const { quantity, reason } = complaint;
  if (quantity !== undefined && (!Number.isInteger(quantity) || quantity < 1 || quantity > SUPPORT_LIMITS.quantity)) {
    errors.quantity = `Enter a whole number from 1 to ${SUPPORT_LIMITS.quantity}.`;
  }
  return { reason, ...(itemDescription ? { itemDescription } : {}), ...(quantity === undefined ? {} : { quantity }) };
}

export function normalizeSupportCreateRequest(request: SupportCreateRequest): SupportCreateRequest {
  const errors: FieldErrors = {};
  const { category, accountReason } = request;
  if (!SUPPORT_CATEGORIES.includes(category)) errors.category = 'Choose a support category.';
  if (category === 'account') {
    if (accountReason === undefined || !SUPPORT_ACCOUNT_REASONS.includes(accountReason)) {
      errors.accountReason = 'Choose an account or store reason.';
    }
  } else if (accountReason !== undefined) {
    errors.accountReason = 'This category does not use an account or store reason.';
  }
  const requestId = requiredText(request.requestId, 'requestId', errors);
  const subject = requiredText(request.subject, 'subject', errors);
  const description = requiredText(request.description, 'description', errors);
  const relatedReference = normalizeReference(request, errors);
  const complaint = normalizeComplaint(request, errors);
  if (Object.keys(errors).length > 0) throw new SupportValidationError(errors);
  return {
    requestId, category, subject, description,
    ...(relatedReference ? { relatedReference } : {}),
    ...(accountReason ? { accountReason } : {}),
    ...(complaint ? { complaint } : {}),
  };
}

export function normalizeSupportReplyRequest(request: SupportReplyRequest): SupportReplyRequest {
  const errors: FieldErrors = {};
  const requestId = requiredText(request.requestId, 'requestId', errors);
  const message = requiredText(request.message, 'message', errors);
  if (Object.keys(errors).length > 0) throw new SupportValidationError(errors);
  return { requestId, message };
}

function positiveInteger(value: number | undefined, fallback: number, ceiling: number): number {
  return value !== undefined && Number.isSafeInteger(value) && value > 0 ? Math.min(value, ceiling) : fallback;
}

export function normalizeSupportListRequest(request: SupportListRequest) {
  if (request.category !== undefined && !SUPPORT_CATEGORIES.includes(request.category)) {
    throw new RepositoryError('invalid', 'Choose a support category.');
  }
  if (request.status !== undefined && !SUPPORT_STATUSES.includes(request.status)) {
    throw new RepositoryError('invalid', 'Choose a ticket status.');
  }
  return {
    search: trim(request.search).slice(0, SUPPORT_LIMITS.search).toLowerCase(),
    ...(request.category === undefined ? {} : { category: request.category }),
    ...(request.status === undefined ? {} : { status: request.status }),
    page: positiveInteger(request.page, 1, 1_000_000),
    pageSize: positiveInteger(request.pageSize, 8, 50),
  };
}
