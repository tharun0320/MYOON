import { describe, expect, it } from 'vitest';
import { SELLER_CAPABILITIES, roleHasCapabilityHint, type SellerCapability, type StoreStaffRole } from '../src';

describe('seller capability hints (proposed matrix, S0 8.2)', () => {
  it('gives an owner of an approved store every permitted capability while disabling ownership.transfer', () => {
    for (const capability of SELLER_CAPABILITIES) {
      expect(roleHasCapabilityHint('owner', capability, 'approved')).toBe(capability !== 'ownership.transfer');
    }
    expect(roleHasCapabilityHint('owner', 'ownership.transfer', 'pending')).toBe(false);
    expect(roleHasCapabilityHint('owner', 'ownership.transfer', 'suspended')).toBe(false);
  });

  it('limits staff to orders and stock', () => {
    const allowed = SELLER_CAPABILITIES.filter((c) => roleHasCapabilityHint('staff', c, 'approved'));
    expect(allowed).toEqual(['orders.view_and_advance', 'stock.adjust']);
  });

  it('keeps owner-only capabilities away from managers while allowing read-only team view', () => {
    expect(roleHasCapabilityHint('manager', 'team.view', 'approved')).toBe(true);
    expect(roleHasCapabilityHint('manager', 'team.manage', 'approved')).toBe(false);
    expect(roleHasCapabilityHint('manager', 'ownership.transfer', 'approved')).toBe(false);
    expect(roleHasCapabilityHint('manager', 'store.propose_delivery_tax', 'approved')).toBe(false);
  });

  it('blocks catalog and team mutations on suspended stores while keeping read-only team view and in-progress orders', () => {
    expect(roleHasCapabilityHint('owner', 'catalog.manage', 'suspended')).toBe(false);
    expect(roleHasCapabilityHint('owner', 'team.manage', 'suspended')).toBe(false);
    expect(roleHasCapabilityHint('owner', 'team.view', 'suspended')).toBe(true);
    expect(roleHasCapabilityHint('manager', 'team.view', 'suspended')).toBe(true);
    expect(roleHasCapabilityHint('staff', 'team.view', 'suspended')).toBe(false);
    expect(roleHasCapabilityHint('owner', 'orders.view_and_advance', 'suspended')).toBe(true);
  });

  it('gives pending stores configuration but no orders', () => {
    expect(roleHasCapabilityHint('owner', 'catalog.manage', 'pending')).toBe(true);
    expect(roleHasCapabilityHint('owner', 'orders.view_and_advance', 'pending')).toBe(false);
  });

  it('fails closed on unknown roles and capabilities', () => {
    expect(roleHasCapabilityHint('admin' as StoreStaffRole, 'stock.adjust', 'approved')).toBe(false);
    expect(roleHasCapabilityHint('owner', 'delete.everything' as SellerCapability, 'approved')).toBe(false);
  });
});
