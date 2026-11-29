/**
 * Fixture implementation of SellerInventoryRepository (Stage S1B-2).
 *
 * Reads and mutates the shared FixtureCatalog so that Inventory, Products and
 * Dashboard stay in step. It simulates the server rules of the PROPOSED
 * seller inventory RPCs (packages/contracts/src/rpc/seller-inventory.ts):
 * membership, capability and store-status checks on every call; variant
 * ownership; compare-and-set revisions; per-caller idempotency; an audit
 * ledger whose actor comes from the session; and price changes held for review.
 */
import {
  DEFAULT_LOW_STOCK_THRESHOLD,
  InventoryListQuerySchema,
  MAX_INPUT_PAISE,
  MAX_STOCK_QUANTITY,
  OfferIdSchema,
  ProductIdSchema,
  RepositoryError,
  RequestIdSchema,
  StoreIdSchema,
  VariantIdSchema,
  classifyStock,
  paise,
  roleHasCapabilityHint,
  variantlessVariantId,
  type InventoryAdjustmentHistoryEntry,
  type InventoryListPage,
  type InventoryListQuery,
  type PendingPriceChange,
  type PriceChangeReviewStatus,
  type ProductVariant,
  type SellerCapability,
  type SellerInventoryItem,
} from '@myoon/contracts';
import type {
  AdjustStockParams,
  SellerInventoryRepository,
  SetActiveParams,
  SetPriceParams,
  SetStockParams,
} from '../features/inventory/domain/inventory-repository';
import { simulatedPriceReview } from './price-review';
import type { CatalogAccess, CatalogRecord, FixtureCatalog } from './products';

interface IdempotentExecution {
  fingerprint: string;
  result: unknown;
}

/** Simulated MYOON reviewer decisions. Not reachable from the seller UI. */
export interface FixturePriceReviewer {
  approvePendingPrice(storeId: string, productId: string): void;
  rejectPendingPrice(storeId: string, productId: string): void;
}

export interface FixtureInventoryBackend {
  readonly repository: SellerInventoryRepository;
  readonly reviewer: FixturePriceReviewer;
}

const SET_COUNT_REASON = 'Exact stock count recorded';

type StockTarget = { kind: 'variant'; variant: ProductVariant } | { kind: 'variantless' };

function invalid(message: string, code?: string): RepositoryError {
  return new RepositoryError('invalid', message, { sqlState: '22023', ...(code !== undefined ? { code } : {}) });
}

function businessRule(message: string, code: string): RepositoryError {
  return new RepositoryError('business_rule', message, { sqlState: '55000', code });
}

function hasVariantRows(record: CatalogRecord): boolean {
  return record.content.hasVariants && record.content.variants.length > 0;
}

