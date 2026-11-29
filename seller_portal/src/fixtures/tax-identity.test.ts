import { describe, expect, it } from 'vitest';
import { isRepositoryError } from '@myoon/contracts';
import { createFixtureTaxIdentity } from './tax-identity';

function setup() {
  let user = 'user-a';
  const repository = createFixtureTaxIdentity({ wait: () => Promise.resolve(), currentUserId: () => user });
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

describe('fixture tax identity (PROPOSED port, synthetic only)', () => {
  it('accepts only synthetic PANs and Enrolment IDs', async () => {
    const { repository } = setup();
    expect(await refusal(repository.save({ nameAsPerPan: 'A', pan: 'ABCPE1234F', enrolmentId: '' }))).toBe('PAN_NOT_SYNTHETIC');
    expect(await refusal(repository.save({ nameAsPerPan: 'A', pan: 'ABCZE1234F', enrolmentId: '27AB1234' }))).toBe('ENROLMENT_NOT_SYNTHETIC');
    expect(await refusal(repository.save({ nameAsPerPan: 'A', pan: 'ABCZ1234F', enrolmentId: '' }))).toBe('INVALID_CONTENT');
    expect(await refusal(repository.save({ nameAsPerPan: ' ', pan: 'ABCZE1234F', enrolmentId: '' }))).toBe('INVALID_CONTENT');
    expect(await repository.get()).toBeNull();
  });

  it('returns only a masked PAN, keeps a saved PAN when none is sent, and clears', async () => {
    const { repository } = setup();
    expect(await refusal(repository.save({ nameAsPerPan: 'A', pan: null, enrolmentId: '' }))).toBe('PAN_REQUIRED');
    await repository.save({ nameAsPerPan: ' Sample Owner ', pan: 'abcze1234f', enrolmentId: 'test01' });
    expect(await repository.get()).toEqual({ nameAsPerPan: 'Sample Owner', maskedPan: '••••••234F', enrolmentId: 'TEST01' });
    await repository.save({ nameAsPerPan: 'Renamed', pan: null, enrolmentId: '' });
    expect(await repository.get()).toEqual({ nameAsPerPan: 'Renamed', maskedPan: '••••••234F', enrolmentId: '' });
    await repository.clear();
    expect(await repository.get()).toBeNull();
  });

  it('keeps each account apart and writes nothing to browser storage', async () => {
    window.sessionStorage.clear();
    window.localStorage.clear();
    const { repository, as } = setup();
    await repository.save({ nameAsPerPan: 'A', pan: 'ABCZE1234F', enrolmentId: '' });
    as('user-b');
    expect(await repository.get()).toBeNull();
    expect(window.sessionStorage.length).toBe(0);
    expect(window.localStorage.length).toBe(0);
  });
});
