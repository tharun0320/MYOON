import { describe, expect, it } from 'vitest';
import {
  evaluateStoreOpenState,
  formatOperatingHours,
  isOvernightInterval,
  isValidContactPhone,
  SellerStoreDetailsSchema,
  SellerStoreRpc,
  StoreDeliveryPolicySummarySchema,
  StoreHourExceptionSchema,
  StoreHourSchema,
  StoreProfileSchema,
  StoreTaxProfileSummarySchema,
  validateWeeklyHours,
} from '../index';

describe('Store Management Contracts (Stage S1B-4A)', () => {
  const validProfile = {
    id: 'devfx-indigo-loom',
    name: 'Indigo Loom Studio',
    categoryLabel: 'Artisanal Handlooms',
    fashionGroups: ['women', 'sustainable'],
    logoUrl: '/placeholder-logo.png',
    coverImageUrl: '/placeholder-cover.png',
    address: '14 Sample Street, Test Nagar, Chennai',
    description: 'Contemporary artisanal handloom clothing and bespoke sarees.',
    contactEmail: 'contact@indigoloom.invalid',
    contactPhone: '+91 98765 43210',
    timeZone: 'Asia/Kolkata',
    status: 'approved',
    isVerified: true,
    locationVerified: true,
    isDemo: true,
    updatedAt: '2026-11-12T10:00:00Z',
    revision: 1,
  };

  it('validates a correct store profile including cleared logoUrl and non-null empty coverImageUrl', () => {
    expect(StoreProfileSchema.safeParse(validProfile).success).toBe(true);
    expect(
      StoreProfileSchema.safeParse({
        ...validProfile,
        logoUrl: null,
        coverImageUrl: '',
      }).success
    ).toBe(true);
    expect(
      StoreProfileSchema.safeParse({
        ...validProfile,
        coverImageUrl: null,
      }).success
    ).toBe(false);
  });

  it('rejects invalid store status, name, email, or phone', () => {
    expect(StoreProfileSchema.safeParse({ ...validProfile, status: 'invalid_status' }).success).toBe(false);
    expect(StoreProfileSchema.safeParse({ ...validProfile, name: '' }).success).toBe(false);
    expect(StoreProfileSchema.safeParse({ ...validProfile, contactEmail: 'not-an-email' }).success).toBe(false);
    expect(StoreProfileSchema.safeParse({ ...validProfile, contactPhone: 'abc-123' }).success).toBe(false);
    expect(isValidContactPhone('+91 98765 43210')).toBe(true);
    expect(isValidContactPhone('9876543210')).toBe(true);
    expect(isValidContactPhone('123')).toBe(false);
  });

  it('validates regular and overnight store operating hours and rejects equal open/close times', () => {
    const regularHour = {
      isoWeekday: 1,
      opensAt: '10:00',
      closesAt: '21:00',
    };
    expect(StoreHourSchema.safeParse(regularHour).success).toBe(true);
    expect(isOvernightInterval(regularHour.opensAt, regularHour.closesAt)).toBe(false);
    expect(formatOperatingHours(regularHour.opensAt, regularHour.closesAt)).toBe('10:00 – 21:00');

    const overnightHour = {
      isoWeekday: 6,
      opensAt: '18:00',
      closesAt: '02:00',
    };
    expect(StoreHourSchema.safeParse(overnightHour).success).toBe(true);
    expect(isOvernightInterval(overnightHour.opensAt, overnightHour.closesAt)).toBe(true);
    expect(formatOperatingHours(overnightHour.opensAt, overnightHour.closesAt)).toBe('18:00 – 02:00 (overnight)');

    expect(StoreHourSchema.safeParse({ isoWeekday: 1, opensAt: '10:00', closesAt: '10:00' }).success).toBe(false);
    expect(isOvernightInterval('10:00', '10:00')).toBe(false);
  });

  it('rejects invalid weekday numbers and malformed time strings', () => {
    expect(StoreHourSchema.safeParse({ isoWeekday: 0, opensAt: '10:00', closesAt: '20:00' }).success).toBe(false);
    expect(StoreHourSchema.safeParse({ isoWeekday: 8, opensAt: '10:00', closesAt: '20:00' }).success).toBe(false);
    expect(StoreHourSchema.safeParse({ isoWeekday: 1, opensAt: '25:00', closesAt: '20:00' }).success).toBe(false);
  });

  it('validates multi-interval schedules and rejects overlaps including Sunday-to-Monday crossover', () => {
    // Valid split shift + back-to-back touching interval
    const validSplit = validateWeeklyHours([
      { isoWeekday: 1, opensAt: '09:00', closesAt: '13:00' },
      { isoWeekday: 1, opensAt: '16:00', closesAt: '21:00' },
      { isoWeekday: 2, opensAt: '09:00', closesAt: '13:00' },
      { isoWeekday: 2, opensAt: '13:00', closesAt: '18:00' },
    ]);
    expect(validSplit.valid).toBe(true);

    // Same-day overlap
    const sameDayOverlap = validateWeeklyHours([
      { isoWeekday: 1, opensAt: '09:00', closesAt: '14:00' },
      { isoWeekday: 1, opensAt: '13:00', closesAt: '20:00' },
    ]);
    expect(sameDayOverlap.valid).toBe(false);

    // Cross-midnight Monday -> Tuesday overlap
    const monTueOverlap = validateWeeklyHours([
      { isoWeekday: 1, opensAt: '18:00', closesAt: '02:00' },
      { isoWeekday: 2, opensAt: '01:30', closesAt: '10:00' },
    ]);
    expect(monTueOverlap.valid).toBe(false);

    // Sunday -> Monday overnight wrap-around overlap
    const sunMonOverlap = validateWeeklyHours([
      { isoWeekday: 7, opensAt: '18:00', closesAt: '02:00' },
      { isoWeekday: 1, opensAt: '01:00', closesAt: '12:00' },
    ]);
    expect(sunMonOverlap.valid).toBe(false);
  });

  const holidayException = {
    localDate: '2026-11-15',
    isClosed: true,
    reason: 'Diwali Holiday',
  };

  it('validates all-day closures and special hours exceptions, rejecting equal special hours', () => {
    expect(StoreHourExceptionSchema.safeParse(holidayException).success).toBe(true);

    const specialHoursException = {
      localDate: '2026-11-20',
      isClosed: false,
      opensAt: '12:00',
      closesAt: '18:00',
      reason: 'Special Festive Evening Hours',
    };
    expect(StoreHourExceptionSchema.safeParse(specialHoursException).success).toBe(true);

    expect(
      StoreHourExceptionSchema.safeParse({
        localDate: '2026-11-20',
        isClosed: false,
        opensAt: '12:00',
        closesAt: '12:00',
      }).success
    ).toBe(false);

    // If not closed all day, opensAt and closesAt must both be supplied
    const missingHoursException = {
      localDate: '2026-11-20',
      isClosed: false,
      reason: 'Should fail without hours',
    };
    expect(StoreHourExceptionSchema.safeParse(missingHoursException).success).toBe(false);
  });

  it('evaluates live store_open_state in Asia/Kolkata matching SQL semantics', () => {
    const tz = 'Asia/Kolkata';

    // Empty schedule -> unknown
    expect(
      evaluateStoreOpenState({
        timeZone: tz,
        weeklyHours: [],
        exceptions: [],
        at: new Date('2026-11-13T07:00:00Z'), // 12:30 IST Friday
      }).state
    ).toBe('unknown');

    // Weekday boundaries + exact open inclusive / exact close exclusive (2026-11-13 is Friday, isoWeekday 5)
    const fridayHours = [{ isoWeekday: 5, opensAt: '10:30', closesAt: '21:00' }];
    // 10:30:00 IST == 05:00:00Z -> open
    expect(
      evaluateStoreOpenState({ timeZone: tz, weeklyHours: fridayHours, exceptions: [], at: new Date('2026-11-13T05:00:00Z') }).state
    ).toBe('open');
    // 20:59:59 IST == 15:29:59Z -> open
    expect(
      evaluateStoreOpenState({ timeZone: tz, weeklyHours: fridayHours, exceptions: [], at: new Date('2026-11-13T15:29:59Z') }).state
    ).toBe('open');
    // 21:00:00 IST == 15:30:00Z -> closed
    expect(
      evaluateStoreOpenState({ timeZone: tz, weeklyHours: fridayHours, exceptions: [], at: new Date('2026-11-13T15:30:00Z') }).state
    ).toBe('closed');

    // UTC day rollover vs IST: 2026-11-13T19:00:00Z is 2026-11-14 00:30:00 IST (Saturday!)
    const sunOvernight = [{ isoWeekday: 7, opensAt: '18:00', closesAt: '02:00' }];
    // Monday 2026-11-16 01:30:00 IST == Sunday 2026-11-15T20:00:00Z -> open from Sunday overnight
    expect(
      evaluateStoreOpenState({
        timeZone: tz,
        weeklyHours: sunOvernight,
        exceptions: [],
        at: new Date('2026-11-15T20:00:00Z'),
      }).state
    ).toBe('open');

    // Yesterday's closed exception blocks yesterday's weekly overnight tail today (20261105085901 migration fix)
    expect(
      evaluateStoreOpenState({
        timeZone: tz,
        weeklyHours: sunOvernight,
        exceptions: [{ localDate: '2026-11-15', isClosed: true, reason: 'Closed Sunday' }],
        at: new Date('2026-11-15T20:00:00Z'), // Monday 01:30 IST
      }).state
    ).toBe('closed');

    // Yesterday's overnight special-hours exception carries into early morning today
    expect(
      evaluateStoreOpenState({
        timeZone: tz,
        weeklyHours: [],
        exceptions: [{ localDate: '2026-11-15', isClosed: false, opensAt: '19:00', closesAt: '02:00' }],
        at: new Date('2026-11-15T20:00:00Z'), // Monday 01:30 IST
      }).state
    ).toBe('open');
  });

  it('validates delivery policy and tax profile summaries', () => {
    const deliveryPolicy = {
      status: 'ACTIVE',
      coverageMode: 'EXPLICIT_PIN_ALLOWLIST',
      baseFeePaise: 4900,
      minOrderPaise: 50000,
      freeDeliveryThresholdPaise: 150000,
      quoteValiditySeconds: 900,
      serviceablePincodesCount: 42,
      samplePincodes: ['600001', '600002', '600017'],
      approvalNotes: 'Standard boutique delivery policy approved',
    };
    expect(StoreDeliveryPolicySummarySchema.safeParse(deliveryPolicy).success).toBe(true);

    const taxProfile = {
      legalName: 'Indigo Loom Handloom LLP',
      tradeName: 'Indigo Loom Studio',
      gstin: '33AABCI1234F1Z5',
      gstRegistered: true,
      sellerStateCode: '33',
      taxpayerType: 'regular',
      taxModel: 'inclusive',
      deliveryTaxRateBasisPoints: 1800,
      taxInvoiceEligible: true,
      verificationStatus: 'verified',
      verifiedAt: '2026-10-15T09:00:00Z',
      verificationSource: 'GSTN Portal API',
    };
    expect(StoreTaxProfileSummarySchema.safeParse(taxProfile).success).toBe(true);

    const storeDetails = {
      profile: validProfile,
      weeklyHours: [
        { isoWeekday: 1, opensAt: '10:00', closesAt: '21:00' },
        { isoWeekday: 2, opensAt: '10:00', closesAt: '21:00' },
      ],
      exceptions: [holidayException],
      deliveryPolicy,
      taxProfile,
      scheduleRevision: 1,
    };
    expect(SellerStoreDetailsSchema.safeParse(storeDetails).success).toBe(true);
  });

  it('validates SellerStoreRpc parameter schemas including revision and overlap rules', () => {
    expect(
      SellerStoreRpc.seller_store_get.params.safeParse({
        p_store_id: 'devfx-indigo-loom',
      }).success
    ).toBe(true);

    expect(
      SellerStoreRpc.seller_store_profile_update.params.safeParse({
        p_store_id: 'devfx-indigo-loom',
        p_expected_revision: 1,
        p_name: 'Indigo Loom Studio Updated',
        p_description: 'Updated description',
        p_address: 'New address, Chennai',
        p_contact_email: 'new@indigoloom.invalid',
        p_cover_image_url: '',
      }).success
    ).toBe(true);

    // cover_image_url is non-nullable in SQL
    expect(
      SellerStoreRpc.seller_store_profile_update.params.safeParse({
        p_store_id: 'devfx-indigo-loom',
        p_expected_revision: 1,
        p_name: 'Indigo Loom',
        p_address: 'New address',
        p_cover_image_url: null,
      }).success
    ).toBe(false);

    expect(
      SellerStoreRpc.seller_store_hours_replace.params.safeParse({
        p_store_id: 'devfx-indigo-loom',
        p_expected_revision: 1,
        p_hours: [{ isoWeekday: 1, opensAt: '10:00', closesAt: '21:00' }],
      }).success
    ).toBe(true);

    // Overlapping hours rejected in RPC schema
    expect(
      SellerStoreRpc.seller_store_hours_replace.params.safeParse({
        p_store_id: 'devfx-indigo-loom',
        p_expected_revision: 1,
        p_hours: [
          { isoWeekday: 1, opensAt: '10:00', closesAt: '16:00' },
          { isoWeekday: 1, opensAt: '15:00', closesAt: '21:00' },
        ],
      }).success
    ).toBe(false);

    expect(
      SellerStoreRpc.seller_store_hour_exception_set.params.safeParse({
        p_store_id: 'devfx-indigo-loom',
        p_expected_revision: 1,
        p_exception: {
          localDate: '2026-12-25',
          isClosed: true,
          reason: 'Christmas Holiday',
        },
      }).success
    ).toBe(true);

    expect(
      SellerStoreRpc.seller_store_hour_exception_delete.params.safeParse({
        p_store_id: 'devfx-indigo-loom',
        p_expected_revision: 1,
        p_local_date: '2026-12-25',
      }).success
    ).toBe(true);
  });
});
