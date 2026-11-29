import { RepositoryError, type StoreId } from '@myoon/contracts';
import { canReplyToSupportStatus, canUseSupportCategory, canViewSupport, type SupportMembership } from '../domain/support-access';
import { SUPPORT_LIMITS, type SupportCreateRequest, type SupportExpectedScope, type SupportReference, type SupportRepository, type SupportTicket, type SupportTicketSummary } from '../domain/support-types';
import {
  normalizeSupportCreateRequest,
  normalizeSupportListRequest,
  normalizeSupportReplyRequest,
  SupportValidationError,
} from '../domain/support-validation';

export interface FixtureSupportTicket {
  readonly requesterUserId: string;
  readonly ticket: SupportTicket;
}

type FixtureSupportScenario = 'ready' | 'empty' | 'error' | 'slow';
interface FixtureSession {
  readonly userId: string;
  readonly generation: number;
}

interface FixtureSupportAccess {
  session(): FixtureSession | null;
  membership(userId: string, storeId: StoreId): SupportMembership | null;
  waitForData(): Promise<FixtureSupportScenario>;
  readReference(storeId: StoreId, reference: SupportReference): { readonly itemLabels?: readonly string[] } | null;
  now(): Date;
  readonly seedTickets: readonly FixtureSupportTicket[];
}

interface OperationContext {
  readonly storeId: StoreId;
  readonly session: FixtureSession;
  readonly signal: AbortSignal | undefined;
  readonly expectedScope: SupportExpectedScope | undefined;
}

interface Operation extends OperationContext {
  readonly membership: SupportMembership;
}

interface RetryRecord {
  readonly payload: string;
  readonly ticket: SupportTicket;
}

function matchesMembership(current: SupportMembership, expected: SupportMembership) {
  return current.role === expected.role && current.storeStatus === expected.storeStatus &&
    current.isActive === expected.isActive && (expected.joinedAt === undefined || current.joinedAt === expected.joinedAt);
}

function identifyOrderItem(labels: readonly string[], description: string | undefined): string {
  if (labels.length === 1) return (description ?? labels[0] ?? '').slice(0, SUPPORT_LIMITS.itemDescription);

  const line = /^line\s+([1-9]\d*)(?:$|[:,])/i.exec(description ?? '')?.[1];
  const label = description?.toLowerCase();
  const matches = line === undefined ? labels.filter((item) => item.toLowerCase() === label) : [labels[Number(line) - 1]];
  const [identified] = matches;
  if (matches.length !== 1 || identified === undefined) {
    throw new SupportValidationError({ itemDescription: 'Identify the affected item by its product and variant label or by its order line number.' });
  }
  return identified.slice(0, SUPPORT_LIMITS.itemDescription);
}

function projectSummary(ticket: SupportTicket): SupportTicketSummary {
  const { id, reference, storeId, category, subject, status, createdAt, updatedAt, relatedReference } = ticket;
  return {
    id, reference, storeId, category, subject, status, createdAt, updatedAt,
    ...(relatedReference ? { relatedReference: { type: relatedReference.type, value: relatedReference.value } } : {}),
  };
}

function projectTicket(ticket: SupportTicket): SupportTicket {
  const { description, accountReason, complaint, timeline, outcome } = ticket;
  return {
    ...projectSummary(ticket),
    description,
    ...(accountReason ? { accountReason } : {}),
    ...(complaint ? {
      complaint: {
        origin: complaint.origin,
        reason: complaint.reason,
        ...(complaint.itemDescription === undefined ? {} : { itemDescription: complaint.itemDescription }),
        ...(complaint.quantity === undefined ? {} : { quantity: complaint.quantity }),
      },
    } : {}),
    timeline: timeline.map(({ id, actor, message, createdAt }) => ({ id, actor, message, createdAt })),
    ...(outcome ? { outcome: { message: outcome.message, createdAt: outcome.createdAt } } : {}),
  };
}

