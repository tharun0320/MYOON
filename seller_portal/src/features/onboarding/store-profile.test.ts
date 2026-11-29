import { describe, expect, it } from 'vitest';
import { EMPTY_APPLICATION_CONTENT } from '@myoon/contracts';
import { storeImageProblem } from './domain/store-profile-repository';
import { applyStoreProfile, validateStoreProfile, valuesFromContent, type StoreProfileValues } from './store-profile';

const values = (overrides: Partial<StoreProfileValues> = {}): StoreProfileValues => ({
  storeName: 'Store',
  ownerName: 'Owner',
  businessType: 'other',
  categories: ['footwear'],
  ...overrides,
});

describe('Screen 3 store profile rules', () => {
  it('requires a name, an owner, a business type and a category, within the contract limits', () => {
    expect(validateStoreProfile(values())).toEqual({});
    expect(Object.keys(validateStoreProfile(values({ storeName: ' ', ownerName: '', businessType: '', categories: [] })))).toEqual([
      'storeName',
      'ownerName',
      'businessType',
      'categories',
    ]);
    expect(validateStoreProfile(values({ storeName: 'x'.repeat(121) })).storeName).toMatch(/120/);
    expect(validateStoreProfile(values({ ownerName: 'x'.repeat(101) })).ownerName).toMatch(/100/);
  });

  it('changes only the three contract fields it owns', () => {
    const before = { ...EMPTY_APPLICATION_CONTENT, legalName: 'Legal Name Pvt Ltd', fashionGroups: ['menswear' as const], description: 'Kept' };
    const after = applyStoreProfile(before, values({ storeName: '  Customer Name  ', ownerName: ' Owner ', businessType: 'llp' }));
    expect(after).toEqual({ ...before, storeName: 'Customer Name', contactName: 'Owner', businessType: 'llp' });
  });

  it('reads saved values and drops unknown category ids', () => {
    const content = { ...EMPTY_APPLICATION_CONTENT, storeName: 'S', contactName: 'O', businessType: 'partnership' as const };
    expect(valuesFromContent(content, ['footwear', 'not-a-category' as never])).toEqual({
      storeName: 'S',
      ownerName: 'O',
      businessType: 'partnership',
      categories: ['footwear'],
    });
  });

  it('accepts JPG, PNG and WebP up to 5 MB', () => {
    expect(storeImageProblem({ type: 'image/jpeg', size: 10 })).toBeUndefined();
    expect(storeImageProblem({ type: 'image/webp', size: 5 * 1024 * 1024 })).toBeUndefined();
    expect(storeImageProblem({ type: 'image/gif', size: 10 })).toMatch(/JPG, PNG or WebP/);
    expect(storeImageProblem({ type: 'image/png', size: 5 * 1024 * 1024 + 1 })).toMatch(/5 MB/);
  });
});
