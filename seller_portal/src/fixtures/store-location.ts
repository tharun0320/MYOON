import { RepositoryError, StoreHourSchema, validateWeeklyHours } from '@myoon/contracts';
import { LANDMARK_MAX, type StoreLocationDetails, type StoreLocationRepository } from '../features/onboarding/domain/store-location-repository';

/**
 * SYNTHETIC ONLY. Simulates the PROPOSED store-location port for the fixture preview. Everything
 * lives in this object's memory for the life of the tab: nothing is sent anywhere or written to
 * browser storage, and a reload forgets it. Hours are checked with the store contract's rules.
 */
function invalid(message: string, code: string): RepositoryError {
  return new RepositoryError('invalid', message, { code });
}

export function createFixtureStoreLocation(options: { wait: () => Promise<void>; currentUserId: () => string }): StoreLocationRepository {
  const byUser = new Map<string, StoreLocationDetails>();
  const copy = (details: StoreLocationDetails): StoreLocationDetails => ({ ...details, weeklyHours: details.weeklyHours.map((hour) => ({ ...hour })) });

  return {
    async get() {
      await options.wait();
      const stored = byUser.get(options.currentUserId());
      return stored === undefined ? null : copy(stored);
    },
    async save(input) {
      await options.wait();
      const landmark = input.landmark.trim();
      if (landmark.length > LANDMARK_MAX) throw invalid(`Use ${String(LANDMARK_MAX)} characters or fewer for the landmark.`, 'INVALID_CONTENT');
      if (!input.weeklyHours.every((hour) => StoreHourSchema.safeParse(hour).success)) throw invalid('Enter valid opening and closing times.', 'INVALID_HOURS');
      const check = validateWeeklyHours(input.weeklyHours);
      if (!check.valid) throw invalid(check.issues[0]?.message ?? 'These opening hours overlap.', 'INVALID_HOURS');
      const stored: StoreLocationDetails = { landmark, weeklyHours: input.weeklyHours };
      byUser.set(options.currentUserId(), copy(stored));
      return copy(stored);
    },
  };
}
