import { describe, expect, it } from 'vitest';
import type { ModerationStatus, SellerInventoryItem } from '@myoon/contracts';
import {
  formatVariantLabel,
  listingBlockReason,
  inventoryStatusFilterLabel,
  stockStatusBadge,
  stockStatusDisplay,
} from './inventory-labels';

describe('inventory-labels', () => {
  it('formats stock badges accurately', () => {
    expect(stockStatusBadge('in_stock', 10)).toEqual({ label: '10 in stock', tone: 'ok' });
    expect(stockStatusBadge('low_stock', 2)).toEqual({ label: 'Low stock (2)', tone: 'warn' });
    expect(stockStatusBadge('sold_out', 0)).toEqual({ label: 'Sold out', tone: 'danger' });
    expect(stockStatusBadge('unentered', null)).toEqual({ label: 'Stock not entered', tone: 'muted' });
  });

  it('formats dot-and-plain-text status indicators cleanly', () => {
    expect(stockStatusDisplay('in_stock')).toEqual({ label: 'In stock', dot: 'turquoise' });
    expect(stockStatusDisplay('low_stock')).toEqual({ label: 'Low stock', dot: 'amber', textTone: 'warn' });
    expect(stockStatusDisplay('sold_out')).toEqual({ label: 'Sold out', dot: 'red', textTone: 'danger' });
    expect(stockStatusDisplay('unentered')).toEqual({ label: 'Stock not entered', dot: 'grey', textTone: 'muted' });
  });

  it('formats filter option labels', () => {
    expect(inventoryStatusFilterLabel('all')).toBe('All stock');
    expect(inventoryStatusFilterLabel('low_stock')).toBe('Low stock (≤3)');
    expect(inventoryStatusFilterLabel('sold_out')).toBe('Sold out');
    expect(inventoryStatusFilterLabel('unentered')).toBe('Stock not entered');
  });

  it('formats variant combinations', () => {
    expect(formatVariantLabel('L', 'Indigo')).toBe('L • Indigo');
    expect(formatVariantLabel('M', null)).toBe('M');
    expect(formatVariantLabel(null, 'Emerald')).toBe('Emerald');
    expect(formatVariantLabel(null, null)).toBe('Standard option');
  });
});

describe('listingBlockReason (D2 presentation rule)', () => {
  const item = (moderationStatus: ModerationStatus, isListed = false) => ({ moderationStatus, isListed }) as SellerInventoryItem;

  it('allows listing only an approved product in an approved store', () => {
    expect(listingBlockReason(item('approved'), true, 'approved')).toBeNull();
    for (const status of ['draft', 'pending_review', 'rejected', 'suspended'] as const) {
      expect(listingBlockReason(item(status), true, 'approved')).toMatch(/only approved products can be listed/i);
    }
    expect(listingBlockReason(item('approved'), true, 'pending')).toMatch(/after MYOON approves the store/i);
    expect(listingBlockReason(item('approved'), true, 'draft')).toMatch(/after MYOON approves the store/i);
  });

  it('always lets a manager take a listed product off sale, except in a suspended store', () => {
    expect(listingBlockReason(item('suspended', true), true, 'approved')).toBeNull();
    expect(listingBlockReason(item('approved', true), true, 'suspended')).toMatch(/suspended/i);
  });

  it('blocks roles without the offers capability', () => {
    expect(listingBlockReason(item('approved', true), false, 'approved')).toMatch(/owner or manager/i);
  });
});
