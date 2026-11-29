import type { StoreId } from '@myoon/contracts';
import { describe, expect, it } from 'vitest';
import { allowedSupportCategories, canReadHelp, canUseSupportCategory, type SupportMembership } from '../domain/support-access';
import type { SupportCreateRequest, SupportReference, SupportStatus, SupportTicket } from '../domain/support-types';
import { createFixtureSupportRepository, type FixtureSupportTicket } from './fixture-support-repository';
import { seedFixtureSupportTickets } from './support-seed';

const store = 'devfx-indigo-loom' as StoreId;
const foreign = 'devfx-kora-threads' as StoreId;
const approvedOwner: SupportMembership = { isActive: true, role: 'owner', storeStatus: 'approved' };
const timestamp = '2026-11-25T12:00:00.000Z';
const anyString: unknown = expect.any(String);
const request: SupportCreateRequest = {
  requestId: 'create-intent', category: 'technical', subject: ' Synthetic sign-in question ', description: ' Two lines\nfor the preview ',
};

function seededTicket(parts: Partial<SupportTicket> = {}, requesterUserId = 'owner'): FixtureSupportTicket {
  return {
    requesterUserId,
    ticket: {
      id: 'seed-case', reference: 'SUP-FX-00001', storeId: store, category: 'technical', subject: 'Sample',
      status: 'open', createdAt: timestamp, updatedAt: timestamp, description: 'Synthetic details', timeline: [],
      ...parts,
    },
  };
}

function setup(seedTickets: readonly FixtureSupportTicket[] = []) {
  let session: { userId: string; generation: number } | null = { userId: 'owner', generation: 1 };
  let membership: SupportMembership | null = approvedOwner;
  let scenario: Awaited<ReturnType<Parameters<typeof createFixtureSupportRepository>[0]['waitForData']>> = 'ready';
  let delay = Promise.resolve();
  const lookups: SupportReference[] = [];
  const repository = createFixtureSupportRepository({
    session: () => session,
    membership: (_, storeId) => storeId === store ? membership : null,
    waitForData: async () => { await delay; return scenario; },
    readReference(storeId, reference) {
      lookups.push(reference);
      if (storeId !== store) return null;
      if (reference.type === 'order' && reference.value === 'MULTI') return { itemLabels: ['Sample shirt', 'Sample scarf'] };
      return reference.type === 'order' && reference.value === 'SINGLE'
        ? { itemLabels: ['Sample kurta · Blue'] }
        : null;
    },
    now: () => new Date(timestamp),
    seedTickets,
  });
  return {
    repository, lookups,
    setMembership: (next: SupportMembership | null) => { membership = next; },
    setSession: (next: typeof session) => { session = next; },
    setScenario: (next: typeof scenario) => { scenario = next; },
    pause: () => {
      let resume = () => {};
      delay = new Promise<void>((resolve) => { resume = resolve; });
      return resume;
    },
  };
}

describe('support access', () => {
  it('gives staff general help, managers operational cases, and restricted owners lifecycle assistance', () => {
    const staff = { ...approvedOwner, role: 'staff' } as const;
    const manager = { ...approvedOwner, role: 'manager' } as const;
    expect(canReadHelp(staff)).toBe(true);
    expect(allowedSupportCategories(staff)).toEqual([]);
    expect(allowedSupportCategories(manager)).toEqual(['orders', 'products', 'exceptional', 'technical']);
    expect(canUseSupportCategory(manager, 'payments')).toBe(false);
    for (const storeStatus of ['draft', 'pending', 'suspended'] as const) {
      expect(allowedSupportCategories({ ...manager, storeStatus })).toEqual([]);
      expect(allowedSupportCategories({ ...approvedOwner, storeStatus })).toEqual(['account']);
      expect(canUseSupportCategory({ ...approvedOwner, storeStatus }, 'account', 'lifecycle')).toBe(true);
      expect(canUseSupportCategory({ ...approvedOwner, storeStatus }, 'account', 'ownership')).toBe(false);
    }
    expect(canReadHelp({ ...approvedOwner, role: 'other' } as unknown as SupportMembership)).toBe(false);
    expect(canReadHelp({ ...approvedOwner, storeStatus: 'other' } as unknown as SupportMembership)).toBe(false);
    expect(canReadHelp({ ...approvedOwner, isActive: false })).toBe(false);
  });
});

