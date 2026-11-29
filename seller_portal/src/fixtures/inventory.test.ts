import { beforeEach, describe, expect, it } from 'vitest';
import {
  InventoryAdjustmentHistoryEntrySchema,
  RepositoryError,
  SellerInventoryItemSchema,
  StoreIdSchema,
  isRepositoryError,
  variantlessVariantId,
  type InventoryListQuery,
  type ModerationStatus,
  type SellerInventoryItem,
} from '@myoon/contracts';
import { createFixtureBackend, createFixtureRepositories } from './index';
import { simulatedPriceReview } from './price-review';

const INDIGO = 'devfx-indigo-loom';
const KORA = 'devfx-kora-threads';
const SUTRA = 'devfx-sutra-lane';
const MIRA = 'devfx-mira-handloom';
const ALL: InventoryListQuery = { search: '', status: 'all', sort: 'product_asc', page: 1, pageSize: 100 };

let backend: ReturnType<typeof createFixtureBackend>;
let repos: ReturnType<typeof createFixtureRepositories>;
let sequence = 0;
const rid = () => `00000000-0000-4000-8000-${String(++sequence).padStart(12, '0')}`;

async function as(persona: string) {
  await repos.fixtureControls?.startSession(persona);
}
async function rows(storeId = INDIGO): Promise<SellerInventoryItem[]> {
  return (await repos.inventory.list(storeId, ALL)).items;
}
async function row(variantId: string, storeId = INDIGO): Promise<SellerInventoryItem> {
  const found = (await rows(storeId)).find((r) => r.variantId === variantId);
  if (found === undefined) throw new Error(`no row ${variantId}`);
  return found;
}
async function firstRow(predicate: (r: SellerInventoryItem) => boolean, storeId = INDIGO): Promise<SellerInventoryItem> {
  const found = (await rows(storeId)).find(predicate);
  if (found === undefined) throw new Error('no matching row');
  return found;
}
async function failure(promise: Promise<unknown>): Promise<RepositoryError> {
  try {
    await promise;
  } catch (error) {
    if (isRepositoryError(error)) return error;
    throw error;
  }
  throw new Error('expected the call to fail');
}
const withStock = (r: SellerInventoryItem) => r.stockQuantity !== null && r.stockQuantity < 9000;
const approvedListed = (r: SellerInventoryItem) => r.moderationStatus === 'approved' && r.isListed && r.pricePaise !== null;

beforeEach(async () => {
  window.sessionStorage.clear();
  backend = createFixtureBackend({ latencyMs: 0 });
  repos = backend.repositories;
  await as('owner-multi');
});

describe('FixtureInventoryRepository: listing and filters', () => {
  it('lists inventory with search and status filters, keeping null stock apart from zero', async () => {
    const all = await rows();
    expect(all.length).toBeGreaterThan(0);
    for (const status of ['low_stock', 'sold_out', 'unentered', 'in_stock'] as const) {
      const page = await repos.inventory.list(INDIGO, { ...ALL, status });
      for (const item of page.items) expect(item.stockStatus).toBe(status);
    }
    const soldOut = await repos.inventory.list(INDIGO, { ...ALL, status: 'sold_out' });
    for (const item of soldOut.items) expect(item.stockQuantity).toBe(0);
    const unentered = await repos.inventory.list(INDIGO, { ...ALL, status: 'unentered' });
    expect(unentered.items.length).toBeGreaterThan(0);
    for (const item of unentered.items) expect(item.stockQuantity).toBeNull();
  });

  it('D8: every row matches the contract; a missing price is null, not 0', async () => {
    for (const storeId of [INDIGO, KORA, SUTRA, MIRA]) {
      for (const item of await rows(storeId)) {
        expect(SellerInventoryItemSchema.safeParse(item).success).toBe(true);
      }
    }
    const lounge = await row(variantlessVariantId('devfx-cotton-lounge-set'));
    expect(lounge.pricePaise).toBeNull();
  });

  it('D9: honours the empty-store fixture scenario', async () => {
    repos.fixtureControls?.setScenario('empty');
    const page = await repos.inventory.list(INDIGO, ALL);
    expect(page.totalCount).toBe(0);
    expect(page.items).toEqual([]);
  });

  it('D12: refuses out-of-range list requests', async () => {
    expect((await failure(repos.inventory.list(INDIGO, { ...ALL, pageSize: 500 }))).kind).toBe('invalid');
    expect((await failure(repos.inventory.list(INDIGO, { ...ALL, page: 0 }))).kind).toBe('invalid');
  });
});

