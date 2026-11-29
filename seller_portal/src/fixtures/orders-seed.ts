/**
 * SYNTHETIC ORDER FIXTURES — development only.
 *
 * Every order here is invented. There are no customer names, phone numbers or
 * street addresses: an order carries only a delivery city and postal code,
 * which is all the seller views show (S1B-3 design summary A8). Riders are
 * "Fixture Rider" placeholders with no phone numbers.
 */
import type { CancellationRequestStatus, OrderStatus, PaymentMethod, PaymentStatus } from '@myoon/contracts';

export interface OrderLineSeed {
  /** Catalog slug without the `devfx-` prefix. */
  slug: string;
  /** Index into the product's sizes, or null for a one-option product. */
  variant: number | null;
  quantity: number;
}

export interface OrderSeed {
  seq: number;
  storeId: string;
  status: OrderStatus;
  minutesAgo: number;
  lines: readonly OrderLineSeed[];
  deliveryFeePaise: number;
  paymentMethod: PaymentMethod;
  /** Defaults follow the status: COD pending until delivered; online collected at checkout. */
  paymentStatus?: PaymentStatus;
  area: { city: string; postalCode: string; interstate?: boolean };
  request?: { status: CancellationRequestStatus; reason: string; minutesAgo: number };
  /** Delivery assignment for ready_for_delivery and later. */
  assignment?: { status: 'broadcast' | 'assigned'; rider: 'A' | 'B' | null };
  cancellation?: { actor: 'customer' | 'seller'; reason: string };
}

export const FIXTURE_RIDERS = {
  A: { userId: '00000000-0000-4000-8000-00000000f101', displayName: 'Fixture Rider A' },
  B: { userId: '00000000-0000-4000-8000-00000000f102', displayName: 'Fixture Rider B' },
} as const;

const I = 'devfx-indigo-loom';
const K = 'devfx-kora-threads';
const M = 'devfx-mira-handloom';
const CHENNAI = (postalCode: string) => ({ city: 'Chennai', postalCode });

