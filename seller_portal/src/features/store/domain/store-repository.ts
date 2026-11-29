import type {
  SellerStoreDetails,
  StoreHour,
  StoreHourException,
  StoreId,
  StoreProfile,
} from '@myoon/contracts';

export interface StoreProfileUpdateInput {
  readonly expectedRevision: number;
  readonly name: string;
  readonly description?: string | null;
  readonly address: string;
  readonly contactEmail?: string | null;
  readonly contactPhone?: string | null;
  /** Nullable in `public.stores.logo_url`; pass `null` to clear. */
  readonly logoUrl?: string | null;
  /** Non-nullable in `public.stores.cover_image_url NOT NULL DEFAULT ''`; pass `''` to clear. */
  readonly coverImageUrl?: string;
}

export interface StoreHoursUpdateResult {
  readonly scheduleRevision: number;
  readonly weeklyHours: readonly StoreHour[];
}

export interface StoreExceptionSetOptions {
  readonly allowOverwrite?: boolean;
}

export interface StoreExceptionUpdateResult {
  readonly scheduleRevision: number;
  readonly exception: StoreHourException;
}

export interface StoreExceptionDeleteResult {
  readonly scheduleRevision: number;
  readonly localDate: string;
}

export interface SellerStoreRepository {
  /**
   * Fetches full store configuration details including profile, weekly hours,
   * active closures/exceptions, delivery policy, and tax profile summary.
   */
  getStore(storeId: StoreId): Promise<SellerStoreDetails>;

  /**
   * Updates boutique identity, description, address, contacts, and visual placeholders.
   * Modifying the physical address clears `location_verified`.
   */
  updateProfile(storeId: StoreId, profile: StoreProfileUpdateInput): Promise<StoreProfile>;

  /**
   * Atomically replaces the weekly operating hours schedule using compare-and-set revision.
   */
  replaceHours(
    storeId: StoreId,
    expectedRevision: number,
    hours: readonly StoreHour[]
  ): Promise<StoreHoursUpdateResult>;

  /**
   * Creates or updates a single-day closure or special hours exception using compare-and-set revision.
   */
  setException(
    storeId: StoreId,
    expectedRevision: number,
    exception: StoreHourException,
    options?: StoreExceptionSetOptions
  ): Promise<StoreExceptionUpdateResult>;

  /**
   * Deletes a date-specific closure or exception using compare-and-set revision.
   */
  deleteException(
    storeId: StoreId,
    expectedRevision: number,
    localDate: string
  ): Promise<StoreExceptionDeleteResult>;
}
