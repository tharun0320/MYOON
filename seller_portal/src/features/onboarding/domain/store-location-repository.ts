import type { StoreHour } from '@myoon/contracts';

/**
 * PROPOSED — NOT DEPLOYED. Location and hours details for Screen 4 that the deployed seller
 * application contract cannot hold:
 * - a landmark (the contract has address lines, city, state and PIN code only), and
 * - weekly opening hours, in the store contract's own `StoreHour` shape (one row per interval;
 *   `closesAt` earlier than `opensAt` runs past midnight), checked with `validateWeeklyHours`.
 *
 * No backend implements this. It is a seller-portal port only: nothing is added to
 * `@myoon/contracts`, no RPC is named, and no SQL exists. The fixture adapter keeps everything in
 * the tab's memory; every other build refuses with `not_configured`. Map coordinates are
 * deliberately absent: there is no map provider and no contract field, so none are collected.
 *
 * A real implementation needs owner decisions on: where these live before a store exists
 * (application vs a store-setup table), copying hours into `store_hours` at approval, and a map
 * provider for location pins.
 */
export const LANDMARK_MAX = 100;

export interface StoreLocationDetails {
  /** Empty when none was given. */
  readonly landmark: string;
  /** Open intervals; a day with no rows is closed. */
  readonly weeklyHours: readonly StoreHour[];
}

export interface StoreLocationRepository {
  /** The caller's saved details, or null. The server resolves the applicant from the session. */
  get(): Promise<StoreLocationDetails | null>;
  save(input: StoreLocationDetails): Promise<StoreLocationDetails>;
}
