import { describe, expect, it } from 'vitest';
import { addDaysToLocalDate, evaluateStoreOpenState, getLocalDateInTimeZone, type StoreId } from '@myoon/contracts';
import { createFixtureRepositories } from '.';
import { createFixtureStoreRepository } from './store';
import { FIXTURE_PERSONAS, FIXTURE_STORES, type FixturePersona } from './data';

const ownerPersona = FIXTURE_PERSONAS.find((p) => p.id === 'owner-multi');
const staffPersona = FIXTURE_PERSONAS.find((p) => p.id === 'staff-single');
if (!ownerPersona || !staffPersona) {
  throw new Error('Missing fixture personas');
}
const defaultOwner: FixturePersona = ownerPersona;
const defaultStaff: FixturePersona = staffPersona;

// Fixed deterministic instant: Friday 2026-11-13 12:30:00 IST (07:00:00Z)
const FIXED_NOW = new Date('2026-11-13T07:00:00Z');
const TODAY_IST = getLocalDateInTimeZone(FIXED_NOW, 'Asia/Kolkata'); // 2026-11-13
const TOMORROW_IST = addDaysToLocalDate(TODAY_IST, 1);
const NEXT_WEEK_IST = addDaysToLocalDate(TODAY_IST, 7);

describe('Fixture Store Repository (Stage S1B-4A)', () => {
  function makeRepo(persona: FixturePersona = defaultOwner, now: () => Date = () => FIXED_NOW) {
    const currentPersona = persona;
    return createFixtureStoreRepository({
      getPersona: () => currentPersona,
      getScenario: () => 'ready',
      delay: () => Promise.resolve(),
      now,
    });
  }

  it('retrieves store details for authorized owners and managers', async () => {
    const repo = makeRepo(defaultOwner);
    const store = await repo.getStore('devfx-indigo-loom' as StoreId);

    expect(store.profile.id).toBe('devfx-indigo-loom');
    expect(store.profile.name).toBe('Indigo Loom Studio');
    expect(store.profile.revision).toBe(1);
    expect(store.scheduleRevision).toBe(1);
    expect(store.profile.isVerified).toBe(true);
    expect(store.profile.locationVerified).toBe(true);
    expect(store.weeklyHours.length).toBeGreaterThan(0);
    expect(store.deliveryPolicy?.status).toBe('ACTIVE');
    expect(store.taxProfile?.verificationStatus).toBe('verified');

    // Manager on devfx-kora-threads can update profile and schedule
    const managerStore = await repo.getStore('devfx-kora-threads' as StoreId);
    const updatedKora = await repo.updateProfile('devfx-kora-threads' as StoreId, {
      expectedRevision: managerStore.profile.revision,
      name: 'Kora Threads Updated',
      address: managerStore.profile.address,
    });
    expect(updatedKora.name).toBe('Kora Threads Updated');
    expect(updatedKora.locationVerified).toBe(false);
    expect(updatedKora.revision).toBe(2);
  });

  it('updates store profile, resets location_verified on address change, and preserves it otherwise', async () => {
    const repo = makeRepo(defaultOwner);
    const initial = await repo.getStore('devfx-indigo-loom' as StoreId);
    expect(initial.profile.locationVerified).toBe(true);

    // Unchanged address preserves locationVerified
    const sameAddress = await repo.updateProfile('devfx-indigo-loom' as StoreId, {
      expectedRevision: initial.profile.revision,
      name: 'Indigo Loom Renamed',
      address: initial.profile.address,
      description: 'Brand new description',
    });
    expect(sameAddress.locationVerified).toBe(true);
    expect(sameAddress.revision).toBe(2);

    // Changed address resets locationVerified = false
    const changedAddress = await repo.updateProfile('devfx-indigo-loom' as StoreId, {
      expectedRevision: sameAddress.revision,
      name: 'Indigo Loom Boutique & Workshop',
      address: '99 Brand New Workshop Road, Test Nagar, Chennai',
      description: 'Handcrafted textiles with natural dyes.',
      contactEmail: 'workshop@indigoloom.invalid',
      contactPhone: '+91 98765 00000',
    });

    expect(changedAddress.name).toBe('Indigo Loom Boutique & Workshop');
    expect(changedAddress.locationVerified).toBe(false);
    expect(changedAddress.revision).toBe(3);

    const refetched = await repo.getStore('devfx-indigo-loom' as StoreId);
    expect(refetched.profile.locationVerified).toBe(false);
    // Global FIXTURE_STORES constant must never be mutated
    expect(FIXTURE_STORES.find((s) => s.id === 'devfx-indigo-loom')?.address.startsWith('Fixture address')).toBe(true);
  });

  it('allows clearing logoUrl to null and coverImageUrl to empty string while rejecting verification tampering and bad contacts', async () => {
    const repo = makeRepo(defaultOwner);
    const initial = await repo.getStore('devfx-indigo-loom' as StoreId);

    const cleared = await repo.updateProfile('devfx-indigo-loom' as StoreId, {
      expectedRevision: initial.profile.revision,
      name: initial.profile.name,
      address: initial.profile.address,
      logoUrl: null,
      coverImageUrl: '',
    });
    expect(cleared.logoUrl).toBeNull();
    expect(cleared.coverImageUrl).toBe('');

    // Reject seller-supplied platform verification or approval flags
    const tamperedPayload = {
      expectedRevision: cleared.revision,
      name: initial.profile.name,
      address: initial.profile.address,
      isVerified: false,
      locationVerified: true,
      status: 'pending',
    };
    await expect(
      repo.updateProfile('devfx-indigo-loom' as StoreId, tamperedPayload)
    ).rejects.toMatchObject({ kind: 'unauthorised' });

    // Reject invalid email & phone
    await expect(
      repo.updateProfile('devfx-indigo-loom' as StoreId, {
        expectedRevision: cleared.revision,
        name: initial.profile.name,
        address: initial.profile.address,
        contactEmail: 'invalid-email',
      })
    ).rejects.toMatchObject({ kind: 'invalid' });

    await expect(
      repo.updateProfile('devfx-indigo-loom' as StoreId, {
        expectedRevision: cleared.revision,
        name: initial.profile.name,
        address: initial.profile.address,
        contactPhone: 'not-a-phone',
      })
    ).rejects.toMatchObject({ kind: 'invalid' });
  });

  it('replaces weekly operating hours including 18:00-02:00 and multi-interval days, and rejects equal times and overlaps', async () => {
    const repo = makeRepo(defaultOwner);
    const initial = await repo.getStore('devfx-indigo-loom' as StoreId);

    const newHours = [
      { isoWeekday: 1, opensAt: '09:00', closesAt: '13:00' },
      { isoWeekday: 1, opensAt: '16:00', closesAt: '21:00' },
      { isoWeekday: 5, opensAt: '18:00', closesAt: '02:00' }, // overnight
    ];

    const saved = await repo.replaceHours('devfx-indigo-loom' as StoreId, initial.scheduleRevision, newHours);
    expect(saved.weeklyHours).toHaveLength(3);
    expect(saved.scheduleRevision).toBe(2);

    const refetched = await repo.getStore('devfx-indigo-loom' as StoreId);
    expect(refetched.weeklyHours).toEqual(newHours);

    // Reject equal open/close times
    await expect(
      repo.replaceHours('devfx-indigo-loom' as StoreId, saved.scheduleRevision, [
        { isoWeekday: 1, opensAt: '10:00', closesAt: '10:00' },
      ])
    ).rejects.toMatchObject({ kind: 'invalid' });

    // Reject Sunday -> Monday overnight crossover overlap
    await expect(
      repo.replaceHours('devfx-indigo-loom' as StoreId, saved.scheduleRevision, [
        { isoWeekday: 7, opensAt: '18:00', closesAt: '02:00' },
        { isoWeekday: 1, opensAt: '01:00', closesAt: '12:00' },
      ])
    ).rejects.toMatchObject({ kind: 'invalid' });
  });

  it('adds, edits, protects duplicates, rejects past dates, and deletes temporary closures', async () => {
    const repo = makeRepo(defaultOwner);
    const initial = await repo.getStore('devfx-indigo-loom' as StoreId);

    // Reject past date before 2026-11-13
    await expect(
      repo.setException('devfx-indigo-loom' as StoreId, initial.scheduleRevision, {
        localDate: '2026-11-12',
        isClosed: true,
        reason: 'Yesterday',
      })
    ).rejects.toMatchObject({ kind: 'invalid' });

    // Add future closure
    const created = await repo.setException('devfx-indigo-loom' as StoreId, initial.scheduleRevision, {
      localDate: NEXT_WEEK_IST,
      isClosed: true,
      reason: 'Festival Holiday Closure',
    });
    expect(created.scheduleRevision).toBe(2);

    // Reject duplicate date without allowOverwrite
    await expect(
      repo.setException('devfx-indigo-loom' as StoreId, created.scheduleRevision, {
        localDate: NEXT_WEEK_IST,
        isClosed: false,
        opensAt: '12:00',
        closesAt: '18:00',
        reason: 'Accidental overwrite',
      })
    ).rejects.toMatchObject({ kind: 'conflict', code: 'DUPLICATE_DATE' });

    // Explicit overwrite / edit succeeds
    const edited = await repo.setException(
      'devfx-indigo-loom' as StoreId,
      created.scheduleRevision,
      {
        localDate: NEXT_WEEK_IST,
        isClosed: false,
        opensAt: '12:00',
        closesAt: '18:00',
        reason: 'Edited Holiday Special Hours',
      },
      { allowOverwrite: true }
    );
    expect(edited.exception.opensAt).toBe('12:00');
    expect(edited.scheduleRevision).toBe(3);

    // Delete exception
    const deleted = await repo.deleteException('devfx-indigo-loom' as StoreId, edited.scheduleRevision, NEXT_WEEK_IST);
    expect(deleted.scheduleRevision).toBe(4);
    const details = await repo.getStore('devfx-indigo-loom' as StoreId);
    expect(details.exceptions.some((e) => e.localDate === NEXT_WEEK_IST)).toBe(false);
  });

  it('detects revision conflicts on profile, hours, and closures without losing previously saved values', async () => {
    const repo = makeRepo(defaultOwner);
    const initial = await repo.getStore('devfx-indigo-loom' as StoreId);

    // Profile conflict
    const p1 = await repo.updateProfile('devfx-indigo-loom' as StoreId, {
      expectedRevision: initial.profile.revision,
      name: 'First Concurrent Save',
      address: initial.profile.address,
    });
    await expect(
      repo.updateProfile('devfx-indigo-loom' as StoreId, {
        expectedRevision: initial.profile.revision, // stale revision 1
        name: 'Stale Overwrite Attempt',
        address: initial.profile.address,
      })
    ).rejects.toMatchObject({ kind: 'conflict', code: 'REVISION_MISMATCH' });
    expect((await repo.getStore('devfx-indigo-loom' as StoreId)).profile.name).toBe('First Concurrent Save');
    expect(p1.revision).toBe(2);

    // Weekly hours conflict
    const h1 = await repo.replaceHours('devfx-indigo-loom' as StoreId, initial.scheduleRevision, [
      { isoWeekday: 1, opensAt: '10:00', closesAt: '20:00' },
    ]);
    await expect(
      repo.replaceHours('devfx-indigo-loom' as StoreId, initial.scheduleRevision, [
        { isoWeekday: 1, opensAt: '08:00', closesAt: '18:00' },
      ])
    ).rejects.toMatchObject({ kind: 'conflict', code: 'REVISION_MISMATCH' });

    // Exception set & delete conflict
    await expect(
      repo.setException('devfx-indigo-loom' as StoreId, initial.scheduleRevision, {
        localDate: TOMORROW_IST,
        isClosed: true,
        reason: 'Stale Add',
      })
    ).rejects.toMatchObject({ kind: 'conflict', code: 'REVISION_MISMATCH' });

    const ex = await repo.setException('devfx-indigo-loom' as StoreId, h1.scheduleRevision, {
      localDate: TOMORROW_IST,
      isClosed: true,
      reason: 'Fresh Add',
    });
    await expect(
      repo.deleteException('devfx-indigo-loom' as StoreId, h1.scheduleRevision, TOMORROW_IST)
    ).rejects.toMatchObject({ kind: 'conflict', code: 'REVISION_MISMATCH' });
    await expect(
      repo.deleteException('devfx-indigo-loom' as StoreId, ex.scheduleRevision, TOMORROW_IST)
    ).resolves.toMatchObject({ localDate: TOMORROW_IST });
  });

  it('synchronizes dashboard availability and profile updates cleanly with deterministic timezones', async () => {
    let simulatedNow = new Date('2026-11-13T12:30:00Z'); // 18:00 IST Friday
    const repositories = createFixtureRepositories({ latencyMs: 0, now: () => simulatedNow });
    await repositories.fixtureControls?.startSession('owner-multi');

    // Initial Friday 18:00 IST -> open (10:30-21:00)
    const initialDash = await repositories.dashboard.getSummary('devfx-indigo-loom' as StoreId);
    expect(initialDash.openState.isOpenNow).toBe(true);

    // Update profile name -> synced on dashboard and switcher context
    const storeDetails = await repositories.store.getStore('devfx-indigo-loom' as StoreId);
    await repositories.store.updateProfile('devfx-indigo-loom' as StoreId, {
      expectedRevision: storeDetails.profile.revision,
      name: 'Indigo Synced Studio',
      address: storeDetails.profile.address,
    });
    const updatedDash = await repositories.dashboard.getSummary('devfx-indigo-loom' as StoreId);
    expect(updatedDash.store.name).toBe('Indigo Synced Studio');

    // Add today's closure -> dashboard flips immediately to Closed now with reason
    await repositories.store.setException('devfx-indigo-loom' as StoreId, storeDetails.scheduleRevision, {
      localDate: '2026-11-13',
      isClosed: true,
      reason: 'Emergency Maintenance',
    });
    const closedDash = await repositories.dashboard.getSummary('devfx-indigo-loom' as StoreId);
    expect(closedDash.openState.isOpenNow).toBe(false);
    expect(closedDash.openState.exceptionNote).toBe('Emergency Maintenance');

    // Sunday overnight schedule crossing into Monday 01:30 IST
    const removed = await repositories.store.deleteException(
      'devfx-indigo-loom' as StoreId,
      storeDetails.scheduleRevision + 1,
      '2026-11-13'
    );
    await repositories.store.replaceHours('devfx-indigo-loom' as StoreId, removed.scheduleRevision, [
      { isoWeekday: 7, opensAt: '18:00', closesAt: '02:00' },
    ]);
    // 2026-11-15T20:00:00Z is Monday 2026-11-16 01:30:00 IST.
    // While seeded Diwali closure (Sunday 2026-11-15) exists, yesterday's exception blocks overnight continuation.
    simulatedNow = new Date('2026-11-15T20:00:00Z');
    const holidayBlockedDash = await repositories.dashboard.getSummary('devfx-indigo-loom' as StoreId);
    expect(holidayBlockedDash.openState.isOpenNow).toBe(false);

    // Deleting Sunday 2026-11-15 closure restores Sunday's 18:00-02:00 overnight continuation into Monday 01:30 IST
    await repositories.store.deleteException(
      'devfx-indigo-loom' as StoreId,
      removed.scheduleRevision + 1,
      '2026-11-15'
    );
    const overnightDash = await repositories.dashboard.getSummary('devfx-indigo-loom' as StoreId);
    expect(overnightDash.openState.isOpenNow).toBe(true);
    expect(evaluateStoreOpenState({
      timeZone: 'Asia/Kolkata',
      weeklyHours: [],
      exceptions: [],
      at: simulatedNow,
    }).state).toBe('unknown');
  });

  it('returns the business and tax summary to owners and managers only, never to staff', async () => {
    expect((await makeRepo(defaultOwner).getStore('devfx-indigo-loom' as StoreId)).taxProfile).not.toBeNull();
    const staffView = await makeRepo(defaultStaff).getStore('devfx-indigo-loom' as StoreId);
    expect(staffView.profile.name).toBe('Indigo Loom Studio');
    expect(staffView.taxProfile).toBeNull();
  });

  it('refuses profile, hours, and closure mutations from staff members (42501)', async () => {
    const repo = makeRepo(defaultStaff);
    const store = await repo.getStore('devfx-indigo-loom' as StoreId);
    expect(store.profile.name).toBeDefined();

    await expect(
      repo.updateProfile('devfx-indigo-loom' as StoreId, {
        expectedRevision: store.profile.revision,
        name: 'Unauthorized Edit',
        address: 'Some address',
      })
    ).rejects.toThrow('Staff members have read-only access');

    await expect(
      repo.replaceHours('devfx-indigo-loom' as StoreId, store.scheduleRevision, [
        { isoWeekday: 1, opensAt: '10:00', closesAt: '20:00' },
      ])
    ).rejects.toThrow('Staff members have read-only access');

    await expect(
      repo.setException('devfx-indigo-loom' as StoreId, store.scheduleRevision, {
        localDate: TOMORROW_IST,
        isClosed: true,
        reason: 'New Year Eve',
      })
    ).rejects.toThrow('Staff members have read-only access');

    await expect(
      repo.deleteException('devfx-indigo-loom' as StoreId, store.scheduleRevision, '2026-11-15')
    ).rejects.toThrow('Staff members have read-only access');
  });

  it('refuses mutations for suspended stores (42501)', async () => {
    const repo = makeRepo(defaultOwner);
    const store = await repo.getStore('devfx-mira-handloom' as StoreId);
    expect(store.profile.status).toBe('suspended');

    await expect(
      repo.updateProfile('devfx-mira-handloom' as StoreId, {
        expectedRevision: store.profile.revision,
        name: 'Attempted Suspended Edit',
        address: 'Some address',
      })
    ).rejects.toThrow('Store is suspended');

    await expect(
      repo.replaceHours('devfx-mira-handloom' as StoreId, store.scheduleRevision, [])
    ).rejects.toThrow('Store is suspended');
  });

  it('returns not_found (404) for foreign or non-existent stores', async () => {
    const repo = makeRepo(defaultStaff);
    await expect(repo.getStore('devfx-kora-threads' as StoreId)).rejects.toThrow('Store not found.');
    await expect(repo.getStore('devfx-nonexistent' as StoreId)).rejects.toThrow('Store not found.');
  });
});
