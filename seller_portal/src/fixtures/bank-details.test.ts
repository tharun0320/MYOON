import { describe, expect, it } from 'vitest';
import { isRepositoryError } from '@myoon/contracts';
import { createFixtureBankDetails } from './bank-details';

// Synthetic values only. The "real-looking" values below use a well-known public bank code
// shape with made-up digits; they are only ever refused.
const ACCOUNT = '000000123456';
const IFSC = 'ZZZZ0000001';

function setup() {
  let user = 'user-a';
  const repository = createFixtureBankDetails({ wait: () => Promise.resolve(), currentUserId: () => user });
  return {
    repository,
    as: (next: string) => {
      user = next;
    },
  };
}

async function refusal(promise: Promise<unknown>): Promise<{ code: string | undefined; message: string }> {
  try {
    await promise;
  } catch (error) {
    if (isRepositoryError(error)) return { code: error.code, message: error.message };
    throw error;
  }
  throw new Error('expected a refusal');
}

describe('fixture bank details (PROPOSED port, synthetic only, memory only)', () => {
  it('refuses anything that could be a real account, without repeating the number', async () => {
    const { repository } = setup();
    const realBank = await refusal(repository.save({ accountHolderName: 'A', accountNumber: ACCOUNT, ifsc: 'ABCD0123456' }));
    expect(realBank.code).toBe('IFSC_NOT_SYNTHETIC');
    const realNumber = await refusal(repository.save({ accountHolderName: 'A', accountNumber: '123456789012', ifsc: IFSC }));
    expect(realNumber.code).toBe('ACCOUNT_NOT_SYNTHETIC');
    expect(realNumber.message).not.toContain('123456789012');
    expect((await refusal(repository.save({ accountHolderName: 'A', accountNumber: '0000001', ifsc: IFSC }))).code).toBe('INVALID_CONTENT');
    expect((await refusal(repository.save({ accountHolderName: ' ', accountNumber: ACCOUNT, ifsc: IFSC }))).code).toBe('INVALID_CONTENT');
    expect(await repository.get()).toBeNull();
  });

  it('returns only a masked number, and keeps the saved number when none is sent', async () => {
    const { repository } = setup();
    expect((await refusal(repository.save({ accountHolderName: 'A', accountNumber: null, ifsc: IFSC }))).code).toBe('ACCOUNT_NUMBER_REQUIRED');
    const saved = await repository.save({ accountHolderName: ' Sample Owner ', accountNumber: ACCOUNT, ifsc: 'zzzz0000001' });
    expect(saved).toEqual({ accountHolderName: 'Sample Owner', maskedAccountNumber: '•••• 3456', ifsc: IFSC });
    expect(JSON.stringify(await repository.get())).not.toContain(ACCOUNT);
    expect(await repository.save({ accountHolderName: 'Renamed', accountNumber: null, ifsc: IFSC })).toEqual({
      accountHolderName: 'Renamed',
      maskedAccountNumber: '•••• 3456',
      ifsc: IFSC,
    });
  });

  it('keeps each account apart and writes nothing to browser storage', async () => {
    window.sessionStorage.clear();
    window.localStorage.clear();
    const { repository, as } = setup();
    await repository.save({ accountHolderName: 'A', accountNumber: ACCOUNT, ifsc: IFSC });
    as('user-b');
    expect(await repository.get()).toBeNull();
    expect(window.sessionStorage.length).toBe(0);
    expect(window.localStorage.length).toBe(0);
  });
});
