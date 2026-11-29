import {
  RepositoryError,
  SellerStoreDetailsSchema,
  StoreHourExceptionSchema,
  StoreHourSchema,
  StoreProfileSchema,
  getLocalDateInTimeZone,
  validateWeeklyHours,
  type SellerStoreDetails,
  type StoreHour,
  type StoreHourException,
  type StoreId,
  type StoreProfile,
  type StoreStaffRole,
} from '@myoon/contracts';
import type {
  SellerStoreRepository,
  StoreExceptionDeleteResult,
  StoreExceptionSetOptions,
  StoreExceptionUpdateResult,
  StoreHoursUpdateResult,
  StoreProfileUpdateInput,
} from '../features/store/domain/store-repository';
import type { FixturePersona } from './data';
import { createInitialStoreSeeds } from './store-seed';

export interface StoreAccess {
  getPersona(): FixturePersona | null;
  getScenario(): 'ready' | 'empty' | 'error' | 'slow';
  delay(): Promise<void>;
  now?: () => Date;
  onStoreMutated?: (storeId: StoreId) => void;
  getMemberships?: (userId: string) => readonly { storeId: string; role: 'owner' | 'manager' | 'staff' }[];
}

const RESTRICTED_PROFILE_KEYS = ['status', 'isVerified', 'locationVerified', 'isDemo', 'id', 'timeZone'] as const;

function cloneStoreDetails(details: SellerStoreDetails): SellerStoreDetails {
  return SellerStoreDetailsSchema.parse({
    ...details,
    profile: { ...details.profile, fashionGroups: [...details.profile.fashionGroups] },
    weeklyHours: details.weeklyHours.map((h) => ({ ...h })),
    exceptions: details.exceptions.map((e) => ({ ...e })),
    deliveryPolicy: details.deliveryPolicy ? { ...details.deliveryPolicy, samplePincodes: [...details.deliveryPolicy.samplePincodes] } : null,
    taxProfile: details.taxProfile ? { ...details.taxProfile } : null,
  });
}

export interface FixtureStoreBackend {
  readonly repository: SellerStoreRepository;
  getLiveStore(storeId: StoreId): SellerStoreDetails | undefined;
  hasScheduleMutated(storeId: StoreId): boolean;
}