export const ORDER_SEED: readonly OrderSeed[] = [
  { seq: 1, storeId: I, status: 'placed', minutesAgo: 6, lines: [{ slug: 'chanderi-dupatta', variant: null, quantity: 1 }], deliveryFeePaise: 0, paymentMethod: 'cash_on_delivery', area: CHENNAI('600017') },
  { seq: 2, storeId: I, status: 'placed', minutesAgo: 18, lines: [{ slug: 'block-print-shirt', variant: 1, quantity: 2 }, { slug: 'tie-dye-scarf', variant: null, quantity: 1 }], deliveryFeePaise: 4900, paymentMethod: 'online_upi', area: CHENNAI('600020') },
  { seq: 3, storeId: I, status: 'placed', minutesAgo: 41, lines: [{ slug: 'embroidered-potli', variant: null, quantity: 1 }, { slug: 'mul-cotton-palazzo', variant: 0, quantity: 1 }], deliveryFeePaise: 4900, paymentMethod: 'cash_on_delivery', area: CHENNAI('600028') },
  { seq: 4, storeId: I, status: 'confirmed', minutesAgo: 64, lines: [{ slug: 'kalamkari-printed-saree', variant: null, quantity: 1 }], deliveryFeePaise: 0, paymentMethod: 'cash_on_delivery', area: CHENNAI('600040') },
  { seq: 5, storeId: I, status: 'confirmed', minutesAgo: 95, lines: [{ slug: 'handloom-cotton-kurta', variant: 0, quantity: 1 }, { slug: 'linen-trousers', variant: 1, quantity: 1 }], deliveryFeePaise: 0, paymentMethod: 'cash_on_delivery', area: CHENNAI('600017') },
  { seq: 6, storeId: I, status: 'packing', minutesAgo: 130, lines: [{ slug: 'linen-coord-set', variant: 1, quantity: 1 }], deliveryFeePaise: 0, paymentMethod: 'cash_on_delivery', area: CHENNAI('600020'), request: { status: 'pending', reason: 'Ordered the wrong size by mistake.', minutesAgo: 20 } },
  { seq: 7, storeId: I, status: 'ready_for_delivery', minutesAgo: 175, lines: [{ slug: 'chanderi-dupatta', variant: null, quantity: 1 }], deliveryFeePaise: 4900, paymentMethod: 'cash_on_delivery', area: CHENNAI('600028'), assignment: { status: 'assigned', rider: 'A' } },
  { seq: 8, storeId: I, status: 'out_for_delivery', minutesAgo: 240, lines: [{ slug: 'jamdani-dupatta', variant: null, quantity: 2 }], deliveryFeePaise: 0, paymentMethod: 'cash_on_delivery', area: CHENNAI('600040'), assignment: { status: 'assigned', rider: 'B' } },
  { seq: 9, storeId: I, status: 'delivered', minutesAgo: 1_480, lines: [{ slug: 'organza-dupatta', variant: null, quantity: 1 }], deliveryFeePaise: 0, paymentMethod: 'cash_on_delivery', area: CHENNAI('600017'), assignment: { status: 'assigned', rider: 'A' } },
  { seq: 10, storeId: I, status: 'delivered', minutesAgo: 2_900, lines: [{ slug: 'tie-dye-scarf', variant: null, quantity: 2 }, { slug: 'embroidered-potli', variant: null, quantity: 1 }], deliveryFeePaise: 4900, paymentMethod: 'online_card', area: CHENNAI('600020'), assignment: { status: 'assigned', rider: 'B' } },
  { seq: 11, storeId: I, status: 'delivered', minutesAgo: 4_310, lines: [{ slug: 'kantha-jacket', variant: null, quantity: 1 }], deliveryFeePaise: 0, paymentMethod: 'cash_on_delivery', area: CHENNAI('600028'), assignment: { status: 'assigned', rider: 'A' } },
  { seq: 12, storeId: I, status: 'delivered', minutesAgo: 5_760, lines: [{ slug: 'block-print-shirt', variant: 0, quantity: 2 }, { slug: 'mul-cotton-palazzo', variant: 1, quantity: 2 }], deliveryFeePaise: 0, paymentMethod: 'cash_on_delivery', area: CHENNAI('600040'), assignment: { status: 'assigned', rider: 'B' } },
  { seq: 13, storeId: I, status: 'cancelled', minutesAgo: 3_100, lines: [{ slug: 'tie-dye-scarf', variant: null, quantity: 1 }], deliveryFeePaise: 4900, paymentMethod: 'cash_on_delivery', area: CHENNAI('600017'), cancellation: { actor: 'customer', reason: 'Changed my mind before confirmation.' } },
  { seq: 14, storeId: K, status: 'placed', minutesAgo: 22, lines: [{ slug: 'silk-blend-stole', variant: null, quantity: 1 }], deliveryFeePaise: 4900, paymentMethod: 'cash_on_delivery', area: CHENNAI('600020') },
  { seq: 15, storeId: K, status: 'delivered', minutesAgo: 2_000, lines: [{ slug: 'khadi-nehru-jacket', variant: 0, quantity: 1 }], deliveryFeePaise: 0, paymentMethod: 'cash_on_delivery', area: CHENNAI('600028'), assignment: { status: 'assigned', rider: 'A' } },
  { seq: 16, storeId: I, status: 'packing', minutesAgo: 150, lines: [{ slug: 'quilted-cotton-jacket', variant: null, quantity: 1 }], deliveryFeePaise: 0, paymentMethod: 'cash_on_delivery', area: CHENNAI('600040'), request: { status: 'escalated', reason: 'The delivery date no longer works for me.', minutesAgo: 60 } },
  { seq: 17, storeId: I, status: 'ready_for_delivery', minutesAgo: 200, lines: [{ slug: 'handloom-cotton-kurta', variant: 1, quantity: 1 }], deliveryFeePaise: 0, paymentMethod: 'cash_on_delivery', area: CHENNAI('600017'), assignment: { status: 'broadcast', rider: null } },
  { seq: 18, storeId: I, status: 'confirmed', minutesAgo: 300, lines: [{ slug: 'silk-blend-saree', variant: null, quantity: 1 }], deliveryFeePaise: 0, paymentMethod: 'online_upi', area: CHENNAI('600020') },
  { seq: 19, storeId: I, status: 'placed', minutesAgo: 360, lines: [{ slug: 'myoon-basics-cotton-tee', variant: null, quantity: 3 }], deliveryFeePaise: 9900, paymentMethod: 'cash_on_delivery', area: { city: 'Bengaluru', postalCode: '560001', interstate: true } },
  { seq: 20, storeId: I, status: 'cancelled', minutesAgo: 4_000, lines: [{ slug: 'linen-coord-set', variant: 0, quantity: 1 }], deliveryFeePaise: 0, paymentMethod: 'online_upi', paymentStatus: 'refund_pending', area: CHENNAI('600028'), cancellation: { actor: 'seller', reason: 'Item failed our quality check before packing.' } },
  { seq: 21, storeId: I, status: 'delivered', minutesAgo: 6_100, lines: [{ slug: 'jamdani-dupatta', variant: null, quantity: 1 }], deliveryFeePaise: 0, paymentMethod: 'online_netbanking', area: CHENNAI('600040'), assignment: { status: 'assigned', rider: 'A' } },
  { seq: 22, storeId: I, status: 'packing', minutesAgo: 420, lines: [{ slug: 'kantha-jacket', variant: null, quantity: 1 }], deliveryFeePaise: 0, paymentMethod: 'cash_on_delivery', area: CHENNAI('600017'), request: { status: 'rejected', reason: 'Found a cheaper option elsewhere.', minutesAgo: 120 } },
  { seq: 23, storeId: I, status: 'placed', minutesAgo: 500, lines: [{ slug: 'organza-dupatta', variant: null, quantity: 1 }], deliveryFeePaise: 4900, paymentMethod: 'cash_on_delivery', area: CHENNAI('600020') },
  { seq: 24, storeId: I, status: 'ready_for_delivery', minutesAgo: 220, lines: [{ slug: 'embroidered-yoke-kurta', variant: 2, quantity: 1 }], deliveryFeePaise: 0, paymentMethod: 'cash_on_delivery', area: CHENNAI('600028'), assignment: { status: 'assigned', rider: 'B' } },
  { seq: 25, storeId: M, status: 'packing', minutesAgo: 600, lines: [{ slug: 'mira-handloom-saree', variant: null, quantity: 1 }], deliveryFeePaise: 0, paymentMethod: 'cash_on_delivery', area: CHENNAI('600040') },
  { seq: 26, storeId: M, status: 'ready_for_delivery', minutesAgo: 700, lines: [{ slug: 'mira-handloom-saree', variant: null, quantity: 1 }], deliveryFeePaise: 4900, paymentMethod: 'cash_on_delivery', area: CHENNAI('600017'), assignment: { status: 'assigned', rider: 'A' } },
];
