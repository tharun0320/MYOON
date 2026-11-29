/**
 * PROPOSED — NOT DEPLOYED. Store-profile details for Screen 3 that the deployed seller
 * application contract cannot hold:
 * - the categories a store sells (the contract's `fashionGroups` covers fashion only), and
 * - a store logo and a storefront photo (the contract has only placeholder `logoTone` /
 *   `coverTone`; no upload or storage exists).
 *
 * No backend implements this. It is a seller-portal port only: nothing is added to
 * `@myoon/contracts`, no RPC or storage bucket is named, and no SQL exists. The fixture adapter
 * keeps everything in the tab's memory; every other build refuses with `not_configured`.
 *
 * A real implementation needs owner decisions on: the official category taxonomy, a storage
 * bucket with per-store write rules, where image references live (application or a store-media
 * table), file checks (type, size, malware), and image moderation.
 */

// The category list now lives in the shared contract (v2, Step 03B) so the database checks the same ids.
import { STORE_CATEGORIES, type StoreCategoryId } from '@myoon/contracts';
export { STORE_CATEGORIES, type StoreCategoryId };
export const STORE_CATEGORY_IDS: ReadonlySet<string> = new Set(STORE_CATEGORIES.map((category) => category.id));

/** PROPOSED image rules (no existing product rule was found to reuse). */
export const STORE_IMAGE_TYPES = ['image/jpeg', 'image/png', 'image/webp'] as const;
export const STORE_IMAGE_MAX_BYTES = 5 * 1024 * 1024;

export type StoreImageSlot = 'logo' | 'storefront';

export interface StoreImage {
  /** Where the saved image can be shown from. */
  readonly url: string;
  readonly fileName: string;
}

export interface StoreProfileExtras {
  readonly categories: readonly StoreCategoryId[];
  readonly logo: StoreImage | null;
  readonly storefront: StoreImage | null;
}

/** Per image: a new file, keep what is saved, or remove it. */
export type StoreImageChange = { readonly kind: 'replace'; readonly file: File } | { readonly kind: 'keep' } | { readonly kind: 'remove' };

export interface SaveStoreProfileInput {
  readonly categories: readonly StoreCategoryId[];
  readonly logo: StoreImageChange;
  readonly storefront: StoreImageChange;
}

/** `RepositoryError.code` values these calls may return. */
export const STORE_PROFILE_ERROR_CODES = ['CATEGORY_UNKNOWN', 'IMAGE_TYPE', 'IMAGE_TOO_LARGE'] as const;

export interface StoreProfileRepository {
  /** The caller's saved extras, or null. The server resolves the applicant from the session. */
  get(): Promise<StoreProfileExtras | null>;
  save(input: SaveStoreProfileInput): Promise<StoreProfileExtras>;
}

/** Why a chosen file cannot be used, or undefined if it can. Checked on the screen and by the port. */
export function storeImageProblem(file: { type: string; size: number }): string | undefined {
  if (!(STORE_IMAGE_TYPES as readonly string[]).includes(file.type)) return 'Choose a JPG, PNG or WebP image.';
  if (file.size > STORE_IMAGE_MAX_BYTES) return 'Choose an image of 5 MB or less.';
  return undefined;
}
