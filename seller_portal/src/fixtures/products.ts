/**
 * Fixture catalog and product repository (S1B-1). Development only.
 *
 * Simulates what the PROPOSED Proposal 027 RPCs must do on the server, so the
 * UI is built against server-decided behaviour. It enforces nothing real:
 * MYOON's backend has no seller catalog writes or moderation yet.
 *
 * Simulated server rules:
 * - store id is a selector; non-members get not-found;
 * - catalog writes need `catalog.manage` for the role and store status
 *   (staff → unauthorised; suspended store → business rule);
 * - platform-owned products cannot have their content changed by a store;
 * - drafts are always unlisted; seller-entered HSN codes are always unverified;
 * - moderation state never changes from a seller parameter;
 * - every content write is compare-and-set on `revision`;
 * - a repeated request id returns the first answer without applying twice.
 */
import {
  ProductDraftInputSchema,
  RepositoryError,
  SellerProductDetailSchema,
  VariantIdSchema,
  classifyInventory,
  changedContentFields,
  contentEditMode,
  duplicateVariantIssues,
  productSizeLabels,
  roleHasCapabilityHint,
  sizeGuidePublishIssues,
  sizeGuideStructureIssues,
  submissionIssues,
  type ChangeRequest,
  type ModerationStatus,
  type OfferTerms,
  type ProductContent,
  type SellerProductDetail,
  type SellerProductListItem,
  type StockSummary,
  type StoreStaffRole,
  type StoreStatus,
  type UserId,
} from '@myoon/contracts';
import type { SellerProductRepository } from '../features/products/domain/product-repository';
import { CATALOG_SEED, FIXTURE_CATEGORIES, sizeGuideTemplateOf, type CatalogSeed } from './catalog-seed';

export interface CatalogRecord {
  productId: string;
  offerId: string;
  storeId: string;
  ownerStoreId: string | null;
  revision: number;
  moderation: { status: ModerationStatus; note: string | null; submittedAt: string | null; reviewedAt: string | null };
  content: ProductContent;
  offer: OfferTerms;
  changeRequest: (ChangeRequest & { proposed: ProductContent }) | null;
  updatedAt: string;
}

export interface CatalogAccess {
  /** Throws not_found unless the current persona belongs to the store. */
  membership(storeId: string): { role: StoreStaffRole; storeStatus: StoreStatus };
  /** Latency and scenario simulation; throws for the error scenario. */
  simulate(): Promise<'ready' | 'empty' | 'error' | 'slow'>;
  now(): Date;
  /** The signed-in fixture user, as the server would read it from auth.uid(). */
  actor(): { userId: UserId; displayName: string };
}

const vid = (value: string) => VariantIdSchema.parse(value);

const hoursAgoIso = (now: Date, hours: number) => new Date(now.getTime() - hours * 3_600_000).toISOString();

function skuPart(text: string | null): string {
  return (text ?? '').toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 4);
}

function recordFromSeed(seed: CatalogSeed, now: Date): CatalogRecord {
  const productId = `devfx-${seed.slug}`;
  const updatedAt = hoursAgoIso(now, seed.updatedHoursAgo);
  const stem = seed.slug
    .split('-')
    .map((part) => part.slice(0, 1).toUpperCase())
    .join('');
  const hasVariants = seed.variants !== undefined;
  const content: ProductContent = {
    name: seed.name,
    description: seed.description,
    categoryId: seed.category,
    brand: seed.brand ?? '',
    images: Array.from({ length: seed.images }, (_, i) => ({
      kind: 'placeholder' as const,
      id: `${productId}-img-${String(i + 1)}`,
      tone: (seed.slug.length + i) % 6,
      altText: `${seed.name}, photo ${String(i + 1)}`,
    })),
    hsn: { code: seed.hsn, verification: seed.hsnVerified === true ? 'verified' : 'unverified' },
    hasVariants,
    variants: (seed.variants ?? []).map(([size, colour, stock], i) => ({
      variantId: vid(`${productId}-v${String(i + 1)}`),
      sizeLabel: size,
      colorName: colour,
      colorHex: null,
      sku: seed.status === 'draft' && stock === null ? null : `${stem}-${skuPart(colour)}${skuPart(size)}`.replace(/-$/, ''),
      stockQuantity: stock,
    })),
    baseSku: hasVariants ? null : `${stem}-01`,
    baseStockQuantity: hasVariants ? null : (seed.baseStock ?? null),
    sizeGuide: seed.sizeGuide ?? null,
  };
  const reviewed = seed.status === 'approved' || seed.status === 'rejected' || seed.status === 'suspended';
  const record: CatalogRecord = {
    productId,
    offerId: `${productId}-offer`,
    storeId: seed.storeId,
    ownerStoreId: seed.owner === 'platform' ? null : seed.storeId,
    revision: 3,
    moderation: {
      status: seed.status,
      note: seed.note ?? null,
      submittedAt: seed.status === 'draft' ? null : hoursAgoIso(now, seed.updatedHoursAgo + 24),
      reviewedAt: reviewed ? updatedAt : null,
    },
    content,
    offer: { pricePaise: seed.price as OfferTerms['pricePaise'], originalPricePaise: (seed.originalPrice ?? null) as OfferTerms['originalPricePaise'], isListed: seed.listed },
    changeRequest: null,
    updatedAt,
  };
  if (seed.pendingChange !== undefined) {
    record.changeRequest = {
      id: '00000000-0000-4000-8000-0000000c0001',
      status: 'pending',
      changedFields: [...seed.pendingChange],
      submittedAt: hoursAgoIso(now, 2),
      reviewNote: null,
      proposed: { ...content, name: `${content.name} (relaxed fit)`, description: `${content.description ?? ''} Now in a relaxed fit.`.trim() },
    };
  }
  return record;
}