describe('fixture support repository', () => {
  it('filters, orders and paginates only the caller’s authorized rows', async () => {
    const { repository } = setup([
      seededTicket({ id: 'older', category: 'orders', subject: 'Packing example', relatedReference: { type: 'order', value: 'SINGLE' } }),
      seededTicket({ id: 'newer', category: 'orders', subject: 'Another packing example', updatedAt: '2026-11-26T13:00:00.000Z' }),
      seededTicket({ id: 'wrong-status', category: 'orders', status: 'closed', subject: 'Packing example' }),
      seededTicket({ id: 'private', category: 'account', accountReason: 'lifecycle', subject: 'Packing example' }, 'another-owner'),
      seededTicket({ id: 'local-private', category: 'account', accountReason: 'lifecycle', subject: 'Own private case' }),
      seededTicket({ id: 'foreign', storeId: foreign, category: 'orders', subject: 'Packing example' }),
    ]);
    const first = await repository.list(store, { search: '  PACKING ', category: 'orders', status: 'open', page: 1, pageSize: 1 });
    expect(first).toMatchObject({ items: [{ id: 'newer' }], total: 2, page: 1, pageSize: 1 });
    expect(await repository.list(store, { search: 'single' })).toMatchObject({ items: [{ id: 'older' }], total: 1 });
    await expect(repository.get(store, 'foreign')).rejects.toMatchObject({ kind: 'not_found' });
    await expect(repository.get(store, 'private')).rejects.toMatchObject({ kind: 'not_found' });
    await expect(repository.reply(store, 'private', { requestId: 'scoped', message: 'Reply' })).rejects.toMatchObject({ kind: 'not_found' });
    expect(await repository.get(store, 'local-private')).not.toHaveProperty('requesterUserId');
    expect(first.items[0]).not.toHaveProperty('description');
  });

  it('removes financial and team cases from a manager’s results even for known ticket IDs', async () => {
    const { repository, setMembership } = setup([
      seededTicket({ id: 'payments', category: 'payments' }),
      seededTicket({ id: 'team', category: 'team' }),
      seededTicket({ id: 'operational', category: 'orders' }),
    ]);
    setMembership({ ...approvedOwner, role: 'manager' });
    expect(await repository.list(store, {})).toMatchObject({ items: [{ id: 'operational' }], total: 1 });
    await expect(repository.get(store, 'payments')).rejects.toMatchObject({ kind: 'not_found' });
    await expect(repository.get(store, 'team')).rejects.toMatchObject({ kind: 'not_found' });
  });

  it('keeps an owner’s lifecycle case available after suspension and denies other types', async () => {
    const { repository, setMembership } = setup([
      seededTicket({ id: 'lifecycle', category: 'account', accountReason: 'lifecycle' }),
      seededTicket({ id: 'ownership', category: 'account', accountReason: 'ownership' }),
      seededTicket({ id: 'finance', category: 'payments' }),
      seededTicket({ id: 'orders', category: 'orders' }),
    ]);
    setMembership({ ...approvedOwner, storeStatus: 'suspended' });
    expect(await repository.list(store, {})).toMatchObject({ items: [{ id: 'lifecycle' }], total: 1 });
    await expect(repository.create(store, { ...request, category: 'account', accountReason: 'ownership' })).rejects.toMatchObject({ kind: 'unauthorised' });
    await expect(repository.reply(store, 'lifecycle', { requestId: 'lifecycle-reply', message: 'Synthetic follow-up' }))
      .resolves.toMatchObject({ id: 'lifecycle', timeline: [{ actor: 'seller' }] });
  });

  it('rejects malformed intake before a reference lookup', async () => {
    const { repository, lookups } = setup();
    await expect(repository.create(store, { ...request, category: 'orders', subject: ' ', description: 'x'.repeat(2001), relatedReference: { type: 'order', value: 'SINGLE' } }))
      .rejects.toMatchObject({ kind: 'invalid', fieldErrors: { subject: anyString, description: anyString } });
    await expect(repository.create(store, { ...request, category: 'account' }))
      .rejects.toMatchObject({ kind: 'invalid', fieldErrors: { accountReason: anyString } });
    await expect(repository.create(store, { ...request, category: 'products', relatedReference: { type: 'order', value: 'SINGLE' } }))
      .rejects.toMatchObject({ kind: 'invalid', fieldErrors: { relatedReference: anyString } });
    expect(lookups).toEqual([]);
  });

  it('denies restricted categories before any reference lookup', async () => {
    const { repository, setMembership, lookups } = setup();
    setMembership({ ...approvedOwner, role: 'manager' });
    await expect(repository.create(store, { ...request, category: 'payments', relatedReference: { type: 'transaction', value: 'TXN-EXAMPLE' } }))
      .rejects.toMatchObject({ kind: 'unauthorised' });
    expect(lookups).toEqual([]);
  });

  it('makes a foreign reference indistinguishable from a missing reference', async () => {
    const { repository } = setup();
    const submit = (value: string) => repository.create(store, { ...request, category: 'orders', relatedReference: { type: 'order', value } });
    const first = await submit('FOREIGN').catch((error: unknown) => error);
    const second = await submit('MISSING').catch((error: unknown) => error);
    expect(first).toMatchObject({ kind: 'invalid', fieldErrors: { relatedReference: anyString } });
    expect(second).toMatchObject(first as object);
  });

  it('requires sufficient item identification for multi-item exceptional complaints', async () => {
    const { repository } = setup();
    const exceptional = { ...request, category: 'exceptional', complaint: { reason: 'damaged' } } as const;
    await expect(repository.create(store, exceptional))
      .rejects.toMatchObject({ kind: 'invalid', fieldErrors: { relatedReference: anyString } });
    const withReference = { ...exceptional, relatedReference: { type: 'order', value: 'MULTI' } } as const;
    await expect(repository.create(store, withReference))
      .rejects.toMatchObject({ kind: 'invalid', fieldErrors: { itemDescription: anyString } });
    for (const itemDescription of ['item', 'Different product', 'Line 3']) {
      await expect(repository.create(store, { ...withReference, complaint: { reason: 'damaged', itemDescription } }))
        .rejects.toMatchObject({ kind: 'invalid', fieldErrors: { itemDescription: anyString } });
    }
    const validComplaint = { reason: 'damaged', itemDescription: ' Sample shirt ', quantity: 2 } as const;
    await expect(repository.create(store, { ...withReference, complaint: validComplaint }))
      .resolves.toMatchObject({ status: 'open', complaint: { origin: 'seller', reason: 'damaged', itemDescription: 'Sample shirt', quantity: 2 } });
  });

  it('refuses stale permission snapshots before a read and when permissions change during a read', async () => {
    const { repository, pause, setMembership } = setup([seededTicket({ category: 'payments' })]);
    const manager = { ...approvedOwner, role: 'manager' } as const;
    await expect(repository.list(store, {}, undefined, { ...manager, userId: 'owner' }))
      .rejects.toMatchObject({ kind: 'unauthorised', code: 'SUPPORT_SCOPE_CHANGED' });
    setMembership(manager);
    const resume = pause();
    const result = repository.list(store, {});
    setMembership(approvedOwner);
    resume();
    await expect(result).rejects.toMatchObject({ kind: 'unauthorised', code: 'SUPPORT_SCOPE_CHANGED' });
  });

  it('identifies a single affected item from its authorized order line and leaves quantity optional', async () => {
    const { repository } = setup();
    const created = await repository.create(store, {
      ...request, category: 'exceptional', complaint: { reason: 'defective' },
      relatedReference: { type: 'order', value: 'SINGLE' },
    });
    expect(created.complaint).toEqual({ origin: 'seller', reason: 'defective', itemDescription: 'Sample kurta · Blue' });
  });

  it('coalesces concurrent identical creates and rejects an altered retry', async () => {
    const { repository } = setup();
    const [first, second] = await Promise.all([repository.create(store, request), repository.create(store, request)]);
    expect(second).toEqual(first);
    expect(first).toMatchObject({ status: 'open', subject: 'Synthetic sign-in question', description: 'Two lines\nfor the preview' });
    await expect(repository.create(store, { ...request, subject: 'Different intent' })).rejects.toMatchObject({ kind: 'conflict', retryable: false });
    expect(await repository.list(store, {})).toMatchObject({ total: 1 });
  });

  it('scopes create intent IDs to the session account and reply IDs to the ticket and operation', async () => {
    const { repository, setSession } = setup();
    const first = await repository.create(store, request);
    setSession({ userId: 'second-owner', generation: 2 });
    const second = await repository.create(store, request);
    expect(first.id).not.toBe(second.id);
    expect(first.reference).toMatch(/^SUP-FX-[0-9A-F]{12}$/);
    expect(first.reference).not.toBe(second.reference);
    for (const id of [first.id, second.id]) {
      await expect(repository.reply(store, id, { requestId: request.requestId, message: 'A reply' }))
        .resolves.toMatchObject({ id, timeline: [{ actor: 'seller', message: 'A reply' }] });
    }
  });

  it.each<SupportStatus>(['open', 'under_review', 'awaiting_seller'])('appends a single seller entry while preserving %s', async (status) => {
    const { repository } = setup([seededTicket({ status })]);
    const reply = { requestId: 'reply-intent', message: '  Fixture clarification  ' };
    const [first, second] = await Promise.all([repository.reply(store, 'seed-case', reply), repository.reply(store, 'seed-case', reply)]);
    expect(first).toEqual(second);
    expect(await repository.get(store, 'seed-case')).toMatchObject({
      status, timeline: [{ actor: 'seller', message: 'Fixture clarification', createdAt: timestamp }],
    });
    await expect(repository.reply(store, 'seed-case', { ...reply, message: 'Changed reply' })).rejects.toMatchObject({ kind: 'conflict' });
  });

  it.each<SupportStatus>(['resolved', 'closed'])('keeps %s cases read-only', async (status) => {
    const { repository } = setup([seededTicket({ status })]);
    await expect(repository.reply(store, 'seed-case', { requestId: 'reply-intent', message: 'Late reply' }))
      .rejects.toMatchObject({ kind: 'business_rule' });
    expect(await repository.get(store, 'seed-case')).toMatchObject({ status, timeline: [] });
  });

  it('rechecks the session generation and abort signal before committing delayed changes', async () => {
    const { repository, pause, setSession } = setup([seededTicket()]);
    const resume = pause();
    const create = repository.create(store, request);
    setSession({ userId: 'owner', generation: 2 });
    resume();
    await expect(create).rejects.toMatchObject({ kind: 'unauthenticated' });
    const resumeReply = pause();
    const controller = new AbortController();
    const reply = repository.reply(store, 'seed-case', { requestId: 'reply-intent', message: 'Stale reply' }, controller.signal);
    controller.abort();
    resumeReply();
    await expect(reply).rejects.toMatchObject({ name: 'AbortError' });
    expect(await repository.list(store, {})).toMatchObject({ total: 1 });
    expect(await repository.get(store, 'seed-case')).toMatchObject({ timeline: [] });
  });

  it('rechecks category and audience after role changes in flight', async () => {
    const { repository, pause, setMembership, lookups } = setup([seededTicket({ category: 'payments' })]);
    const resume = pause();
    const read = repository.get(store, 'seed-case');
    const create = repository.create(store, { ...request, category: 'payments', relatedReference: { type: 'transaction', value: 'TXN-EXAMPLE' } });
    const reply = repository.reply(store, 'seed-case', { requestId: 'reply-intent', message: 'Financial question' });
    setMembership({ ...approvedOwner, role: 'manager' });
    resume();
    await expect(read).rejects.toMatchObject({ kind: 'unauthorised', code: 'SUPPORT_SCOPE_CHANGED' });
    await expect(create).rejects.toMatchObject({ kind: 'unauthorised', code: 'SUPPORT_SCOPE_CHANGED' });
    await expect(reply).rejects.toMatchObject({ kind: 'unauthorised', code: 'SUPPORT_SCOPE_CHANGED' });
    expect(lookups).toEqual([]);
  });

  it('distinguishes a revoked store membership from a missing ticket during a pending read', async () => {
    const { repository, pause, setMembership } = setup([seededTicket()]);
    await expect(repository.get(store, 'missing-case')).rejects.toMatchObject({ kind: 'not_found', code: undefined });
    const resume = pause();
    const read = repository.get(store, 'seed-case');
    setMembership({ ...approvedOwner, isActive: false });
    resume();
    await expect(read).rejects.toMatchObject({ kind: 'not_found', code: 'STORE_NOT_FOUND' });
  });

  it('returns only preview-created cases in the empty scenario', async () => {
    const { repository, setScenario } = setup([seededTicket()]);
    setScenario('empty');
    expect(await repository.list(store, {})).toMatchObject({ items: [], total: 0 });
    await expect(repository.get(store, 'seed-case')).rejects.toMatchObject({ kind: 'not_found' });
    const created = await repository.create(store, request);
    expect(await repository.list(store, {})).toMatchObject({ items: [{ id: created.id }], total: 1 });
  });

  it('retains only the seller-facing complaint fields of the synthetic consumer seed', async () => {
    const seedTickets = seedFixtureSupportTickets({
      now: new Date(timestamp), requesterUserId: 'owner', orderReference: (_, seq) => `ORDER-${seq}`,
    });
    const { repository, setSession, setMembership } = setup(seedTickets);
    setSession({ userId: 'manager', generation: 2 });
    setMembership({ ...approvedOwner, role: 'manager' });
    const list = await repository.list(store, { category: 'exceptional', status: 'awaiting_seller' });
    expect(list).toMatchObject({ items: [{ reference: 'SUP-FX-00003', relatedReference: { value: 'ORDER-10' } }], total: 1 });
    const complaint = await repository.get(store, list.items[0]?.id ?? 'missing');
    expect(complaint.complaint).toEqual({ origin: 'consumer', reason: 'damaged', itemDescription: 'Tie-dye scarf', quantity: 1 });
    expect(complaint).not.toHaveProperty('requesterUserId');
    expect(complaint).not.toHaveProperty('consumerId');
  });

  it('shows a resolved exceptional complaint and records the synthetic support outcome', async () => {
    const seedTickets = seedFixtureSupportTickets({
      now: new Date(timestamp), requesterUserId: 'owner', orderReference: (_, seq) => `ORDER-${seq}`,
    });
    const { repository } = setup(seedTickets);
    const list = await repository.list(store, { category: 'exceptional', status: 'resolved' });
    expect(list).toMatchObject({ items: [{ reference: 'SUP-FX-00012', relatedReference: { value: 'ORDER-11' } }], total: 1 });
    const complaint = await repository.get(store, list.items[0]?.id ?? 'missing');
    expect(complaint.outcome).toEqual({ message: anyString, createdAt: complaint.updatedAt });
  });
});