export function createFixtureSupportRepository(access: FixtureSupportAccess): SupportRepository {
  const tickets = new Map<string, FixtureSupportTicket>();
  for (const { requesterUserId, ticket } of access.seedTickets) {
    tickets.set(ticket.id, { requesterUserId, ticket: projectTicket(ticket) });
  }
  const seededIds = new Set(tickets.keys());
  const retries = new Map<string, RetryRecord>();
  function authorize(operation: OperationContext, initialMembership?: SupportMembership): SupportMembership {
    operation.signal?.throwIfAborted();
    const current = access.session();
    if (!current || current.userId !== operation.session.userId || current.generation !== operation.session.generation) {
      throw new RepositoryError('unauthenticated', 'Your fixture session has changed.');
    }
    const membership = access.membership(current.userId, operation.storeId);
    if (!membership?.isActive) {
      throw new RepositoryError('not_found', 'Store not found.', { code: 'STORE_NOT_FOUND' });
    }
    const expected = operation.expectedScope;
    if ((expected && (current.userId !== expected.userId || !matchesMembership(membership, expected))) ||
        (initialMembership && !matchesMembership(membership, initialMembership))) {
      throw new RepositoryError('unauthorised', 'Your support access changed. Open support again for the current store.', { code: 'SUPPORT_SCOPE_CHANGED' });
    }
    if (!canViewSupport(membership)) {
      throw new RepositoryError('unauthorised', 'Support tickets are unavailable for this store and role.');
    }
    return membership;
  }

  function begin(storeId: StoreId, signal: AbortSignal | undefined, expectedScope: SupportExpectedScope | undefined): Operation {
    signal?.throwIfAborted();
    const session = access.session();
    if (!session) throw new RepositoryError('unauthenticated', 'Sign in to use support tickets.');
    const context = { storeId, session: { ...session }, signal, expectedScope: expectedScope && { ...expectedScope } };
    return { ...context, membership: { ...authorize(context) } };
  }

  function wait(operation: Operation) {
    return access.waitForData().catch((error: unknown) => {
      authorize(operation, operation.membership);
      throw error;
    });
  }

  function afterDelay(operation: Operation, scenario: FixtureSupportScenario) {
    const membership = authorize(operation, operation.membership);
    if (scenario === 'error') throw new RepositoryError('unreachable', 'The support preview could not load.');
    return { membership, empty: scenario === 'empty' };
  }

  function ticketVisible(
    operation: Operation,
    membership: SupportMembership,
    record: FixtureSupportTicket,
    empty: boolean,
  ): boolean {
    const { ticket, requesterUserId } = record;
    return ticket.storeId === operation.storeId &&
      !(empty && seededIds.has(ticket.id)) &&
      canUseSupportCategory(membership, ticket.category, ticket.accountReason) &&
      (ticket.category !== 'account' || requesterUserId === operation.session.userId);
  }

  function requireTicket(operation: Operation, membership: SupportMembership, ticketId: string, empty: boolean): FixtureSupportTicket {
    const record = tickets.get(ticketId);
    if (!record || !ticketVisible(operation, membership, record, empty)) {
      throw new RepositoryError('not_found', 'Support ticket not found.');
    }
    return record;
  }

  function requireCreateAccess(membership: SupportMembership, request: SupportCreateRequest) {
    if (!canUseSupportCategory(membership, request.category, request.accountReason)) {
      throw new RepositoryError('unauthorised', 'This support category is unavailable for this store and role.');
    }
  }

  function requireReplyAccess(ticket: SupportTicket) {
    if (!canReplyToSupportStatus(ticket.status)) {
      throw new RepositoryError('business_rule', 'This ticket is read-only.');
    }
  }

  function findRetry(key: string, payload: string): SupportTicket | undefined {
    const retry = retries.get(key);
    if (!retry) return;
    if (retry.payload !== payload) {
      throw new RepositoryError('conflict', 'This request ID is already used for different details.', { retryable: false });
    }
    return retry.ticket;
  }

  return {
    async list(storeId, request, signal, expectedScope) {
      const operation = begin(storeId, signal, expectedScope);
      const { search, category, status, page, pageSize } = normalizeSupportListRequest(request);
      const { membership, empty } = afterDelay(operation, await wait(operation));
      const matching = Array.from(tickets.values())
        .filter((record) => ticketVisible(operation, membership, record, empty))
        .map(({ ticket }) => ticket)
        .filter((ticket) => (category === undefined || ticket.category === category) &&
          (status === undefined || ticket.status === status) &&
          (!search || [ticket.reference, ticket.subject, ticket.relatedReference?.value]
            .some((value) => value?.toLowerCase().includes(search))))
        .sort((a, b) => b.updatedAt.localeCompare(a.updatedAt) || b.reference.localeCompare(a.reference) || a.id.localeCompare(b.id));
      const start = (page - 1) * pageSize;
      return { items: matching.slice(start, start + pageSize).map(projectSummary), total: matching.length, page, pageSize };
    },

    async get(storeId, ticketId, signal, expectedScope) {
      const operation = begin(storeId, signal, expectedScope);
      requireTicket(operation, operation.membership, ticketId, false);
      const { membership, empty } = afterDelay(operation, await wait(operation));
      return projectTicket(requireTicket(operation, membership, ticketId, empty).ticket);
    },

    async create(storeId, request, signal, expectedScope) {
      const operation = begin(storeId, signal, expectedScope);
      const normalized = normalizeSupportCreateRequest(request);
      requireCreateAccess(operation.membership, normalized);
      const { membership, empty } = afterDelay(operation, await wait(operation));
      requireCreateAccess(membership, normalized);

      const { requestId, relatedReference, accountReason, complaint, subject, description, category } = normalized;
      const key = JSON.stringify([operation.session.userId, storeId, 'create', requestId]);
      const payload = JSON.stringify({ category, subject, description, relatedReference, accountReason, complaint });
      const replay = findRetry(key, payload);
      if (replay) {
        requireTicket(operation, membership, replay.id, empty);
        return projectTicket(replay);
      }
      let inferredItem: string | undefined;
      if (relatedReference) {
        const result = access.readReference(storeId, relatedReference);
        requireCreateAccess(authorize(operation, operation.membership), normalized);
        if (result === null) {
          throw new SupportValidationError({ relatedReference: 'Enter a valid reference for this store.' });
        }
        if (complaint) inferredItem = identifyOrderItem(result.itemLabels ?? [], complaint.itemDescription);
      }

      const stamp = access.now().toISOString();
      requireCreateAccess(authorize(operation, operation.membership), normalized);
      const id = crypto.randomUUID();
      const ticket: SupportTicket = {
        id,
        reference: `SUP-FX-${id.slice(-12).toUpperCase()}`,
        storeId, category, subject, description,
        status: 'open', createdAt: stamp, updatedAt: stamp, timeline: [],
        ...(relatedReference ? { relatedReference } : {}),
        ...(accountReason ? { accountReason } : {}),
        ...(complaint ? { complaint: { origin: 'seller', ...complaint, ...(inferredItem ? { itemDescription: inferredItem } : {}) } } : {}),
      };
      tickets.set(ticket.id, { requesterUserId: operation.session.userId, ticket });
      retries.set(key, { payload, ticket });
      return projectTicket(ticket);
    },

    async reply(storeId, ticketId, request, signal, expectedScope) {
      const operation = begin(storeId, signal, expectedScope);
      const initial = requireTicket(operation, operation.membership, ticketId, false);
      requireReplyAccess(initial.ticket);
      const { requestId, message } = normalizeSupportReplyRequest(request);
      const { membership, empty } = afterDelay(operation, await wait(operation));
      const { ticket } = requireTicket(operation, membership, ticketId, empty);
      requireReplyAccess(ticket);
      const key = JSON.stringify([operation.session.userId, storeId, 'reply', ticketId, requestId]);
      const replay = findRetry(key, message);
      if (replay) return projectTicket(replay);

      const stamp = access.now().toISOString();
      const current = requireTicket(operation, authorize(operation, operation.membership), ticketId, empty);
      requireReplyAccess(current.ticket);
      const updated: SupportTicket = {
        ...current.ticket,
        updatedAt: stamp,
        timeline: [...current.ticket.timeline, { id: crypto.randomUUID(), actor: 'seller', message, createdAt: stamp }],
      };
      tickets.set(ticketId, { requesterUserId: current.requesterUserId, ticket: updated });
      retries.set(key, { payload: message, ticket: updated });
      return projectTicket(updated);
    },
  };
}