describe('FixtureInventoryRepository: stock CAS, idempotency and ledger', () => {
  it('sets stock, increments the revision and refuses a stale revision without changing stock', async () => {
    const item = await firstRow(withStock);
    const updated = await repos.inventory.setStock({
      storeId: INDIGO,
      productId: item.productId,
      variantId: item.variantId,
      expectedRevision: item.revision,
      stockQuantity: 15,
      requestId: rid(),
    });
    expect(updated.stockQuantity).toBe(15);
    expect(updated.revision).toBe(item.revision + 1);

    const conflict = await failure(
      repos.inventory.setStock({
        storeId: INDIGO,
        productId: item.productId,
        variantId: item.variantId,
        expectedRevision: item.revision,
        stockQuantity: 20,
        requestId: rid(),
      }),
    );
    expect(conflict.code).toBe('REVISION_MISMATCH');
    expect((await row(item.variantId)).stockQuantity).toBe(15);
  });

  it('adjusts stock with a mandatory reason and refuses a negative result', async () => {
    const item = await firstRow(withStock);
    const before = item.stockQuantity ?? -1;
    const adjusted = await repos.inventory.adjustStock({
      storeId: INDIGO,
      productId: item.productId,
      variantId: item.variantId,
      expectedRevision: item.revision,
      adjustmentDelta: 5,
      reason: 'Fresh inventory arrived',
      requestId: rid(),
    });
    expect(adjusted.stockQuantity).toBe(before + 5);
    const negative = await failure(
      repos.inventory.adjustStock({
        storeId: INDIGO,
        productId: item.productId,
        variantId: item.variantId,
        expectedRevision: adjusted.revision,
        adjustmentDelta: -(before + 10),
        reason: 'Too many removed',
        requestId: rid(),
      }),
    );
    expect(negative.kind).toBe('invalid');
    const blank = await failure(
      repos.inventory.adjustStock({
        storeId: INDIGO,
        productId: item.productId,
        variantId: item.variantId,
        expectedRevision: adjusted.revision,
        adjustmentDelta: 1,
        reason: '   ',
        requestId: rid(),
      }),
    );
    expect(blank.kind).toBe('invalid');
  });

  it('replays an identical request and refuses a reused id with a different payload', async () => {
    const item = await firstRow(withStock);
    const params = {
      storeId: INDIGO,
      productId: item.productId,
      variantId: item.variantId,
      expectedRevision: item.revision,
      adjustmentDelta: 2,
      reason: 'Inventory audit',
      requestId: rid(),
    };
    const first = await repos.inventory.adjustStock(params);
    const second = await repos.inventory.adjustStock(params);
    expect(second).toEqual(first);
    const reused = await failure(repos.inventory.adjustStock({ ...params, adjustmentDelta: 10 }));
    expect(reused.code).toBe('IDEMPOTENCY_KEY_REUSED');
    expect((await row(item.variantId)).stockQuantity).toBe((item.stockQuantity ?? 0) + 2);
  });

  it('duplicate requests, sequential or concurrent, write exactly one ledger entry', async () => {
    const item = await firstRow(withStock);
    const adjust = {
      storeId: INDIGO,
      productId: item.productId,
      variantId: item.variantId,
      expectedRevision: item.revision,
      adjustmentDelta: 3,
      reason: 'Restock',
      requestId: rid(),
    };
    const results = await Promise.all([repos.inventory.adjustStock(adjust), repos.inventory.adjustStock(adjust), repos.inventory.adjustStock(adjust)]);
    await repos.inventory.adjustStock(adjust);
    expect(new Set(results.map((r) => r.stockQuantity))).toEqual(new Set([(item.stockQuantity ?? 0) + 3]));
    expect(await repos.inventory.getAdjustmentHistory(INDIGO, item.variantId)).toHaveLength(1);

    const current = await row(item.variantId);
    const set = {
      storeId: INDIGO,
      productId: item.productId,
      variantId: item.variantId,
      expectedRevision: current.revision,
      stockQuantity: 40,
      requestId: rid(),
    };
    await Promise.all([repos.inventory.setStock(set), repos.inventory.setStock(set)]);
    await repos.inventory.setStock(set);
    expect(await repos.inventory.getAdjustmentHistory(INDIGO, item.variantId)).toHaveLength(2);
  });

  it('replays price and listing requests without changing anything twice', async () => {
    const item = await firstRow(approvedListed);
    const price = {
      storeId: INDIGO,
      productId: item.productId,
      offerId: item.offerId,
      expectedRevision: item.revision,
      pricePaise: (item.pricePaise ?? 0) + 100,
      originalPricePaise: null,
      requestId: rid(),
    };
    const first = await repos.inventory.setPrice(price);
    const again = await repos.inventory.setPrice(price);
    expect(again).toEqual(first);
    expect((await row(item.variantId)).revision).toBe(item.revision + 1);

    const active = { storeId: INDIGO, productId: item.productId, offerId: item.offerId, isActive: false, requestId: rid() };
    await repos.inventory.setActive(active);
    await repos.inventory.setActive(active);
    expect((await row(item.variantId)).revision).toBe(item.revision + 2);
  });

  it('D11: request ids are scoped to the caller; another user cannot replay a result', async () => {
    const item = await firstRow(withStock);
    const requestId = rid();
    await repos.inventory.setStock({
      storeId: INDIGO,
      productId: item.productId,
      variantId: item.variantId,
      expectedRevision: item.revision,
      stockQuantity: 9,
      requestId,
    });
    await as('staff-single');
    const fresh = await row(item.variantId);
    const staffResult = await repos.inventory.setStock({
      storeId: INDIGO,
      productId: item.productId,
      variantId: item.variantId,
      expectedRevision: fresh.revision,
      stockQuantity: 9,
      requestId,
    });
    expect(staffResult.revision).toBe(fresh.revision + 1);
    const ledger = await repos.inventory.getAdjustmentHistory(INDIGO, item.variantId);
    expect(ledger.map((e) => e.actorName)).toEqual(['Fixture Staff', 'Fixture Owner']);
  });

  it('D12: refuses fractional, negative and oversized stock values', async () => {
    const item = await firstRow(withStock);
    const base = { storeId: INDIGO, productId: item.productId, variantId: item.variantId, expectedRevision: item.revision };
    for (const stockQuantity of [2.5, -1, 10_000]) {
      expect((await failure(repos.inventory.setStock({ ...base, stockQuantity, requestId: rid() }))).kind).toBe('invalid');
    }
    for (const adjustmentDelta of [1.5, 0, 10_000]) {
      const error = await failure(repos.inventory.adjustStock({ ...base, adjustmentDelta, reason: 'r', requestId: rid() }));
      expect(error.kind).toBe('invalid');
    }
    expect((await row(item.variantId)).stockQuantity).toBe(item.stockQuantity);
  });
});