export function stockSummary(content: ProductContent): StockSummary {
  const rows = content.hasVariants ? content.variants.map((v) => v.stockQuantity) : [content.baseStockQuantity];
  const known = rows.filter((q): q is number => q !== null);
  return {
    fullyTracked: rows.length > 0 && known.length === rows.length,
    totalUnits: known.reduce((sum, q) => sum + q, 0),
    sellableRows: rows.length,
    outOfStockRows: known.filter((q) => classifyInventory({ stockQuantity: q, inStock: q > 0 }) === 'out_of_stock').length,
    lowRows: known.filter((q) => classifyInventory({ stockQuantity: q, inStock: q > 0 }) === 'low').length,
  };
}

const categoryName = (id: string | null) => FIXTURE_CATEGORIES.find((c) => c.id === id)?.name ?? null;

function toDetail(record: CatalogRecord): SellerProductDetail {
  // Parsing strips internal fields (the proposed content stays on the fixture "server").
  return SellerProductDetailSchema.parse({
    productId: record.productId,
    offerId: record.offerId,
    storeId: record.storeId,
    ownerStoreId: record.ownerStoreId,
    revision: record.revision,
    moderation: record.moderation,
    content: record.content,
    offer: record.offer,
    categoryName: categoryName(record.content.categoryId),
    stock: stockSummary(record.content),
    changeRequest: record.changeRequest,
    updatedAt: record.updatedAt,
  });
}

function toListItem(record: CatalogRecord): SellerProductListItem {
  const unique = (values: (string | null)[]) => [...new Set(values.filter((v): v is string => v !== null))];
  const item: SellerProductListItem = {
    productId: record.productId as SellerProductListItem['productId'],
    offerId: record.offerId as SellerProductListItem['offerId'],
    storeId: record.storeId as SellerProductListItem['storeId'],
    ownerStoreId: record.ownerStoreId as SellerProductListItem['ownerStoreId'],
    name: record.content.name,
    brand: record.content.brand,
    categoryName: categoryName(record.content.categoryId),
    coverImage: record.content.images[0] ?? null,
    moderationStatus: record.moderation.status,
    isListed: record.offer.isListed,
    pricePaise: record.offer.pricePaise,
    sizes: unique(record.content.variants.map((v) => v.sizeLabel)),
    colors: unique(record.content.variants.map((v) => v.colorName)),
    stock: stockSummary(record.content),
    hasPendingChangeRequest: record.changeRequest?.status === 'pending',
    updatedAt: record.updatedAt,
  };
  return item;
}

function slugify(name: string): string {
  const slug = name
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 40)
    .replace(/-+$/g, '');
  return slug === '' ? 'product' : slug;
}

function invalid(message: string): RepositoryError {
  return new RepositoryError('invalid', message, { sqlState: '22023' });
}

export interface FixtureCatalog {
  records: CatalogRecord[];
  forStore(storeId: string): CatalogRecord[];
}

export function createFixtureCatalog(now: Date): FixtureCatalog {
  const records = CATALOG_SEED.map((seed) => recordFromSeed(seed, now));
  return { records, forStore: (storeId) => records.filter((r) => r.storeId === storeId) };
}

