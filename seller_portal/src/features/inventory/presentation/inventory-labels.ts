import type { InventoryStatusFilter, SellerInventoryItem, StockStatus, StoreStatus } from '@myoon/contracts';
import type { BadgeTone } from '../../../shared/ui/Badge';
import { getLocalImagePreview } from '../../products/local-image-previews';
import { MODERATION_LABELS } from '../../products/presentation/product-labels';

export type InventoryDotTone = 'turquoise' | 'amber' | 'red' | 'grey';

export interface StockStatusDisplay {
  readonly label: string;
  readonly dot: InventoryDotTone;
  readonly textTone?: 'warn' | 'danger' | 'muted';
}

export function stockStatusBadge(status: StockStatus, count: number | null): { label: string; tone: BadgeTone } {
  switch (status) {
    case 'in_stock':
      return { label: count !== null ? `${count} in stock` : 'In stock', tone: 'ok' };
    case 'low_stock':
      return { label: count !== null ? `Low stock (${count})` : 'Low stock', tone: 'warn' };
    case 'sold_out':
      return { label: 'Sold out', tone: 'danger' };
    case 'unentered':
      return { label: 'Stock not entered', tone: 'muted' };
  }
}

/** Dot + plain-text status descriptor matching approved Overview/Orders/Products conventions. */
export function stockStatusDisplay(status: StockStatus): StockStatusDisplay {
  switch (status) {
    case 'in_stock':
      return { label: 'In stock', dot: 'turquoise' };
    case 'low_stock':
      return { label: 'Low stock', dot: 'amber', textTone: 'warn' };
    case 'sold_out':
      return { label: 'Sold out', dot: 'red', textTone: 'danger' };
    case 'unentered':
      return { label: 'Stock not entered', dot: 'grey', textTone: 'muted' };
  }
}

export function inventoryStatusFilterLabel(status: InventoryStatusFilter): string {
  switch (status) {
    case 'all':
      return 'All stock';
    case 'in_stock':
      return 'In stock';
    case 'low_stock':
      return 'Low stock (≤3)';
    case 'sold_out':
      return 'Sold out';
    case 'unentered':
      return 'Stock not entered';
  }
}

export function formatVariantLabel(sizeLabel: string | null, colorName: string | null): string {
  if (sizeLabel && colorName) return `${sizeLabel} • ${colorName}`;
  if (sizeLabel) return sizeLabel;
  if (colorName) return colorName;
  return 'Standard option';
}

export function resolveInventoryPreviewSrc(
  item: Pick<SellerInventoryItem, 'productId' | 'thumbnail'>,
  getDemoThumbnail: ((productId: string) => string | null) | undefined,
): string | null {
  if (item.thumbnail !== null) {
    const localPreview = getLocalImagePreview(item.thumbnail.id);
    if (localPreview !== null) return localPreview;
  }
  return getDemoThumbnail?.(item.productId) ?? null;
}

/**
 * Why the switch cannot be used right now, or null when it can.
 * Mirrors the proposed server rule: listing needs an approved product in an
 * approved store. Taking a product off sale is always allowed to managers.
 */
export function listingBlockReason(item: SellerInventoryItem, canManage: boolean, storeStatus: StoreStatus): string | null {
  if (storeStatus === 'suspended') return 'This store is suspended, so listing cannot be changed.';
  if (!canManage) return 'Only an owner or manager can change whether a product is listed.';
  if (item.isListed) return null;
  if (storeStatus !== 'approved') return 'Products can be listed after MYOON approves the store.';
  if (item.moderationStatus !== 'approved') {
    return `Only approved products can be listed. This product is: ${MODERATION_LABELS[item.moderationStatus]}.`;
  }
  return null;
}