describe('S1B-2 review fixes: data integrity', () => {
  it('D3: the ledger records the real session actor, store, action, counts, reason and request id', async () => {
    const item = await firstRow(withStock);
    await as('staff-single');
    const staffRequest = rid();
    const staffView = await row(item.variantId);
    await repos.inventory.adjustStock({
      storeId: INDIGO,
      productId: item.productId,
      variantId: item.variantId,
      expectedRevision: staffView.revision,
      adjustmentDelta: 1,
      reason: 'Found on shelf',
      requestId: staffRequest,
    });
    await as('owner-multi');
    const ownerRequest = rid();
    const ownerView = await row(item.variantId);
    await repos.inventory.setStock({
      storeId: INDIGO,
      productId: item.productId,
      variantId: item.variantId,
      expectedRevision: ownerView.revision,
      stockQuantity: 20,
      requestId: ownerRequest,
    });

    const [ownerEntry, staffEntry] = await repos.inventory.getAdjustmentHistory(INDIGO, item.variantId);
    expect(staffEntry).toMatchObject({
      storeId: INDIGO,
      variantId: item.variantId,
      operation: 'adjust',
      previousQuantity: item.stockQuantity,
      newQuantity: (item.stockQuantity ?? 0) + 1,
      adjustmentDelta: 1,
      reason: 'Found on shelf',
      requestId: staffRequest,
      userId: '00000000-0000-4000-8000-00000000f002',
      actorName: 'Fixture Staff',
    });
    expect(ownerEntry).toMatchObject({
      operation: 'set',
      previousQuantity: (item.stockQuantity ?? 0) + 1,
      newQuantity: 20,
      requestId: ownerRequest,
      userId: '00000000-0000-4000-8000-00000000f001',
      actorName: 'Fixture Owner',
    });
    for (const entry of [ownerEntry, staffEntry]) {
      expect(InventoryAdjustmentHistoryEntrySchema.safeParse(entry).success).toBe(true);
      expect(entry?.createdAt).toMatch(/^\d{4}-\d{2}-\d{2}T/);
    }
  });

  it('D4: refuses a signed adjustment while stock is unknown, then allows it after an exact count', async () => {
    const unknown = await firstRow((r) => r.stockQuantity === null);
    const refused = await failure(
      repos.inventory.adjustStock({
        storeId: INDIGO,
        productId: unknown.productId,
        variantId: unknown.variantId,
        expectedRevision: unknown.revision,
        adjustmentDelta: 2,
        reason: 'Restock',
        requestId: rid(),
      }),
    );
    expect(refused.code).toBe('STOCK_NOT_ENTERED');
    expect((await row(unknown.variantId)).stockQuantity).toBeNull();
    expect(await repos.inventory.getAdjustmentHistory(INDIGO, unknown.variantId)).toHaveLength(0);

    const counted = await repos.inventory.setStock({
      storeId: INDIGO,
      productId: unknown.productId,
      variantId: unknown.variantId,
      expectedRevision: unknown.revision,
      stockQuantity: 0,
      requestId: rid(),
    });
    expect(counted.stockStatus).toBe('sold_out');
    const [first] = await repos.inventory.getAdjustmentHistory(INDIGO, unknown.variantId);
    expect(first).toMatchObject({ previousQuantity: null, newQuantity: 0, adjustmentDelta: null });

    const adjusted = await repos.inventory.adjustStock({
      storeId: INDIGO,
      productId: unknown.productId,
      variantId: unknown.variantId,
      expectedRevision: counted.revision,
      adjustmentDelta: 2,
      reason: 'Restock',
      requestId: rid(),
    });
    expect(adjusted.stockQuantity).toBe(2);
  });

  it('D6: a variantless product accepts only its canonical id; foreign variants are refused', async () => {
    const single = await firstRow((r) => r.sizeLabel === null && r.colorName === null && withStock(r));
    expect(single.variantId).toBe(variantlessVariantId(single.productId));
    const multi = await firstRow((r) => r.sizeLabel !== null && r.productId !== single.productId);

    for (const variantId of ['devfx-not-a-real-variant', multi.variantId]) {
      const error = await failure(
        repos.inventory.setStock({
          storeId: INDIGO,
          productId: single.productId,
          variantId,
          expectedRevision: single.revision,
          stockQuantity: 3,
          requestId: rid(),
        }),
      );
      expect(error.code).toBe('VARIANT_NOT_FOUND');
    }
    const wrongProduct = await failure(
      repos.inventory.adjustStock({
        storeId: INDIGO,
        productId: multi.productId,
        variantId: single.variantId,
        expectedRevision: multi.revision,
        adjustmentDelta: 1,
        reason: 'r',
        requestId: rid(),
      }),
    );
    expect(wrongProduct.code).toBe('VARIANT_NOT_FOUND');
    expect((await row(single.variantId)).stockQuantity).toBe(single.stockQuantity);
    expect(await repos.inventory.getAdjustmentHistory(INDIGO, 'devfx-not-a-real-variant')).toHaveLength(0);

    const ok = await repos.inventory.setStock({
      storeId: INDIGO,
      productId: single.productId,
      variantId: variantlessVariantId(single.productId),
      expectedRevision: single.revision,
      stockQuantity: 3,
      requestId: rid(),
    });
    expect(ok.stockQuantity).toBe(3);
  });

  it('keeps Inventory and Products in step', async () => {
    const item = await firstRow(withStock);
    await repos.inventory.setStock({
      storeId: INDIGO,
      productId: item.productId,
      variantId: item.variantId,
      expectedRevision: item.revision,
      stockQuantity: 42,
      requestId: rid(),
    });
    const detail = await repos.products.get(StoreIdSchema.parse(INDIGO), item.productId);
    const variant = detail.content.variants.find((v) => v.variantId === item.variantId);
    expect(variant !== undefined ? variant.stockQuantity : detail.content.baseStockQuantity).toBe(42);
  });
});