export function createFixtureInventoryBackend(catalog: FixtureCatalog, access: CatalogAccess): FixtureInventoryBackend {
  const adjustmentLedger: InventoryAdjustmentHistoryEntry[] = [];
  const executedMutations = new Map<string, IdempotentExecution>();
  const pendingPrices = new Map<string, PendingPriceChange>();
  let ledgerSequence = 0;

  const offerKey = (storeId: string, productId: string) => `${storeId}/${productId}`;

  function findRecord(storeId: string, productId: string): CatalogRecord {
    const record = catalog.records.find((r) => r.storeId === storeId && r.productId === productId);
    if (record === undefined) {
      throw new RepositoryError('not_found', 'Product not found.');
    }
    return record;
  }

  /** The variant must belong to this product; a one-option product accepts only its canonical id. */
  function resolveStockTarget(record: CatalogRecord, variantId: string): StockTarget {
    if (hasVariantRows(record)) {
      const variant = record.content.variants.find((v) => v.variantId !== null && v.variantId === variantId);
      if (variant === undefined) {
        throw new RepositoryError('not_found', 'This size or colour does not belong to the product.', { code: 'VARIANT_NOT_FOUND' });
      }
      return { kind: 'variant', variant };
    }
    if (variantId !== variantlessVariantId(record.productId)) {
      throw new RepositoryError('not_found', 'This size or colour does not belong to the product.', { code: 'VARIANT_NOT_FOUND' });
    }
    return { kind: 'variantless' };
  }

  function currentStock(record: CatalogRecord, target: StockTarget): number | null {
    return target.kind === 'variant' ? target.variant.stockQuantity : record.content.baseStockQuantity;
  }

  function writeStock(record: CatalogRecord, target: StockTarget, quantity: number): void {
    if (target.kind === 'variant') {
      target.variant.stockQuantity = quantity;
    } else {
      record.content.baseStockQuantity = quantity;
    }
  }

  function recordToItems(record: CatalogRecord): SellerInventoryItem[] {
    const shared = {
      productId: ProductIdSchema.parse(record.productId),
      offerId: OfferIdSchema.parse(record.offerId),
      storeId: StoreIdSchema.parse(record.storeId),
      productName: record.content.name,
      thumbnail: record.content.images[0] ?? null,
      pricePaise: record.offer.pricePaise !== null ? paise(record.offer.pricePaise) : null,
      originalPricePaise: record.offer.originalPricePaise !== null ? paise(record.offer.originalPricePaise) : null,
      pendingPrice: pendingPrices.get(offerKey(record.storeId, record.productId)) ?? null,
      isListed: record.offer.isListed,
      moderationStatus: record.moderation.status,
      revision: record.revision,
      updatedAt: record.updatedAt,
    };

    if (hasVariantRows(record)) {
      return record.content.variants.flatMap((variant) =>
        variant.variantId === null
          ? []
          : [
              {
                ...shared,
                variantId: VariantIdSchema.parse(variant.variantId),
                sizeLabel: variant.sizeLabel,
                colorName: variant.colorName,
                sku: variant.sku,
                stockQuantity: variant.stockQuantity,
                stockStatus: classifyStock(variant.stockQuantity, DEFAULT_LOW_STOCK_THRESHOLD),
              },
            ],
      );
    }

    return [
      {
        ...shared,
        variantId: variantlessVariantId(record.productId),
        sizeLabel: null,
        colorName: null,
        sku: record.content.baseSku,
        stockQuantity: record.content.baseStockQuantity,
        stockStatus: classifyStock(record.content.baseStockQuantity, DEFAULT_LOW_STOCK_THRESHOLD),
      },
    ];
  }

  function itemFor(record: CatalogRecord, variantId: string): SellerInventoryItem {
    const item = recordToItems(record).find((i) => i.variantId === variantId);
    if (item === undefined) throw new RepositoryError('not_found', 'Inventory item not found.');
    return item;
  }

  /** First row of the offer; price and listing apply to every row of the product. */
  function offerItem(record: CatalogRecord): SellerInventoryItem {
    const item = recordToItems(record)[0];
    if (item === undefined) throw new RepositoryError('not_found', 'Inventory item not found.');
    return item;
  }

  /** Membership (not-found for foreign stores), store suspension, then the capability. */
  function authorize(storeId: string, capability: SellerCapability, action: string) {
    const { role, storeStatus } = access.membership(storeId);
    if (storeStatus === 'suspended') {
      throw businessRule('Inventory and pricing changes are paused while this store is suspended.', 'STORE_SUSPENDED');
    }
    if (!roleHasCapabilityHint(role, capability, storeStatus)) {
      throw new RepositoryError('unauthorised', `Your role cannot ${action}.`, { sqlState: '42501' });
    }
    return { storeStatus, actor: access.actor() };
  }

  function requireRequestId(requestId: string): void {
    if (!RequestIdSchema.safeParse(requestId).success) throw invalid('Request id must be a UUID.');
  }

  /** Keys are scoped to the calling user, so one user's request id can never replay another's result. */
  function replay(userId: string, requestId: string, fingerprint: string): unknown {
    const cached = executedMutations.get(`${userId}:${requestId}`);
    if (cached === undefined) return null;
    if (cached.fingerprint !== fingerprint) {
      throw new RepositoryError('conflict', 'This request id was already used for a different change.', {
        code: 'IDEMPOTENCY_KEY_REUSED',
        retryable: false,
      });
    }
    return cached.result;
  }

  function remember(userId: string, requestId: string, fingerprint: string, result: unknown): void {
    executedMutations.set(`${userId}:${requestId}`, { fingerprint, result });
  }

  function checkRevision(record: CatalogRecord, expectedRevision: number): void {
    if (record.revision !== expectedRevision) {
      throw new RepositoryError('conflict', 'This item was changed after it was loaded.', {
        code: 'REVISION_MISMATCH',
        retryable: false,
      });
    }
  }

  function touch(record: CatalogRecord): void {
    record.revision += 1;
    record.updatedAt = access.now().toISOString();
  }

  function appendLedger(
    record: CatalogRecord,
    variantId: string,
    entry: Pick<InventoryAdjustmentHistoryEntry, 'operation' | 'previousQuantity' | 'newQuantity' | 'adjustmentDelta' | 'reason'>,
    actor: { userId: InventoryAdjustmentHistoryEntry['userId']; displayName: string },
    requestId: string,
  ): void {
    ledgerSequence += 1;
    adjustmentLedger.unshift({
      ...entry,
      id: `adj-${String(ledgerSequence)}`,
      storeId: StoreIdSchema.parse(record.storeId),
      productId: ProductIdSchema.parse(record.productId),
      variantId: VariantIdSchema.parse(variantId),
      requestId: RequestIdSchema.parse(requestId),
      createdAt: record.updatedAt,
      userId: actor.userId,
      actorName: actor.displayName,
    });
  }

  const repository: SellerInventoryRepository = {
    async list(storeId: string, query: InventoryListQuery): Promise<InventoryListPage> {
      const scenario = await access.simulate();
      access.membership(storeId);
      const parsedQuery = InventoryListQuerySchema.safeParse(query);
      if (!parsedQuery.success) throw invalid('The inventory list request is out of range.');
      const q = parsedQuery.data;

      const allItems = scenario === 'empty' ? [] : catalog.forStore(storeId).flatMap((record) => recordToItems(record));

      let lowStockCount = 0;
      let soldOutCount = 0;
      let inStockCount = 0;
      let unenteredCount = 0;
      for (const item of allItems) {
        if (item.stockStatus === 'low_stock') lowStockCount++;
        else if (item.stockStatus === 'sold_out') soldOutCount++;
        else if (item.stockStatus === 'in_stock') inStockCount++;
        else unenteredCount++;
      }

      let filtered = q.status === 'all' ? allItems : allItems.filter((item) => item.stockStatus === q.status);
      const needle = q.search.toLowerCase().trim();
      if (needle !== '') {
        filtered = filtered.filter((item) =>
          [item.productName, item.sku ?? '', item.sizeLabel ?? '', item.colorName ?? ''].some((text) => text.toLowerCase().includes(needle)),
        );
      }

      const nullsLast = (a: number | null, b: number | null, direction: 1 | -1) => {
        if (a === null && b === null) return 0;
        if (a === null) return 1;
        if (b === null) return -1;
        return (a - b) * direction;
      };
      filtered.sort((a, b) => {
        switch (q.sort) {
          case 'product_asc':
            return a.productName.localeCompare(b.productName) || (a.sizeLabel ?? '').localeCompare(b.sizeLabel ?? '');
          case 'stock_asc':
            return nullsLast(a.stockQuantity, b.stockQuantity, 1);
          case 'stock_desc':
            return nullsLast(a.stockQuantity, b.stockQuantity, -1);
          case 'updated_desc':
            return b.updatedAt.localeCompare(a.updatedAt);
        }
      });

      const totalCount = filtered.length;
      const totalPages = Math.max(1, Math.ceil(totalCount / q.pageSize));
      const start = (q.page - 1) * q.pageSize;
      return {
        items: filtered.slice(start, start + q.pageSize),
        totalCount,
        page: q.page,
        pageSize: q.pageSize,
        totalPages,
        lowStockCount,
        soldOutCount,
        inStockCount,
        unenteredCount,
      };
    },

    async setStock(params: SetStockParams): Promise<SellerInventoryItem> {
      await access.simulate();
      const { actor } = authorize(params.storeId, 'stock.adjust', 'change stock');
      requireRequestId(params.requestId);
      if (!Number.isInteger(params.stockQuantity) || params.stockQuantity < 0 || params.stockQuantity > MAX_STOCK_QUANTITY) {
        throw invalid(`Stock must be a whole number from 0 to ${String(MAX_STOCK_QUANTITY)}.`);
      }

      const fingerprint = JSON.stringify(['setStock', params.storeId, params.productId, params.variantId, params.stockQuantity]);
      const cached = replay(actor.userId, params.requestId, fingerprint) as SellerInventoryItem | null;
      if (cached !== null) return cached;

      const record = findRecord(params.storeId, params.productId);
      const target = resolveStockTarget(record, params.variantId);
      checkRevision(record, params.expectedRevision);

      const previous = currentStock(record, target);
      writeStock(record, target, params.stockQuantity);
      touch(record);
      appendLedger(
        record,
        params.variantId,
        {
          operation: 'set',
          previousQuantity: previous,
          newQuantity: params.stockQuantity,
          adjustmentDelta: previous === null ? null : params.stockQuantity - previous,
          reason: SET_COUNT_REASON,
        },
        actor,
        params.requestId,
      );

      const result = itemFor(record, params.variantId);
      remember(actor.userId, params.requestId, fingerprint, result);
      return result;
    },

    async adjustStock(params: AdjustStockParams): Promise<SellerInventoryItem> {
      await access.simulate();
      const { actor } = authorize(params.storeId, 'stock.adjust', 'change stock');
      requireRequestId(params.requestId);
      const reason = params.reason.trim();
      if (reason.length === 0 || reason.length > 250) throw invalid('A reason of up to 250 characters is required.');
      if (!Number.isInteger(params.adjustmentDelta) || params.adjustmentDelta === 0 || Math.abs(params.adjustmentDelta) > MAX_STOCK_QUANTITY) {
        throw invalid(`The change must be a whole number from -${String(MAX_STOCK_QUANTITY)} to ${String(MAX_STOCK_QUANTITY)}, not 0.`);
      }

      const fingerprint = JSON.stringify(['adjustStock', params.storeId, params.productId, params.variantId, params.adjustmentDelta, reason]);
      const cached = replay(actor.userId, params.requestId, fingerprint) as SellerInventoryItem | null;
      if (cached !== null) return cached;

      const record = findRecord(params.storeId, params.productId);
      const target = resolveStockTarget(record, params.variantId);
      checkRevision(record, params.expectedRevision);

      const previous = currentStock(record, target);
      if (previous === null) {
        throw businessRule('Stock has not been entered for this item. Record an exact count first.', 'STOCK_NOT_ENTERED');
      }
      const next = previous + params.adjustmentDelta;
      if (next < 0) throw invalid(`Stock cannot go below zero (current count is ${String(previous)}).`);
      if (next > MAX_STOCK_QUANTITY) throw invalid(`Stock cannot exceed ${String(MAX_STOCK_QUANTITY)}.`);

      writeStock(record, target, next);
      touch(record);
      appendLedger(
        record,
        params.variantId,
        { operation: 'adjust', previousQuantity: previous, newQuantity: next, adjustmentDelta: params.adjustmentDelta, reason },
        actor,
        params.requestId,
      );

      const result = itemFor(record, params.variantId);
      remember(actor.userId, params.requestId, fingerprint, result);
      return result;
    },

    async setPrice(params: SetPriceParams): Promise<{ item: SellerInventoryItem; reviewStatus: PriceChangeReviewStatus }> {
      await access.simulate();
      const { actor } = authorize(params.storeId, 'offers.price_and_activation', 'change prices');
      requireRequestId(params.requestId);
      const validAmount = (value: number) => Number.isSafeInteger(value) && value > 0 && value <= MAX_INPUT_PAISE;
      if (!validAmount(params.pricePaise)) throw invalid('Price must be a whole number of paise greater than zero.');
      if (params.originalPricePaise !== null) {
        if (!validAmount(params.originalPricePaise)) throw invalid('Original price must be a whole number of paise greater than zero.');
        if (params.originalPricePaise <= params.pricePaise) throw invalid('Original price must be greater than the selling price.');
      }

      const fingerprint = JSON.stringify(['setPrice', params.storeId, params.productId, params.offerId, params.pricePaise, params.originalPricePaise]);
      const cached = replay(actor.userId, params.requestId, fingerprint) as { item: SellerInventoryItem; reviewStatus: PriceChangeReviewStatus } | null;
      if (cached !== null) return cached;

      const record = findRecord(params.storeId, params.productId);
      if (record.offerId !== params.offerId) throw new RepositoryError('not_found', 'Offer not found.');
      checkRevision(record, params.expectedRevision);

      // Only live (approved) products can be held for review; drafts are not customer-visible.
      const reviewStatus: PriceChangeReviewStatus =
        record.moderation.status === 'approved' ? simulatedPriceReview(record.offer.pricePaise, params.pricePaise) : 'immediate';
      const key = offerKey(record.storeId, record.productId);

      if (reviewStatus === 'requires_review') {
        // The effective price stays as it is. A newer request replaces an older pending one.
        pendingPrices.set(key, {
          requestId: RequestIdSchema.parse(params.requestId),
          pricePaise: paise(params.pricePaise),
          originalPricePaise: params.originalPricePaise !== null ? paise(params.originalPricePaise) : null,
          requestedAt: access.now().toISOString(),
          requestedBy: actor.userId,
        });
      } else {
        record.offer.pricePaise = paise(params.pricePaise);
        record.offer.originalPricePaise = params.originalPricePaise !== null ? paise(params.originalPricePaise) : null;
        pendingPrices.delete(key);
      }
      touch(record);

      const result = { item: offerItem(record), reviewStatus };
      remember(actor.userId, params.requestId, fingerprint, result);
      return result;
    },

    async setActive(params: SetActiveParams): Promise<SellerInventoryItem> {
      await access.simulate();
      const { actor, storeStatus } = authorize(params.storeId, 'offers.price_and_activation', 'change product availability');
      requireRequestId(params.requestId);

      const fingerprint = JSON.stringify(['setActive', params.storeId, params.productId, params.offerId, params.isActive]);
      const cached = replay(actor.userId, params.requestId, fingerprint) as SellerInventoryItem | null;
      if (cached !== null) return cached;

      const record = findRecord(params.storeId, params.productId);
      if (record.offerId !== params.offerId) throw new RepositoryError('not_found', 'Offer not found.');

      if (params.isActive) {
        if (storeStatus !== 'approved') {
          throw businessRule('Products can be listed only after MYOON approves the store.', 'STORE_NOT_APPROVED');
        }
        if (record.moderation.status !== 'approved') {
          throw businessRule('Only products approved by MYOON can be listed.', 'PRODUCT_NOT_APPROVED');
        }
      }

      record.offer.isListed = params.isActive;
      touch(record);

      const result = offerItem(record);
      remember(actor.userId, params.requestId, fingerprint, result);
      return result;
    },

    async getAdjustmentHistory(storeId: string, variantId: string): Promise<InventoryAdjustmentHistoryEntry[]> {
      await access.simulate();
      access.membership(storeId);
      return adjustmentLedger.filter((entry) => entry.storeId === storeId && entry.variantId === variantId);
    },
  };

  /** Simulates a MYOON reviewer. In production this is an admin-side action, never a seller call. */
  const reviewer: FixturePriceReviewer = {
    approvePendingPrice(storeId, productId) {
      const record = findRecord(storeId, productId);
      const key = offerKey(storeId, productId);
      const pending = pendingPrices.get(key);
      if (pending === undefined) throw new RepositoryError('not_found', 'No price change is waiting for review.');
      record.offer.pricePaise = pending.pricePaise;
      record.offer.originalPricePaise = pending.originalPricePaise;
      pendingPrices.delete(key);
      touch(record);
    },
    rejectPendingPrice(storeId, productId) {
      const record = findRecord(storeId, productId);
      if (!pendingPrices.delete(offerKey(storeId, productId))) {
        throw new RepositoryError('not_found', 'No price change is waiting for review.');
      }
      touch(record);
    },
  };

  return { repository, reviewer };
}