export function createFixtureStoreBackend(access: StoreAccess): FixtureStoreBackend {
  const clock = access.now ?? (() => new Date());
  const storeMap = createInitialStoreSeeds(clock());
  const scheduleMutatedStores = new Set<string>();

  function requireStore(storeId: StoreId): { store: SellerStoreDetails; role: StoreStaffRole } {
    const persona = access.getPersona();
    if (persona === null) {
      throw new RepositoryError('unauthenticated', 'Signed out. Sign in to view store settings.');
    }
    const membership = (access.getMemberships ? access.getMemberships(persona.userId) : persona.memberships).find(
      (m) => m.storeId === storeId,
    );
    const store = storeMap.get(storeId);
    if (membership === undefined || store === undefined) {
      throw new RepositoryError('not_found', 'Store not found.');
    }
    return { store, role: membership.role };
  }

  function requireAuthorizedEditor(storeId: StoreId): { persona: FixturePersona; store: SellerStoreDetails } {
    const persona = access.getPersona();
    if (persona === null) {
      throw new RepositoryError('unauthenticated', 'Signed out. Sign in to edit store settings.');
    }
    const membership = (access.getMemberships ? access.getMemberships(persona.userId) : persona.memberships).find(
      (m) => m.storeId === storeId,
    );
    const store = storeMap.get(storeId);
    if (membership === undefined || store === undefined) {
      throw new RepositoryError('not_found', 'Store not found.');
    }
    if (membership.role === 'staff') {
      throw new RepositoryError(
        'unauthorised',
        'Staff members have read-only access to store settings.',
        { sqlState: '42501' }
      );
    }
    if (store.profile.status === 'suspended') {
      throw new RepositoryError(
        'business_rule',
        'Store is suspended. Modifications to store settings are disabled.',
        { sqlState: '42501' }
      );
    }
    return { persona, store };
  }

  function assertProfileRevision(store: SellerStoreDetails, expectedRevision: number): void {
    if (store.profile.revision !== expectedRevision) {
      throw new RepositoryError(
        'conflict',
        `This store profile was updated elsewhere (current revision v${String(store.profile.revision)}). Review the latest values and retry.`,
        { code: 'REVISION_MISMATCH', retryable: false }
      );
    }
  }

  function assertScheduleRevision(store: SellerStoreDetails, expectedRevision: number): void {
    if (store.scheduleRevision !== expectedRevision) {
      throw new RepositoryError(
        'conflict',
        `Operating hours or closures changed elsewhere (current revision v${String(store.scheduleRevision)}). Review the latest schedule and retry.`,
        { code: 'REVISION_MISMATCH', retryable: false }
      );
    }
  }

  const repository: SellerStoreRepository = {
    async getStore(storeId: StoreId): Promise<SellerStoreDetails> {
      await access.delay();
      if (access.getScenario() === 'error') {
        throw new RepositoryError('unreachable', 'Failed to connect to store configuration service.');
      }
      const { store, role } = requireStore(storeId);
      const details = cloneStoreDetails(store);
      // Business and tax details are for owners and managers only (Phase 6); staff never receive them.
      return role === 'staff' ? { ...details, taxProfile: null } : details;
    },

    async updateProfile(storeId: StoreId, profileInput: StoreProfileUpdateInput): Promise<StoreProfile> {
      await access.delay();
      if (access.getScenario() === 'error') {
        throw new RepositoryError('unreachable', 'Failed to update store profile.');
      }
      const { store } = requireAuthorizedEditor(storeId);

      // Sellers may never supply platform verification or approval flags directly
      const rawRecord = profileInput as unknown as Record<string, unknown>;
      for (const restrictedKey of RESTRICTED_PROFILE_KEYS) {
        if (restrictedKey in rawRecord && rawRecord[restrictedKey] !== undefined) {
          throw new RepositoryError(
            'unauthorised',
            `Platform-managed field "${restrictedKey}" cannot be modified by sellers.`,
            { sqlState: '42501' }
          );
        }
      }

      assertProfileRevision(store, profileInput.expectedRevision);

      const trimmedAddress = profileInput.address.trim();
      if (!trimmedAddress) {
        throw new RepositoryError('invalid', 'Physical boutique address is required.');
      }

      const normalizedEmail = profileInput.contactEmail === undefined
        ? store.profile.contactEmail
        : profileInput.contactEmail?.trim() || null;
      const normalizedPhone = profileInput.contactPhone === undefined
        ? store.profile.contactPhone
        : profileInput.contactPhone?.trim() || null;

      // Respect SQL nullability: logo_url nullable (null clears), cover_image_url NOT NULL DEFAULT ''
      const nextLogoUrl = profileInput.logoUrl !== undefined ? (profileInput.logoUrl || null) : store.profile.logoUrl;
      const nextCoverImageUrl =
        profileInput.coverImageUrl !== undefined ? (profileInput.coverImageUrl ?? '') : store.profile.coverImageUrl;

      const addressChanged = trimmedAddress !== store.profile.address.trim();
      const updatedProfileCandidate: StoreProfile = {
        ...store.profile,
        name: profileInput.name.trim(),
        description:
          profileInput.description === undefined
            ? store.profile.description
            : profileInput.description?.trim() || null,
        address: trimmedAddress,
        contactEmail: normalizedEmail,
        contactPhone: normalizedPhone,
        logoUrl: nextLogoUrl,
        coverImageUrl: nextCoverImageUrl,
        locationVerified: addressChanged ? false : store.profile.locationVerified,
        updatedAt: clock().toISOString(),
        revision: store.profile.revision + 1,
      };

      const validation = StoreProfileSchema.safeParse(updatedProfileCandidate);
      if (!validation.success) {
        const firstIssue = validation.error.issues[0];
        throw new RepositoryError('invalid', firstIssue?.message ?? 'Invalid store profile details.');
      }

      store.profile = validation.data;
      access.onStoreMutated?.(storeId);
      return { ...validation.data, fashionGroups: [...validation.data.fashionGroups] };
    },

    async replaceHours(
      storeId: StoreId,
      expectedRevision: number,
      hours: readonly StoreHour[]
    ): Promise<StoreHoursUpdateResult> {
      await access.delay();
      if (access.getScenario() === 'error') {
        throw new RepositoryError('unreachable', 'Failed to update store hours.');
      }
      const { store } = requireAuthorizedEditor(storeId);
      assertScheduleRevision(store, expectedRevision);

      const parsedHours: StoreHour[] = [];
      for (const h of hours) {
        const res = StoreHourSchema.safeParse(h);
        if (!res.success) {
          throw new RepositoryError('invalid', res.error.issues[0]?.message ?? 'Invalid operating hours interval.');
        }
        parsedHours.push({
          isoWeekday: res.data.isoWeekday,
          opensAt: res.data.opensAt.slice(0, 5),
          closesAt: res.data.closesAt.slice(0, 5),
        });
      }

      const scheduleValidation = validateWeeklyHours(parsedHours);
      if (!scheduleValidation.valid) {
        throw new RepositoryError(
          'invalid',
          scheduleValidation.issues[0]?.message ?? 'Weekly schedule contains invalid or overlapping intervals.'
        );
      }

      const sortedHours = [...parsedHours].sort(
        (a, b) => a.isoWeekday - b.isoWeekday || a.opensAt.localeCompare(b.opensAt)
      );

      store.weeklyHours = sortedHours;
      store.scheduleRevision += 1;
      scheduleMutatedStores.add(storeId);
      access.onStoreMutated?.(storeId);

      return {
        scheduleRevision: store.scheduleRevision,
        weeklyHours: sortedHours.map((h) => ({ ...h })),
      };
    },

    async setException(
      storeId: StoreId,
      expectedRevision: number,
      exception: StoreHourException,
      options?: StoreExceptionSetOptions
    ): Promise<StoreExceptionUpdateResult> {
      await access.delay();
      if (access.getScenario() === 'error') {
        throw new RepositoryError('unreachable', 'Failed to save closure exception.');
      }
      const { store } = requireAuthorizedEditor(storeId);
      assertScheduleRevision(store, expectedRevision);

      const parsed = StoreHourExceptionSchema.safeParse(exception);
      if (!parsed.success) {
        throw new RepositoryError('invalid', parsed.error.issues[0]?.message ?? 'Invalid closure exception.');
      }

      const todayLocal = getLocalDateInTimeZone(clock(), store.profile.timeZone);
      if (parsed.data.localDate < todayLocal) {
        throw new RepositoryError(
          'invalid',
          `Cannot schedule or backdate an exception in the past (before ${todayLocal} in ${store.profile.timeZone}).`
        );
      }

      const alreadyExists = store.exceptions.some((e) => e.localDate === parsed.data.localDate);
      if (alreadyExists && options?.allowOverwrite !== true) {
        throw new RepositoryError(
          'conflict',
          `An exception already exists on ${parsed.data.localDate}. Confirm replacement or edit the existing entry.`,
          { code: 'DUPLICATE_DATE', retryable: false }
        );
      }

      const normalizedException: StoreHourException = parsed.data.isClosed
        ? {
            localDate: parsed.data.localDate,
            isClosed: true,
            opensAt: null,
            closesAt: null,
            reason: parsed.data.reason ?? null,
          }
        : {
            localDate: parsed.data.localDate,
            isClosed: false,
            opensAt: parsed.data.opensAt?.slice(0, 5) ?? null,
            closesAt: parsed.data.closesAt?.slice(0, 5) ?? null,
            reason: parsed.data.reason ?? null,
          };

      const filtered = store.exceptions.filter((e) => e.localDate !== normalizedException.localDate);
      filtered.push(normalizedException);
      filtered.sort((a, b) => a.localDate.localeCompare(b.localDate));
      store.exceptions = filtered;
      store.scheduleRevision += 1;
      scheduleMutatedStores.add(storeId);
      access.onStoreMutated?.(storeId);

      return {
        scheduleRevision: store.scheduleRevision,
        exception: { ...normalizedException },
      };
    },

    async deleteException(
      storeId: StoreId,
      expectedRevision: number,
      localDate: string
    ): Promise<StoreExceptionDeleteResult> {
      await access.delay();
      if (access.getScenario() === 'error') {
        throw new RepositoryError('unreachable', 'Failed to delete closure exception.');
      }
      const { store } = requireAuthorizedEditor(storeId);
      assertScheduleRevision(store, expectedRevision);

      const exists = store.exceptions.some((e) => e.localDate === localDate);
      if (!exists) {
        throw new RepositoryError('not_found', `No scheduled exception found on ${localDate}.`);
      }

      store.exceptions = store.exceptions.filter((e) => e.localDate !== localDate);
      store.scheduleRevision += 1;
      scheduleMutatedStores.add(storeId);
      access.onStoreMutated?.(storeId);

      return {
        scheduleRevision: store.scheduleRevision,
        localDate,
      };
    },
  };

  return {
    repository,
    getLiveStore: (storeId) => storeMap.get(storeId),
    hasScheduleMutated: (storeId) => scheduleMutatedStores.has(storeId),
  };
}

export function createFixtureStoreRepository(access: StoreAccess): SellerStoreRepository {
  return createFixtureStoreBackend(access).repository;
}