describe('S1B-2 review fixes: pricing review (D1)', () => {
  it('a change held for review leaves the effective price unchanged everywhere', async () => {
    const item = await firstRow(approvedListed);
    const effective = item.pricePaise ?? 0;
    const proposed = effective * 3;
    expect(simulatedPriceReview(effective, proposed)).toBe('requires_review');

    const result = await repos.inventory.setPrice({
      storeId: INDIGO,
      productId: item.productId,
      offerId: item.offerId,
      expectedRevision: item.revision,
      pricePaise: proposed,
      originalPricePaise: null,
      requestId: rid(),
    });
    expect(result.reviewStatus).toBe('requires_review');
    expect(result.item.pricePaise).toBe(effective);
    expect(result.item.pendingPrice).toMatchObject({ pricePaise: proposed, requestedBy: '00000000-0000-4000-8000-00000000f001' });

    const listed = await row(item.variantId);
    expect(listed.pricePaise).toBe(effective);
    expect(listed.isListed).toBe(true);
    const detail = await repos.products.get(StoreIdSchema.parse(INDIGO), item.productId);
    expect(detail.offer.pricePaise).toBe(effective);
  });

  it('only the simulated reviewer can publish a pending price; rejection keeps the old one', async () => {
    const item = await firstRow(approvedListed);
    const effective = item.pricePaise ?? 0;
    await repos.inventory.setPrice({
      storeId: INDIGO,
      productId: item.productId,
      offerId: item.offerId,
      expectedRevision: item.revision,
      pricePaise: effective * 3,
      originalPricePaise: null,
      requestId: rid(),
    });
    expect('reviewer' in repos).toBe(false);

    backend.reviewer.rejectPendingPrice(INDIGO, item.productId);
    const rejected = await row(item.variantId);
    expect(rejected.pricePaise).toBe(effective);
    expect(rejected.pendingPrice).toBeNull();

    await repos.inventory.setPrice({
      storeId: INDIGO,
      productId: item.productId,
      offerId: item.offerId,
      expectedRevision: rejected.revision,
      pricePaise: effective * 3,
      originalPricePaise: null,
      requestId: rid(),
    });
    backend.reviewer.approvePendingPrice(INDIGO, item.productId);
    const approved = await row(item.variantId);
    expect(approved.pricePaise).toBe(effective * 3);
    expect(approved.pendingPrice).toBeNull();
    expect(() => {
      backend.reviewer.approvePendingPrice(INDIGO, item.productId);
    }).toThrow(RepositoryError);
  });

  it('an immediate change applies at once and replaces any pending request', async () => {
    const item = await firstRow(approvedListed);
    const effective = item.pricePaise ?? 0;
    const held = await repos.inventory.setPrice({
      storeId: INDIGO,
      productId: item.productId,
      offerId: item.offerId,
      expectedRevision: item.revision,
      pricePaise: effective * 3,
      originalPricePaise: null,
      requestId: rid(),
    });
    const small = effective + 100;
    const result = await repos.inventory.setPrice({
      storeId: INDIGO,
      productId: item.productId,
      offerId: item.offerId,
      expectedRevision: held.item.revision,
      pricePaise: small,
      originalPricePaise: null,
      requestId: rid(),
    });
    expect(result.reviewStatus).toBe('immediate');
    expect(result.item.pricePaise).toBe(small);
    expect(result.item.pendingPrice).toBeNull();
  });

  it('a replayed held request does not create a second pending change or bump the revision', async () => {
    const item = await firstRow(approvedListed);
    const params = {
      storeId: INDIGO,
      productId: item.productId,
      offerId: item.offerId,
      expectedRevision: item.revision,
      pricePaise: (item.pricePaise ?? 0) * 3,
      originalPricePaise: null,
      requestId: rid(),
    };
    const first = await repos.inventory.setPrice(params);
    const replay = await repos.inventory.setPrice(params);
    expect(replay).toEqual(first);
    expect((await row(item.variantId)).revision).toBe(item.revision + 1);
  });
});

