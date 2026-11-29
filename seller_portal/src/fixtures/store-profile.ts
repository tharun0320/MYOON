import { RepositoryError } from '@myoon/contracts';
import {
  STORE_CATEGORY_IDS,
  storeImageProblem,
  type SaveStoreProfileInput,
  type StoreCategoryId,
  type StoreImage,
  type StoreImageChange,
  type StoreProfileExtras,
  type StoreProfileRepository,
} from '../features/onboarding/domain/store-profile-repository';

/**
 * SYNTHETIC ONLY. Simulates the PROPOSED store-profile port for the fixture preview.
 *
 * - Everything lives in this object's memory for the life of the tab: nothing is uploaded or
 *   written to browser storage, and a reload forgets it.
 * - Saved images are kept as Blobs. This adapter creates one object URL per saved image and
 *   revokes it when the image is replaced or removed, so previews never leak.
 */
interface StoredImage {
  blob: Blob;
  url: string;
  fileName: string;
}
interface Stored {
  categories: StoreCategoryId[];
  logo: StoredImage | null;
  storefront: StoredImage | null;
}

function invalid(message: string, code: string): RepositoryError {
  return new RepositoryError('invalid', message, { code });
}

const view = (image: StoredImage | null): StoreImage | null => (image === null ? null : { url: image.url, fileName: image.fileName });

export function createFixtureStoreProfile(options: { wait: () => Promise<void>; currentUserId: () => string }): StoreProfileRepository {
  const byUser = new Map<string, Stored>();
  const toView = (stored: Stored): StoreProfileExtras => ({
    categories: [...stored.categories],
    logo: view(stored.logo),
    storefront: view(stored.storefront),
  });

  const apply = (current: StoredImage | null, change: StoreImageChange): StoredImage | null => {
    if (change.kind === 'keep') return current;
    if (current !== null) URL.revokeObjectURL(current.url);
    if (change.kind === 'remove') return null;
    return { blob: change.file, url: URL.createObjectURL(change.file), fileName: change.file.name };
  };

  return {
    async get() {
      await options.wait();
      const stored = byUser.get(options.currentUserId());
      return stored === undefined ? null : toView(stored);
    },
    async save(input: SaveStoreProfileInput) {
      await options.wait();
      if (input.categories.some((id) => !STORE_CATEGORY_IDS.has(id))) throw invalid('Choose categories from the list.', 'CATEGORY_UNKNOWN');
      for (const change of [input.logo, input.storefront]) {
        if (change.kind !== 'replace') continue;
        const problem = storeImageProblem(change.file);
        if (problem !== undefined) throw invalid(problem, problem.includes('MB') ? 'IMAGE_TOO_LARGE' : 'IMAGE_TYPE');
      }
      const userId = options.currentUserId();
      const previous = byUser.get(userId) ?? { categories: [], logo: null, storefront: null };
      const next: Stored = {
        categories: [...new Set(input.categories)],
        logo: apply(previous.logo, input.logo),
        storefront: apply(previous.storefront, input.storefront),
      };
      byUser.set(userId, next);
      return toView(next);
    },
  };
}
