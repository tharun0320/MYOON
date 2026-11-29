import { describe, expect, it } from 'vitest';
import { isRepositoryError } from '@myoon/contracts';
import { createFixtureStoreLocation } from './store-location';

function setup() {
  let user = 'user-a';
  const repository = createFixtureStoreLocation({ wait: () => Promise.resolve(), currentUserId: () => user });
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

describe('fixture store location (PROPOSED port, memory only)', () => {
  it('checks hours with the store contract, including overnight and overlaps', async () => {
    const { repository } = setup();
    expect(await refusal(repository.save({ landmark: '', weeklyHours: [{ isoWeekday: 1, opensAt: '9am', closesAt: '21:00' }] }))).toBe('INVALID_HOURS');
    expect(
      await refusal(
        repository.save({
          landmark: '',
          weeklyHours: [
            { isoWeekday: 1, opensAt: '18:00', closesAt: '03:00' },
            { isoWeekday: 2, opensAt: '02:00', closesAt: '10:00' },
          ],
        }),
      ),
    ).toBe('INVALID_HOURS');
    expect(await refusal(repository.save({ landmark: 'x'.repeat(101), weeklyHours: [] }))).toBe('INVALID_CONTENT');
    expect(await repository.get()).toBeNull();

    const saved = await repository.save({ landmark: ' Near the park ', weeklyHours: [{ isoWeekday: 5, opensAt: '18:00', closesAt: '01:00' }] });
    expect(saved).toEqual({ landmark: 'Near the park', weeklyHours: [{ isoWeekday: 5, opensAt: '18:00', closesAt: '01:00' }] });
    expect(await repository.get()).toEqual(saved);
  });

  it('keeps each account apart and writes nothing to browser storage', async () => {
    window.sessionStorage.clear();
    window.localStorage.clear();
    const { repository, as } = setup();
    await repository.save({ landmark: 'A', weeklyHours: [] });
    as('user-b');
    expect(await repository.get()).toBeNull();
    expect(window.sessionStorage.length).toBe(0);
    expect(window.localStorage.length).toBe(0);
  });
});