describe('S1B-2 review fixes: listing rules (D2)', () => {
  const states: ModerationStatus[] = ['draft', 'pending_review', 'rejected', 'suspended'];

  for (const status of states) {
    it(`refuses to list a product that is ${status}`, async () => {
      let item = await firstRow((r) => r.moderationStatus === status);
      if (item.isListed) {
        // Taking a product off sale is always allowed; only listing is restricted.
        item = await repos.inventory.setActive({ storeId: INDIGO, productId: item.productId, offerId: item.offerId, isActive: false, requestId: rid() });
      }
      const error = await failure(
        repos.inventory.setActive({ storeId: INDIGO, productId: item.productId, offerId: item.offerId, isActive: true, requestId: rid() }),
      );
      expect(error.code).toBe('PRODUCT_NOT_APPROVED');
      expect((await row(item.variantId)).isListed).toBe(false);
      const detail = await repos.products.get(StoreIdSchema.parse(INDIGO), item.productId);
      expect(detail.offer.isListed).toBe(false);
    });
  }

  it('lists and unlists an approved product in an approved store', async () => {
    const item = await firstRow(approvedListed);
    const off = await repos.inventory.setActive({ storeId: INDIGO, productId: item.productId, offerId: item.offerId, isActive: false, requestId: rid() });
    expect(off.isListed).toBe(false);
    const on = await repos.inventory.setActive({ storeId: INDIGO, productId: item.productId, offerId: item.offerId, isActive: true, requestId: rid() });
    expect(on.isListed).toBe(true);
  });

  it('refuses listing in a store that MYOON has not approved yet', async () => {
    const item = await firstRow(() => true, SUTRA);
    const error = await failure(
      repos.inventory.setActive({ storeId: SUTRA, productId: item.productId, offerId: item.offerId, isActive: true, requestId: rid() }),
    );
    expect(error.code).toBe('STORE_NOT_APPROVED');
  });
});

