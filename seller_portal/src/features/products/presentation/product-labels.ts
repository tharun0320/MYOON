import type { ModerationStatus, ProductChangeField, SellerProductDetail, SellerProductListItem, StockSummary } from '@myoon/contracts';
import type { BadgeTone } from '../../../shared/ui/Badge';
import { pluralise } from '../../../shared/lib/format';

export const MODERATION_LABELS: Readonly<Record<ModerationStatus, string>> = {
  draft: 'Draft',
  pending_review: 'In review',
  approved: 'Approved',
  rejected: 'Changes requested',
  suspended: 'Suspended',
};

export const MODERATION_TONE: Readonly<Record<ModerationStatus, BadgeTone>> = {
  draft: 'muted',
  pending_review: 'warn',
  approved: 'ok',
  rejected: 'danger',
  suspended: 'danger',
};

export const MODERATION_DOT: Readonly<Record<ModerationStatus, 'grey' | 'amber' | 'teal' | 'red'>> = {
  draft: 'grey',
  pending_review: 'amber',
  approved: 'teal',
  rejected: 'red',
  suspended: 'red',
};

export const MODERATION_TEXT_TONE: Readonly<Partial<Record<ModerationStatus, 'teal' | 'warn' | 'danger'>>> = {
  approved: 'teal',
  pending_review: 'warn',
  rejected: 'danger',
  suspended: 'danger',
};

export const MODERATION_EXPLANATION: Readonly<Record<ModerationStatus, string>> = {
  draft: 'Only your store can see this draft. Finish the details and submit it for review.',
  pending_review: 'Waiting for MYOON to review. Editing is paused until the review is finished.',
  approved: 'Customers can see this product while it is listed. Changes to what customers see go to MYOON as a change request.',
  rejected: 'MYOON returned this product for changes. Fix the points in the review note and submit it again.',
  suspended: 'MYOON has hidden this product from customers. Editing is paused. MYOON support will explain what happens next.',
};

export const CHANGE_FIELD_LABELS: Readonly<Record<ProductChangeField, string>> = {
  name: 'Name',
  description: 'Description',
  category: 'Category',
  brand: 'Brand',
  images: 'Photos',
  variants: 'Sizes and colours',
  hsn: 'HSN code',
  sizeGuide: 'Size guide',
};

export function listingLabel(item: Pick<SellerProductListItem, 'moderationStatus' | 'isListed'>): { label: string; tone: BadgeTone } {
  if (item.moderationStatus !== 'approved') return { label: 'Hidden from customers', tone: 'muted' };
  return item.isListed ? { label: 'Listed', tone: 'ok' } : { label: 'Not listed', tone: 'muted' };
}

export function stockLabel(stock: StockSummary): { text: string; tone: BadgeTone | null } {
  if (stock.sellableRows === 0) return { text: 'No sizes added', tone: null };
  if (!stock.fullyTracked) return { text: 'Stock not entered', tone: 'warn' };
  if (stock.outOfStockRows === stock.sellableRows) return { text: 'Sold out', tone: 'danger' };
  const parts = [`${String(stock.totalUnits)} in stock`];
  if (stock.outOfStockRows > 0) parts.push(`${pluralise(stock.outOfStockRows, 'option')} sold out`);
  if (stock.lowRows > 0) parts.push(`${String(stock.lowRows)} low`);
  return { text: parts.join(', '), tone: stock.outOfStockRows > 0 || stock.lowRows > 0 ? 'warn' : null };
}

/** Display-only discount percentage computed from seller-entered MRP and selling price. */
export function discountPercent(pricePaise: number | null, originalPricePaise: number | null): number | null {
  if (pricePaise === null || originalPricePaise === null) return null;
  if (originalPricePaise <= pricePaise || originalPricePaise <= 0) return null;
  const pct = Math.round(((originalPricePaise - pricePaise) / originalPricePaise) * 100);
  return pct >= 1 ? pct : null;
}

/** Short display code for a product ID without fabricating alternate IDs. */
export function formatProductCode(productId: string): string {
  return productId.startsWith('devfx-') ? productId.slice('devfx-'.length) : productId;
}

/** Primary SKU summary from hydrated product detail. */
export function primarySkuSummary(detail: SellerProductDetail | undefined): { primary: string | null; extraCount: number } {
  if (detail === undefined) return { primary: null, extraCount: 0 };
  if (!detail.content.hasVariants) {
    return { primary: detail.content.baseSku, extraCount: 0 };
  }
  const skus = [...new Set(detail.content.variants.map((v) => v.sku).filter((s): s is string => s !== null && s !== ''))];
  return { primary: skus[0] ?? null, extraCount: Math.max(0, skus.length - 1) };
}

/** Palette for placeholder image tiles: brand-derived tints, never real photos. */
export const PLACEHOLDER_TONES = ['#B7B9E6', '#9FD9D9', '#E3C9BE', '#C9D4EA', '#D7CDE9', '#BFE3D0'] as const;