export function createFixtureProductRepository(catalog: FixtureCatalog, access: CatalogAccess): SellerProductRepository {
  const processed = new Map<string, SellerProductDetail>();
  let created = 0;

  function find(storeId: string, productId: string): CatalogRecord {
    access.membership(storeId);
    const record = catalog.records.find((r) => r.storeId === storeId && r.productId === productId);
    if (record === undefined) throw new RepositoryError('not_found', 'Product not found.');
    return record;
  }

  function requireCatalogWrite(storeId: string): void {
    const { role, storeStatus } = access.membership(storeId);
    if (storeStatus === 'suspended') {
      throw new RepositoryError('business_rule', 'Catalog changes are paused while this store is suspended.', { sqlState: '55000' });
    }
    if (!roleHasCapabilityHint(role, 'catalog.manage', storeStatus)) {
      throw new RepositoryError('unauthorised', 'Your role cannot change products.', { sqlState: '42501' });
    }
  }

  function requireStoreOwned(record: CatalogRecord): void {
    if (record.ownerStoreId !== record.storeId) {
      throw new RepositoryError('unauthorised', 'This product is managed by the MYOON catalog. Your store can sell it but not edit it.', {
        sqlState: '42501',
      });
    }
  }

  function requireRevision(record: CatalogRecord, expected: number): void {
    if (record.revision !== expected) {
      throw new RepositoryError('conflict', 'This product was changed elsewhere.', { code: 'REVISION_MISMATCH', retryable: false });
    }
  }

  /** Server-side normalisation: never trust client-supplied verification or listing. */
  function normalise(input: unknown, previous: ProductContent | null) {
    const parsed = ProductDraftInputSchema.safeParse(input);
    if (!parsed.success) throw invalid(parsed.error.issues[0]?.message ?? 'Invalid product details.');
    const duplicates = duplicateVariantIssues(parsed.data.content);
    if (duplicates[0] !== undefined) throw invalid(duplicates[0].message);
    const content = parsed.data.content;
    // The size guide must fit this product: its sizes, and the template of its category.
    const guideProblem = sizeGuideStructureIssues(content.sizeGuide, productSizeLabels(content))[0];
    if (guideProblem !== undefined) throw invalid(guideProblem.message);
    const template = sizeGuideTemplateOf(content.categoryId);
    if (content.sizeGuide !== null && content.sizeGuide.templateId !== template) throw invalid('The size guide does not match the product’s category.');
    const keepVerification = previous !== null && previous.hsn.code === content.hsn.code;
    return {
      requestId: parsed.data.requestId,
      content: {
        ...content,
        hsn: { code: content.hsn.code, verification: keepVerification ? previous.hsn.verification : 'unverified' },
      } satisfies ProductContent,
      offer: parsed.data.offer,
    };
  }

  async function once(requestId: string, run: () => SellerProductDetail): Promise<SellerProductDetail> {
    await access.simulate();
    const previous = processed.get(requestId);
    if (previous !== undefined) return previous;
    const result = run();
    processed.set(requestId, result);
    return result;
  }

  const touch = (record: CatalogRecord) => {
    record.revision += 1;
    record.updatedAt = access.now().toISOString();
  };

  return {
    async list(storeId, query) {
      const scenario = await access.simulate();
      access.membership(storeId);
      const needle = query.search.toLowerCase();
      let rows = scenario === 'empty' ? [] : catalog.forStore(storeId).map(toListItem);
      if (needle !== '') {
        rows = rows.filter((r) => [r.name, r.brand, r.categoryName ?? ''].some((text) => text.toLowerCase().includes(needle)));
      }
      if (query.status !== 'all') rows = rows.filter((r) => r.moderationStatus === query.status);
      if (query.stock === 'low') rows = rows.filter((r) => r.stock.lowRows > 0);
      if (query.stock === 'out_of_stock') rows = rows.filter((r) => r.stock.outOfStockRows > 0);
      const price = (r: SellerProductListItem, missing: number) => r.pricePaise ?? missing;
      const sorters: Record<typeof query.sort, (a: SellerProductListItem, b: SellerProductListItem) => number> = {
        updated_desc: (a, b) => b.updatedAt.localeCompare(a.updatedAt),
        name_asc: (a, b) => a.name.localeCompare(b.name, 'en-IN'),
        price_asc: (a, b) => price(a, Number.MAX_SAFE_INTEGER) - price(b, Number.MAX_SAFE_INTEGER),
        price_desc: (a, b) => price(b, -1) - price(a, -1),
        stock_asc: (a, b) => a.stock.totalUnits - b.stock.totalUnits,
      };
      rows.sort(sorters[query.sort]);
      const start = (query.page - 1) * query.pageSize;
      return { items: rows.slice(start, start + query.pageSize), page: query.page, pageSize: query.pageSize, totalCount: rows.length };
    },

    async get(storeId, productId) {
      await access.simulate();
      return toDetail(find(storeId, productId));
    },

    listCategories() {
      return Promise.resolve([...FIXTURE_CATEGORIES]);
    },

    createDraft(storeId, input) {
      return once(input.requestId, () => {
        requireCatalogWrite(storeId);
        const { content, offer } = normalise(input, null);
        const base = `devfx-${slugify(content.name)}`;
        let productId = base;
        while (catalog.records.some((r) => r.productId === productId)) {
          created += 1;
          productId = `${base}-${String(created + 1)}`;
        }
        const record: CatalogRecord = {
          productId,
          offerId: `${productId}-offer`,
          storeId,
          ownerStoreId: storeId,
          revision: 1,
          moderation: { status: 'draft', note: null, submittedAt: null, reviewedAt: null },
          content: {
            ...content,
            variants: content.variants.map((v, i) => ({ ...v, variantId: v.variantId ?? vid(`${productId}-v${String(i + 1)}`) })),
          },
          // Drafts are always created unlisted (S0 §7.4).
          offer: { ...offer, isListed: false },
          changeRequest: null,
          updatedAt: access.now().toISOString(),
        };
        catalog.records.push(record);
        return toDetail(record);
      });
    },

    updateDraft(storeId, productId, expectedRevision, input) {
      return once(input.requestId, () => {
        const record = find(storeId, productId);
        requireCatalogWrite(storeId);
        requireStoreOwned(record);
        if (contentEditMode(record.moderation.status) !== 'edit_draft') {
          throw new RepositoryError('business_rule', 'Only drafts and products returned for changes can be edited directly.', { sqlState: '55000' });
        }
        requireRevision(record, expectedRevision);
        const { content, offer } = normalise(input, record.content);
        record.content = {
          ...content,
          variants: content.variants.map((v, i) => ({ ...v, variantId: v.variantId ?? vid(`${record.productId}-n${String(record.revision)}-${String(i + 1)}`) })),
        };
        record.offer = { ...offer, isListed: false };
        touch(record);
        return toDetail(record);
      });
    },

    submit(storeId, productId, expectedRevision, requestId) {
      return once(requestId, () => {
        const record = find(storeId, productId);
        requireCatalogWrite(storeId);
        requireStoreOwned(record);
        if (contentEditMode(record.moderation.status) !== 'edit_draft') {
          throw new RepositoryError('business_rule', 'This product is not a draft.', { sqlState: '55000' });
        }
        requireRevision(record, expectedRevision);
        const issues = submissionIssues(record.content, record.offer, { sizeGuideTemplate: sizeGuideTemplateOf(record.content.categoryId) });
        if (issues.length > 0) throw invalid(`Not ready for review: ${issues.map((i) => i.message.toLowerCase()).join(', ')}.`);
        record.moderation = { status: 'pending_review', note: null, submittedAt: access.now().toISOString(), reviewedAt: null };
        touch(record);
        return toDetail(record);
      });
    },

    createChangeRequest(storeId, productId, expectedRevision, content, requestId) {
      return once(requestId, () => {
        const record = find(storeId, productId);
        requireCatalogWrite(storeId);
        requireStoreOwned(record);
        if (record.moderation.status !== 'approved') {
          throw new RepositoryError('business_rule', 'Change requests are for approved products.', { sqlState: '55000' });
        }
        if (record.changeRequest?.status === 'pending') {
          throw new RepositoryError('business_rule', 'This product already has a change request waiting for review.', { sqlState: '55000' });
        }
        requireRevision(record, expectedRevision);
        const { content: proposed } = normalise({ requestId, content, offer: record.offer }, record.content);
        // Stock is not changed through a change request: keep the live quantities on existing rows.
        const liveStock = new Map(record.content.variants.map((v) => [v.variantId, v.stockQuantity]));
        proposed.variants = proposed.variants.map((v) => (v.variantId !== null && liveStock.has(v.variantId) ? { ...v, stockQuantity: liveStock.get(v.variantId) ?? null } : v));
        proposed.baseStockQuantity = record.content.baseStockQuantity;
        // Products approved before size guides may stay without one; a guide that is sent must be complete.
        const guideIssue = sizeGuidePublishIssues(proposed.sizeGuide, sizeGuideTemplateOf(proposed.categoryId), productSizeLabels(proposed), { requireForSizes: false })[0];
        if (guideIssue !== undefined) throw invalid(`Size guide: ${guideIssue.message.toLowerCase()}.`);
        const changedFields = changedContentFields(record.content, proposed);
        const [first, ...rest] = changedFields;
        if (first === undefined) throw invalid('Nothing customers see has changed.');
        record.changeRequest = {
          id: crypto.randomUUID(),
          status: 'pending',
          changedFields: [first, ...rest],
          submittedAt: access.now().toISOString(),
          reviewNote: null,
          proposed,
        };
        touch(record);
        return toDetail(record);
      });
    },

    cancelChangeRequest(storeId, productId, changeRequestId, requestId) {
      return once(requestId, () => {
        const record = find(storeId, productId);
        requireCatalogWrite(storeId);
        if (record.changeRequest?.id !== changeRequestId || record.changeRequest.status !== 'pending') {
          throw new RepositoryError('not_found', 'Change request not found.');
        }
        record.changeRequest = null;
        touch(record);
        return toDetail(record);
      });
    },
  };
}