describe('S1B-2 review fixes: roles, capabilities and store scope (D10)', () => {
  it('staff may set and adjust stock but are refused price and listing changes', async () => {
    await as('staff-single');
    const item = await firstRow(withStock);
    const adjusted = await repos.inventory.adjustStock({
      storeId: INDIGO,
      productId: item.productId,
      variantId: item.variantId,
      expectedRevision: item.revision,
      adjustmentDelta: 1,
      reason: 'Found misplaced stock on shelf',
      requestId: rid(),
    });
    await repos.inventory.setStock({
      storeId: INDIGO,
      productId: item.productId,
      variantId: item.variantId,
      expectedRevision: adjusted.revision,
      stockQuantity: 7,
      requestId: rid(),
    });
    const price = await failure(
      repos.inventory.setPrice({
        storeId: INDIGO,
        productId: item.productId,
        offerId: item.offerId,
        expectedRevision: item.revision + 2,
        pricePaise: 199900,
        originalPricePaise: null,
        requestId: rid(),
      }),
    );
    expect(price.kind).toBe('unauthorised');
    const active = await failure(
      repos.inventory.setActive({ storeId: INDIGO, productId: item.productId, offerId: item.offerId, isActive: false, requestId: rid() }),
    );
    expect(active.kind).toBe('unauthorised');
  });

  it('a manager may change price and listing', async () => {
    const item = await firstRow((r) => r.pricePaise !== null && r.moderationStatus === 'approved', KORA);
    const result = await repos.inventory.setPrice({
      storeId: KORA,
      productId: item.productId,
      offerId: item.offerId,
      expectedRevision: item.revision,
      pricePaise: (item.pricePaise ?? 0) + 100,
      originalPricePaise: null,
      requestId: rid(),
    });
    expect(result.reviewStatus).toBe('immediate');
    await repos.inventory.setActive({ storeId: KORA, productId: item.productId, offerId: item.offerId, isActive: !result.item.isListed, requestId: rid() });
  });

  it('a suspended store refuses every mutation', async () => {
    const item = await firstRow(() => true, MIRA);
    const calls = [
      repos.inventory.setStock({ storeId: MIRA, productId: item.productId, variantId: item.variantId, expectedRevision: item.revision, stockQuantity: 1, requestId: rid() }),
      repos.inventory.adjustStock({ storeId: MIRA, productId: item.productId, variantId: item.variantId, expectedRevision: item.revision, adjustmentDelta: 1, reason: 'r', requestId: rid() }),
      repos.inventory.setPrice({ storeId: MIRA, productId: item.productId, offerId: item.offerId, expectedRevision: item.revision, pricePaise: 100000, originalPricePaise: null, requestId: rid() }),
      repos.inventory.setActive({ storeId: MIRA, productId: item.productId, offerId: item.offerId, isActive: !item.isListed, requestId: rid() }),
    ];
    for (const call of calls) expect((await failure(call)).code).toBe('STORE_SUSPENDED');
  });

  it('foreign stores and products are not found for every inventory method', async () => {
    const indigoItem = await firstRow(withStock);
    await as('staff-single');
    const koraCalls = [
      repos.inventory.list(KORA, ALL),
      repos.inventory.getAdjustmentHistory(KORA, 'devfx-anything'),
      repos.inventory.setStock({ storeId: KORA, productId: indigoItem.productId, variantId: indigoItem.variantId, expectedRevision: 1, stockQuantity: 1, requestId: rid() }),
      repos.inventory.adjustStock({ storeId: KORA, productId: indigoItem.productId, variantId: indigoItem.variantId, expectedRevision: 1, adjustmentDelta: 1, reason: 'r', requestId: rid() }),
      repos.inventory.setPrice({ storeId: KORA, productId: indigoItem.productId, offerId: indigoItem.offerId, expectedRevision: 1, pricePaise: 100, originalPricePaise: null, requestId: rid() }),
      repos.inventory.setActive({ storeId: KORA, productId: indigoItem.productId, offerId: indigoItem.offerId, isActive: true, requestId: rid() }),
    ];
    for (const call of koraCalls) expect((await failure(call)).kind).toBe('not_found');

    await as('owner-multi');
    const crossStore = await failure(
      repos.inventory.setStock({ storeId: KORA, productId: indigoItem.productId, variantId: indigoItem.variantId, expectedRevision: indigoItem.revision, stockQuantity: 1, requestId: rid() }),
    );
    expect(crossStore.kind).toBe('not_found');

    await as('newcomer');
    expect((await failure(repos.inventory.list(INDIGO, ALL))).kind).toBe('not_found');
  });
});
