import type {
  InventoryAdjustmentHistoryEntry,
  InventoryListPage,
  InventoryListQuery,
  PriceChangeReviewStatus,
  SellerInventoryItem,
} from '@myoon/contracts';

export interface SetStockParams {
  storeId: string;
  productId: string;
  variantId: string;
  expectedRevision: number;
  stockQuantity: number;
  requestId: string;
}

export interface AdjustStockParams {
  storeId: string;
  productId: string;
  variantId: string;
  expectedRevision: number;
  adjustmentDelta: number;
  reason: string;
  requestId: string;
}

export interface SetPriceParams {
  storeId: string;
  productId: string;
  offerId: string;
  expectedRevision: number;
  pricePaise: number;
  originalPricePaise: number | null;
  requestId: string;
}

export interface SetActiveParams {
  storeId: string;
  productId: string;
  offerId: string;
  isActive: boolean;
  requestId: string;
}

export interface SellerInventoryRepository {
  list(storeId: string, query: InventoryListQuery): Promise<InventoryListPage>;
  setStock(params: SetStockParams): Promise<SellerInventoryItem>;
  adjustStock(params: AdjustStockParams): Promise<SellerInventoryItem>;
  setPrice(params: SetPriceParams): Promise<{ item: SellerInventoryItem; reviewStatus: PriceChangeReviewStatus }>;
  setActive(params: SetActiveParams): Promise<SellerInventoryItem>;
  getAdjustmentHistory(storeId: string, variantId: string): Promise<InventoryAdjustmentHistoryEntry[]>;
}
