import {
  ProductIdSchema,
  ProductListQuerySchema,
  RequestIdSchema,
  StoreIdSchema,
  paise,
  type ProductContent,
  type ProductDraftInput,
  type SizeGuide,
} from '@myoon/contracts';
import { createNotConfiguredRepositories } from '../app/not-configured-repositories';
import { createFixtureRepositories } from '.';

const store = (id: string) => StoreIdSchema.parse(id);
const product = (id: string) => ProductIdSchema.parse(id);
const rid = () => RequestIdSchema.parse(crypto.randomUUID());
const INDIGO = store('devfx-indigo-loom');

async function as(persona: string) {
  const repositories = createFixtureRepositories({ latencyMs: 0 });
  await repositories.fixtureControls?.startSession(persona);
  return repositories.products;
}

const content = (overrides: Partial<ProductContent> = {}): ProductContent => ({
  name: 'Test kurta',
  description: 'Synthetic test product',
  categoryId: 'devfx-kurtas',
  brand: '',
  images: [{ kind: 'placeholder', id: 'img-1', tone: 1, altText: null }],
  hsn: { code: '6206', verification: 'verified' },
  hasVariants: false,
  variants: [],
  baseSku: 'TK-01',
  baseStockQuantity: 4,
  sizeGuide: null,
  ...overrides,
});

const draft = (overrides: Partial<ProductContent> = {}, requestId = rid()): ProductDraftInput => ({
  requestId,
  content: content(overrides),
  offer: { pricePaise: paise(150000), originalPricePaise: null, isListed: true },
});

const query = (patch: Record<string, unknown> = {}) => ProductListQuerySchema.parse(patch);

describe('fixture product repository (simulated proposed server rules)', () => {
  it('pages, searches, filters and sorts within the selected store only', async () => {
    const products = await as('owner-multi');
    const first = await products.list(INDIGO, query());
    expect(first.totalCount).toBe(24);
    expect(first.items).toHaveLength(10);
    expect(first.items.every((item) => item.storeId === 'devfx-indigo-loom')).toBe(true);
    expect((await products.list(INDIGO, query({ page: 3 }))).items).toHaveLength(4);
    expect((await products.list(INDIGO, query({ search: 'dupatta' }))).totalCount).toBe(3);
    const rejected = await products.list(INDIGO, query({ status: 'rejected' }));
    expect(rejected.items.map((i) => i.name).sort()).toEqual(['Bandhani stole', 'Printed tunic']);
    const byPrice = await products.list(INDIGO, query({ sort: 'price_desc', pageSize: 50 }));
    expect(byPrice.items[0]?.name).toBe('Gota patti lehenga');
    expect(byPrice.items.at(-1)?.pricePaise).toBeNull();
  });

  it('answers not-found for a store the caller does not belong to and for another store’s product', async () => {
    const products = await as('staff-single');
    await expect(products.list(store('devfx-kora-threads'), query())).rejects.toMatchObject({ kind: 'not_found' });
    const owner = await as('owner-multi');
    await expect(owner.get(INDIGO, product('devfx-silk-blend-stole'))).rejects.toMatchObject({ kind: 'not_found' });
  });

  it('refuses catalog writes from staff and from a suspended store', async () => {
    const staff = await as('staff-single');
    await expect(staff.createDraft(INDIGO, draft())).rejects.toMatchObject({ kind: 'unauthorised' });
    const owner = await as('owner-multi');
    await expect(owner.createDraft(store('devfx-mira-handloom'), draft())).rejects.toMatchObject({ kind: 'business_rule' });
  });

  it('creates drafts unlisted with an unverified HSN code, whatever the browser sends', async () => {
    const owner = await as('owner-multi');
    const created = await owner.createDraft(INDIGO, draft());
    expect(created.moderation.status).toBe('draft');
    expect(created.offer.isListed).toBe(false);
    expect(created.content.hsn.verification).toBe('unverified');
    expect(created.ownerStoreId).toBe('devfx-indigo-loom');
    expect(created.productId).toMatch(/^devfx-test-kurta/);
  });

  it('applies a repeated request id only once', async () => {
    const owner = await as('owner-multi');
    const input = draft();
    const a = await owner.createDraft(INDIGO, input);
    const b = await owner.createDraft(INDIGO, input);
    expect(b.productId).toBe(a.productId);
    expect((await owner.list(INDIGO, query({ search: 'Test kurta' }))).totalCount).toBe(1);
  });

  it('rejects a save based on an old revision', async () => {
    const owner = await as('owner-multi');
    const created = await owner.createDraft(INDIGO, draft());
    await owner.updateDraft(INDIGO, created.productId, created.revision, draft({ name: 'First edit' }));
    await expect(owner.updateDraft(INDIGO, created.productId, created.revision, draft({ name: 'Stale edit' }))).rejects.toMatchObject({
      kind: 'conflict',
      code: 'REVISION_MISMATCH',
    });
  });

  it('refuses to submit an incomplete draft and moves a complete one to review', async () => {
    const owner = await as('owner-multi');
    const incomplete = await owner.get(INDIGO, product('devfx-ajrakh-wrap-skirt'));
    await expect(owner.submit(INDIGO, incomplete.productId, incomplete.revision, rid())).rejects.toMatchObject({ kind: 'invalid' });
    const created = await owner.createDraft(INDIGO, draft());
    const submitted = await owner.submit(INDIGO, created.productId, created.revision, rid());
    expect(submitted.moderation.status).toBe('pending_review');
    await expect(owner.updateDraft(INDIGO, submitted.productId, submitted.revision, draft())).rejects.toMatchObject({ kind: 'business_rule' });
  });

  it('does not let a store edit a MYOON catalog product', async () => {
    const owner = await as('owner-multi');
    const tee = await owner.get(INDIGO, product('devfx-myoon-basics-cotton-tee'));
    expect(tee.ownerStoreId).toBeNull();
    await expect(owner.createChangeRequest(INDIGO, tee.productId, tee.revision, { ...tee.content, name: 'Mine now' }, rid())).rejects.toMatchObject({
      kind: 'unauthorised',
    });
  });

  it('turns edits to an approved product into a change request and leaves the live content alone', async () => {
    const owner = await as('owner-multi');
    const live = await owner.get(INDIGO, product('devfx-chanderi-dupatta'));
    const updated = await owner.createChangeRequest(
      INDIGO,
      live.productId,
      live.revision,
      { ...live.content, name: 'Chanderi dupatta, gold border', baseStockQuantity: 999 },
      rid(),
    );
    expect(updated.content.name).toBe('Chanderi dupatta');
    expect(updated.content.baseStockQuantity).toBe(11);
    expect(updated.changeRequest?.changedFields).toEqual(['name']);
    await expect(owner.createChangeRequest(INDIGO, live.productId, updated.revision, live.content, rid())).rejects.toMatchObject({
      kind: 'business_rule',
    });
    const cancelled = await owner.cancelChangeRequest(INDIGO, live.productId, updated.changeRequest?.id ?? '', rid());
    expect(cancelled.changeRequest).toBeNull();
  });

  it('rejects duplicate sizes and SKUs', async () => {
    const owner = await as('owner-multi');
    const row = { variantId: null, sizeLabel: 'M', colorName: 'Red', colorHex: null, sku: 'X1', stockQuantity: 1 };
    await expect(owner.createDraft(INDIGO, draft({ hasVariants: true, variants: [row, { ...row, sku: 'X2' }] }))).rejects.toMatchObject({
      kind: 'invalid',
    });
  });
});

