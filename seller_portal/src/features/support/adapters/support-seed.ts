import type { StoreId } from '@myoon/contracts';
import type { SupportTicket, SupportTimelineEntry } from '../domain/support-types';
import type { FixtureSupportTicket } from './fixture-support-repository';

interface SeedOptions {
  readonly now: Date;
  readonly requesterUserId: string;
  readonly orderReference: (storeId: StoreId, sequence: number) => string | undefined;
}

type SeedCase = Pick<SupportTicket, 'category' | 'subject' | 'status' | 'description' | 'relatedReference' | 'accountReason' | 'complaint'> & {
  readonly sequence: number;
  readonly storeId: StoreId;
  readonly createdHoursAgo: number;
  readonly updates?: readonly Omit<SupportTimelineEntry, 'id' | 'createdAt'>[];
  readonly outcomeMessage?: string;
};

const indigo = 'devfx-indigo-loom' as StoreId;
const kora = 'devfx-kora-threads' as StoreId;
const sutra = 'devfx-sutra-lane' as StoreId;
const mira = 'devfx-mira-handloom' as StoreId;

/** Seller-visible synthetic support history for the fixture workspace. */
export function seedFixtureSupportTickets({ now, requesterUserId, orderReference }: SeedOptions): readonly FixtureSupportTicket[] {
  const packingOrder = orderReference(indigo, 6);
  const complaintOrder = orderReference(indigo, 10);
  const resolvedComplaintOrder = orderReference(indigo, 11);
  const dispatchOrder = orderReference(kora, 14);
  const cases: SeedCase[] = [
    {
      sequence: 1, storeId: indigo, category: 'orders', status: 'open', createdHoursAgo: 1,
      subject: 'Packing status question',
      description: 'A sample order is in Packing. Where can I find the current progress and the available next step?',
      ...(packingOrder ? { relatedReference: { type: 'order', value: packingOrder } } : {}),
    },
    {
      sequence: 2, storeId: indigo, category: 'products', status: 'under_review', createdHoursAgo: 38,
      subject: 'Inventory adjustment history',
      description: 'I recorded a sample stock adjustment and would like help finding its history.',
      updates: [
        { actor: 'system', message: 'Status updated to Under review.' },
        { actor: 'support', message: 'We are reviewing where the adjustment appears in the preview.' },
      ],
    },
    {
      sequence: 4, storeId: indigo, category: 'payments', status: 'resolved', createdHoursAgo: 22,
      subject: 'Settlement reference question',
      description: 'Where does the statement reference appear for this sample settlement?',
      relatedReference: { type: 'settlement', value: 'STL-FX-INDIGO-OPEN' },
      updates: [
        { actor: 'support', message: 'The statement reference is visible in the settlement detail for this preview store.' },
        { actor: 'system', message: 'Status updated to Resolved.' },
      ],
      outcomeMessage: 'MYOON support recorded where to find the fixture statement reference. Fee and settlement policy decisions remain pending.',
    },
    {
      sequence: 5, storeId: indigo, category: 'technical', status: 'closed', createdHoursAgo: 66,
      subject: 'Catalog page display issue',
      description: 'The sample product list looked compressed after changing the browser zoom.',
      updates: [
        { actor: 'seller', message: 'The list displays as expected at my usual browser zoom.' },
        { actor: 'system', message: 'Status updated to Closed.' },
      ],
      outcomeMessage: 'The fixture seller confirmed the catalog display issue was resolved.',
    },
    {
      sequence: 6, storeId: indigo, category: 'account', accountReason: 'lifecycle', status: 'under_review', createdHoursAgo: 55,
      subject: 'Store approval guidance',
      description: 'I would like help finding the approval details for this preview store.',
      updates: [{ actor: 'system', message: 'Status updated to Under review.' }],
    },
    {
      sequence: 7, storeId: indigo, category: 'account', accountReason: 'ownership', status: 'open', createdHoursAgo: 48,
      subject: 'Ownership question',
      description: 'I would like help understanding the ownership information displayed for this sample store.',
    },
    {
      sequence: 8, storeId: indigo, category: 'team', status: 'resolved', createdHoursAgo: 62,
      subject: 'Team role clarification',
      description: 'What can the Manager and Staff roles access in this store’s portal?',
      updates: [
        { actor: 'support', message: 'Store owners can review the store’s current roles in Team and permissions.' },
        { actor: 'system', message: 'Status updated to Resolved.' },
      ],
      outcomeMessage: 'MYOON support shared where authorized owners can review store roles.',
    },
    {
      sequence: 9, storeId: kora, category: 'orders', status: 'open', createdHoursAgo: 0.25,
      subject: 'Dispatch screen question',
      description: 'Where do I check the status of a sample order before it is ready for delivery?',
      ...(dispatchOrder ? { relatedReference: { type: 'order', value: dispatchOrder } } : {}),
    },
    {
      sequence: 10, storeId: sutra, category: 'account', accountReason: 'lifecycle', status: 'awaiting_seller', createdHoursAgo: 50,
      subject: 'Store approval follow-up',
      description: 'My preview store is pending approval. Where can I review its current state?',
      updates: [
        { actor: 'support', message: 'Please describe which approval section you are viewing using synthetic details.' },
        { actor: 'system', message: 'Status updated to Awaiting seller response.' },
      ],
    },
    {
      sequence: 11, storeId: mira, category: 'account', accountReason: 'lifecycle', status: 'under_review', createdHoursAgo: 40,
      subject: 'Store suspension guidance',
      description: 'Which portal sections can I use while this preview store is suspended?',
      updates: [{ actor: 'system', message: 'Status updated to Under review.' }],
    },
  ];

  if (complaintOrder) {
    cases.push({
      sequence: 3, storeId: indigo, category: 'exceptional', status: 'awaiting_seller', createdHoursAgo: 34,
      subject: 'Damaged item in a delivered order',
      description: 'The synthetic consumer report describes a torn edge on one tie-dye scarf in a delivered sample order.',
      relatedReference: { type: 'order', value: complaintOrder },
      complaint: { origin: 'consumer', reason: 'damaged', itemDescription: 'Tie-dye scarf', quantity: 1 },
      updates: [
        { actor: 'system', message: 'Status updated to Under review.' },
        { actor: 'seller', message: 'The preview packing check did not record any damage.' },
        { actor: 'support', message: 'Please add any further details about the item’s condition at packing.' },
        { actor: 'system', message: 'Status updated to Awaiting seller response.' },
      ],
    });
  }
  if (resolvedComplaintOrder) {
    cases.push({
      sequence: 12, storeId: indigo, category: 'exceptional', status: 'resolved', createdHoursAgo: 70,
      subject: 'Item identification follow-up',
      description: 'The seller’s synthetic case describes a sample jacket with a different design from the delivered order line.',
      relatedReference: { type: 'order', value: resolvedComplaintOrder },
      complaint: { origin: 'seller', reason: 'incorrect', itemDescription: 'Kantha jacket', quantity: 1 },
      updates: [
        { actor: 'system', message: 'Status updated to Under review.' },
        { actor: 'seller', message: 'The affected jacket is the single item in the sample order.' },
        { actor: 'support', message: 'We recorded the item identification and packing notes in the fixture review.' },
        { actor: 'system', message: 'Status updated to Resolved.' },
      ],
      outcomeMessage: 'MYOON support recorded the order-line description and the seller’s packing notes as review context.',
    });
  }

  return cases.map(({ sequence, createdHoursAgo, updates = [], outcomeMessage, ...fields }) => {
    const id = `d2b71e0a-2a5c-4fe8-a6f5-${String(sequence).padStart(12, '0')}`;
    const stamp = (offset: number) => new Date(now.getTime() - (createdHoursAgo - offset) * 3_600_000).toISOString();
    const createdAt = stamp(0);
    const timeline: readonly SupportTimelineEntry[] = [
      { id: `${id}-open`, actor: 'system', message: 'Preview ticket opened.', createdAt },
      ...updates.map(({ actor, message }, index) => ({
        id: `${id}-${index + 1}`, actor, message, createdAt: stamp(index + 1),
      })),
    ];
    const updatedAt = stamp(updates.length);
    return {
      requesterUserId,
      ticket: {
        ...fields,
        id, reference: `SUP-FX-${String(sequence).padStart(5, '0')}`,
        timeline, createdAt, updatedAt,
        ...(outcomeMessage ? { outcome: { message: outcomeMessage, createdAt: updatedAt } } : {}),
      },
    };
  });
}
