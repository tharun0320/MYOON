import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { isRepositoryError } from '@myoon/contracts';
import { createFixtureStoreProfile } from './store-profile';

const png = (name: string, bytes = 10) => new File([new Uint8Array(bytes)], name, { type: 'image/png' });
const created: string[] = [];
const revoked: string[] = [];
// jsdom may not define these; keep whatever was there and put it back afterwards.
const originals = {
  create: Object.getOwnPropertyDescriptor(URL, 'createObjectURL'),
  revoke: Object.getOwnPropertyDescriptor(URL, 'revokeObjectURL'),
};
const define = (name: string, value: unknown) => {
  Object.defineProperty(URL, name, { configurable: true, writable: true, value });
};

beforeEach(() => {
  created.length = 0;
  revoked.length = 0;
  define('createObjectURL', (blob: Blob) => {
    const url = `blob:fixture/${String(created.length + 1)}-${(blob as File).name}`;
    created.push(url);
    return url;
  });
  define('revokeObjectURL', (url: string) => {
    revoked.push(url);
  });
});
afterEach(() => {
  for (const [name, descriptor] of [['createObjectURL', originals.create], ['revokeObjectURL', originals.revoke]] as const) {
    if (descriptor === undefined) Reflect.deleteProperty(URL, name);
    else Object.defineProperty(URL, name, descriptor);
  }
});

function setup() {
  let user = 'user-a';
  const repository = createFixtureStoreProfile({ wait: () => Promise.resolve(), currentUserId: () => user });
  return {
    repository,
    as: (next: string) => {
      user = next;
    },
  };
}

async function refusal(promise: Promise<unknown>): Promise<string | undefined> {
  try {
    await promise;
  } catch (error) {
    if (isRepositoryError(error)) return error.code;
    throw error;
  }
  throw new Error('expected a refusal');
}

describe('fixture store profile (PROPOSED port, memory only)', () => {
  it('refuses unknown categories and unsuitable images, keeping nothing', async () => {
    const { repository } = setup();
    expect(await refusal(repository.save({ categories: ['spaceships' as never], logo: { kind: 'keep' }, storefront: { kind: 'keep' } }))).toBe('CATEGORY_UNKNOWN');
    const gif = new File(['x'], 'a.gif', { type: 'image/gif' });
    expect(await refusal(repository.save({ categories: [], logo: { kind: 'replace', file: gif }, storefront: { kind: 'keep' } }))).toBe('IMAGE_TYPE');
    expect(await refusal(repository.save({ categories: [], logo: { kind: 'keep' }, storefront: { kind: 'replace', file: png('big.png', 5 * 1024 * 1024 + 1) } }))).toBe(
      'IMAGE_TOO_LARGE',
    );
    expect(await repository.get()).toBeNull();
  });

  it('keeps the two images independent and revokes each URL when replaced or removed', async () => {
    const { repository } = setup();
    const first = await repository.save({ categories: ['footwear', 'footwear'], logo: { kind: 'replace', file: png('logo.png') }, storefront: { kind: 'keep' } });
    expect(first).toEqual({ categories: ['footwear'], logo: { url: created[0], fileName: 'logo.png' }, storefront: null });

    const second = await repository.save({ categories: ['footwear'], logo: { kind: 'keep' }, storefront: { kind: 'replace', file: png('front.png') } });
    expect(second.logo?.url).toBe(created[0]);
    expect(second.storefront).toEqual({ url: created[1], fileName: 'front.png' });

    await repository.save({ categories: ['footwear'], logo: { kind: 'replace', file: png('logo-2.png') }, storefront: { kind: 'remove' } });
    expect(revoked).toEqual([created[0], created[1]]);
    expect(await repository.get()).toEqual({ categories: ['footwear'], logo: { url: created[2], fileName: 'logo-2.png' }, storefront: null });
  });

  it('keeps each account apart and writes nothing to browser storage', async () => {
    window.sessionStorage.clear();
    window.localStorage.clear();
    const { repository, as } = setup();
    await repository.save({ categories: ['jewellery'], logo: { kind: 'keep' }, storefront: { kind: 'keep' } });
    as('user-b');
    expect(await repository.get()).toBeNull();
    expect(window.sessionStorage.length).toBe(0);
    expect(window.localStorage.length).toBe(0);
  });
});