describe('size guides (approved 2026-11-26)', () => {
  const sized = (overrides: Partial<ProductContent> = {}) =>
    draft({
      hasVariants: true,
      variants: [
        { variantId: null, sizeLabel: 'S', colorName: 'Indigo', colorHex: null, sku: 'SG-S', stockQuantity: 2 },
        { variantId: null, sizeLabel: 'M', colorName: 'Indigo', colorHex: null, sku: 'SG-M', stockQuantity: 3 },
      ],
      baseSku: null,
      baseStockQuantity: null,
      ...overrides,
    });
  const chart = (overrides: Partial<SizeGuide> = {}): SizeGuide => ({
    status: 'chart',
    templateId: 'kurta',
    unit: 'in',
    basis: 'garment',
    rows: [
      { sizeLabel: 'S', values: { chest: 38, length: 42 } },
      { sizeLabel: 'M', values: { chest: 40, length: 43 } },
    ],
    hiddenRows: [],
    source: 'Measured by our store',
    note: null,
    ...overrides,
  });

  it('keeps a product’s own measurements with that product', async () => {
    const owner = await as('owner-multi');
    const created = await owner.createDraft(INDIGO, sized({ sizeGuide: chart() }));
    expect((await owner.get(INDIGO, created.productId)).content.sizeGuide).toEqual(chart());
    const other = await owner.createDraft(INDIGO, sized({ name: 'Another kurta' }));
    expect((await owner.get(INDIGO, other.productId)).content.sizeGuide).toBeNull();
  });

  it('refuses rows for sizes the product does not have, and a guide from another category', async () => {
    const owner = await as('owner-multi');
    const unknown = chart({ rows: [{ sizeLabel: 'XXL', values: { chest: 46 } }] });
    await expect(owner.createDraft(INDIGO, sized({ sizeGuide: unknown }))).rejects.toMatchObject({ kind: 'invalid' });
    await expect(owner.createDraft(INDIGO, sized({ sizeGuide: chart({ templateId: 'dress', rows: [] }) }))).rejects.toMatchObject({ kind: 'invalid' });
    await expect(owner.createDraft(INDIGO, sized({ sizeGuide: chart({ rows: [{ sizeLabel: 'S', values: { chest: 0.2 } }] }) }))).rejects.toMatchObject({
      kind: 'invalid',
    });
  });

  it('a sized product in a size-chart category cannot be submitted without a complete chart; drafts may be incomplete', async () => {
    const owner = await as('owner-multi');
    const bare = await owner.createDraft(INDIGO, sized());
    await expect(owner.submit(INDIGO, bare.productId, bare.revision, rid())).rejects.toMatchObject({ kind: 'invalid', message: /size guide/i });
    const partial = await owner.createDraft(INDIGO, sized({ name: 'Partial', sizeGuide: chart({ rows: [{ sizeLabel: 'S', values: { chest: 38 } }], source: '' }) }));
    await expect(owner.submit(INDIGO, partial.productId, partial.revision, rid())).rejects.toMatchObject({ kind: 'invalid' });
    const complete = await owner.createDraft(INDIGO, sized({ name: 'Complete', sizeGuide: chart() }));
    expect((await owner.submit(INDIGO, complete.productId, complete.revision, rid())).moderation.status).toBe('pending_review');
  });

  it('a size-guide edit to an approved product waits for MYOON; customers keep the approved chart', async () => {
    const owner = await as('owner-multi');
    const live = await owner.get(INDIGO, product('devfx-handloom-cotton-kurta'));
    const approved = live.content.sizeGuide;
    if (approved === null) throw new Error('the seeded kurta has an approved size guide');
    expect(approved.rows.map((row) => row.sizeLabel)).toEqual(['S', 'M', 'L']);
    const edited = { ...live.content, sizeGuide: { ...approved, note: 'Relaxed fit.' } };
    const updated = await owner.createChangeRequest(INDIGO, live.productId, live.revision, edited, rid());
    expect(updated.changeRequest?.changedFields).toEqual(['sizeGuide']);
    expect(updated.content.sizeGuide).toEqual(approved);
  });

  it('older approved products may stay without a chart, but a chart they send must be complete', async () => {
    const owner = await as('owner-multi');
    const shirt = await owner.get(INDIGO, product('devfx-block-print-shirt'));
    expect(shirt.content.sizeGuide).toBeNull();
    const incomplete: SizeGuide = { ...chart({ templateId: 'shirt' }), rows: [{ sizeLabel: 'S', values: { chest: 38 } }] };
    await expect(owner.createChangeRequest(INDIGO, shirt.productId, shirt.revision, { ...shirt.content, sizeGuide: incomplete }, rid())).rejects.toMatchObject({
      kind: 'invalid',
    });
    const renamed = await owner.createChangeRequest(INDIGO, shirt.productId, shirt.revision, { ...shirt.content, name: 'Block-print cotton shirt' }, rid());
    expect(renamed.changeRequest?.changedFields).toEqual(['name']);
  });

  it('staff cannot edit a size guide, and another store cannot reach it', async () => {
    const staff = await as('staff-single');
    const live = await staff.get(INDIGO, product('devfx-handloom-cotton-kurta'));
    await expect(staff.createChangeRequest(INDIGO, live.productId, live.revision, { ...live.content, sizeGuide: null }, rid())).rejects.toMatchObject({
      kind: 'unauthorised',
    });
    const owner = await as('owner-multi');
    await expect(owner.get(store('devfx-kora-threads'), product('devfx-handloom-cotton-kurta'))).rejects.toMatchObject({ kind: 'not_found' });
  });

  it('categories name their template; accessories have none', async () => {
    const owner = await as('owner-multi');
    const categories = await owner.listCategories();
    expect(categories.find((c) => c.id === 'devfx-kurtas')?.sizeGuideTemplateId).toBe('kurta');
    expect(categories.find((c) => c.id === 'devfx-tees')?.sizeGuideTemplateId).toBe('shirt');
    expect(categories.find((c) => c.id === 'devfx-accessories')?.sizeGuideTemplateId).toBeNull();
  });
});

describe('production build without a backend', () => {
  it('fails closed for size-guide reads and writes', async () => {
    const products = createNotConfiguredRepositories().products;
    await expect(products.listCategories()).rejects.toBeDefined();
    await expect(products.updateDraft(INDIGO, product('devfx-handloom-cotton-kurta'), 1, draft())).rejects.toBeDefined();
    await expect(products.createChangeRequest(INDIGO, product('devfx-handloom-cotton-kurta'), 1, content(), rid())).rejects.toBeDefined();
  });
});
