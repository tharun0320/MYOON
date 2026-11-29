import { BUSINESS_TYPES, type ApplicationContent, type BusinessType } from '@myoon/contracts';
import { STORE_CATEGORY_IDS, type StoreCategoryId } from './domain/store-profile-repository';

/**
 * Screen 3 (Store profile) logic, kept apart from the page so it can be tested directly.
 * See docs/superpowers/specs/2026-11-16-onboarding-screen-3-store-profile-design.md.
 */

/** Same limits as the contract's `storeName` and `contactName`. */
export const STORE_NAME_MAX = 120;
export const OWNER_NAME_MAX = 100;

export interface StoreProfileValues {
  storeName: string;
  ownerName: string;
  businessType: BusinessType | '';
  categories: StoreCategoryId[];
}
export type StoreProfileField = keyof StoreProfileValues | 'logo' | 'storefront';
export type StoreProfileErrors = Partial<Record<StoreProfileField, string>>;

/** Field order on screen, so the first problem can take focus. */
export const STORE_FIELD_ORDER: readonly StoreProfileField[] = ['storeName', 'ownerName', 'businessType', 'categories', 'logo', 'storefront'];

export function valuesFromContent(content: ApplicationContent, categories: readonly StoreCategoryId[]): StoreProfileValues {
  return {
    storeName: content.storeName,
    ownerName: content.contactName,
    businessType: content.businessType,
    categories: categories.filter((id) => STORE_CATEGORY_IDS.has(id)),
  };
}

export function validateStoreProfile(values: StoreProfileValues): StoreProfileErrors {
  const errors: StoreProfileErrors = {};
  const storeName = values.storeName.trim();
  if (storeName === '') errors.storeName = 'Enter your store name.';
  else if (storeName.length > STORE_NAME_MAX) errors.storeName = `Use ${String(STORE_NAME_MAX)} characters or fewer.`;
  const ownerName = values.ownerName.trim();
  if (ownerName === '') errors.ownerName = 'Enter the store owner’s full name.';
  else if (ownerName.length > OWNER_NAME_MAX) errors.ownerName = `Use ${String(OWNER_NAME_MAX)} characters or fewer.`;
  if (values.businessType === '' || !(BUSINESS_TYPES as readonly string[]).includes(values.businessType)) {
    errors.businessType = 'Choose your business type.';
  }
  if (values.categories.length === 0) errors.categories = 'Choose at least one category.';
  return errors;
}

/**
 * The application content after this screen, changing only the three contract fields Screen 3
 * owns. The store name is the customer-facing name; it does not need to match Screen 2's legal
 * name. The owner's name goes to `contactName`, the person MYOON contacts.
 */
export function applyStoreProfile(content: ApplicationContent, values: StoreProfileValues): ApplicationContent {
  return {
    ...content,
    storeName: values.storeName.trim(),
    contactName: values.ownerName.trim(),
    businessType: values.businessType,
  };
}
